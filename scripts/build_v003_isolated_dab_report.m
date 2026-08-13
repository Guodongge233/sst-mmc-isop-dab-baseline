function artifacts = build_v003_isolated_dab_report()
%BUILD_V003_ISOLATED_DAB_REPORT Create comparison tables and figures.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
resultRoot = fullfile(repoRoot,'results','isolated_dab_v003');
reportDir = fullfile(resultRoot,'report');
if ~exist(reportDir,'dir')
    mkdir(reportDir);
end

caseIds = [ ...
    "I0_720uF_proposed"; ...
    "I1_420uF_proposed"; ...
    "C0_420uF_no_balance"; ...
    "C1_420uF_equal_power"; ...
    "C2_420uF_voltage_zero_sum"; ...
    "C5_420uF_voltage_moderate"; ...
    "C6_420uF_proposed_moderate"];
summary = table();
for index = 1:numel(caseIds)
    metric = case_metrics(resultRoot,caseIds(index));
    row = table(caseIds(index),string(metric.balance_mode_name), ...
        metric.Clv_per_module_F*1e6,metric.initial_vpri_std_V, ...
        logical(metric.pass),metric.task_vlv_min_V, ...
        metric.task_vlv_max_V,metric.task_vlv_pp_V, ...
        metric.task_vlv_rms_error_V,metric.Pload_full_mean_W/1e6, ...
        metric.task_vpri_min_V,metric.task_vpri_max_V, ...
        metric.task_vpri_std_mean_V,metric.task_vpri_std_max_V, ...
        metric.preload_vpri_std_iae_Vs,metric.task_wpri_std_mean_J, ...
        metric.IdcL_raw_peak_A,metric.IdcL_raw_peak_time_s, ...
        metric.phi_max_rad,metric.phi_saturation_ratio, ...
        'VariableNames',{'case_id','balance_method','Clv_per_module_uF', ...
        'initial_Vpri_std_V','pass','Vlv_min_V','Vlv_max_V','Vlv_pp_V', ...
        'Vlv_rms_error_V','Pload_full_mean_MW','Vpri_min_V','Vpri_max_V', ...
        'Vpri_std_mean_V','Vpri_std_max_V','preload_Vpri_std_IAE_Vs', ...
        'primary_energy_std_mean_J','IdcL_raw_peak_A', ...
        'IdcL_raw_peak_time_s','phi_max_rad','phi_saturation_ratio'});
    summary = [summary;row]; %#ok<AGROW>
end
summaryFile = fullfile(reportDir,'isolated_dab_case_summary.csv');
writetable(summary,summaryFile);

nominalVoltage = case_metrics(resultRoot,"C2_420uF_voltage_zero_sum");
nominalProposed = case_metrics(resultRoot,"I1_420uF_proposed");
moderateVoltage = case_metrics(resultRoot,"C5_420uF_voltage_moderate");
moderateProposed = case_metrics(resultRoot,"C6_420uF_proposed_moderate");
comparison = table( ...
    ["nominal_equal_initial_state";"moderate_initial_imbalance"], ...
    [percent_reduction(nominalVoltage.task_vpri_std_mean_V, ...
        nominalProposed.task_vpri_std_mean_V); ...
     percent_reduction(moderateVoltage.task_vpri_std_mean_V, ...
        moderateProposed.task_vpri_std_mean_V)], ...
    [percent_reduction(nominalVoltage.task_vpri_std_max_V, ...
        nominalProposed.task_vpri_std_max_V); ...
     percent_reduction(moderateVoltage.task_vpri_std_max_V, ...
        moderateProposed.task_vpri_std_max_V)], ...
    [percent_reduction(nominalVoltage.IdcL_raw_peak_A, ...
        nominalProposed.IdcL_raw_peak_A); ...
     percent_reduction(moderateVoltage.IdcL_raw_peak_A, ...
        moderateProposed.IdcL_raw_peak_A)], ...
    [percent_reduction(nominalVoltage.preload_vpri_std_iae_Vs, ...
        nominalProposed.preload_vpri_std_iae_Vs); ...
     percent_reduction(moderateVoltage.preload_vpri_std_iae_Vs, ...
        moderateProposed.preload_vpri_std_iae_Vs)], ...
    [percent_increase(nominalVoltage.task_vlv_pp_V, ...
        nominalProposed.task_vlv_pp_V); ...
     percent_increase(moderateVoltage.task_vlv_pp_V, ...
        moderateProposed.task_vlv_pp_V)], ...
    'VariableNames',{'scenario','Vpri_std_mean_reduction_pct', ...
    'Vpri_std_max_reduction_pct','raw_current_peak_reduction_pct', ...
    'preload_Vpri_std_IAE_reduction_pct','Vlv_pp_change_pct'});
