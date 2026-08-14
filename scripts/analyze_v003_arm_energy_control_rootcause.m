function [equationFit,controlSummary,predictionSummary] = ...
    analyze_v003_arm_energy_control_rootcause(repoRoot,caseId)
%ANALYZE_V003_ARM_ENERGY_CONTROL_ROOTCAUSE Audit the six-arm energy MPC.

if nargin < 1 || strlength(string(repoRoot)) == 0
    repoRoot = fileparts(fileparts(mfilename('fullpath')));
end
if nargin < 2 || strlength(string(caseId)) == 0
    caseId = 'E21_no_mvdc_fair_boundary_no_load_0p12s';
end
caseId = char(string(caseId));
resultFile = fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '.mat']);
assert(isfile(resultFile),'V003:ArmEnergyAudit:MissingResult', ...
    'Missing result: %s',resultFile);
loaded = load(resultFile,'data');
data = loaded.data;

[t,dbgIndex] = unique(data.t,'last');
dbg = data.dbg(dbgIndex,:);
[tArm,armIndex] = unique(data.tArm,'last');
armCurrent = interp1(tArm,data.arm(armIndex,:),t,'linear','extrap');
armNames = {'AP','AL','BP','BL','CP','CL'};
phaseNames = {'A','B','C'};
vInserted = dbg(:,193:198);
armPower = vInserted.*armCurrent;
phasePowerPhysical = [armPower(:,1)+armPower(:,2), ...
    armPower(:,3)+armPower(:,4),armPower(:,5)+armPower(:,6)];
ulPowerPhysical = [armPower(:,1)-armPower(:,2), ...
    armPower(:,3)-armPower(:,4),armPower(:,5)-armPower(:,6)];

ePhase = dbg(:,27:29);
iLineController = dbg(:,7:9);
iCircController = dbg(:,73:75);
iLineArm = [armCurrent(:,2)-armCurrent(:,1), ...
    armCurrent(:,4)-armCurrent(:,3), ...
    armCurrent(:,6)-armCurrent(:,5)];
iCircArm = 0.5*[armCurrent(:,1)+armCurrent(:,2), ...
    armCurrent(:,3)+armCurrent(:,4), ...
    armCurrent(:,5)+armCurrent(:,6)];
vdc = dbg(:,243);
vSum = [vInserted(:,1)+vInserted(:,2), ...
    vInserted(:,3)+vInserted(:,4), ...
    vInserted(:,5)+vInserted(:,6)];
vDiffHalf = 0.5*[vInserted(:,2)-vInserted(:,1), ...
    vInserted(:,4)-vInserted(:,3), ...
    vInserted(:,6)-vInserted(:,5)];
% Use one coherent current source for the exact identity. The independently
% downsampled arm-current log and DBG bus otherwise acquire a false MW-scale
% residual around switching edges solely from interpolation timing.
phasePowerAlgebra = vSum.*iCircArm+vDiffHalf.*iLineArm;
ulPowerAlgebra = -2.0*vDiffHalf.*iCircArm-0.5*vSum.*iLineArm;
phasePowerController = ePhase.*iLineController+vdc.*iCircController;
ulPowerController = -2.0*ePhase.*iCircController- ...
    0.5*vdc.*iLineController;

postMask = t >= 35.0e-3 & t <= t(end);
windows = [0.0,50.0e-6,1.0e-3];
windowNames = ["raw","mean_50us","mean_1ms"];
equationTemplate = struct('equation',"",'scale',"",'phase',"", ...
    'physical_rms_W',0.0,'exact_algebra_error_rms_W',0.0, ...
    'controller_model_error_rms_W',0.0, ...
    'controller_model_error_mean_W',0.0, ...
    'controller_model_correlation',0.0,'model_gain',0.0);
