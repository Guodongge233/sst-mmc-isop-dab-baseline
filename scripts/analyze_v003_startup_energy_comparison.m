function [summary,armSummary] = ...
    analyze_v003_startup_energy_comparison(repoRoot,caseIds)
%ANALYZE_V003_STARTUP_ENERGY_COMPARISON Compare startup FBSM mechanisms.

if nargin < 1 || strlength(string(repoRoot)) == 0
    repoRoot = fileparts(fileparts(mfilename('fullpath')));
end
if nargin < 2 || isempty(caseIds)
    caseIds = { ...
        'E13_no_mvdc_interval_charge_sorting_startup_12ms', ...
        'E15_no_mvdc_nlm_startup_12ms', ...
        'E18_no_mvdc_boundary_cache_startup_12ms'};
end

moduleCount = 22;
capacitance = 1.8e-3;
armNames = {'AP','AL','BP','BL','CP','CL'};
caseCount = numel(caseIds);
summaryRows = repmat(struct(),caseCount,1);
armRows = repmat(struct(),caseCount*6,1);
plotData = cell(caseCount,1);
armRow = 0;

for caseIndex = 1:caseCount
    caseId = char(string(caseIds{caseIndex}));
    resultFile = fullfile(repoRoot,'results','repaired_v003',caseId, ...
        [caseId '.mat']);
    assert(isfile(resultFile),'V003:StartupEnergy:MissingResult', ...
        'Missing result: %s',resultFile);
    loaded = load(resultFile,'data');
    data = loaded.data;
    t = data.tVcap;
    voltage = data.vcap;
    startIndex = find(t >= 0.50e-3,1,'first');
    finalIndex = numel(t);
    fitMask = t >= max(t(end)-2.0e-3,t(startIndex));

    armMean = zeros(numel(t),6);
    armStd = zeros(numel(t),6);
    armEnergy = zeros(numel(t),6);
    for arm = 1:6
        columns = (arm-1)*moduleCount+(1:moduleCount);
        armVoltage = voltage(:,columns);
        armMean(:,arm) = mean(armVoltage,2);
        armStd(:,arm) = std(armVoltage,0,2);
        armEnergy(:,arm) = 0.5*capacitance*sum(armVoltage.^2,2);
        armRow = armRow+1;
        armRows(armRow).case_id = string(caseId);
        armRows(armRow).arm = string(armNames{arm});
        armRows(armRow).final_mean_V = armMean(finalIndex,arm);
        armRows(armRow).final_min_V = min(armVoltage(finalIndex,:));
        armRows(armRow).final_max_V = max(armVoltage(finalIndex,:));
        armRows(armRow).final_std_V = armStd(finalIndex,arm);
        armRows(armRow).maximum_std_after_0p5ms_V = ...
            max(armStd(startIndex:end,arm));
        armRows(armRow).final_energy_J = armEnergy(finalIndex,arm);
    end

    totalEnergy = sum(armEnergy,2);
    phaseEnergy = [armEnergy(:,1)+armEnergy(:,2), ...
        armEnergy(:,3)+armEnergy(:,4), ...
        armEnergy(:,5)+armEnergy(:,6)];
    slopeFit = polyfit(t(fitMask),totalEnergy(fitMask),1);
    rawArmPeak = max(abs(data.arm),[],'all');
    summaryRows(caseIndex).case_id = string(caseId);
    summaryRows(caseIndex).raw_arm_current_peak_A = rawArmPeak;
    summaryRows(caseIndex).final_global_min_V = min(voltage(finalIndex,:));
    summaryRows(caseIndex).final_global_max_V = max(voltage(finalIndex,:));
    summaryRows(caseIndex).final_arm_mean_min_V = min(armMean(finalIndex,:));
    summaryRows(caseIndex).final_arm_mean_max_V = max(armMean(finalIndex,:));
    summaryRows(caseIndex).final_arm_mean_spread_V = ...
        max(armMean(finalIndex,:))-min(armMean(finalIndex,:));
    summaryRows(caseIndex).final_max_within_arm_std_V = ...
        max(armStd(finalIndex,:));
    summaryRows(caseIndex).maximum_within_arm_std_after_0p5ms_V = ...
        max(armStd(startIndex:end,:),[],'all');
    summaryRows(caseIndex).total_energy_start_J = totalEnergy(startIndex);
    summaryRows(caseIndex).total_energy_end_J = totalEnergy(finalIndex);
    summaryRows(caseIndex).total_energy_change_J = ...
        totalEnergy(finalIndex)-totalEnergy(startIndex);
    summaryRows(caseIndex).total_energy_last_2ms_slope_W = slopeFit(1);
    summaryRows(caseIndex).final_phase_energy_spread_J = ...
        max(phaseEnergy(finalIndex,:))-min(phaseEnergy(finalIndex,:));
    summaryRows(caseIndex).final_upper_lower_abs_sum_J = sum(abs( ...
        armEnergy(finalIndex,[1 3 5])-armEnergy(finalIndex,[2 4 6])));

    plotData{caseIndex} = struct('caseId',caseId,'t',t, ...
        'totalEnergy',totalEnergy-totalEnergy(startIndex), ...
        'armMeanSpread',max(armMean,[],2)-min(armMean,[],2), ...
        'maxWithinStd',max(armStd,[],2));
end

summary = struct2table(summaryRows);
armSummary = struct2table(armRows);
outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'no_mvdc_boundary_cache_comparison');
if ~exist(outDir,'dir')
    mkdir(outDir);
end
writetable(summary,fullfile(outDir,'startup_energy_summary.csv'));
writetable(armSummary,fullfile(outDir,'startup_arm_summary.csv'));

figureHandle = figure('Color','w','Position',[120 80 1120 820]);
tiledlayout(3,1,'TileSpacing','compact','Padding','compact');
nexttile;
hold on;
for k = 1:caseCount
    plot(1e3*plotData{k}.t,plotData{k}.totalEnergy,'LineWidth',1.1);
end
grid on; ylabel('Delta W_FBSM (J)'); title('Total FBSM energy');
nexttile;
hold on;
for k = 1:caseCount
    plot(1e3*plotData{k}.t,plotData{k}.armMeanSpread,'LineWidth',1.1);
end
grid on; ylabel('Arm-mean spread (V)'); title('Inter-arm separation');
nexttile;
hold on;
for k = 1:caseCount
    plot(1e3*plotData{k}.t,plotData{k}.maxWithinStd,'LineWidth',1.1);
end
grid on; xlabel('Time from continuous start (ms)');
ylabel('Max within-arm std (V)'); title('Module-level imbalance');
legend(string(caseIds),'Interpreter','none','Location','best');
exportgraphics(figureHandle,fullfile(outDir, ...
    'startup_energy_comparison.png'),'Resolution',180);
close(figureHandle);

disp(summary);
disp(armSummary);
end
