function result = identify_v003_fbsm_energy_dynamics(caseId)
% Identify phase and upper/lower FBSM energy dynamics and screen a
% physically derived upper/lower circulating-current damping term.
if nargin < 1 || strlength(string(caseId)) == 0
    caseId = 'R0_repaired_no_preview_dq_slew_r2';
end
caseId = char(string(caseId));
repoRoot = fileparts(fileparts(mfilename('fullpath')));
caseDir = fullfile(repoRoot,'results','repaired_v003',caseId);
saved = load(fullfile(caseDir,[caseId '.mat']),'data','result');
plant = v003_repaired_plant();

[t,dbg] = uniform_trace(saved.data.t,saved.data.dbg,0.220,0.900,50e-6);
Ts = median(diff(t));
smoothN = max(round(1.0e-3/Ts),1);
smoothSignal = @(x) movmean(x,smoothN,'Endpoints','shrink');
armCurrent = interp1(saved.data.tArm,saved.data.arm,t,'linear','extrap');
assert(all(isfinite(armCurrent),'all'),'V003:W7:ArmCurrentFinite', ...
    'Interpolated arm-current trace contains nonfinite values.');
armCurrent = smoothSignal(armCurrent);
vInserted = smoothSignal(dbg(:,193:198));
wArmMeasured = smoothSignal(dbg(:,212:217));
dWArm = gradient_matrix(wArmMeasured,Ts);
armRows = table();
armLabels = ["AP";"AL";"BP";"BL";"CP";"CL"];
for armIndex = 1:6
    fitArm = fit_one_input(vInserted(:,armIndex).*armCurrent(:,armIndex), ...
        dWArm(:,armIndex));
    armRows = [armRows; table(armLabels(armIndex),fitArm.gain, ...
        fitArm.offset,fitArm.nrmse)]; %#ok<AGROW>
end
armRows.Properties.VariableNames = {'arm','inserted_power_to_dW_gain', ...
    'offset_W','NRMSE'};
wPhase = smoothSignal(dbg(:,218:220));
wUl = smoothSignal(dbg(:,222:224));
vPhase = smoothSignal(dbg(:,84:86));
iLine = smoothSignal(dbg(:,7:9));
iCirc = smoothSignal(dbg(:,73:75));
vdc = smoothSignal(dbg(:,243));

dWPhase = gradient_matrix(wPhase,Ts);
dWUl = gradient_matrix(wUl,Ts);
phaseRows = table();
phaseModel = zeros(3,3);
ulModel = zeros(3,3);
for phase = 1:3
    xPhase = [vPhase(:,phase).*iLine(:,phase), ...
        vdc.*iCirc(:,phase)];
    fitPhase = fit_two_input(xPhase,dWPhase(:,phase));
    xUl = [-2.0*vPhase(:,phase).*iCirc(:,phase), ...
        -0.5*vdc.*iLine(:,phase)];
    fitUl = fit_two_input(xUl,dWUl(:,phase));
    phaseModel(phase,:) = fitPhase.beta;
    ulModel(phase,:) = fitUl.beta;
    phaseRows = [phaseRows; table(phase,"phase_energy", ...
        fitPhase.beta(2),fitPhase.beta(3),fitPhase.nrmse); ...
        table(phase,"upper_lower_energy",fitUl.beta(2), ...
        fitUl.beta(3),fitUl.nrmse)]; %#ok<AGROW>
end
phaseRows.Properties.VariableNames = {'phase','equation', ...
    'power_term_1_gain','power_term_2_gain','NRMSE'};

ulTauCandidates = [0.0015 0.002 0.003 0.005 0.0075 0.010].';
phaseTauCandidates = [0.003 0.005 0.0075 0.010 0.015].';
sweep = table();
bestScore = inf;
best = struct();
for ku = 1:numel(ulTauCandidates)
    for kp = 1:numel(phaseTauCandidates)
        candidate = simulate_energy_damping(t,wPhase,wUl,vPhase, ...
            iLine,iCirc,vdc,dWPhase,dWUl,phaseModel,ulModel, ...
            plant,ulTauCandidates(ku),phaseTauCandidates(kp),160.0);
        lowerMargin = candidate.vArmEqMin_V-0.90*plant.Vcap_nom_V;
        upperMargin = 1.10*plant.Vcap_nom_V-candidate.vArmEqMax_V;
        violation = max(-lowerMargin,0.0)+max(-upperMargin,0.0);
        score = 100.0*violation+candidate.iAddAbsMax_A+ ...
            0.01*candidate.phaseSpreadMax_J+0.005*candidate.ulAbsMax_J;
        sweep = [sweep; table(ulTauCandidates(ku), ...
            phaseTauCandidates(kp),candidate.kUl_A_per_J, ...
            candidate.kPhase_A_per_J,candidate.iUlAbsMax_A, ...
            candidate.iPhaseAddAbsMax_A,candidate.iAddAbsMax_A, ...
            candidate.vArmEqMin_V,candidate.vArmEqMax_V, ...
            candidate.phaseSpreadMax_J,candidate.ulAbsMax_J, ...
            lowerMargin,upperMargin,score)]; %#ok<AGROW>
        if lowerMargin >= 10.0 && upperMargin >= 10.0 && ...
                candidate.iAddAbsMax_A <= 160.0 && score < bestScore
            bestScore = score;
            best = candidate;
            best.ul_tau_s = ulTauCandidates(ku);
            best.phase_tau_s = phaseTauCandidates(kp);
        end
    end
