function comparison = plot_v003_e11_e13_startup_comparison(repoRoot)
%PLOT_V003_E11_E13_STARTUP_COMPARISON Compare structural sorting repairs.

if nargin < 1 || strlength(string(repoRoot)) == 0
    repoRoot = fileparts(fileparts(mfilename('fullpath')));
end
caseIds = { ...
    'E11_no_mvdc_bounded_swap_startup_12ms', ...
    'E12_no_mvdc_predicted_sorting_startup_12ms', ...
    'E13_no_mvdc_interval_charge_sorting_startup_12ms'};
labels = {'E11 bounded swap','E12 endpoint prediction', ...
    'E13 interval-charge prediction'};
colors = lines(numel(caseIds));
nominalVoltage = v003_repaired_plant().Vcap_nom_V;
lowerLimit = 0.90*nominalVoltage;
upperLimit = 1.10*nominalVoltage;

rows = repmat(struct(),numel(caseIds),1);
loadedCases = cell(size(caseIds));
for caseIndex = 1:numel(caseIds)
    resultFile = fullfile(repoRoot,'results','repaired_v003', ...
        caseIds{caseIndex},[caseIds{caseIndex} '.mat']);
    assert(isfile(resultFile),'V003:StartupComparison:MissingResult', ...
        'Missing startup result: %s',resultFile);
    loadedCases{caseIndex} = load(resultFile,'data','result');
    data = loadedCases{caseIndex}.data;
    result = loadedCases{caseIndex}.result;
    withinArmStd = zeros(numel(data.tVcap),6);
    for arm = 1:6
        columns = (arm-1)*22+(1:22);
        withinArmStd(:,arm) = std(data.vcap(:,columns),0,2);
    end
    rows(caseIndex).case_id = string(caseIds{caseIndex});
    rows(caseIndex).raw_arm_peak_A = result.arm_current_raw_peak_A;
    rows(caseIndex).raw_arm_peak_time_s = ...
        result.arm_current_raw_peak_time_s;
    rows(caseIndex).vcap_min_V = min(data.vcap,[],'all');
    rows(caseIndex).vcap_max_V = max(data.vcap,[],'all');
    rows(caseIndex).vcap_span_V = rows(caseIndex).vcap_max_V- ...
        rows(caseIndex).vcap_min_V;
    rows(caseIndex).max_within_arm_std_V = max(withinArmStd,[],'all');
    rows(caseIndex).state_hamming_max = result.arm_state_hamming_max;
    rows(caseIndex).inserted_voltage_step_max_V = ...
        result.arm_inserted_voltage_step_max_V;
    rows(caseIndex).breaker_close_time_s = result.breaker_close_time_s;
    rows(caseIndex).startup_gate_pass = ...
        result.arm_current_raw_peak_A <= 1200.0 && ...
        result.arm_state_hamming_max <= 2.0 && ...
        rows(caseIndex).vcap_min_V >= lowerLimit && ...
        rows(caseIndex).vcap_max_V <= upperLimit && ...
        result.breaker_closed >= 0.5;
end
comparison = struct2table(rows);

outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'no_mvdc_e13_rootcause');
if ~exist(outDir,'dir')
    mkdir(outDir);
end
writetable(comparison,fullfile(outDir, ...
    'e11_e12_e13_startup_comparison.csv'));

figureHandle = figure('Color','w','Position',[80 60 1500 900]);
tiledlayout(2,2,'TileSpacing','compact','Padding','compact');
nexttile;
for caseIndex = 1:numel(caseIds)
    data = loadedCases{caseIndex}.data;
    plot(data.tVcap,max(data.vcap,[],2),'Color',colors(caseIndex,:), ...
        'LineWidth',1.15); hold on;
end
yline(upperLimit,'k--'); grid on;
xlabel('Time (s)'); ylabel('Maximum FBSM voltage (V)');
title('Upper capacitor envelope'); legend(labels,'Location','best');

nexttile;
for caseIndex = 1:numel(caseIds)
    data = loadedCases{caseIndex}.data;
    plot(data.tVcap,min(data.vcap,[],2),'Color',colors(caseIndex,:), ...
        'LineWidth',1.15); hold on;
end
yline(lowerLimit,'k--'); grid on;
xlabel('Time (s)'); ylabel('Minimum FBSM voltage (V)');
title('Lower capacitor envelope'); legend(labels,'Location','best');

nexttile;
for caseIndex = 1:numel(caseIds)
    data = loadedCases{caseIndex}.data;
    withinArmStd = zeros(numel(data.tVcap),6);
    for arm = 1:6
        columns = (arm-1)*22+(1:22);
        withinArmStd(:,arm) = std(data.vcap(:,columns),0,2);
    end
    plot(data.tVcap,max(withinArmStd,[],2), ...
        'Color',colors(caseIndex,:),'LineWidth',1.15); hold on;
end
grid on; xlabel('Time (s)');
ylabel('Maximum within-arm standard deviation (V)');
title('Worst individual-module imbalance');
legend(labels,'Location','best');

nexttile;
for caseIndex = 1:numel(caseIds)
    data = loadedCases{caseIndex}.data;
    plot(data.tArm,data.armEnvelope,'Color',colors(caseIndex,:), ...
        'LineWidth',1.0); hold on;
end
yline(1200.0,'k--'); grid on;
xlabel('Time (s)'); ylabel('Six-arm raw current envelope (A)');
title('Uncropped startup arm current'); legend(labels,'Location','best');

plotFile = fullfile(outDir,'e11_e12_e13_startup_comparison.png');
exportgraphics(figureHandle,plotFile,'Resolution',180);
close(figureHandle);
fprintf('Startup comparison: %s\n',plotFile);
disp(comparison);
end