rows = repmat(equationTemplate,18,1);
row = 0;
for scale = 1:numel(windows)
    phasePhysicalScale = time_average(phasePowerPhysical,t,windows(scale));
    phaseAlgebraScale = time_average(phasePowerAlgebra,t,windows(scale));
    phaseControllerScale = time_average(phasePowerController,t,windows(scale));
    ulPhysicalScale = time_average(ulPowerPhysical,t,windows(scale));
    ulAlgebraScale = time_average(ulPowerAlgebra,t,windows(scale));
    ulControllerScale = time_average(ulPowerController,t,windows(scale));
    for phase = 1:3
        row = row+1;
        rows(row) = equation_row("phase",windowNames(scale), ...
            phaseNames{phase},phasePhysicalScale(:,phase), ...
            phaseAlgebraScale(:,phase),phaseControllerScale(:,phase),postMask);
        row = row+1;
        rows(row) = equation_row("upper_lower",windowNames(scale), ...
            phaseNames{phase},ulPhysicalScale(:,phase), ...
            ulAlgebraScale(:,phase),ulControllerScale(:,phase),postMask);
    end
end
equationFit = struct2table(rows);

sensorRows = repmat(struct(),3,1);
for phase = 1:3
    sensorRows(phase).phase = string(phaseNames{phase});
    sensorRows(phase).iline_arm_rms_A = rms_mask(iLineArm(:,phase),postMask);
    sensorRows(phase).iline_controller_rms_A = ...
        rms_mask(iLineController(:,phase),postMask);
    sensorRows(phase).iline_mismatch_rms_A = rms_mask( ...
        iLineArm(:,phase)-iLineController(:,phase),postMask);
    sensorRows(phase).icirc_arm_rms_A = rms_mask(iCircArm(:,phase),postMask);
    sensorRows(phase).icirc_controller_rms_A = ...
        rms_mask(iCircController(:,phase),postMask);
    sensorRows(phase).icirc_mismatch_rms_A = rms_mask( ...
        iCircArm(:,phase)-iCircController(:,phase),postMask);
end
sensorConsistency = struct2table(sensorRows);

wPhase = dbg(:,218:220);
wUl = dbg(:,222:224);
wArm = dbg(:,[212 214 216 213 215 217]);
distributionRef = dbg(:,260:262);
iCircRef = dbg(:,257:259);
phaseError = wPhase-mean(wPhase,2);
actualDistribution = iCircController-mean(iCircController,2);
phaseControlPower = vdc.*actualDistribution;
ulControlPower = -2.0*ePhase.*actualDistribution;
controlRows = repmat(struct(),9,1);
row = 0;
for scale = 1:numel(windows)
    distributionRefScale = time_average(distributionRef,t,windows(scale));
    actualDistributionScale = time_average(actualDistribution,t,windows(scale));
    phasePowerScale = time_average(phaseControlPower,t,windows(scale));
    ulPowerScale = time_average(ulControlPower,t,windows(scale));
    phaseErrorScale = time_average(phaseError,t,windows(scale));
    ulErrorScale = time_average(wUl,t,windows(scale));
    iCircRefScale = time_average(iCircRef,t,windows(scale));
    for phase = 1:3
        row = row+1;
        phaseMask = postMask & abs(phaseErrorScale(:,phase)) >= 50.0;
        ulMask = postMask & abs(ulErrorScale(:,phase)) >= 50.0;
        [lagSamples,lagCorrelation] = best_lag_correlation( ...
            distributionRefScale(:,phase),actualDistributionScale(:,phase), ...
            postMask,500);
        controlRows(row).scale = windowNames(scale);
        controlRows(row).phase = string(phaseNames{phase});
        controlRows(row).distribution_ref_rms_A = ...
            rms_mask(distributionRefScale(:,phase),postMask);
        controlRows(row).actual_distribution_rms_A = ...
            rms_mask(actualDistributionScale(:,phase),postMask);
        controlRows(row).reference_tracking_rms_A = rms_mask( ...
            actualDistributionScale(:,phase)- ...
            distributionRefScale(:,phase),postMask);
        controlRows(row).best_tracking_lag_us = ...
            1.0e6*median(diff(t))*lagSamples;
        controlRows(row).best_tracking_correlation = lagCorrelation;
        controlRows(row).phase_corrective_correlation = safe_corr( ...
            phasePowerScale(phaseMask,phase),-phaseErrorScale(phaseMask,phase));
        controlRows(row).phase_corrective_sign_agreement = sign_agreement( ...
            phasePowerScale(phaseMask,phase),-phaseErrorScale(phaseMask,phase));
        controlRows(row).ul_corrective_correlation = safe_corr( ...
            ulPowerScale(ulMask,phase),-ulErrorScale(ulMask,phase));
        controlRows(row).ul_corrective_sign_agreement = sign_agreement( ...
            ulPowerScale(ulMask,phase),-ulErrorScale(ulMask,phase));
        controlRows(row).i_circ_ref_rms_A = ...
            rms_mask(iCircRefScale(:,phase),postMask);
    end