end
sweep.Properties.VariableNames = {'ul_time_constant_s', ...
    'phase_time_constant_s','kUl_A_per_J','kPhase_A_per_J', ...
    'iUl_abs_max_A','iPhase_add_abs_max_A','iTotal_add_abs_max_A', ...
    'Varm_eq_min_V','Varm_eq_max_V','phase_spread_max_J', ...
    'upper_lower_abs_max_J', ...
    'lower_margin_V','upper_margin_V','screening_score'};
if ~isfield(best,'ul_tau_s')
    [~,bestIndex] = min(sweep.screening_score);
    best = simulate_energy_damping(t,wPhase,wUl,vPhase, ...
        iLine,iCirc,vdc,dWPhase,dWUl,phaseModel,ulModel,plant, ...
        sweep.ul_time_constant_s(bestIndex), ...
        sweep.phase_time_constant_s(bestIndex),160.0);
    best.ul_tau_s = sweep.ul_time_constant_s(bestIndex);
    best.phase_tau_s = sweep.phase_time_constant_s(bestIndex);
end

outDir = fullfile(repoRoot,'results','repaired_v003','W7_fbsm_repair');
if ~exist(outDir,'dir')
    mkdir(outDir);
end
writetable(phaseRows,fullfile(outDir,'W7_fbsm_energy_equation_fit.csv'));
writetable(armRows,fullfile(outDir,'W7_fbsm_arm_power_sign_fit.csv'));
writetable(sweep,fullfile(outDir,'W7_fbsm_damping_screen.csv'));
write_screen_figure(t,wPhase,wUl,best,plant,fullfile(outDir, ...
    'W7_fbsm_damping_screen.png'));

result = struct();
result.case_id = caseId;
result.phase_models = phaseRows;
result.arm_power_models = armRows;
result.sweep = sweep;
result.selected_ul_time_constant_s = best.ul_tau_s;
result.selected_phase_time_constant_s = best.phase_tau_s;
result.selected_kUl_A_per_J = best.kUl_A_per_J;
result.selected_kPhase_A_per_J = best.kPhase_A_per_J;
result.selected_iAdd_abs_max_A = best.iAddAbsMax_A;
result.selected_predicted_arm_min_V = best.vArmEqMin_V;
result.selected_predicted_arm_max_V = best.vArmEqMax_V;
result.offline_constraint_pass = best.vArmEqMin_V >= ...
    0.90*plant.Vcap_nom_V && best.vArmEqMax_V <= ...
    1.10*plant.Vcap_nom_V && best.iAddAbsMax_A <= 160.0;
if result.offline_constraint_pass
    result.status = 'offline_screen_requires_short_full_switching_validation';
else
    result.status = 'no_offline_candidate_meets_constraints';
end
selection = table(string(caseId),best.ul_tau_s,best.phase_tau_s, ...
    best.kUl_A_per_J,best.kPhase_A_per_J,best.iAddAbsMax_A, ...
    best.vArmEqMin_V,best.vArmEqMax_V,string(result.status), ...
    'VariableNames',{'case_id','selected_ul_tau_s', ...
    'selected_phase_tau_s','selected_kUl_A_per_J', ...
    'selected_kPhase_A_per_J','predicted_iAdd_abs_max_A', ...
    'predicted_arm_min_V','predicted_arm_max_V','status'});
writetable(selection,fullfile(outDir, ...
    'W7_fbsm_damping_selection.csv'));
disp(phaseRows);
disp(armRows);
disp(sweep);
disp(selection);
end

function [tq,xq] = uniform_trace(t,x,t0,t1,Ts)
tq = (ceil(t0/Ts)*Ts:Ts:min(floor(t1/Ts)*Ts,t(end))).';
xq = interp1(t,x,tq,'linear');
assert(all(isfinite(xq),'all'),'V003:W7:FbsmFinite', ...
    'FBSM identification trace contains nonfinite values.');
