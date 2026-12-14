function report = replay_v003_incremental_arm_energy_mpc(caseId)
%REPLAY_V003_INCREMENTAL_ARM_ENERGY_MPC Replay the executable MPC action.
% The recorded trace supplies the non-circulating-current arm-power terms.
% The replay replaces only the zero-sum circulating-current distribution.

if nargin < 1 || strlength(string(caseId)) == 0
    caseId = 'R0_arm_energy_mpc_no_preview_full_r2';
end
caseId = char(string(caseId));
repoRoot = fileparts(fileparts(mfilename('fullpath')));
caseDir = fullfile(repoRoot,'results','repaired_v003',caseId);
saved = load(fullfile(caseDir,[caseId '.mat']),'data');
plant = v003_repaired_plant();

[t,dbg] = uniform_trace(saved.data.t,saved.data.dbg,0.020,0.900,50e-6);
Ts = median(diff(t));
smoothN = max(round(1.0e-3/Ts),1);
smoothSignal = @(x) movmean(x,smoothN,'Endpoints','shrink');
wPhaseMeasured = smoothSignal(dbg(:,218:220));
wUlMeasured = smoothSignal(dbg(:,222:224));
vPhase = smoothSignal(dbg(:,84:86));
iLine = smoothSignal(dbg(:,7:9));
iCircMeasured = smoothSignal(dbg(:,73:75));
vdc = smoothSignal(dbg(:,243));
pGridCommand = smoothSignal(dbg(:,3));
iCommonFeedforward = smoothSignal(dbg(:,250));

dWPhaseMeasured = gradient_matrix(wPhaseMeasured,Ts);
dWUlMeasured = gradient_matrix(wUlMeasured,Ts);
phaseExternal = dWPhaseMeasured-vdc.*iCircMeasured;
ulExternal = dWUlMeasured+2.0*vPhase.*iCircMeasured;
commonMeasured = mean(iCircMeasured,2);

replay = simulate_incremental_controller(t,wPhaseMeasured,wUlMeasured, ...
    vPhase,iLine,vdc,pGridCommand,iCommonFeedforward,commonMeasured, ...
    phaseExternal,ulExternal,plant);
direct = simulate_direct_controller(t,wPhaseMeasured,wUlMeasured, ...
    vPhase,iLine,vdc,commonMeasured,phaseExternal,ulExternal,plant);
measured = energy_metrics(wPhaseMeasured,wUlMeasured,zeros(size(t)),plant);

report = [metric_row("measured production",measured); ...
    metric_row("incremental executable MPC replay",replay); ...
    metric_row("direct absolute arm-energy FCS replay",direct)];
outDir = fullfile(repoRoot,'results','repaired_v003','W7_fbsm_repair');
if exist(outDir,'dir') ~= 7
    mkdir(outDir);
end
writetable(report,fullfile(outDir, ...
    'W7_incremental_arm_energy_mpc_replay.csv'));
write_figure(t,wPhaseMeasured,wUlMeasured,replay,direct,plant,fullfile(outDir, ...
    'W7_incremental_arm_energy_mpc_replay.png'));
disp(report);
end

function out = simulate_direct_controller(t,wPhaseMeasured,wUlMeasured, ...
    vPhase,iLine,vdc,commonMeasured,phaseExternal,ulExternal,plant)
Ts = median(diff(t));
n = numel(t);
wPhase = zeros(n,3);
wUl = zeros(n,3);
zeroReference = zeros(n,3);
wPhase(1,:) = wPhaseMeasured(1,:);
wUl(1,:) = wUlMeasured(1,:);

