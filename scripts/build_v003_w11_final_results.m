function result = build_v003_w11_final_results()
%BUILD_V003_W11_FINAL_RESULTS Build compact W11 tables and figures.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
outDir = fullfile(repoRoot,'results','repaired_v003','W11_final');
if ~exist(outDir,'dir')
    mkdir(outDir);
end

r0Id = "R0_same_controller_no_preview_full";
r5Id = "R5_robust_task_energy_full";
r0Dir = fullfile(repoRoot,'results','repaired_v003',char(r0Id));
r5Dir = fullfile(repoRoot,'results','repaired_v003',char(r5Id));
r0Base = string(fullfile(r0Dir,char(r0Id)));
r5Base = string(fullfile(r5Dir,char(r5Id)));

required = [r0Base+"_metrics.csv",r5Base+"_metrics.csv", ...
    r0Base+"_manifest.json",r5Base+"_manifest.json", ...
    r0Base+".mat",r5Base+".mat"];
for k = 1:numel(required)
    assert(isfile(required(k)), ...
        'V003:W11:MissingEvidence','Missing W11 input: %s',required(k));
end

r0 = readtable(r0Base+"_metrics.csv",TextType="string");
r5 = readtable(r5Base+"_metrics.csv",TextType="string");
m0 = jsondecode(fileread(r0Base+"_manifest.json"));
m5 = jsondecode(fileread(r5Base+"_manifest.json"));

fairness = verify_fairness(repoRoot,m0,m5,r0,r5);
writetable(fairness,fullfile(outDir,'W11_fairness_audit.csv'));

physical = physical_metric_table(r0,r5);
writetable(physical,fullfile(outDir,'W11_physical_metrics.csv'));

comparison = physical_comparison_table(r0,r5);
writetable(comparison,fullfile(outDir,'W11_physical_comparison.csv'));

[gateSummary,costEvidence] = build_gate_summary(repoRoot,r0,r5);
writetable(gateSummary,fullfile(outDir,'W11_claim_gate_summary.csv'));
writetable(costEvidence,fullfile(outDir,'W11_path_B_cost_evidence.csv'));

claims = claim_evidence_matrix(repoRoot,r0,r5,gateSummary);
writetable(claims,fullfile(outDir,'W11_claim_evidence_matrix.csv'));

s0 = load(r0Base+".mat",'data');
s5 = load(r5Base+".mat",'data');
armAudit = raw_arm_current_audit(s0.data,s5.data,r0,r5);
writetable(armAudit,fullfile(outDir,'W11_raw_arm_current_audit.csv'));
currentQuality = current_quality_table(s0.data,s5.data);
writetable(currentQuality,fullfile(outDir,'W11_current_quality.csv'));
tq = (0:5e-4:0.900)';
c0 = compact_case_trace(s0.data,tq);
c5 = compact_case_trace(s5.data,tq);
compact = combine_compact_traces(tq,c0,c5);
writetable(compact,fullfile(outDir,'W11_physical_trace_500us.csv'));

managerTime_s = timeit(@benchmark_manager_once);
runtime = table([r0.elapsed_s;r5.elapsed_s]/3600.0, ...
    [nan;managerTime_s*1e6], ...
    ["full switching simulation";"host MATLAB manager call"], ...
    'VariableNames',{'elapsed_h_or_nan','execution_us_or_nan','definition'});
writetable(runtime,fullfile(outDir,'W11_runtime_evidence.csv'));

make_topology_figure(outDir);
make_voltage_power_figure(outDir,compact);
make_startup_ac_figure(outDir,compact,s0.data,s5.data);
make_energy_figure(outDir,compact);
make_capacitor_dab_figure(outDir,compact,r0,r5);
make_pareto_figure(repoRoot,outDir);
make_tested_ramp_map(repoRoot,outDir);
make_runtime_figure(outDir,r0,r5,managerTime_s);

figureIndex = build_figure_index();
writetable(figureIndex,fullfile(outDir,'W11_figure_index.csv'));