end

function dx = gradient_matrix(x,Ts)
dx = zeros(size(x));
for k = 1:size(x,2)
    dx(:,k) = gradient(x(:,k),Ts);
end
end

function fit = fit_two_input(x,y)
x = double(x);
y = double(y);
finiteRows = all(isfinite(x),2) & isfinite(y);
x = x(finiteRows,:);
y = y(finiteRows);
assert(size(x,1) >= 100,'V003:W7:RegressionSamples', ...
    'Insufficient finite samples for the two-input energy fit.');
scales = max(std(x,0,1),1.0);
design = [ones(size(x,1),1),x./scales];
betaScaled = design\y;
beta = [betaScaled(1),betaScaled(2)/scales(1), ...
    betaScaled(3)/scales(2)];
yHat = beta(1)+beta(2)*x(:,1)+beta(3)*x(:,2);
fit = struct('beta',beta,'nrmse', ...
    1.0-norm(y-yHat)/max(norm(y-mean(y)),eps));
end

function fit = fit_one_input(x,y)
x = double(x(:));
y = double(y(:));
finiteRows = isfinite(x) & isfinite(y);
x = x(finiteRows);
y = y(finiteRows);
assert(numel(x) >= 100,'V003:W7:RegressionSamples', ...
    'Insufficient finite samples for the arm-power energy fit.');
scale = max(std(x),1.0);
design = [ones(numel(x),1),x/scale];
beta = design\y;
gain = beta(2)/scale;
yHat = beta(1)+gain*x;
fit = struct('offset',beta(1),'gain',gain,'nrmse', ...
    1.0-norm(y-yHat)/max(norm(y-mean(y)),eps));
end

function out = simulate_energy_damping(t,wPhaseMeasured,wUlMeasured, ...
    vPhase,iLine,iCirc,vdc,dWPhaseMeasured,dWUlMeasured, ...
    phaseModel,ulModel,plant,ulTau,phaseTau,limitA)
Ts = median(diff(t));
n = numel(t);
wPhase = zeros(n,3);
wUl = zeros(n,3);
iUl = zeros(n,3);
iPhaseAdd = zeros(n,3);
iAdd = zeros(n,3);
wPhase(1,:) = wPhaseMeasured(1,:);
wUl(1,:) = wUlMeasured(1,:);
kUl = 1.0/(max(ulTau,1.0e-3)*sqrt(2.0)* ...
    (plant.Vll_rms_V/sqrt(3.0)));
kPhase = 1.0/(max(phaseTau,1.0e-3)*plant.Vdc_bus_ref_V);
kPhaseBaseline = 1.0e-3*2.0;
vRegularization = 0.15*sqrt(2.0)*(plant.Vll_rms_V/sqrt(3.0));
for k = 1:n-1
    phaseAverage = mean(wPhase(k,:));
    phaseAverageMeasured = mean(wPhaseMeasured(k,:));
    pPhase = vPhase(k,:).*iLine(k,:);
    pPhaseDeviation = pPhase-mean(pPhase);
    phasePowerGain = mean(phaseModel(:,2));
    phaseCurrentGain = max(mean(phaseModel(:,3)),0.10);
    iPhaseDesired = ((phaseAverage-wPhase(k,:))/ ...
        max(phaseTau,1.0e-3)-phasePowerGain*pPhaseDeviation)/ ...
        max(phaseCurrentGain*vdc(k),1000.0);
    iPhaseDesired = iPhaseDesired-mean(iPhaseDesired);
    iPhaseBaseline = kPhaseBaseline* ...
        (phaseAverageMeasured-wPhaseMeasured(k,:));
    iPhaseBaseline = iPhaseBaseline-mean(iPhaseBaseline);
    iBase = iCirc(k,:)-iPhaseBaseline+iPhaseDesired;
    for phase = 1:3
        ulCurrentGain = ulModel(phase,2);
        ulLineGain = ulModel(phase,3);
        dUlBase = ulCurrentGain*(-2.0*vPhase(k,phase)*iBase(phase))+ ...
            ulLineGain*(-0.5*vdc(k)*iLine(k,phase));
        denominator = (2.0*ulCurrentGain*vPhase(k,phase))^2+ ...
            (2.0*ulCurrentGain*vRegularization)^2;
        iUl(k,phase) = 2.0*ulCurrentGain*vPhase(k,phase)* ...
            (dUlBase+wUl(k,phase)/max(ulTau,1.0e-3))/ ...
            max(denominator,1.0);
        iUl(k,phase) = min(max(iUl(k,phase),-limitA),limitA);
        iPhaseAdd(k,phase) = iPhaseDesired(phase)- ...
            iPhaseBaseline(phase);
    end
    iUl(k,:) = project_zero_sum_box3(iUl(k,:),limitA);
    iAdd(k,:) = iUl(k,:)+iPhaseAdd(k,:);
    iAdd(k,:) = project_zero_sum_box3(iAdd(k,:),limitA);
    for phase = 1:3
        phaseCurrentTerm = vdc(k)*iCirc(k,phase);
        ulCurrentTerm = -2.0*vPhase(k,phase)*iCirc(k,phase);
        phaseExternal = dWPhaseMeasured(k,phase)- ...
            phaseModel(phase,3)*phaseCurrentTerm;
        ulExternal = dWUlMeasured(k,phase)- ...
            ulModel(phase,2)*ulCurrentTerm;
        dPhaseNew = phaseExternal+phaseModel(phase,3)*vdc(k)* ...
            (iCirc(k,phase)+iAdd(k,phase));
        dUlNew = ulExternal+ulModel(phase,2)*(-2.0*vPhase(k,phase)* ...
            (iCirc(k,phase)+iAdd(k,phase)));
        wPhase(k+1,phase) = max(wPhase(k,phase)+Ts*dPhaseNew,100.0);
        wUl(k+1,phase) = wUl(k,phase)+Ts*dUlNew;
    end