zeroHold = zeros(1,3);
lastUpdate = t(1)-1.0e-3;
candidateStep = 20.0;
distributionLimit = 160.0;
horizon = 2.0e-3;
armNominal = plant.Nmmc*0.5*plant.C0_F*plant.Vcap_nom_V^2;
hardLow = 0.90^2*armNominal;
hardHigh = 1.10^2*armNominal;
for k = 1:n-1
    if t(k)+1.0e-12 >= lastUpdate+0.99e-3
        bestHard = inf;
        bestSpread = inf;
        bestMove = inf;
        bestZero = zeroHold;
        for qa = -8:8
            for qb = -8:8
                zeroCandidate = candidateStep*[qa,qb,-qa-qb];
                if max(abs(zeroCandidate)) <= distributionLimit+1.0e-9
                    iCandidate = commonMeasured(k)+zeroCandidate;
                    wPhasePred = wPhase(k,:)+horizon*( ...
                        vPhase(k,:).*iLine(k,:)+vdc(k)*iCandidate);
                    wUlPred = wUl(k,:)+horizon*( ...
                        -2.0*vPhase(k,:).*iCandidate- ...
                        0.5*vdc(k)*iLine(k,:));
                    wArmPred = arm_energy_vector(wPhasePred,wUlPred);
                    hard = max([max(hardLow-wArmPred), ...
                        max(wArmPred-hardHigh),0.0]);
                    spread = max(wArmPred)-min(wArmPred);
                    movement = sum((zeroCandidate-zeroHold).^2);
                    if lexicographically_better(hard,spread,movement, ...
                            bestHard,bestSpread,bestMove)
                        bestHard = hard;
                        bestSpread = spread;
                        bestMove = movement;
                        bestZero = zeroCandidate;
                    end
                end
            end
        end
        zeroHold = bestZero;
        lastUpdate = t(k);
    end
    zeroReference(k,:) = zeroHold;
    iAlternative = commonMeasured(k)+zeroHold;
    wPhase(k+1,:) = max(wPhase(k,:)+Ts*(phaseExternal(k,:)+ ...
        vdc(k)*iAlternative),100.0);
    wUl(k+1,:) = wUl(k,:)+Ts*(ulExternal(k,:)- ...
        2.0*vPhase(k,:).*iAlternative);
end
zeroReference(end,:) = zeroReference(end-1,:);
out = energy_metrics(wPhase,wUl,zeroReference,plant);
out.wPhase = wPhase;
out.wUl = wUl;
out.zeroReference = zeroReference;
end

function out = simulate_incremental_controller(t,wPhaseMeasured, ...
    wUlMeasured,vPhase,iLine,vdc,pGridCommand,iCommonFeedforward, ...
    commonMeasured,phaseExternal,ulExternal,plant)
Ts = median(diff(t));
n = numel(t);
wPhase = zeros(n,3);
wUl = zeros(n,3);
zeroReference = zeros(n,3);
offsetCommand = zeros(n,3);
wPhase(1,:) = wPhaseMeasured(1,:);
wUl(1,:) = wUlMeasured(1,:);

offsetHold = zeros(1,3);
residualApplied = zeros(1,3);
amplitudeApplied = 0.0;
lastUpdate = t(1)-1.0e-3;
candidateStep = 20.0;
distributionLimit = 160.0;
slewRate = 12.0e3;
horizon = 2.0e-3;
reachableDelta = slewRate*horizon;
phaseGain = 2.0e-3;
ePeak = sqrt(2.0)*(plant.Vll_rms_V/sqrt(3.0));
phaseShift = [0.0,-2.0*pi/3.0,2.0*pi/3.0];
armNominal = plant.Nmmc*0.5*plant.C0_F*plant.Vcap_nom_V^2;
hardLow = 0.90^2*armNominal;
hardHigh = 1.10^2*armNominal;