end
controlSummary = struct2table(controlRows);

controlTime = dbg(:,208);
updateIndex = find([true;diff(controlTime) > 0.5e-6]);
updateIndex = updateIndex(t(updateIndex) >= 35.0e-3 & ...
    t(updateIndex) <= t(end)-2.0e-3);
predictionRows = repmat(struct(),numel(updateIndex),1);
for k = 1:numel(updateIndex)
    index = updateIndex(k);
    futureIndex = find(t >= t(index)+2.0e-3,1,'first');
    commonCurrent = mean(iCircController(index,:));
    wPhasePred = zeros(1,3);
    wUlPred = zeros(1,3);
    for phase = 1:3
        iCandidate = commonCurrent+distributionRef(index,phase);
        wPhasePred(phase) = wPhase(index,phase)+2.0e-3*( ...
            ePhase(index,phase)*iLineController(index,phase)+ ...
            vdc(index)*iCandidate);
        wUlPred(phase) = wUl(index,phase)+2.0e-3*( ...
            -2.0*ePhase(index,phase)*iCandidate- ...
            0.5*vdc(index)*iLineController(index,phase));
    end
    predictedArm = [0.5*(wPhasePred+wUlPred), ...
        0.5*(wPhasePred-wUlPred)];
    currentSpread = max(wArm(index,:))-min(wArm(index,:));
    predictedSpread = max(predictedArm)-min(predictedArm);
    actualFutureSpread = max(wArm(futureIndex,:))-min(wArm(futureIndex,:));
    predictionRows(k).time_s = t(index);
    predictionRows(k).current_spread_J = currentSpread;
    predictionRows(k).predicted_spread_J = predictedSpread;
    predictionRows(k).actual_future_spread_J = actualFutureSpread;
    predictionRows(k).predicted_correction_J = currentSpread-predictedSpread;
    predictionRows(k).actual_correction_J = currentSpread-actualFutureSpread;
    predictionRows(k).prediction_error_J = actualFutureSpread-predictedSpread;
    predictionRows(k).distribution_abs_max_A = ...
        max(abs(distributionRef(index,:)));
end
predictionTrace = struct2table(predictionRows);
predictionSummary = table(height(predictionTrace), ...
    mean(predictionTrace.predicted_correction_J), ...
    mean(predictionTrace.actual_correction_J), ...
    rms_mask(predictionTrace.prediction_error_J,true(height(predictionTrace),1)), ...
    safe_corr(predictionTrace.predicted_correction_J, ...
    predictionTrace.actual_correction_J), ...
    mean(predictionTrace.predicted_correction_J > 0.0 & ...
    predictionTrace.actual_correction_J < 0.0), ...
    max(predictionTrace.distribution_abs_max_A), ...
    'VariableNames',{'update_count','mean_predicted_correction_J', ...
    'mean_actual_correction_J','prediction_error_rms_J', ...
    'predicted_actual_correction_correlation', ...
    'predicted_improvement_actual_worsening_ratio', ...
    'distribution_abs_max_A'});

outDir = fullfile(repoRoot,'results','repaired_v003', ...
    ['diagnostic_' caseId '_arm_energy']);
if ~exist(outDir,'dir')
    mkdir(outDir);
end
writetable(equationFit,fullfile(outDir,'energy_equation_fit.csv'));
writetable(sensorConsistency,fullfile(outDir,'current_sensor_consistency.csv'));
writetable(controlSummary,fullfile(outDir,'energy_control_action.csv'));
writetable(predictionTrace,fullfile(outDir,'energy_prediction_trace.csv'));
writetable(predictionSummary,fullfile(outDir,'energy_prediction_summary.csv'));