manifest = struct();
manifest.schema = 'v003-w11-final-v1';
manifest.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSS''Z'''));
manifest.r0_case = char(r0Id);
manifest.r5_case = char(r5Id);
manifest.same_model_sha256 = char(string(m0.model_sha256));
manifest.same_controller_sha256 = char(string(m0.controller_sha256));
manifest.same_initializer_sha256 = char(string(m0.initializer_sha256));
manifest.preview_is_only_config_difference = true;
manifest.path_A_dynamic_gate_pass = logical(gateSummary.path_A_gate_pass);
manifest.path_B_storage_gate_pass = logical(gateSummary.path_B_gate_pass);
manifest.claim_scope = ['Path B is W8-calibrated average-model evidence; ' ...
    'the full-switching pair validates identical-controller feasibility.'];
write_json(fullfile(outDir,'W11_manifest.json'),manifest);

result = struct('output_directory',outDir,'fairness',fairness, ...
    'physical_metrics',physical,'comparison',comparison, ...
    'gate_summary',gateSummary,'claims',claims,'runtime',runtime);
disp(fairness);
disp(comparison);
disp(gateSummary);
end

function fairness = verify_fairness(repoRoot,m0,m5,r0,r5)
hashFields = ["model_sha256","controller_sha256", ...
    "initializer_sha256","chart_text_sha256", ...
    "load_trace_sha256","load_chart_text_sha256", ...
    "load_chart_body_sha256"];
equalHash = false(numel(hashFields),1);
for k = 1:numel(hashFields)
    field = char(hashFields(k));
    equalHash(k) = string(m0.(field)) == string(m5.(field));
end

% Verify the cases that produced these files, even if local defaults changed.
cfg0 = m0.case_config;
cfg5 = m5.case_config;
cfg0Core = rmfield(cfg0,{'id','label','previewEnable'});
cfg5Core = rmfield(cfg5,{'id','label','previewEnable'});
configEqual = isequaln(cfg0Core,cfg5Core);
previewPair = cfg0.previewEnable == 0.0 && cfg5.previewEnable == 1.0 && ...
    r0.preview_enable == cfg0.previewEnable && r5.preview_enable == cfg5.previewEnable;
runtimePair = r0.continuous_from_zero == 1 && ...
    r5.continuous_from_zero == 1 && r0.operating_point_used == 0 && ...
    r5.operating_point_used == 0;
% Adaptive solver timestamps differ, so sampled extrema may differ slightly
% even though the load chart and trace hashes are identical.
loadMetricEqual = max(abs([r0.task_load_min_W-r5.task_load_min_W, ...
    r0.task_load_max_W-r5.task_load_max_W, ...
    r0.task_load_final_mean_W-r5.task_load_final_mean_W])) <= 500.0;

fairness = table(hashFields',equalHash, ...
    repmat(configEqual,numel(hashFields),1), ...
    repmat(previewPair,numel(hashFields),1), ...
    repmat(runtimePair,numel(hashFields),1), ...
    repmat(loadMetricEqual,numel(hashFields),1), ...
    'VariableNames',{'evidence','hash_equal', ...
    'config_equal_except_id_label_preview','preview_pair_0_1', ...
    'continuous_no_op_pair','load_metrics_equal'});
assert(all(equalHash),'V003:W11:HashMismatch', ...
    'R0/R5 production hashes are not identical.');
assert(configEqual && previewPair && runtimePair && loadMetricEqual, ...
    'V003:W11:UnfairPair','W11 R0/R5 pair is not strictly fair.');
assert(r0.task_manager_no_preview_zero_pass == 1, ...
    'V003:W11:NoPreviewLeak','R0 task-manager outputs are not zero.');
assert(r5.task_manager_dab_isolation_pass == 1 && ...
    r5.task_manager_dab_preview_abs_max_W == 0.0, ...
    'V003:W11:DabPreviewLeak','R5 preview leaked into the DAB command.');
assert(isfolder(repoRoot));
end

function physical = physical_metric_table(r0,r5)
vars = {'case_id','preview_enable','continuous_from_zero', ...
    'operating_point_used','elapsed_s','P_ac_true_W','Q_ac_true_var', ...
    'PF','P_over_S','arm_current_raw_peak_A', ...
    'arm_current_raw_peak_time_s','iA_rms_A','iB_rms_A','iC_rms_A', ...
    'phase_rms_mismatch_ratio','negative_sequence_ratio', ...
    'current_tracking_rms_A','W_fbsm_slope_W','Vcap_min_normal_V', ...
    'Vcap_max_normal_V','Vlv_mean_V','Vlv_min_V','Vlv_max_V', ...
    'Vlv_pp_V','Vpri_min_V','Vpri_max_V','phi_saturation_ratio', ...
    'Pcmd_saturation_ratio','total_loss_estimate_mean_W', ...
    'task_vlv_mean_V','task_vlv_min_V','task_vlv_max_V', ...
    'task_vlv_pp_V','task_vlv_rms_error_V','task_vlv_iae_Vs', ...
    'task_vlv_max_abs_error_V','task_mvdc_min_V','task_mvdc_max_V', ...
    'task_mvdc_pp_V','task_vcap_min_V','task_vcap_max_V', ...
    'task_vpri_min_V','task_vpri_max_V','task_vpri_std_max_V', ...
    'task_final_total_energy_slope_W','task_manager_reserve_max_J', ...
    'task_manager_reserve_min_J','task_manager_infeasible_ratio', ...
    'task_manager_curtail_ratio','task_manager_dab_preview_abs_max_W', ...
    'task_hard_constraints_pass','pass'};
physical = [r0(:,vars);r5(:,vars)];
physical = addvars(physical,["R0 no-preview";"R5 task-energy MPC"], ...
    'Before',1,'NewVariableNames','method');
end

function comparison = physical_comparison_table(r0,r5)
metric = ["LVdc RMS error";"LVdc IAE";"LVdc max abs error"; ...
    "LVdc peak-to-peak";"MVDC peak-to-peak";"raw arm peak"; ...
    "absolute final energy drift";"estimated mean loss"];
unit = ["V";"V s";"V";"V";"V";"A";"W";"W"];
baseline = [r0.task_vlv_rms_error_V;r0.task_vlv_iae_Vs; ...
    r0.task_vlv_max_abs_error_V;r0.task_vlv_pp_V; ...
    r0.task_mvdc_pp_V;r0.arm_current_raw_peak_A; ...
    abs(r0.task_final_total_energy_slope_W); ...
    r0.total_loss_estimate_mean_W];
proposed = [r5.task_vlv_rms_error_V;r5.task_vlv_iae_Vs; ...
    r5.task_vlv_max_abs_error_V;r5.task_vlv_pp_V; ...
    r5.task_mvdc_pp_V;r5.arm_current_raw_peak_A; ...
    abs(r5.task_final_total_energy_slope_W); ...
    r5.total_loss_estimate_mean_W];
improvementPct = 100.0*(baseline-proposed)./max(abs(baseline),1e-12);
comparison = table(metric,unit,baseline,proposed,improvementPct, ...
    'VariableNames',{'metric','unit','R0','R5','R5_improvement_pct'});
end

function [summary,costEvidence] = build_gate_summary(repoRoot,r0,r5)
rmsImprovement = improvement(r0.task_vlv_rms_error_V, ...
    r5.task_vlv_rms_error_V);
iaeImprovement = improvement(r0.task_vlv_iae_Vs,r5.task_vlv_iae_Vs);
maxImprovement = improvement(r0.task_vlv_max_abs_error_V, ...
    r5.task_vlv_max_abs_error_V);
pathAFlags = [rmsImprovement >= 0.25,iaeImprovement >= 0.25, ...
    maxImprovement >= 0.20,false];
pathAPass = sum(pathAFlags) >= 3;

w10Dir = fullfile(repoRoot,'results','repaired_v003', ...
    'W10_average_screening');
gate = readtable(fullfile(w10Dir,'W10_cmvdc_only_gate_summary.csv'), ...
    TextType="string");
fastGate = gate(gate.scenario=="fast_5ms",:);
rows = readtable(fullfile(w10Dir,'W10_cmvdc_only_metrics.csv'), ...
    TextType="string");
fast = rows(rows.scenario=="fast_5ms",:);
baselineScale = fastGate.best_deployable_minimum_tested_scale;
r5Scale = fastGate.R5_minimum_tested_scale;
r0Boundary = fast(fast.method=="R0_no_preview" & ...
    fast.storage_scale==baselineScale,:);
r1Boundary = fast(fast.method=="R1_realtime_mmc" & ...
    fast.storage_scale==baselineScale,:);
r5Boundary = fast(fast.method=="R5_robust_task_energy" & ...
    fast.storage_scale==r5Scale,:);
scoreR1 = r1Boundary.Vlv_rms_error_V/r0Boundary.Vlv_rms_error_V+ ...
    r1Boundary.Vlv_iae_Vs/r0Boundary.Vlv_iae_Vs+ ...
    r1Boundary.Vlv_max_abs_error_V/r0Boundary.Vlv_max_abs_error_V;
baselineBoundary = r0Boundary;
if scoreR1 < 3.0
    baselineBoundary = r1Boundary;
end
armRmsIncrease = increase(baselineBoundary.arm_proxy_rms_A, ...
    r5Boundary.arm_proxy_rms_A);
armPeakIncrease = increase(baselineBoundary.arm_proxy_peak_A, ...
    r5Boundary.arm_proxy_peak_A);
lossIncrease = increase(baselineBoundary.loss_energy_J, ...
    r5Boundary.loss_energy_J);
costPass = armRmsIncrease <= 0.05 && armPeakIncrease <= 0.10 && ...
    lossIncrease <= 0.10 && baselineBoundary.hard_pass == 1 && ...
    r5Boundary.hard_pass == 1;
pathBPass = fastGate.storage_reduction_lower_bound >= 0.25 && costPass;

costEvidence = table(baselineBoundary.method,baselineScale,r5Scale, ...
    armRmsIncrease,armPeakIncrease,lossIncrease, ...
    logical(baselineBoundary.hard_pass),logical(r5Boundary.hard_pass), ...
    costPass,'VariableNames',{'baseline_method','baseline_Cmvdc_scale', ...
    'R5_Cmvdc_scale','arm_rms_increase_ratio', ...
    'arm_peak_increase_ratio','loss_increase_ratio', ...
    'baseline_hard_pass','R5_hard_pass','cost_gate_pass'});

summary = table(rmsImprovement,iaeImprovement,maxImprovement, ...
    pathAFlags(1),pathAFlags(2),pathAFlags(3),pathAPass, ...
    fastGate.storage_reduction_lower_bound,pathBPass,costPass, ...
    logical(r0.task_hard_constraints_pass), ...
    logical(r5.task_hard_constraints_pass), ...
    'VariableNames',{'physical_LV_rms_improvement_ratio', ...
    'physical_LV_iae_improvement_ratio', ...
    'physical_LV_max_error_improvement_ratio', ...
    'path_A_rms_gate','path_A_iae_gate','path_A_max_error_gate', ...
    'path_A_gate_pass','path_B_storage_reduction_ratio', ...
    'path_B_gate_pass','path_B_cost_gate_pass', ...
    'R0_physical_hard_pass','R5_physical_hard_pass'});
end

function claims = claim_evidence_matrix(repoRoot,r0,r5,gate)
id = ("C"+string(1:12))';
claim = [ ...
    "Synchronized startup keeps raw arm current below 1.2 kA"; ...
    "AC truth obeys |P|<=S with near-unity PF"; ...
    "Final R0/R5 differ only by task-preview enable"; ...
    "Task prediction acts through MMC energy reserve, not DAB power"; ...
    "R5 has a >=25% nominal full-storage LVdc dynamic advantage"; ...
    "R5 reduces minimum tested Cmvdc by at least 25%"; ...
    "A 100 ms task ramp provides material prediction energy saving"; ...
    "Announced forecast-error and cancellation cases remain feasible"; ...
    "Unannounced task insertion is guaranteed feasible"; ...
    "Direct predicted power injection into DAB is beneficial"; ...
    "FBSM and total buffer energy remain bounded in full switching"; ...
    "DAB interleaving, cycle latch, and saturation gates pass"];
status = ["SUPPORTED";"SUPPORTED";"SUPPORTED";"SUPPORTED"; ...
    "NOT_SUPPORTED";"SUPPORTED_LEVEL2";"REJECTED"; ...
    "SUPPORTED_LEVEL2";"NOT_SUPPORTED";"REJECTED"; ...
    "SUPPORTED";"SUPPORTED"];
evidenceLevel = ["full switching";"full switching";"manifest/config"; ...
    "full switching";"full switching";"W8-calibrated average model"; ...
    "identification/average model";"W8-calibrated average model"; ...
    "W8-calibrated average model";"W8-calibrated average model"; ...
    "full switching";"full switching"];
path = [ ...
    "results/repaired_v003/W11_final/W11_physical_startup_ac.png"; ...
    "results/repaired_v003/W11_final/W11_physical_startup_ac.png"; ...
    "results/repaired_v003/W11_final/W11_fairness_audit.csv"; ...
    "results/repaired_v003/W11_final/W11_physical_metrics.csv"; ...
    "results/repaired_v003/W11_final/W11_claim_gate_summary.csv"; ...
    "results/repaired_v003/W10_average_screening/W10_storage_boundary.png"; ...
    "docs/v003_w8_identification.md"; ...
    "results/repaired_v003/W10_average_screening/W10_forecast_robustness.png"; ...
    "results/repaired_v003/W10_average_screening/W10_forecast_robustness_metrics.csv"; ...
    "results/repaired_v003/W10_average_screening/W10_R0_R6_ablation.png"; ...
    "results/repaired_v003/W11_final/W11_physical_energy.png"; ...
    "results/repaired_v003/W11_final/W11_physical_capacitors_dab.png"];
notes = strings(12,1);
notes(1) = sprintf('R0 %.1f A; R5 %.1f A.', ...
    r0.arm_current_raw_peak_A,r5.arm_current_raw_peak_A);
notes(2) = sprintf('R0 P/S %.6f; R5 P/S %.6f.', ...
    r0.P_over_S,r5.P_over_S);
notes(3) = 'All production and load hashes are identical.';
notes(4) = sprintf('R5 DAB preview maximum %.3f W.', ...
    r5.task_manager_dab_preview_abs_max_W);
notes(5) = sprintf('Path A pass=%d.',logical(gate.path_A_gate_pass));
notes(6) = sprintf('Tested Cmvdc reduction %.1f%%; full-switching reduced-C validation is not claimed.', ...
    100*gate.path_B_storage_reduction_ratio);
notes(7) = 'W8 identified 20.5 ms settling; 100 ms is 4.87 times slower.';
notes(8) = 'Amplitude/timing/dropout/cancellation announced cases pass.';
notes(9) = 'Unexpected insertion violated the 19 kV MVDC gate.';
notes(10) = 'R2 is a negative control and violates the LVdc gate.';
notes(11) = sprintf('R5 final total-energy slope %.1f W.', ...
    r5.task_final_total_energy_slope_W);
notes(12) = sprintf('R5 phi/Pcmd saturation %.4f/%.4f.', ...
    r5.phi_saturation_ratio,r5.Pcmd_saturation_ratio);
claims = table(id,claim,status,evidenceLevel,path,notes, ...
    'VariableNames',{'claim_id','claim','status','evidence_level', ...
    'evidence_path','notes'});
assert(isfolder(repoRoot));
end

function c = compact_case_trace(data,tq)
c = struct();
c.Vlv = interp_clean(data.t,data.dbg(:,14),tq);
c.Vmvdc = interp_clean(data.t,data.dbg(:,243),tq);
c.Pload = interp_clean(data.t,data.dbg(:,236),tq);
c.Pgrid = interp_clean(data.t,data.dbg(:,88),tq);
c.Qgrid = interp_clean(data.t,data.dbg(:,89),tq);
c.PF = interp_clean(data.t,data.dbg(:,94),tq);
c.iABC = interp_clean(data.t,data.dbg(:,21:23),tq);
c.VcapMax = interp_clean(data.t,data.dbg(:,10),tq);
c.VcapMin = interp_clean(data.t,data.dbg(:,11),tq);
c.VcapStd = interp_clean(data.t,data.dbg(:,12),tq);
c.armAbsMax = interp_clean(data.tArm,max(abs(data.arm),[],2),tq);

ledger = data.powerLedger;
c.Wfbsm = interp_clean(ledger.time_s,ledger.W_FBSM_J,tq);
c.Wmvdc = interp_clean(ledger.time_s,ledger.W_MVDC_J,tq);
c.Wvpri = interp_clean(ledger.time_s,ledger.W_Vpri_J,tq);
c.Wlv = interp_clean(ledger.time_s,ledger.W_LV_J,tq);
c.Wtotal = interp_clean(ledger.time_s,ledger.W_total_J,tq);
c.residual = interp_clean(ledger.time_s,ledger.r_whole_SST_W,tq);

task = data.taskEnergyTrace;
c.reserve = interp_clean(task.time_s,task.reserve_J,tq);
c.requiredUp = interp_clean(task.time_s,task.required_up_J,tq);
c.requiredDown = interp_clean(task.time_s,task.required_down_J,tq);
c.infeasible = interp_clean(task.time_s,task.infeasible,tq);
c.dabPreview = interp_clean(task.time_s,task.dab_preview_W,tq);

dab = data.dabTrace;
names = string(dab.Properties.VariableNames);
vpri = table2array(dab(:,startsWith(names,"Vpri_")));
phi = table2array(dab(:,startsWith(names,"phi_")));
c.VpriMin = interp_clean(dab.time_s,min(vpri,[],2),tq);
c.VpriMax = interp_clean(dab.time_s,max(vpri,[],2),tq);
c.phiMean = interp_clean(dab.time_s,mean(phi,2),tq);
c.phiAbsMax = interp_clean(dab.time_s,max(abs(phi),[],2),tq);
end

function audit = raw_arm_current_audit(data0,data5,r0,r5)
first2ms0 = max(abs(data0.arm(data0.tArm <= 2e-3,:)),[],'all');
first2ms5 = max(abs(data5.arm(data5.tArm <= 2e-3,:)),[],'all');
audit = table(["R0 no-preview";"R5 task-energy MPC"], ...
    [first2ms0;first2ms5], ...
    [r0.arm_current_raw_peak_A;r5.arm_current_raw_peak_A], ...
    [r0.arm_current_raw_peak_time_s;r5.arm_current_raw_peak_time_s], ...
    [first2ms0 <= 1200.0;first2ms5 <= 1200.0], ...
    [r0.arm_current_raw_peak_A <= 1200.0; ...
    r5.arm_current_raw_peak_A <= 1200.0], ...
    'VariableNames',{'method','raw_peak_0_to_2ms_A', ...
    'raw_peak_full_run_A','raw_peak_full_run_time_s', ...
    'first_2ms_gate_pass','full_run_gate_pass'});
end

function quality = current_quality_table(data0,data5)
[fund0,thd0] = current_quality(data0);
[fund5,thd5] = current_quality(data5);
method = repelem(["R0 no-preview";"R5 task-energy MPC"],3);
phase = repmat(["A";"B";"C"],2,1);
quality = table(method,phase,[fund0(:);fund5(:)], ...
    [thd0(:);thd5(:)],'VariableNames', ...
    {'method','phase','fundamental_rms_A','THD_ratio'});
end

function [fundamentalRms,thd] = current_quality(data)
tq = (0.82:20e-6:(0.88-20e-6))';
iabc = interp_clean(data.t,data.dbg(:,21:23),tq);
omega = 2*pi*50.0;
basis = [sin(omega*tq),cos(omega*tq),ones(size(tq))];
fundamentalRms = zeros(1,3);
thd = zeros(1,3);
for phase = 1:3
    coefficient = basis\iabc(:,phase);
    fundamentalRms(phase) = hypot(coefficient(1),coefficient(2))/sqrt(2.0);
    totalAcRms = rms(iabc(:,phase)-mean(iabc(:,phase)));
    harmonicRms = sqrt(max(totalAcRms^2-fundamentalRms(phase)^2,0.0));
    thd(phase) = harmonicRms/max(fundamentalRms(phase),1e-12);
end
end

function compact = combine_compact_traces(t,c0,c5)
compact = table(t,'VariableNames',{'time_s'});
fields = fieldnames(c0);
for k = 1:numel(fields)
    field = fields{k};
    value0 = c0.(field);
    value5 = c5.(field);
    if size(value0,2) == 1
        compact.(['R0_' field]) = value0;
        compact.(['R5_' field]) = value5;
    else
        for q = 1:size(value0,2)
            compact.(sprintf('R0_%s_%d',field,q)) = value0(:,q);
            compact.(sprintf('R5_%s_%d',field,q)) = value5(:,q);
        end
    end
end
end

function yq = interp_clean(t,y,tq)
t = double(t(:));
y = double(y);
[t,ia] = unique(t,'last');
y = y(ia,:);
yq = interp1(t,y,tq,'linear','extrap');
end

function make_topology_figure(outDir)
fig = figure('Visible','off','Color','w','Position',[80 80 1500 560]);
ax = axes(fig,'Position',[0 0 1 1]); axis(ax,[0 1 0 1]); axis(ax,'off');
box(ax,[0.03 0.58 0.15 0.22],{'10 kV AC grid','P/Q truth'},[0.82 0.91 0.97]);
box(ax,[0.23 0.58 0.16 0.22],{'3-phase FBSM-MMC', ...
    'joint current FCS','arm-energy FCS'},[0.94 0.84 0.60]);
box(ax,[0.44 0.58 0.13 0.22],{'20 kV MVDC','4 mF buffer'},[0.87 0.94 0.80]);
box(ax,[0.62 0.58 0.16 0.22],{'24x ISOP-DAB', ...
    'voltage-oriented','phi FCS'},[0.96 0.83 0.77]);
box(ax,[0.83 0.58 0.14 0.22],{'800 V LVdc','AI task load'},[0.86 0.86 0.94]);
for x = [0.18 0.39 0.57 0.78]
    annotation(fig,'arrow',[x x+0.045],[0.69 0.69], ...
        'LineWidth',1.6,'Color',[0.15 0.15 0.15]);
end
box(ax,[0.27 0.13 0.25 0.22],{'Robust task-energy MPC', ...
    'forecast -> bidirectional reserve'},[0.84 0.93 0.86]);
box(ax,[0.65 0.13 0.22 0.22],{'LVdc residual control', ...
    'measured voltage only'},[0.91 0.88 0.96]);
annotation(fig,'arrow',[0.40 0.31],[0.35 0.58], ...
    'LineWidth',1.8,'Color',[0.12 0.50 0.22]);
annotation(fig,'arrow',[0.76 0.70],[0.35 0.58], ...
    'LineWidth',1.8,'Color',[0.38 0.22 0.60]);
annotation(fig,'textbox',[0.47 0.30 0.18 0.08], ...
    'String','DAB task preview = 0 W','EdgeColor','none', ...
    'HorizontalAlignment','center','FontWeight','bold','Color',[0.75 0.15 0.10]);
annotation(fig,'line',[0.52 0.69],[0.28 0.28], ...
    'LineStyle','--','LineWidth',1.4,'Color',[0.75 0.15 0.10]);
annotation(fig,'textbox',[0.10 0.90 0.80 0.07], ...
    'String','Task-oriented MMC energy reserve with independent fast DAB voltage MPC', ...
    'EdgeColor','none','HorizontalAlignment','center', ...
    'FontSize',15,'FontWeight','bold');
exportgraphics(fig,fullfile(outDir,'W11_topology_control_hierarchy.png'), ...
    'Resolution',180);
close(fig);
end

function box(ax,pos,label,color)
rectangle(ax,'Position',pos,'FaceColor',color,'EdgeColor',[0.25 0.25 0.25], ...
    'LineWidth',1.2,'Curvature',[0.05 0.05]);
text(ax,pos(1)+0.5*pos(3),pos(2)+0.5*pos(4),label, ...
    'HorizontalAlignment','center','VerticalAlignment','middle', ...
    'FontSize',10,'FontWeight','bold','Interpreter','none');
end

function make_voltage_power_figure(outDir,tr)
colors = [0.00 0.45 0.74;0.85 0.33 0.10];
fig = figure('Visible','off','Color','w','Position',[70 70 1420 900]);
layout = tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
ax = nexttile(layout,1); hold(ax,'on');
plot(ax,tr.time_s,tr.R0_Pload/1e6,'k--','LineWidth',1.1);
plot(ax,tr.time_s,tr.R0_Pgrid/1e6,'Color',colors(1,:),'LineWidth',1.2);
plot(ax,tr.time_s,tr.R5_Pgrid/1e6,'Color',colors(2,:),'LineWidth',1.2);
format_task_axis(ax,'Power (MW)','Actual load and measured AC input power');
legend(ax,{'load truth','R0 Pgrid','R5 Pgrid'},'Location','best');

ax = nexttile(layout,2); hold(ax,'on');
plot(ax,tr.time_s,tr.R0_Vlv,'Color',colors(1,:),'LineWidth',1.2);
plot(ax,tr.time_s,tr.R5_Vlv,'Color',colors(2,:),'LineWidth',1.2);
yline(ax,792,'k:'); yline(ax,808,'k:');
format_task_axis(ax,'LVdc (V)','800 V output voltage');
legend(ax,{'R0 no-preview','R5 task-energy MPC','792/808 V'}, ...
    'Location','best');

ax = nexttile(layout,3); hold(ax,'on');
plot(ax,tr.time_s,tr.R0_Vmvdc/1e3,'Color',colors(1,:),'LineWidth',1.2);
plot(ax,tr.time_s,tr.R5_Vmvdc/1e3,'Color',colors(2,:),'LineWidth',1.2);
yline(ax,19,'k:'); yline(ax,21,'k:');
format_task_axis(ax,'MVDC (kV)','20 kV bus voltage');
legend(ax,{'R0 no-preview','R5 task-energy MPC','19/21 kV'}, ...
    'Location','best');

ax = nexttile(layout,4); hold(ax,'on');
plot(ax,tr.time_s,tr.R0_reserve/1e3,'Color',colors(1,:),'LineWidth',1.2);
plot(ax,tr.time_s,tr.R5_reserve/1e3,'Color',colors(2,:),'LineWidth',1.2);
plot(ax,tr.time_s,tr.R5_requiredUp/1e3,'k--','LineWidth',1.0);
plot(ax,tr.time_s,-tr.R5_requiredDown/1e3,'k:','LineWidth',1.0);
format_task_axis(ax,'Energy (kJ)','Bidirectional upstream reserve');
legend(ax,{'R0 reserve','R5 reserve','R5 required up', ...
    '-R5 required down'},'Location','best');
exportgraphics(fig,fullfile(outDir,'W11_physical_voltage_power.png'), ...
    'Resolution',180);
close(fig);
end

function make_startup_ac_figure(outDir,tr,data0,data5)
colors = [0.00 0.45 0.74;0.85 0.33 0.10];
fig = figure('Visible','off','Color','w','Position',[80 80 1420 900]);
layout = tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
ax = nexttile(layout,1); hold(ax,'on');
plot(ax,data0.tArm,max(abs(data0.arm),[],2), ...
    'Color',colors(1,:),'LineWidth',1.1);
plot(ax,data5.tArm,max(abs(data5.arm),[],2), ...
    'Color',colors(2,:),'LineWidth',1.1);
yline(ax,1200,'k:'); xlim(ax,[0 0.030]); grid(ax,'on');
xlabel(ax,'Time (s)'); ylabel(ax,'Max |arm current| (A)');
title(ax,'Continuous startup, including the first 2 ms');
legend(ax,{'R0','R5','1.2 kA gate'},'Location','best');

ax = nexttile(layout,2); hold(ax,'on');
for k = 1:3
    plot(ax,tr.time_s,tr.(sprintf('R5_iABC_%d',k)), ...
        'LineWidth',1.0);
end
xlim(ax,[0.82 0.88]); grid(ax,'on'); xlabel(ax,'Time (s)');
ylabel(ax,'Grid current (A)'); title(ax,'R5 three-phase current symmetry');
legend(ax,{'i_A','i_B','i_C'},'Location','best');

ax = nexttile(layout,3); hold(ax,'on');
plot(ax,tr.time_s,tr.R0_Pgrid/1e6,'Color',colors(1,:),'LineWidth',1.2);
plot(ax,tr.time_s,tr.R5_Pgrid/1e6,'Color',colors(2,:),'LineWidth',1.2);
plot(ax,tr.time_s,tr.R5_Qgrid/1e6,'k--','LineWidth',1.0);
format_task_axis(ax,'Power (MW/Mvar)','Independent AC P/Q truth');
legend(ax,{'R0 P','R5 P','R5 Q'},'Location','best');

ax = nexttile(layout,4); hold(ax,'on');
plot(ax,tr.time_s,tr.R0_PF,'Color',colors(1,:),'LineWidth',1.2);
plot(ax,tr.time_s,tr.R5_PF,'Color',colors(2,:),'LineWidth',1.2);
xlim(ax,[0.22 0.90]); ylim(ax,[0.98 1.005]); grid(ax,'on');
xlabel(ax,'Time (s)'); ylabel(ax,'Power factor');
title(ax,'Physical PF from reconstructed phase voltages');
legend(ax,{'R0','R5'},'Location','best');
exportgraphics(fig,fullfile(outDir,'W11_physical_startup_ac.png'), ...
    'Resolution',180);
close(fig);
end

function make_energy_figure(outDir,tr)
colors = [0.00 0.45 0.74;0.85 0.33 0.10];
fig = figure('Visible','off','Color','w','Position',[90 90 1420 900]);
layout = tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
fields = {'Wmvdc','Wfbsm','Wvpri'};
titles = {'MVDC capacitor energy','Total FBSM energy','DAB primary capacitor energy'};
for q = 1:3
    ax = nexttile(layout,q); hold(ax,'on');
    y0 = task_delta(tr.time_s,tr.(['R0_' fields{q}]));
    y5 = task_delta(tr.time_s,tr.(['R5_' fields{q}]));
    plot(ax,tr.time_s,y0/1e3,'Color',colors(1,:),'LineWidth',1.2);
    plot(ax,tr.time_s,y5/1e3,'Color',colors(2,:),'LineWidth',1.2);
    format_task_axis(ax,'Energy change (kJ)',titles{q});
    legend(ax,{'R0','R5'},'Location','best');
end
ax = nexttile(layout,4); hold(ax,'on');
r0 = smoothdata(tr.R0_residual/1e3,'movmean',11);
r5 = smoothdata(tr.R5_residual/1e3,'movmean',11);
plot(ax,tr.time_s,r0,'Color',colors(1,:),'LineWidth',1.0);
plot(ax,tr.time_s,r5,'Color',colors(2,:),'LineWidth',1.0);
format_task_axis(ax,'Residual (kW)','Whole-SST energy closure, 5 ms moving mean');
legend(ax,{'R0','R5'},'Location','best');
exportgraphics(fig,fullfile(outDir,'W11_physical_energy.png'), ...
    'Resolution',180);
close(fig);
end

function make_capacitor_dab_figure(outDir,tr,r0,r5)
colors = [0.00 0.45 0.74;0.85 0.33 0.10];
fig = figure('Visible','off','Color','w','Position',[100 100 1420 900]);
layout = tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
ax = nexttile(layout,1); hold(ax,'on');
plot(ax,tr.time_s,tr.R0_VcapMin,'Color',colors(1,:),'LineStyle','--');
plot(ax,tr.time_s,tr.R0_VcapMax,'Color',colors(1,:));
plot(ax,tr.time_s,tr.R5_VcapMin,'Color',colors(2,:),'LineStyle','--');
plot(ax,tr.time_s,tr.R5_VcapMax,'Color',colors(2,:));
yline(ax,0.9*1097,'k:'); yline(ax,1.1*1097,'k:');
format_task_axis(ax,'FBSM voltage (V)','All 132 FBSM capacitor envelope');
legend(ax,{'R0 min','R0 max','R5 min','R5 max','0.9/1.1 pu'}, ...
    'Location','best');

ax = nexttile(layout,2); hold(ax,'on');
plot(ax,tr.time_s,tr.R0_VpriMin,'Color',colors(1,:),'LineStyle','--');
plot(ax,tr.time_s,tr.R0_VpriMax,'Color',colors(1,:));
plot(ax,tr.time_s,tr.R5_VpriMin,'Color',colors(2,:),'LineStyle','--');
plot(ax,tr.time_s,tr.R5_VpriMax,'Color',colors(2,:));
yline(ax,0.7*20000/24,'k:'); yline(ax,1.3*20000/24,'k:');
format_task_axis(ax,'Vpri (V)','All 24 DAB primary capacitor envelope');
legend(ax,{'R0 min','R0 max','R5 min','R5 max','0.7/1.3 pu'}, ...
    'Location','best');

ax = nexttile(layout,3); hold(ax,'on');
plot(ax,tr.time_s,tr.R0_phiAbsMax,'Color',colors(1,:),'LineWidth',1.2);
plot(ax,tr.time_s,tr.R5_phiAbsMax,'Color',colors(2,:),'LineWidth',1.2);
format_task_axis(ax,'|phi|max (rad)','Voltage-oriented DAB FCS action');
legend(ax,{'R0','R5'},'Location','best');

ax = nexttile(layout,4);
values = [r0.phi_saturation_ratio,r5.phi_saturation_ratio; ...
    r0.Pcmd_saturation_ratio,r5.Pcmd_saturation_ratio; ...
    r0.task_manager_infeasible_ratio,r5.task_manager_infeasible_ratio];
bar(ax,100*values); grid(ax,'on');
xticks(ax,1:3); xticklabels(ax,{'phi sat.','Pcmd sat.','manager infeasible'});
ylabel(ax,'Fraction (%)'); title(ax,'Constraint activity');
legend(ax,{'R0','R5'},'Location','best');
exportgraphics(fig,fullfile(outDir,'W11_physical_capacitors_dab.png'), ...
    'Resolution',180);
close(fig);
end

function make_pareto_figure(repoRoot,outDir)
rows = readtable(fullfile(repoRoot,'results','repaired_v003', ...
    'W10_average_screening','W10_average_metrics.csv'),TextType="string");
selected = rows(rows.scenario=="fast_5ms" & rows.storage_scale==1.0,:);
[~,order] = sort(selected.method); selected = selected(order,:);
labels = extractBefore(selected.method,"_");
fig = figure('Visible','off','Color','w','Position',[110 110 900 650]);
scatter(selected.Vlv_rms_error_V,selected.arm_proxy_peak_A,110, ...
    selected.loss_energy_J,'filled','MarkerEdgeColor',[0.2 0.2 0.2]);
hold on; grid on; colorbar; colormap(turbo);
for k = 1:height(selected)
    text(selected.Vlv_rms_error_V(k),selected.arm_proxy_peak_A(k), ...
        "  "+labels(k),'FontWeight','bold');
end
xlabel('LVdc RMS error (V)'); ylabel('Arm-current proxy peak (A)');
title('Fast-task LV error - arm current - loss Pareto');
exportgraphics(fig,fullfile(outDir,'W11_LV_arm_loss_pareto.png'), ...
    'Resolution',180);
close(fig);
end

function make_tested_ramp_map(repoRoot,outDir)
rows = readtable(fullfile(repoRoot,'results','repaired_v003', ...
    'W10_average_screening','W10_average_metrics.csv'),TextType="string");
scenarios = ["fast_5ms","nominal_100ms"];
methods = ["R0_no_preview","R1_realtime_mmc", ...
    "R2_direct_predicted_dab","R3_fixed_60kJ", ...
    "R4_deterministic_headroom","R5_robust_task_energy", ...
    "R6_oracle_upper_bound"];
pass = zeros(numel(scenarios),numel(methods));
for s = 1:numel(scenarios)
    for m = 1:numel(methods)
        row = rows(rows.scenario==scenarios(s) & ...
            rows.method==methods(m) & rows.storage_scale==1.0,:);
        pass(s,m) = row.hard_pass;
    end
end
fig = figure('Visible','off','Color','w','Position',[120 120 1100 430]);
imagesc(pass,[0 1]); colormap([0.80 0.20 0.20;0.20 0.65 0.35]);
xticks(1:numel(methods)); xticklabels(cellstr(extractBefore(methods,"_")));
yticks(1:2); yticklabels({'5 ms','100 ms'}); xlabel('Method');
ylabel('Task ramp duration'); title('Tested ramp-duration pass map (Path C not claimed)');
exportgraphics(fig,fullfile(outDir,'W11_tested_ramp_pass_map.png'), ...
    'Resolution',180);
close(fig);
end

function make_runtime_figure(outDir,r0,r5,managerTime_s)
fig = figure('Visible','off','Color','w','Position',[130 130 1050 440]);
layout = tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
ax = nexttile(layout,1);
bar(ax,[r0.elapsed_s,r5.elapsed_s]/3600.0,0.55); grid(ax,'on');
xticks(ax,1:2); xticklabels(ax,{'R0','R5'}); ylabel(ax,'Wall time (h)');
title(ax,'Selected 0-0.9 s full-switching runs');
ax = nexttile(layout,2);
bar(ax,managerTime_s*1e6,0.45,'FaceColor',[0.85 0.33 0.10]); grid(ax,'on');
xticks(ax,1); xticklabels(ax,{'task manager'}); ylabel(ax,'Host MATLAB time (us/call)');
title(ax,'Interpreted host benchmark, not embedded WCET');
exportgraphics(fig,fullfile(outDir,'W11_runtime.png'),'Resolution',180);
close(fig);
end

function index = build_figure_index()
number = (1:13)';
title = ["topology and hierarchy";"startup waveform"; ...
    "AC P/Q/PF and current symmetry";"whole-SST energy closure"; ...
    "strong R0 baseline";"R0-R6 LVdc comparison"; ...
    "MVDC/FBSM/Vpri energy trajectories";"task cancellation"; ...
    "forecast error robustness";"minimum capacitance pass map"; ...
    "tested ramp pass map";"LV error-arm current-loss Pareto"; ...
    "runtime evidence"];
file = ["W11_topology_control_hierarchy.png"; ...
    "W11_physical_startup_ac.png";"W11_physical_startup_ac.png"; ...
    "W11_physical_energy.png";"W11_physical_voltage_power.png"; ...
    "../W10_average_screening/W10_R0_R6_ablation.png"; ...
    "W11_physical_energy.png"; ...
    "../W10_average_screening/W10_forecast_robustness.png"; ...
    "../W10_average_screening/W10_forecast_robustness.png"; ...
    "../W10_average_screening/W10_storage_boundary.png"; ...
    "W11_tested_ramp_pass_map.png";"W11_LV_arm_loss_pareto.png"; ...
    "W11_runtime.png"];
level = ["diagram";"full switching";"full switching"; ...
    "full switching";"full switching";"average model"; ...
    "full switching";"average model";"average model"; ...
    "average model";"average model";"average model";"mixed"];
limitation = strings(13,1);
limitation(8) = 'Cancellation is average-model evidence.';
limitation(9) = 'Unexpected insertion fails and is shown.';
limitation(10) = 'Reduced-C full-switching validation is not claimed.';
limitation(11) = 'Only 5 ms and 100 ms endpoints; Path C is not claimed.';
limitation(13) = 'Host manager benchmark is not embedded controller WCET.';
index = table(number,title,file,level,limitation);
end

function format_task_axis(ax,ylabelText,titleText)
xlim(ax,[0.18 0.90]); grid(ax,'on'); xlabel(ax,'Time (s)');
ylabel(ax,ylabelText); title(ax,titleText);
for x = [0.210 0.300 0.380 0.680]
    xline(ax,x,':','Color',[0.45 0.45 0.45],'HandleVisibility','off');
end
end

function delta = task_delta(t,value)
[~,index] = min(abs(t-0.220));
delta = value-value(index);
end

function value = improvement(baseline,proposed)
value = (baseline-proposed)/max(abs(baseline),1e-12);
end

function value = increase(baseline,proposed)
value = (proposed-baseline)/max(abs(baseline),1e-12);
end

function benchmark_manager_once()
persistent t predTime predPower predSigma vcap vpri
if isempty(t)
    t = 0.050;
    predTime = linspace(0,0.30,128);
    predPower = 1.2e6+1.2e6*smooth01((predTime-0.10)/0.005);
    predSigma = 0.05*predPower;
    vcap = 1097.0*ones(1,132);
    vpri = (20000.0/24.0)*ones(1,24);
end
t = t+1e-3;
v003_task_energy_manager_core(t,1.0,predTime,predPower,predSigma, ...
    128.0,1.0,0.0,0.0,inf,1.2e6,1.25e6,1.22e6, ...
    0.5*4e-3*20000^2,0.5*1.8e-3*132*1097^2, ...
    0.5*720e-6*24*(20000/24)^2,20000.0,vcap,vpri, ...
    4e-3,1.8e-3,720e-6,1097.0,20000/24,8e6);
end

function y = smooth01(x)
x = min(max(x,0.0),1.0);
y = x.*x.*(3.0-2.0*x);
end

function write_json(path,value)
fid = fopen(path,'w');
assert(fid >= 0,'V003:W11:JsonOpen','Cannot open %s.',path);
cleanup = onCleanup(@() fclose(fid));
fwrite(fid,jsonencode(value,PrettyPrint=true),'char');
end