for k = 1:n-1
    theta = 2.0*pi*50.0*t(k);
    amplitudeTarget = physical_2omega_amplitude(pGridCommand(k), ...
        iCommonFeedforward(k),vdc(k),ePeak,distributionLimit);
    baseTarget = zeros(1,3);
    for phase = 1:3
        baseTarget(phase) = amplitudeTarget*cos( ...
            2.0*(theta+phaseShift(phase)));
    end
    phaseTarget = phaseGain*(mean(wPhase(k,:))-wPhase(k,:));
    phaseTarget = phaseTarget-mean(phaseTarget);

    if t(k)+1.0e-12 >= lastUpdate+0.99e-3
        bestHard = inf;
        bestSpread = inf;
        bestMove = inf;
        bestOffset = offsetHold;
        currentApplied = commonMeasured(k)+zeroReference(max(k-1,1),:);
        for qa = -8:8
            for qb = -8:8
                offset = candidateStep*[qa,qb,-qa-qb];
                offsetDelta = offset-offsetHold;
                finalTarget = baseTarget+phaseTarget+offset;
                if max(abs(finalTarget)) <= distributionLimit+1.0e-9 && ...
                        max(abs(offsetDelta)) <= reachableDelta+1.0e-9
                    iCandidate = currentApplied+offsetDelta;
                    wPhasePred = wPhase(k,:)+horizon*( ...
                        vPhase(k,:).*iLine(k,:)+vdc(k)*iCandidate);
                    wUlPred = wUl(k,:)+horizon*( ...
                        -2.0*vPhase(k,:).*iCandidate- ...
                        0.5*vdc(k)*iLine(k,:));
                    wArmPred = arm_energy_vector(wPhasePred,wUlPred);
                    hard = max([max(hardLow-wArmPred), ...
                        max(wArmPred-hardHigh),0.0]);
                    spread = max(wArmPred)-min(wArmPred);
                    movement = sum(offsetDelta.^2);
                    if lexicographically_better(hard,spread,movement, ...
                            bestHard,bestSpread,bestMove)
                        bestHard = hard;
                        bestSpread = spread;
                        bestMove = movement;
                        bestOffset = offset;
                    end
                end
            end
        end
        offsetHold = bestOffset;
        lastUpdate = t(k);
    end

    maxStep = slewRate*Ts;
    amplitudeApplied = amplitudeApplied+limit_local( ...
        amplitudeTarget-amplitudeApplied,-maxStep,maxStep);
    residualTarget = phaseTarget+offsetHold;
    for phase = 1:3
        residualApplied(phase) = residualApplied(phase)+limit_local( ...
            residualTarget(phase)-residualApplied(phase), ...
            -maxStep,maxStep);
    end
    residualApplied = residualApplied-mean(residualApplied);
    zeroNow = zeros(1,3);
    for phase = 1:3
        zeroNow(phase) = amplitudeApplied*cos( ...
            2.0*(theta+phaseShift(phase)))+residualApplied(phase);
    end
    zeroNow = zeroNow-mean(zeroNow);
    peak = max(abs(zeroNow));
    if peak > distributionLimit
        zeroNow = zeroNow*(distributionLimit/peak);
    end
    zeroReference(k,:) = zeroNow;
    offsetCommand(k,:) = offsetHold;
    iAlternative = commonMeasured(k)+zeroNow;
    wPhase(k+1,:) = max(wPhase(k,:)+Ts*(phaseExternal(k,:)+ ...
        vdc(k)*iAlternative),100.0);
    wUl(k+1,:) = wUl(k,:)+Ts*(ulExternal(k,:)- ...
        2.0*vPhase(k,:).*iAlternative);
end
zeroReference(end,:) = zeroReference(end-1,:);
offsetCommand(end,:) = offsetCommand(end-1,:);
out = energy_metrics(wPhase,wUl,zeroReference,plant);
out.wPhase = wPhase;
out.wUl = wUl;
out.zeroReference = zeroReference;
out.offsetCommand = offsetCommand;
end

function out = energy_metrics(wPhase,wUl,zeroReference,plant)
wArm = arm_energy_vector(wPhase,wUl);
vArm = sqrt(max(2.0*wArm/(plant.Nmmc*plant.C0_F),0.0));
normal = true(size(vArm,1),1);
out = struct();
out.vArmMin_V = min(vArm(normal,:),[],'all');
out.vArmMax_V = max(vArm(normal,:),[],'all');
out.phaseSpreadMax_J = max(max(wPhase,[],2)-min(wPhase,[],2));
out.upperLowerAbsMax_J = max(abs(wUl),[],'all');
out.zeroReferenceAbsMax_A = max(abs(zeroReference),[],'all');
out.zeroReferenceStepAbsMax_A = max(abs(diff(zeroReference,1,1)), ...
    [],'all');
end

function row = metric_row(method,x)
row = table(string(method),x.vArmMin_V,x.vArmMax_V, ...
    x.phaseSpreadMax_J,x.upperLowerAbsMax_J, ...
    x.zeroReferenceAbsMax_A,x.zeroReferenceStepAbsMax_A, ...
    'VariableNames',{'method','Varm_eq_min_V','Varm_eq_max_V', ...
    'phase_spread_max_J','upper_lower_abs_max_J', ...
    'zero_reference_abs_max_A','zero_reference_step_abs_max_A'});
end