figureHandle = figure('Color','w','Position',[100 60 1200 900]);
tiledlayout(4,1,'TileSpacing','compact','Padding','compact');
nexttile; plot(1e3*t,wArm,'LineWidth',0.9); grid on;
ylabel('Arm energy (J)'); title('Six physical FBSM arm energies');
legend(armNames,'Location','eastoutside');
nexttile; plot(1e3*t,phaseError,'LineWidth',0.9); grid on;
ylabel('Phase error (J)'); title('Phase energy minus three-phase mean');
nexttile; plot(1e3*t,distributionRef,'LineWidth',0.9); hold on;
plot(1e3*t,actualDistribution,'--','LineWidth',0.8); grid on;
ylabel('Current (A)'); title('Distribution references and measured currents');
nexttile; plot(1e3*predictionTrace.time_s, ...
    predictionTrace.predicted_correction_J,'LineWidth',1.0); hold on;
plot(1e3*predictionTrace.time_s, ...
    predictionTrace.actual_correction_J,'LineWidth',1.0); grid on;
xlabel('Time from continuous start (ms)'); ylabel('2 ms correction (J)');
title('Predicted versus realized six-arm spread correction');
legend('predicted','actual','Location','best');
exportgraphics(figureHandle,fullfile(outDir, ...
    'arm_energy_control_rootcause.png'),'Resolution',180);
close(figureHandle);

disp(equationFit);
disp(sensorConsistency);
disp(controlSummary);
disp(predictionSummary);
end

function row = equation_row(equation,scale,phase,physical,algebra,controller,mask)
row = struct();
row.equation = equation;
row.scale = scale;
row.phase = string(phase);
row.physical_rms_W = rms_mask(physical,mask);
row.exact_algebra_error_rms_W = rms_mask(physical-algebra,mask);
row.controller_model_error_rms_W = rms_mask(physical-controller,mask);
row.controller_model_error_mean_W = mean(physical(mask)-controller(mask));
row.controller_model_correlation = safe_corr(physical(mask),controller(mask));
row.model_gain = linear_gain(controller(mask),physical(mask));
end

function filtered = time_average(x,t,window)
if window <= 0.0
    filtered = x;
else
    filtered = movmean(x,[0.5*window 0.5*window],1, ...
        'SamplePoints',t,'Endpoints','shrink');
end
end

function value = rms_mask(x,mask)
values = x(mask);
value = sqrt(mean(values.*values));
end

function value = safe_corr(x,y)
x = x(:);
y = y(:);
mask = isfinite(x) & isfinite(y);
x = x(mask);
y = y(mask);
if numel(x) < 3 || std(x) < 1.0e-12 || std(y) < 1.0e-12
    value = NaN;
else
    matrix = corrcoef(x,y);
    value = matrix(1,2);
end
end

function value = linear_gain(x,y)
x = x(:);
y = y(:);
mask = isfinite(x) & isfinite(y);
x = x(mask);
y = y(mask);
xCentered = x-mean(x);
yCentered = y-mean(y);
value = (xCentered'*yCentered)/max(xCentered'*xCentered,1.0e-18);
end

function value = sign_agreement(x,y)
x = x(:);
y = y(:);
mask = isfinite(x) & isfinite(y) & abs(x) > 1.0 & abs(y) > 1.0;
if any(mask)
    value = mean(sign(x(mask)) == sign(y(mask)));
else
    value = NaN;
end
end

function [bestLag,bestCorrelation] = best_lag_correlation(x,y,mask,maxLag)
x = x(:);
y = y(:);
validIndex = find(mask);
first = validIndex(1);
last = validIndex(end);
bestLag = 0;
bestCorrelation = -1.0;
for lag = -maxLag:10:maxLag
    xFirst = max(first,first-lag);
    xLast = min(last,last-lag);
    if xLast-xFirst >= 100
        xIndex = (xFirst:xLast)';
        yIndex = xIndex+lag;
        correlation = safe_corr(x(xIndex),y(yIndex));
        if isfinite(correlation) && correlation > bestCorrelation
            bestCorrelation = correlation;
            bestLag = lag;
        end
    end
end
end
