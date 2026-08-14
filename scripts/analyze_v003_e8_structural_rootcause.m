function report = analyze_v003_e8_structural_rootcause()
%ANALYZE_V003_E8_STRUCTURAL_ROOTCAUSE Reproduce the E7/E8 failure evidence.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'no_mvdc_e8_rootcause');
if ~exist(outDir,'dir')
    mkdir(outDir);
end

caseIds = {'E7_no_mvdc_repaired_baseline_full_720uF', ...
    'E8_no_mvdc_arm_energy_guard_full_720uF'};
records = cell(1,numel(caseIds));
metricRows = cell(numel(caseIds),1);
hammingRows = cell(numel(caseIds),1);
for caseIndex = 1:numel(caseIds)
    caseId = caseIds{caseIndex};
    caseFile = fullfile(repoRoot,'results','repaired_v003',caseId, ...
        [caseId '.mat']);
    assert(exist(caseFile,'file') == 2, ...
        'V003:E8RootCause:MissingCase','Missing %s.',caseFile);
    records{caseIndex} = load(caseFile,'result','data');
    result = records{caseIndex}.result;
    data = records{caseIndex}.data;
    metricRows{caseIndex} = metric_row(result);
    hammingRows{caseIndex} = hamming_row(caseId,data);
end

metricTable = struct2table(vertcat(metricRows{:}));
hammingTable = struct2table(vertcat(hammingRows{:}));
writetable(metricTable,fullfile(outDir,'e7_e8_metric_comparison.csv'));
writetable(hammingTable,fullfile(outDir,'e7_e8_pwm_hamming_summary.csv'));

figureHandle = figure('Visible','off','Color','w', ...
    'Position',[100 100 1500 900]);
tiledlayout(2,2,'TileSpacing','compact','Padding','compact');
colors = [0.10 0.42 0.72;0.82 0.22 0.18];

nexttile;
hold on;
for caseIndex = 1:numel(caseIds)
    data = records{caseIndex}.data;
    use = data.tArm >= 0.50 & data.tArm <= 0.75;
    plot(data.tArm(use),data.armEnvelope(use), ...
        'Color',colors(caseIndex,:),'LineWidth',1.0);
    result = records{caseIndex}.result;
    plot(result.arm_current_raw_peak_time_s, ...
        result.arm_current_raw_peak_A,'o','Color',colors(caseIndex,:), ...
        'MarkerFaceColor',colors(caseIndex,:));
end
yline(1200,'k--','1.2 kA limit');
xlabel('Time (s)'); ylabel('Raw arm-current envelope (A)');
title('Arm current during task transitions'); grid on;
legend({'E7 saved waveform','E7 exact peak','E8 saved waveform', ...
    'E8 exact peak','limit'},'Location','northwest');

nexttile;
hold on;
for caseIndex = 1:numel(caseIds)
    data = records{caseIndex}.data;
    use = data.t >= 0.22;
    plot(data.t(use),data.dbg(use,10),'-', ...
        'Color',colors(caseIndex,:),'LineWidth',1.0);
    plot(data.t(use),data.dbg(use,11),'--', ...
        'Color',colors(caseIndex,:),'LineWidth',1.0);
end
yline(0.9*1097,'k--');
yline(1.1*1097,'k--');
xlabel('Time (s)'); ylabel('FBSM capacitor voltage (V)');
title('Individual FBSM extrema'); grid on;

nexttile;
hold on;
for caseIndex = 1:numel(caseIds)
    trace = records{caseIndex}.data.dabTrace;
    plot(trace.time_s,trace.Vlv_V,'Color',colors(caseIndex,:), ...
        'LineWidth',1.0);
end
yline(792,'k--'); yline(808,'k--');
xlabel('Time (s)'); ylabel('LVdc (V)');
title('LVdc response'); grid on;
legend({'E7','E8','792 V','808 V'},'Location','best');

nexttile;
hold on;
for caseIndex = 1:numel(caseIds)
    data = records{caseIndex}.data;
    [time,hamming] = sampled_hamming(data);
    plot(time,hamming,'Color',colors(caseIndex,:),'LineWidth',0.8);
end
yline(1,'k--','new per-step structural bound');
xlabel('Saved-sample time (s)');
ylabel('Max six-arm set Hamming distance');
title('Old global re-sort evidence'); grid on;
legend({'E7','E8','new bound'},'Location','best');

plotFile = fullfile(outDir,'e7_e8_structural_rootcause.png');
exportgraphics(figureHandle,plotFile,'Resolution',180);
close(figureHandle);

report = struct();
report.pass = true;
report.metric_table = metricTable;
report.hamming_table = hammingTable;
report.output_directory = outDir;
report.plot_file = plotFile;
disp(metricTable);
disp(hammingTable);
end

function row = metric_row(result)
row = struct();
row.case_id = string(result.case_id);
row.elapsed_h = result.elapsed_s/3600.0;
row.raw_arm_peak_A = result.arm_current_raw_peak_A;
row.raw_arm_peak_time_s = result.arm_current_raw_peak_time_s;
row.task_LVdc_pp_V = result.task_vlv_pp_V;
row.task_LVdc_min_V = result.task_vlv_min_V;
row.task_LVdc_max_V = result.task_vlv_max_V;
row.task_FBSM_min_V = result.task_vcap_min_V;
row.task_FBSM_max_V = result.task_vcap_max_V;
row.task_Vpri_min_V = result.task_vpri_min_V;
row.task_Vpri_max_V = result.task_vpri_max_V;
row.IdcL_raw_peak_A = result.IdcL_raw_peak_A;
row.Isec_raw_peak_A = result.Isec_raw_peak_A;
row.phase_rms_mismatch_ratio = result.phase_rms_mismatch_ratio;
row.negative_sequence_ratio = result.negative_sequence_ratio;
row.failure_class = string(result.failure_class);
end

function row = hamming_row(caseId,data)
[~,hamming,excess] = sampled_hamming(data);
ordered = sort(hamming);
p95Index = max(1,ceil(0.95*numel(ordered)));
row = struct();
row.case_id = string(caseId);
row.saved_sample_count = numel(data.t);
row.sampled_hamming_max = max(hamming);
row.sampled_hamming_median = median(hamming);
row.sampled_hamming_p95 = ordered(p95Index);
row.excess_over_count_change_max = max(excess);
row.excess_over_count_change_gt6_ratio = mean(excess > 6.0);
end

function [time,hamming,excess] = sampled_hamming(data)
gate4Columns = [145 149 153 157 161 165];
countColumns = 97:102;
hammingByArm = zeros(size(data.dbg,1)-1,6);
for arm = 1:6
    packed = uint32(round(data.dbg(:,gate4Columns(arm))));
    states = zeros(size(data.dbg,1),22);
    for module = 1:22
        states(:,module) = bitget(packed,module);
    end
    hammingByArm(:,arm) = sum(abs(diff(states,1,1)),2);
end
countChange = abs(diff(data.dbg(:,countColumns),1,1));
hamming = max(hammingByArm,[],2);
excess = max(hammingByArm-countChange,[],2);
time = data.t(2:end);
end