function wArm = arm_energy_vector(wPhase,wUl)
wArm = [0.5*(wPhase+wUl),0.5*(wPhase-wUl)];
end

function amplitude = physical_2omega_amplitude( ...
    pGridCommand,iCommon,vdc,ePeak,limitValue)
iPeak = max(pGridCommand,0.0)/max(1.5*ePeak,1.0);
denominator = 0.5*vdc*vdc+(20.0/9.0)*ePeak*ePeak;
amplitude = (1.25*vdc*ePeak*iPeak+ ...
    4.0*ePeak*ePeak*iCommon)/max(denominator,1.0);
amplitude = limit_local(amplitude,0.0,limitValue);
end

function better = lexicographically_better(hard,spread,move, ...
    bestHard,bestSpread,bestMove)
tol = 1.0e-9;
better = hard < bestHard-tol || ...
    (abs(hard-bestHard) <= tol && ...
    (spread < bestSpread-tol || ...
    (abs(spread-bestSpread) <= tol && move < bestMove)));
end

function [tq,xq] = uniform_trace(t,x,t0,t1,Ts)
tq = (ceil(t0/Ts)*Ts:Ts:min(floor(t1/Ts)*Ts,t(end))).';
xq = interp1(t,x,tq,'linear');
assert(all(isfinite(xq),'all'),'V003:W7:ReplayFinite', ...
    'Arm-energy replay trace contains nonfinite values.');
end

function dx = gradient_matrix(x,Ts)
dx = zeros(size(x));
for k = 1:size(x,2)
    dx(:,k) = gradient(x(:,k),Ts);
end
end

function y = limit_local(x,lo,hi)
y = min(max(x,lo),hi);
end

function write_figure(t,wPhaseMeasured,wUlMeasured,replay,direct,plant,fileName)
measuredArm = arm_energy_vector(wPhaseMeasured,wUlMeasured);
replayArm = arm_energy_vector(replay.wPhase,replay.wUl);
directArm = arm_energy_vector(direct.wPhase,direct.wUl);
measuredV = sqrt(max(2.0*measuredArm/(plant.Nmmc*plant.C0_F),0.0));
replayV = sqrt(max(2.0*replayArm/(plant.Nmmc*plant.C0_F),0.0));
directV = sqrt(max(2.0*directArm/(plant.Nmmc*plant.C0_F),0.0));
fig = figure('Visible','off','Color','w','Position',[80 60 1200 820]);
layout = tiledlayout(fig,3,1,'TileSpacing','compact','Padding','compact');
nexttile(layout);
plot(t,min(measuredV,[],2),'Color',[0.75 0.20 0.15]); hold on;
plot(t,max(measuredV,[],2),'Color',[0.75 0.20 0.15]);
plot(t,min(replayV,[],2),'Color',[0.05 0.40 0.70]);
plot(t,max(replayV,[],2),'Color',[0.05 0.40 0.70]);
plot(t,min(directV,[],2),'Color',[0.10 0.55 0.25]);
plot(t,max(directV,[],2),'Color',[0.10 0.55 0.25]);
yline(0.90*plant.Vcap_nom_V,'k--');
yline(1.10*plant.Vcap_nom_V,'k--');
grid on; ylabel('Arm equivalent (V)');
legend('measured min','measured max','incremental min','incremental max', ...
    'direct min','direct max','limits','Location','southwest', ...
    'NumColumns',3);
nexttile(layout);
plot(t,max(wPhaseMeasured,[],2)-min(wPhaseMeasured,[],2), ...
    'Color',[0.75 0.20 0.15]); hold on;
plot(t,max(replay.wPhase,[],2)-min(replay.wPhase,[],2), ...
    'Color',[0.05 0.40 0.70]);
plot(t,max(direct.wPhase,[],2)-min(direct.wPhase,[],2), ...
    'Color',[0.10 0.55 0.25]);
grid on; ylabel('Phase spread (J)');
legend('measured','incremental','direct','Location','northwest');
nexttile(layout);
plot(t,direct.zeroReference,'LineWidth',0.8);
grid on; ylabel('Zero-sum i_z ref (A)'); xlabel('Time (s)');
legend('A','B','C','Location','northwest','NumColumns',3);
title(layout,'Causal executable arm-energy MPC replay');
exportgraphics(fig,fileName,'Resolution',180);
close(fig);
end