comparisonFile = fullfile(reportDir,'energy_vs_voltage_balance.csv');
writetable(comparison,comparisonFile);

microRoot = fullfile(repoRoot,'results','micro_dab_v003', ...
    'M0_4cell_1kW_proposed');
microMetric = readtable(fullfile(microRoot, ...
    'M0_4cell_1kW_proposed_metrics.csv'));
microSummary = microMetric(:,{'case_id','pass','module_count', ...
    'rated_power_W','mvdc_min_V','mvdc_max_V','task_vlv_min_V', ...
    'task_vlv_max_V','task_vlv_pp_V','Pload_full_mean_W', ...
    'task_vpri_min_V','task_vpri_max_V','task_vpri_std_mean_V', ...
    'task_vpri_std_max_V','IdcL_raw_peak_A','IdcL_raw_peak_time_s', ...
    'phi_max_rad','phi_saturation_ratio','Pcmd_saturation_ratio'});
microSummaryFile = fullfile(reportDir,'micro_dab_case_summary.csv');
writetable(microSummary,microSummaryFile);

capFigure = fullfile(reportDir,'fig_capacitance_comparison.png');
plot_capacitance(resultRoot,capFigure);
balanceFigure = fullfile(reportDir,'fig_balance_comparison.png');
plot_balance(resultRoot,balanceFigure,false);
imbalanceFigure = fullfile(reportDir,'fig_moderate_imbalance.png');
plot_balance(resultRoot,imbalanceFigure,true);
ablationFigure = fullfile(reportDir,'fig_balance_ablation.png');
plot_ablation(resultRoot,ablationFigure);
microFigure = fullfile(reportDir,'fig_micro_validation.png');
plot_micro(microRoot,microFigure);

artifacts = struct('summary_file',summaryFile, ...
    'comparison_file',comparisonFile, ...
    'micro_summary_file',microSummaryFile, ...
    'capacitance_figure',capFigure,'balance_figure',balanceFigure, ...
    'imbalance_figure',imbalanceFigure, ...
    'ablation_figure',ablationFigure,'micro_figure',microFigure);
disp(artifacts);
end

function metric = case_metrics(resultRoot,caseId)
path = fullfile(resultRoot,char(caseId),char(caseId)+"_metrics.csv");
assert(isfile(path),'V003:IsolatedReport:MissingMetric', ...
    'Missing metric file: %s',path);
tableValue = readtable(path);
metric = table2struct(tableValue(1,:));
end

function trace = case_trace(resultRoot,caseId)
path = fullfile(resultRoot,char(caseId),char(caseId)+"_trace.csv");
assert(isfile(path),'V003:IsolatedReport:MissingTrace', ...
    'Missing trace file: %s',path);
trace = readtable(path);
end

function value = percent_reduction(reference,proposed)
value = 100.0*(1.0-proposed/reference);
end

function value = percent_increase(reference,proposed)
value = 100.0*(proposed/reference-1.0);
end

function plot_capacitance(root,path)
a = case_trace(root,"I0_720uF_proposed");
b = case_trace(root,"I1_420uF_proposed");
f = report_figure();
tiledlayout(f,2,1,'TileSpacing','compact','Padding','compact');
nexttile;
plot(a.time_s*1e3,a.Vlv_V,'LineWidth',1.3); hold on;
plot(b.time_s*1e3,b.Vlv_V,'LineWidth',1.3);
yline(792,'--','Color',[0.45 0.45 0.45]);
yline(808,'--','Color',[0.45 0.45 0.45]);
ylabel('LVdc (V)'); title('LVdc capacitance reduction');
legend('720 uF/module','420 uF/module','+/-1% limits', ...
    'Location','best'); grid on; xlim([0 180]);
nexttile;
plot(b.time_s*1e3,b.Pload_W/1e6,'Color',[0.20 0.20 0.20], ...
    'LineWidth',1.4);
xlabel('Time (ms)'); ylabel('Load power (MW)');
title('Common load mission'); grid on; xlim([0 180]);
exportgraphics(f,path,'Resolution',240); close(f);
end

function plot_balance(root,path,moderate)
if moderate
    voltageId = "C5_420uF_voltage_moderate";
    proposedId = "C6_420uF_proposed_moderate";
    titleSuffix = 'moderate initial imbalance';
else
    voltageId = "C2_420uF_voltage_zero_sum";
    proposedId = "I1_420uF_proposed";
    titleSuffix = 'equal initial state';
