function summary = build_v003_phase01_comparison()
%BUILD_V003_PHASE01_COMPARISON Compare fair B0 and B3 results from MAT data.

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
addpath(genpath(repoRoot));
caseDir = fullfile(repoRoot,'results','paper_v003','switching_selected');
b0 = load(fullfile(caseDir,'B0_no_preview_mpc.mat'),'result','data','manifest');
b3 = load(fullfile(caseDir,'B3_v002_task_energy_preview.mat'),'result','data','manifest');
assert_fair_manifests(b0,b3);

metricNames = { ...
    'Vlv_legacy_rise_pp_V','Vlv_pp_V','Vlv_rms_error_V','Vlv_IAE_Vs', ...
    'Vlv_full_load_plateau_pp_V','Vlv_recovery_pp_V', ...
    'VdcBus_pp_V','arm_current_raw_peak_A','arm_current_normal_peak_A', ...
    'arm_current_legacy_rise_peak_A','arm_current_after_DAB_plus_2ms_peak_A', ...
    'FBSM_full_min_V','FBSM_full_max_V','FBSM_final20ms_min_V', ...
    'FBSM_final20ms_max_V','Vpri_full_min_V','Vpri_full_max_V', ...
    'phi_saturation_ratio','Pcmd_saturation_ratio'};
direction = {'lower','lower','lower','lower','lower','lower','lower', ...
    'lower','lower','lower','lower','higher','lower','higher','lower', ...
    'higher','lower','lower','lower'};
rows = cell(numel(metricNames),7);
for k = 1:numel(metricNames)
    name = metricNames{k};
    v0 = b0.result.(name);
    v3 = b3.result.(name);
    change = 100*(v3-v0)/max(abs(v0),eps);
    if strcmp(direction{k},'lower')
        verdict = choose(v3 < v0,'B3_better',choose(v3 > v0,'B3_worse','equal'));
    else
        verdict = choose(v3 > v0,'B3_better',choose(v3 < v0,'B3_worse','equal'));
    end
    rows(k,:) = {name,v0,v3,v3-v0,change,direction{k},verdict};
end
comparison = cell2table(rows,'VariableNames',{'metric','B0','B3','delta_B3_minus_B0', ...
    'change_percent','preferred_direction','verdict'});

summary = struct();
summary.schema = 'v003_phase01_comparison_v1';
summary.common_op_sha256 = b0.manifest.common_op_sha256;
summary.identical_common_op = strcmp(b0.manifest.common_op_sha256,b3.manifest.common_op_sha256);
summary.identical_model = strcmp(b0.manifest.model_sha256,b3.manifest.model_sha256);
summary.identical_controller = strcmp(b0.manifest.controller_sha256,b3.manifest.controller_sha256);
summary.identical_initializer = strcmp(b0.manifest.initializer_sha256,b3.manifest.initializer_sha256);
summary.identical_actual_trace = isequaln(b0.manifest.actual_trace,b3.manifest.actual_trace);
summary.identical_forecast_trace = isequaln(b0.manifest.forecast_trace,b3.manifest.forecast_trace);
summary.only_method_variable = 'previewEnable';
summary.pre_action_max_Vlv_difference_V = pre_action_difference( ...
    b0.data.tVlv,b0.data.Vlv,b3.data.tVlv,b3.data.Vlv,0.13);
summary.pre_action_max_VdcBus_difference_V = pre_action_difference( ...
    b0.data.t,b0.data.VdcBus,b3.data.t,b3.data.VdcBus,0.13);
summary.pre_action_max_arm_envelope_difference_A = pre_action_difference( ...
    b0.data.tArm,b0.data.armEnvelope,b3.data.tArm,b3.data.armEnvelope,0.13);
summary.initial_FBSM_min_difference_V = ...
    b3.result.FBSM_branch_initial_min_V-b0.result.FBSM_branch_initial_min_V;
