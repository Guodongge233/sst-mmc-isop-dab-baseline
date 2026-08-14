function [fitTable,bestByHorizon,operatingPoint] = ...
    analyze_v003_circulating_execution(repoRoot,caseId)
%ANALYZE_V003_CIRCULATING_EXECUTION Identify common-drive current dynamics.

if nargin < 1 || strlength(string(repoRoot)) == 0
    repoRoot = fileparts(fileparts(mfilename('fullpath')));
end
if nargin < 2 || strlength(string(caseId)) == 0
    caseId = 'E24_no_mvdc_observer_strict_fair_50ms';
end
caseId = char(string(caseId));
resultFile = fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '.mat']);
assert(isfile(resultFile),'V003:CircExecution:MissingResult', ...
    'Missing result: %s',resultFile);
saved = load(resultFile,'data');
[t,index] = unique(saved.data.t,'last');
dbg = saved.data.dbg(index,:);

windowStart = 30.0e-3;
windowEnd = min(50.0e-3,t(end));
sampleTime = 1.0e-6;
tUniform = (windowStart:sampleTime:windowEnd).';
iCirc = interp1(t,dbg(:,73:75),tUniform,'linear');
vdc = interp1(t,dbg(:,243),tUniform,'linear');
vInserted = interp1(t,dbg(:,193:198),tUniform,'previous');
commonDrive = [vdc-vInserted(:,1)-vInserted(:,2), ...
    vdc-vInserted(:,3)-vInserted(:,4), ...
    vdc-vInserted(:,5)-vInserted(:,6)];
iReference = interp1(t,dbg(:,257:259),tUniform,'previous');
iEnergy = interp1(t,dbg(:,173:175),tUniform,'previous');

horizons = [50.0e-6,200.0e-6,1.0e-3];
delaySamples = -3:3;
rows = repmat(fit_template(),numel(horizons)*numel(delaySamples),1);
row = 0;
for horizonIndex = 1:numel(horizons)
    horizonSamples = round(horizons(horizonIndex)/sampleTime);
    stride = max(round(horizonSamples/10),1);
    driveIntegral = [zeros(1,3);cumsum(commonDrive,1)*sampleTime];
    currentIntegral = [zeros(1,3);cumsum(iCirc,1)*sampleTime];
    for delay = delaySamples
        first = 1+max(0,-delay);
        last = size(iCirc,1)-horizonSamples-max(0,delay);
        sample = (first:stride:last).';
        driveFirst = sample+delay;
        deltaCurrent = iCirc(sample+horizonSamples,:)-iCirc(sample,:);
        integratedDrive = driveIntegral(driveFirst+horizonSamples,:)- ...
            driveIntegral(driveFirst,:);
        integratedCurrent = currentIntegral(sample+horizonSamples,:)- ...
            currentIntegral(sample,:);
        response = deltaCurrent(:);
        design = [integratedDrive(:),integratedCurrent(:), ...
            ones(numel(response),1)];
        coefficient = design\response;
        predicted = design*coefficient;
        driveGain = coefficient(1);
        if abs(driveGain) > 1.0e-12
            identifiedInductance = 1.0/driveGain;
            identifiedResistance = -coefficient(2)/driveGain;
        else
            identifiedInductance = Inf;
            identifiedResistance = NaN;
        end
        nominalImpulse = integratedDrive(:)/4.0e-6;
        centeredImpulse = nominalImpulse-mean(nominalImpulse);
        centeredResponse = response-mean(response);
        nominalGain = (centeredImpulse'*centeredResponse)/ ...
            max(centeredImpulse'*centeredImpulse,1.0e-18);
        row = row+1;
        rows(row).horizon_us = 1.0e6*horizons(horizonIndex);
        rows(row).drive_delay_us = delay*sampleTime*1.0e6;
        rows(row).sample_count = numel(response);
        rows(row).drive_coefficient_A_per_Vs = driveGain;
        rows(row).identified_inductance_H = identifiedInductance;
        rows(row).identified_resistance_ohm = identifiedResistance;
        rows(row).nominal_4uH_gain = nominalGain;
        rows(row).prediction_rmse_A = rms_value(response-predicted);
        rows(row).prediction_nrmse = rows(row).prediction_rmse_A/ ...
            max(std(response),1.0e-12);
        rows(row).prediction_correlation = safe_corr(response,predicted);
    end
end
fitTable = struct2table(rows);

bestRows = repmat(fit_template(),numel(horizons),1);
for horizonIndex = 1:numel(horizons)
    use = abs(fitTable.horizon_us-1.0e6*horizons(horizonIndex)) < 0.1;
    candidates = fitTable(use,:);
    [~,bestIndex] = min(candidates.prediction_nrmse);
    bestRows(horizonIndex) = table2struct(candidates(bestIndex,:));
end
bestByHorizon = struct2table(bestRows);

operatingPoint = table(string(caseId),mean(commonDrive,1), ...
    mean(iCirc,1),mean(iEnergy,1),mean(iReference,1), ...
    rms_value(iEnergy-iReference), ...
    mean(-vdc.*sum(iEnergy,2)),mean(-vdc.*sum(iReference,2)), ...
    'VariableNames',{'case_id','common_drive_mean_V', ...
    'raw_icirc_mean_A','energy_icirc_mean_A','icirc_reference_mean_A', ...
    'energy_reference_tracking_rms_A', ...
    'pmmc_from_energy_current_mean_W','pmmc_from_reference_mean_W'});

outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'no_mvdc_circulating_execution');
if ~exist(outDir,'dir')
    mkdir(outDir);
end
writetable(fitTable,fullfile(outDir,'circulating_execution_fit.csv'));
writetable(bestByHorizon,fullfile(outDir, ...
    'circulating_execution_best_by_horizon.csv'));
writetable(operatingPoint,fullfile(outDir, ...
    'circulating_execution_operating_point.csv'));

figureHandle = figure('Visible','off','Color','w', ...
    'Position',[100 80 1180 760]);
tiledlayout(3,1,'TileSpacing','compact','Padding','compact');
nexttile;
plot(1e3*tUniform,iCirc,'LineWidth',0.7); grid on;
ylabel('Raw iCirc (A)');
nexttile;
plot(1e3*tUniform,iEnergy,'LineWidth',1.0); hold on;
plot(1e3*tUniform,iReference,'--','LineWidth',0.9); grid on;
ylabel('1 ms state/ref (A)');
nexttile;
plot(1e3*tUniform,commonDrive,'LineWidth',0.7); grid on;
xlabel('Time from continuous start (ms)');
ylabel('Vdc-vU-vL (V)');
exportgraphics(figureHandle,fullfile(outDir, ...
    'circulating_execution.png'),'Resolution',180);
close(figureHandle);

disp(bestByHorizon);
disp(operatingPoint);
end

function row = fit_template()
row = struct('horizon_us',0.0,'drive_delay_us',0.0,'sample_count',0.0, ...
    'drive_coefficient_A_per_Vs',0.0,'identified_inductance_H',0.0, ...
    'identified_resistance_ohm',0.0,'nominal_4uH_gain',0.0, ...
    'prediction_rmse_A',0.0,'prediction_nrmse',0.0, ...
    'prediction_correlation',0.0);
end

function value = rms_value(x)
value = sqrt(mean(x(:).^2));
end

function value = safe_corr(x,y)
x = x(:);
y = y(:);
if numel(x) < 3 || std(x) < 1.0e-12 || std(y) < 1.0e-12
    value = NaN;
else
    matrix = corrcoef(x,y);
    value = matrix(1,2);
end
end