end
a = case_trace(root,voltageId);
b = case_trace(root,proposedId);
f = report_figure();
tiledlayout(f,2,1,'TileSpacing','compact','Padding','compact');
nexttile;
plot(a.time_s*1e3,a.Vpri_std_V,'LineWidth',1.25); hold on;
plot(b.time_s*1e3,b.Vpri_std_V,'LineWidth',1.25);
ylabel('std(Vpri) (V)');
title(['Module balancing: ' titleSuffix]);
legend('Voltage-deviation balance','Energy-deviation balance', ...
    'Location','best'); grid on; xlim([0 180]);
nexttile;
plot(a.time_s*1e3,a.Vlv_V,'LineWidth',1.25); hold on;
plot(b.time_s*1e3,b.Vlv_V,'LineWidth',1.25);
yline(792,'--','Color',[0.45 0.45 0.45]);
yline(808,'--','Color',[0.45 0.45 0.45]);
xlabel('Time (ms)'); ylabel('LVdc (V)');
legend('Voltage-deviation balance','Energy-deviation balance', ...
    '+/-1% limits','Location','best'); grid on; xlim([0 180]);
exportgraphics(f,path,'Resolution',240); close(f);
end

function plot_ablation(root,path)
ids = ["C0_420uF_no_balance","C1_420uF_equal_power", ...
    "C2_420uF_voltage_zero_sum","I1_420uF_proposed"];
labels = {'No balance','Equal power','Voltage deviation', ...
    'Energy deviation'};
f = report_figure();
tiledlayout(f,2,1,'TileSpacing','compact','Padding','compact');
nexttile;
hold on;
for index = 1:numel(ids)
    trace = case_trace(root,ids(index));
    semilogy(trace.time_s*1e3,max(abs(trace.Vlv_V-800),1e-3), ...
        'LineWidth',1.1);
end
set(gca,'YScale','log'); ylim([1e-3 2e3]);
ylabel('|LVdc-800| (V)'); title('Balancing-method ablation');
legend(labels,'Location','best'); grid on; xlim([0 180]);
nexttile;
hold on;
for index = 1:numel(ids)
    trace = case_trace(root,ids(index));
    semilogy(trace.time_s*1e3,max(trace.Vpri_std_V,1e-3), ...
        'LineWidth',1.1);
end
set(gca,'YScale','log'); ylim([1e-3 3e3]);
xlabel('Time (ms)'); ylabel('std(Vpri) (V)');
legend(labels,'Location','best'); grid on; xlim([0 180]);
exportgraphics(f,path,'Resolution',240); close(f);
end

function plot_micro(root,path)
trace = readtable(fullfile(root,'M0_4cell_1kW_proposed_trace.csv'));
f = figure('Visible','off','Color','w','Position',[80 80 1100 850]);
tiledlayout(f,4,1,'TileSpacing','compact','Padding','compact');
nexttile;
plot(trace.time_s*1e3,trace.Vlv_V,'LineWidth',1.25); hold on;
yline(47.04,'--','Color',[0.45 0.45 0.45]);
yline(48.96,'--','Color',[0.45 0.45 0.45]);
ylabel('LVdc (V)'); title('Four-cell 1 kW micro model');
legend('LVdc','+/-2% limits','Location','best'); grid on; xlim([0 180]);
nexttile;
plot(trace.time_s*1e3,trace.Pload_W,'Color',[0.20 0.20 0.20], ...
    'LineWidth',1.25);
ylabel('Load power (W)'); grid on; xlim([0 180]);
nexttile;
valid = trace.time_s >= 100e-6;
plot(trace.time_s(valid)*1e3,trace.Vpri_min_V(valid),'LineWidth',1.15); hold on;
plot(trace.time_s(valid)*1e3,trace.Vpri_mean_V(valid),'LineWidth',1.15);
plot(trace.time_s(valid)*1e3,trace.Vpri_max_V(valid),'LineWidth',1.15);
plot(trace.time_s(valid)*1e3,trace.Vmvdc_V(valid)/4,'k--','LineWidth',1.0);
ylabel('Vpri (V)'); legend('Minimum','Mean','Maximum','Source / 4', ...
    'Location','best'); grid on; xlim([0 180]);
nexttile;
plot(trace.time_s*1e3,trace.IdcL_abs_max_A,'LineWidth',1.25);
yline(6.0,'--','Color',[0.70 0.20 0.20]);
xlabel('Time (ms)'); ylabel('max |IdcL| (A)');
legend('Raw module maximum','6 A design limit','Location','best');
grid on; xlim([0 180]);
exportgraphics(f,path,'Resolution',240); close(f);
end

function f = report_figure()
f = figure('Visible','off','Color','w','Position',[80 80 1100 700]);
end