summary.initial_FBSM_max_difference_V = ...
    b3.result.FBSM_branch_initial_max_V-b0.result.FBSM_branch_initial_max_V;
summary.legacy_rise_Vlv_pp_improvement_percent = improvement( ...
    b0.result.Vlv_legacy_rise_pp_V,b3.result.Vlv_legacy_rise_pp_V);
summary.full_normal_Vlv_pp_improvement_percent = improvement( ...
    b0.result.Vlv_pp_V,b3.result.Vlv_pp_V);
summary.Vlv_rms_error_improvement_percent = improvement( ...
    b0.result.Vlv_rms_error_V,b3.result.Vlv_rms_error_V);
summary.Vlv_IAE_improvement_percent = improvement( ...
    b0.result.Vlv_IAE_Vs,b3.result.Vlv_IAE_Vs);
summary.raw_arm_current_penalty_percent = penalty( ...
    b0.result.arm_current_raw_peak_A,b3.result.arm_current_raw_peak_A);
summary.normal_arm_current_penalty_percent = penalty( ...
    b0.result.arm_current_normal_peak_A,b3.result.arm_current_normal_peak_A);
summary.legacy_rise_arm_current_penalty_percent = penalty( ...
    b0.result.arm_current_legacy_rise_peak_A,b3.result.arm_current_legacy_rise_peak_A);
summary.after_DAB_plus_2ms_arm_current_penalty_percent = penalty( ...
    b0.result.arm_current_after_DAB_plus_2ms_peak_A, ...
    b3.result.arm_current_after_DAB_plus_2ms_peak_A);
summary.B0_pass = b0.result.pass;
summary.B3_pass = b3.result.pass;
summary.B0_failure_class = b0.result.failure_class;
summary.B3_failure_class = b3.result.failure_class;
summary.raw_startup_peak_resolved = b0.result.raw_arm_current_hard_pass && ...
    b3.result.raw_arm_current_hard_pass;
summary.FBSM_overvoltage_resolved = b0.result.FBSM_full_max_V <= 1.1*1097 && ...
    b3.result.FBSM_full_max_V <= 1.1*1097;
summary.FBSM_low_energy_resolved = b0.result.FBSM_full_min_V >= 0.9*1097 && ...
    b3.result.FBSM_full_min_V >= 0.9*1097;

tableFile = fullfile(repoRoot,'results','paper_v003','tables', ...
    'v003_phase01_B0_vs_B3_metrics.csv');
summaryFile = fullfile(repoRoot,'results','paper_v003','manifests', ...
    'v003_phase01_comparison_summary.json');
figureFile = fullfile(repoRoot,'results','paper_v003','figures', ...
    'v003_phase01_B0_vs_B3.png');
constraintFigure = fullfile(repoRoot,'results','paper_v003','figures', ...
    'v003_phase01_B0_vs_B3_constraints.png');
writetable(comparison,tableFile);
write_json(summaryFile,summary);
plot_voltage_power(b0,b3,figureFile);
plot_constraints(b0,b3,constraintFigure);
disp(comparison);
disp(summary);
end

function assert_fair_manifests(b0,b3)
assert(strcmp(b0.manifest.common_op_sha256,b3.manifest.common_op_sha256));
assert(strcmp(b0.manifest.model_sha256,b3.manifest.model_sha256));
assert(strcmp(b0.manifest.controller_sha256,b3.manifest.controller_sha256));
assert(strcmp(b0.manifest.initializer_sha256,b3.manifest.initializer_sha256));
assert(isequaln(b0.manifest.actual_trace,b3.manifest.actual_trace));
assert(isequaln(b0.manifest.forecast_trace,b3.manifest.forecast_trace));
assert(b0.manifest.case_config.previewEnable == 0);
assert(b3.manifest.case_config.previewEnable == 1);
assert(strcmp(b0.manifest.case_config.controllerVariant, ...
    b3.manifest.case_config.controllerVariant));