end
iUl(end,:) = iUl(end-1,:);
iPhaseAdd(end,:) = iPhaseAdd(end-1,:);
iAdd(end,:) = iAdd(end-1,:);
wUpper = 0.5*(wPhase+wUl);
wLower = 0.5*(wPhase-wUl);
wArm = [wUpper(:,1),wLower(:,1),wUpper(:,2),wLower(:,2), ...
    wUpper(:,3),wLower(:,3)];
vArmEq = sqrt(max(2.0*wArm/(plant.Nmmc*plant.C0_F),0.0));
out = struct();
out.t = t;
out.wPhase = wPhase;
out.wUl = wUl;
out.iUl = iUl;
out.iPhaseAdd = iPhaseAdd;
out.iAdd = iAdd;
out.vArmEq = vArmEq;
out.kUl_A_per_J = kUl;
out.kPhase_A_per_J = kPhase;
out.iUlAbsMax_A = max(abs(iUl),[],'all');
out.iPhaseAddAbsMax_A = max(abs(iPhaseAdd),[],'all');
out.iAddAbsMax_A = max(abs(iAdd),[],'all');
out.vArmEqMin_V = min(vArmEq,[],'all');
out.vArmEqMax_V = max(vArmEq,[],'all');
out.phaseSpreadMax_J = max(max(wPhase,[],2)-min(wPhase,[],2));
out.ulAbsMax_J = max(abs(wUl),[],'all');
end

function x = project_zero_sum_box3(x,limitValue)
x = x-mean(x);
peak = max(abs(x));
if peak > limitValue
    x = x*(limitValue/peak);
end
end

function write_screen_figure(t,wPhase,wUl,best,plant,fileName)
measuredUpper = 0.5*(wPhase+wUl);
measuredLower = 0.5*(wPhase-wUl);
measuredArm = [measuredUpper(:,1),measuredLower(:,1), ...
    measuredUpper(:,2),measuredLower(:,2), ...
    measuredUpper(:,3),measuredLower(:,3)];
vMeasured = sqrt(max(2.0*measuredArm/(plant.Nmmc*plant.C0_F),0.0));
fig = figure('Visible','off','Color','w','Position',[80 80 1240 850]);
layout = tiledlayout(fig,3,1,'TileSpacing','compact','Padding','compact');
nexttile(layout);
plot(t,vMeasured,'LineWidth',0.8); hold on;
yline(0.9*plant.Vcap_nom_V,'k--');
yline(1.1*plant.Vcap_nom_V,'k--');
grid on; ylabel('Measured arm V_{eq} (V)');
nexttile(layout);
plot(t,best.vArmEq,'LineWidth',0.8); hold on;
yline(0.9*plant.Vcap_nom_V,'k--');
yline(1.1*plant.Vcap_nom_V,'k--');
grid on; ylabel('Screened arm V_{eq} (V)');
nexttile(layout);
plot(t,best.iAdd,'LineWidth',0.9); grid on;
ylabel('Added iZ (A)'); xlabel('Time (s)');
legend('A','B','C','Location','northwest','NumColumns',3);
title(layout,sprintf( ...
    'Offline coordinated energy screen, tauUL %.1f ms, tauPhase %.1f ms', ...
    1e3*best.ul_tau_s,1e3*best.phase_tau_s));
exportgraphics(fig,fileName,'Resolution',180);
close(fig);
end