assert(isequal(b0.manifest.case_config.allowedMethodDifferences, ...
    {'previewEnable'}));
assert(isequal(b3.manifest.case_config.allowedMethodDifferences, ...
    {'previewEnable'}));
assert(strcmp(b0.result.common_op_hash,b3.result.common_op_hash));
assert(abs(b0.result.FBSM_branch_initial_min_V- ...
    b3.result.FBSM_branch_initial_min_V) < 1e-9);
assert(abs(b0.result.FBSM_branch_initial_max_V- ...
    b3.result.FBSM_branch_initial_max_V) < 1e-9);
end

function value = pre_action_difference(t0,y0,t3,y3,tEnd)
tStart = max(t0(1),t3(1));
grid = unique([t0(t0 >= tStart & t0 <= tEnd); ...
    t3(t3 >= tStart & t3 <= tEnd)]);
y0i = interp1(t0,y0,grid,'linear');
y3i = interp1(t3,y3,grid,'linear');
value = max(abs(y3i-y0i));
end

function value = improvement(baseline,proposed)
value = 100*(baseline-proposed)/max(abs(baseline),eps);
end

function value = penalty(baseline,proposed)
value = 100*(proposed-baseline)/max(abs(baseline),eps);
end

function value = choose(condition,ifTrue,ifFalse)
if condition
    value = ifTrue;
else
    value = ifFalse;
end
end

function plot_voltage_power(b0,b3,fileName)
fig = figure('Visible','off','Color','w','Position',[100 100 1500 980]);
tiledlayout(fig,2,2,'Padding','compact','TileSpacing','compact');
nexttile; hold on; grid on;
plot(b0.data.tVlv,b0.data.Vlv,'Color',[0.35 0.35 0.35], ...
    'LineWidth',0.9,'DisplayName','B0 no preview');
plot(b3.data.tVlv,b3.data.Vlv,'Color',[0.00 0.38 0.72], ...
    'LineWidth',0.9,'DisplayName','B3 v002 preview');
yline(800,'k--','800 V','HandleVisibility','off');
yline(792,'r:','792 V','HandleVisibility','off');
yline(808,'r:','808 V','HandleVisibility','off');
xlabel('Time (s)'); ylabel('LVdc (V)'); xlim([0.12 0.70]);
title('LVdc, complete task cycle'); legend('Location','best');
nexttile; hold on; grid on;
plot(b0.data.tVlv,b0.data.Vlv,'Color',[0.35 0.35 0.35], ...
    'LineWidth',1.0,'DisplayName','B0');
plot(b3.data.tVlv,b3.data.Vlv,'Color',[0.00 0.38 0.72], ...
    'LineWidth',1.0,'DisplayName','B3');
yline(792,'r:','HandleVisibility','off');
yline(808,'r:','HandleVisibility','off');
xline(0.25,'k--','HandleVisibility','off');
xline(0.35,'k--','HandleVisibility','off');
xlabel('Time (s)'); ylabel('LVdc (V)'); xlim([0.24 0.36]);
title('Original 0.25-0.35 s comparison window');
nexttile; hold on; grid on;
plot(b0.data.t,b0.data.VdcBus/1e3,'Color',[0.35 0.35 0.35], ...
    'LineWidth',0.9,'DisplayName','B0');
plot(b3.data.t,b3.data.VdcBus/1e3,'Color',[0.00 0.38 0.72], ...
    'LineWidth',0.9,'DisplayName','B3');
xlabel('Time (s)'); ylabel('MVDC (kV)'); xlim([0.12 0.70]);
title('20 kV bus'); legend('Location','best');
nexttile; hold on; grid on;
plot(b0.data.t,b0.data.Pload/1e6,'k','LineWidth',1.2, ...
    'DisplayName','physical load');
plot(b0.data.t,b0.data.PdabModel/1e6,'Color',[0.35 0.35 0.35], ...
    'LineWidth',0.9,'DisplayName','B0 DAB output model');
plot(b3.data.t,b3.data.PdabModel/1e6,'Color',[0.00 0.38 0.72], ...
    'LineWidth',0.9,'DisplayName','B3 DAB output model');
xlabel('Time (s)'); ylabel('Power (MW)'); xlim([0.12 0.70]);
title('Physical load and DAB output power'); legend('Location','best');
exportgraphics(fig,fileName,'Resolution',200);
close(fig);
end

function plot_constraints(b0,b3,fileName)
fig = figure('Visible','off','Color','w','Position',[100 100 1500 980]);
tiledlayout(fig,2,2,'Padding','compact','TileSpacing','compact');
nexttile; hold on; grid on;
plot(b0.data.t,b0.data.VcapMin,'Color',[0.35 0.35 0.35], ...
    'LineWidth',0.9,'DisplayName','B0 min');
plot(b0.data.t,b0.data.VcapMax,'--','Color',[0.35 0.35 0.35], ...
    'LineWidth',0.9,'DisplayName','B0 max');
plot(b3.data.t,b3.data.VcapMin,'Color',[0.00 0.38 0.72], ...
    'LineWidth',0.9,'DisplayName','B3 min');
plot(b3.data.t,b3.data.VcapMax,'--','Color',[0.00 0.38 0.72], ...
    'LineWidth',0.9,'DisplayName','B3 max');
yline(0.9*1097,'r:','987.3 V','HandleVisibility','off');
yline(1.1*1097,'r:','1206.7 V','HandleVisibility','off');
xlabel('Time (s)'); ylabel('FBSM voltage (V)');
title('FBSM hard-constraint envelope'); legend('Location','best');
nexttile; hold on; grid on;
plot(b0.data.tArm,b0.data.armEnvelope,'Color',[0.35 0.35 0.35], ...
    'DisplayName','B0');
plot(b3.data.tArm,b3.data.armEnvelope,'Color',[0.00 0.38 0.72], ...
    'DisplayName','B3');
yline(1200,'r:','1.2 kA','HandleVisibility','off'); xlim([0.12 0.70]);
xlabel('Time (s)'); ylabel('Raw six-arm envelope (A)');
title('Raw arm current, no ignored interval'); legend('Location','best');
nexttile; hold on; grid on;
plot(b0.data.tArm,b0.data.armEnvelope,'Color',[0.35 0.35 0.35], ...
    'DisplayName','B0');
plot(b3.data.tArm,b3.data.armEnvelope,'Color',[0.00 0.38 0.72], ...
    'DisplayName','B3');
yline(1200,'r:','HandleVisibility','off'); xlim([0.24 0.36]);
xlabel('Time (s)'); ylabel('Raw six-arm envelope (A)');
title('Load-rise arm-current comparison');
nexttile; hold on; grid on;
yyaxis left;
plot(b0.data.t,b0.data.PmmcPreviewDiagnostic/1e6,'Color',[0.35 0.35 0.35], ...
    'DisplayName','B0 pMmcPreview DBG');
plot(b3.data.t,b3.data.PmmcPreviewDiagnostic/1e6,'Color',[0.00 0.38 0.72], ...
    'DisplayName','B3 pMmcPreview DBG');
ylabel('pMmcPreview DBG (MW)');
yyaxis right;
plot(b3.data.t,b3.data.VdcRefTaskDiagnostic, ...
    'Color',[0.80 0.32 0.08],'DisplayName','B3 VdcRefTask DBG');
ylabel('VdcRefTask DBG (V)');
xlabel('Time (s)');
title('Diagnostic values, not direct control-law inputs'); legend('Location','best');
exportgraphics(fig,fileName,'Resolution',200);
close(fig);
end

function write_json(fileName,value)
fid = fopen(fileName,'wt');
if fid < 0
    error('V003:Comparison:Write','Cannot write %s.',fileName);
end
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
end
