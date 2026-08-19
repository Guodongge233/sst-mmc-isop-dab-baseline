function report = replay_v003_s8_state_current_candidates( ...
    checkpointFile,outputDir)
%REPLAY_V003_S8_STATE_CURRENT_CANDIDATES Offline S8 replay of S6 states.

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
addpath(genpath(repoRoot));
s6Id = 'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast';
s8Id = 'S8_ac2_sps_state_current_0p52s_520uF';
s6Dir = fullfile(repoRoot,'results','repaired_v003',s6Id);
if nargin < 1 || strlength(string(checkpointFile)) == 0
    checkpointFile = fullfile(s6Dir,[s6Id '_raw_checkpoint.mat']);
end
if nargin < 2 || strlength(string(outputDir)) == 0
    outputDir = fullfile(repoRoot,'results','repaired_v003',s8Id);
end
checkpointFile = char(string(checkpointFile));
outputDir = char(string(outputDir));
if ~exist(outputDir,'dir')
    mkdir(outputDir);
end
loaded = load(checkpointFile,'out','values','plant','caseConfig');
out = loaded.out;
windowStart = 0.452;
windowEnd = 0.461;

[~,dbg] = v003_logged_signal(out,'log_DBG');
[tVpri,vpri] = v003_logged_signal(out,'log_Vpri');
[tIdcL,idcL] = v003_logged_signal(out,'log_IdcL');
[tIsec,iSec] = v003_logged_signal(out,'log_IdcSec');
parameters = replay_parameters(loaded.values,loaded.plant);
controlTime = dbg(:,137);
decisionRows = find([false; diff(controlTime) > 0.5* ...
    parameters.gateTimeStep_s] & controlTime >= windowStart & ...
    controlTime <= windowEnd);
assert(~isempty(decisionRows),'V003:S8Replay:DecisionRows', ...
    'No DAB decision rows were found in the requested saved window.');

decisionCount = numel(decisionRows);
time_s = zeros(decisionCount,1);
steady_module = zeros(decisionCount,1);
steady_action = strings(decisionCount,1);
steady_level = nan(decisionCount,1);
steady_Ipk_A = nan(decisionCount,1);
steady_Ipk_state_A = nan(decisionCount,1);
steady_Ipk_fused_A = nan(decisionCount,1);
steady_Ipk_max_A = nan(decisionCount,1);
steady_Isec_max_A = nan(decisionCount,1);
steady_cost = nan(decisionCount,1);
steady_current_feasible = false(decisionCount,1);
s8_module = zeros(decisionCount,1);
s8_action = strings(decisionCount,1);
s8_level = nan(decisionCount,1);
s8_Ipk_steady_A = nan(decisionCount,1);
s8_Ipk_state_A = nan(decisionCount,1);
s8_Ipk_fused_A = nan(decisionCount,1);
s8_Irms_A = nan(decisionCount,1);
s8_Ipk_max_A = nan(decisionCount,1);
s8_Isec_max_A = nan(decisionCount,1);
s8_cost = nan(decisionCount,1);
s8_current_feasible = false(decisionCount,1);
s8_current_violation = nan(decisionCount,1);
selected_false_safe = false(decisionCount,1);
candidate_false_safe_count = zeros(decisionCount,1);
high_vpri_recovery_available = zeros(decisionCount,1);
high_vpri_recovery_feasible = zeros(decisionCount,1);
s7_zero_lock_signal = false(decisionCount,1);

N = size(idcL,2);
heldPhiNext = dbg(decisionRows(1)-1,113:136);
maxSteadySelectedPrimary = zeros(1,N);
maxS8SelectedStatePrimary = zeros(1,N);
maxS8SelectedFusedPrimary = zeros(1,N);
maxS8SelectedRmsPrimary = zeros(1,N);
maxS8SelectedFusedSecondary = zeros(1,N);
recoveryAvailableByModule = zeros(1,N);
recoverySelectedByModule = zeros(1,N);
peakCandidates = table();
peakDetail = struct();
peakDecisionDistance = inf;
validCandidateEvaluationCount = 0;

for index = 1:decisionCount
    row = decisionRows(index);
    preRow = max(row-1,1);
    decisionTime = controlTime(row);
    snapshot = struct();
    snapshot.time_s = decisionTime;
    snapshot.Vpri_V = sample_at(tVpri,vpri,decisionTime);
    snapshot.Vlv_V = dbg(row,138);
    snapshot.IdcL_A = sample_at(tIdcL,idcL,decisionTime);
    snapshot.Isec_A = sample_at(tIsec,iSec,decisionTime);
    snapshot.phiActive_rad = dbg(preRow,113:136);
    snapshot.phiNext_rad = heldPhiNext;
    snapshot.pMeasuredPrimary_W = dbg(preRow,45);
    snapshot.pMeasuredSecondary_W = dbg(preRow,48);
    snapshot.ILoad_A = dbg(row,15);
    [candidates,detail] = ...
        v003_dab_s8_candidate_replay_core(snapshot,parameters);
    steadyChosen = candidates(candidates.chosen_steady,:);
    s8Chosen = candidates(candidates.chosen_s8,:);

    time_s(index) = decisionTime;
    steady_module(index) = steadyChosen.module;
    steady_action(index) = steadyChosen.candidate_action;
    steady_level(index) = steadyChosen.candidate_level;
    steady_Ipk_A(index) = steadyChosen.Ipk_steady_A;
    steady_Ipk_state_A(index) = steadyChosen.Ipk_state_A;
    steady_Ipk_fused_A(index) = steadyChosen.Ipk_fused_A;
    steady_Ipk_max_A(index) = steadyChosen.Ipk_fused_max_A;
    steady_Isec_max_A(index) = steadyChosen.Isec_pk_fused_max_A;
    steady_cost(index) = steadyChosen.total_cost;
    steady_current_feasible(index) = steadyChosen.current_feasible;
    s8_module(index) = s8Chosen.module;
    s8_action(index) = s8Chosen.candidate_action;
    s8_level(index) = s8Chosen.candidate_level;
    s8_Ipk_steady_A(index) = s8Chosen.Ipk_steady_A;
    s8_Ipk_state_A(index) = s8Chosen.Ipk_state_A;
    s8_Ipk_fused_A(index) = s8Chosen.Ipk_fused_A;
    s8_Irms_A(index) = s8Chosen.Irms_state_A;
    s8_Ipk_max_A(index) = s8Chosen.Ipk_fused_max_A;
    s8_Isec_max_A(index) = s8Chosen.Isec_pk_fused_max_A;
    s8_cost(index) = s8Chosen.total_cost_s8;
    s8_current_feasible(index) = s8Chosen.current_feasible;
    s8_current_violation(index) = s8Chosen.current_violation;

    steadyPredictedFeasible = steadyChosen.Ipk_steady_max_A <= ...
        parameters.primaryFeasibleLimit_A && ...
        steadyChosen.Isec_pk_steady_max_A <= ...
        parameters.secondaryFeasibleLimit_A;
    selected_false_safe(index) = steadyPredictedFeasible && ...
        ~steadyChosen.current_feasible;
    valid = candidates.valid;
    validCandidateEvaluationCount = validCandidateEvaluationCount+nnz(valid);
    steadyCandidateFeasible = candidates.Ipk_steady_max_A <= ...
        parameters.primaryFeasibleLimit_A & ...
        candidates.Isec_pk_steady_max_A <= ...
        parameters.secondaryFeasibleLimit_A;
    candidate_false_safe_count(index) = nnz(valid & ...
        steadyCandidateFeasible & ~candidates.current_feasible);

    meanVpri = mean(snapshot.Vpri_V);
    increaseRows = find(candidates.valid & ...
        candidates.candidate_action == "increase");
    for recoveryIndex = 1:numel(increaseRows)
        recoveryRow = increaseRows(recoveryIndex);
        module = candidates.module(recoveryRow);
        if snapshot.Vpri_V(module) > meanVpri
            high_vpri_recovery_available(index) = ...
                high_vpri_recovery_available(index)+1;
            recoveryAvailableByModule(module) = ...
                recoveryAvailableByModule(module)+1;
            if candidates.current_feasible(recoveryRow)
                high_vpri_recovery_feasible(index) = ...
                    high_vpri_recovery_feasible(index)+1;
            end
        end
    end
    if s8Chosen.module > 0 && s8Chosen.candidate_action == "increase" && ...
            snapshot.Vpri_V(s8Chosen.module) > meanVpri
        recoverySelectedByModule(s8Chosen.module) = ...
            recoverySelectedByModule(s8Chosen.module)+1;
    end
    if s8Chosen.module > 0 && s8Chosen.candidate_action == "decrease" && ...
            s8Chosen.candidate_level == 0 && ...
            snapshot.Vpri_V(s8Chosen.module) > meanVpri
        sameModuleIncrease = candidates.module == s8Chosen.module & ...
            candidates.candidate_action == "increase" & ...
            candidates.current_feasible;
        s7_zero_lock_signal(index) = any(sameModuleIncrease);
    end

    maxSteadySelectedPrimary = max(maxSteadySelectedPrimary, ...
        detail.steady_selected_primary_A);
    maxS8SelectedStatePrimary = max(maxS8SelectedStatePrimary, ...
        detail.s8_selected_state_primary_A);
    maxS8SelectedFusedPrimary = max(maxS8SelectedFusedPrimary, ...
        detail.s8_selected_fused_primary_A);
    maxS8SelectedRmsPrimary = max(maxS8SelectedRmsPrimary, ...
        detail.s8_selected_rms_primary_A);
    maxS8SelectedFusedSecondary = max(maxS8SelectedFusedSecondary, ...
        detail.s8_selected_fused_secondary_A);
    heldPhiNext = detail.phi_selected_rad;
    if abs(decisionTime-0.456700) < peakDecisionDistance
        peakDecisionDistance = abs(decisionTime-0.456700);
        peakCandidates = candidates;
        peakDetail = detail;
    end
end

decisions = table(time_s,steady_module,steady_action,steady_level, ...
    steady_Ipk_A,steady_Ipk_state_A,steady_Ipk_fused_A, ...
    steady_Ipk_max_A,steady_Isec_max_A,steady_cost, ...
    steady_current_feasible,s8_module,s8_action,s8_level, ...
    s8_Ipk_steady_A,s8_Ipk_state_A,s8_Ipk_fused_A,s8_Irms_A, ...
    s8_Ipk_max_A,s8_Isec_max_A,s8_cost,s8_current_feasible, ...
    s8_current_violation,selected_false_safe, ...
    candidate_false_safe_count,high_vpri_recovery_available, ...
    high_vpri_recovery_feasible,s7_zero_lock_signal);

windowPrimary = find(tIdcL >= windowStart & tIdcL <= windowEnd);
windowSecondary = find(tIsec >= windowStart & tIsec <= windowEnd);
module = (1:N).';
actual_primary_peak_A = zeros(N,1);
actual_primary_peak_time_s = zeros(N,1);
actual_secondary_peak_A = zeros(N,1);
actual_secondary_peak_time_s = zeros(N,1);
for index = 1:N
    [actual_primary_peak_A(index),localPrimary] = ...
        max(abs(idcL(windowPrimary,index)));
    actual_primary_peak_time_s(index) = ...
        tIdcL(windowPrimary(localPrimary));
    [actual_secondary_peak_A(index),localSecondary] = ...
        max(abs(iSec(windowSecondary,index)));
    actual_secondary_peak_time_s(index) = ...
        tIsec(windowSecondary(localSecondary));
end
moduleSummary = table(module,actual_primary_peak_A, ...
    actual_primary_peak_time_s,actual_secondary_peak_A, ...
    actual_secondary_peak_time_s,maxSteadySelectedPrimary(:), ...
    maxS8SelectedStatePrimary(:),maxS8SelectedFusedPrimary(:), ...
    maxS8SelectedRmsPrimary(:),maxS8SelectedFusedSecondary(:), ...
    recoveryAvailableByModule(:),recoverySelectedByModule(:), ...
    'VariableNames',{'module','actual_primary_peak_A', ...
    'actual_primary_peak_time_s','actual_secondary_peak_A', ...
    'actual_secondary_peak_time_s','max_steady_selected_primary_A', ...
    'max_s8_selected_state_primary_A','max_s8_selected_fused_primary_A', ...
    'max_s8_selected_rms_primary_A','max_s8_selected_fused_secondary_A', ...
    'high_vpri_recovery_available','high_vpri_recovery_selected'});

module4Candidates = module_level_candidates(peakCandidates,peakDetail,4, ...
    parameters);

peakFile = fullfile(outputDir,'S8_s6_peak_decision_candidates.csv');
module4File = fullfile(outputDir,'S8_s6_module4_level_candidates.csv');
decisionFile = fullfile(outputDir,'S8_s6_window_decisions.csv');
moduleFile = fullfile(outputDir,'S8_s6_module_summary.csv');
reportFile = fullfile(outputDir,'S8_s6_offline_replay_report.json');
writetable(peakCandidates,peakFile);
writetable(module4Candidates,module4File);
writetable(decisions,decisionFile);
writetable(moduleSummary,moduleFile);

peakPrimary = max(actual_primary_peak_A);
[~,peakModule] = max(actual_primary_peak_A);
peakRows = abs(peakCandidates.time_s-0.456700) < 0.25e-6;
module4Level3 = peakCandidates(peakRows & ...
    peakCandidates.module == 4 & ...
    peakCandidates.candidate_level == 3,:);
report = struct();
report.schema = 'v003_s8_s6_boundary_normalized_replay_v1';
report.case_id = s8Id;
report.source_case_id = s6Id;
report.source_checkpoint = normalize_path(checkpointFile);
report.dynamic_simulation_run = false;
report.window_s = [windowStart windowEnd];
report.decision_count = decisionCount;
report.valid_candidate_evaluations = validCandidateEvaluationCount;
report.false_safe_candidate_evaluations = sum(candidate_false_safe_count);
report.false_safe_selected_decisions = nnz(selected_false_safe);
report.s7_zero_lock_signal_count = nnz(s7_zero_lock_signal);
report.high_vpri_recovery_available = sum(high_vpri_recovery_available);
report.high_vpri_recovery_feasible = sum(high_vpri_recovery_feasible);
report.actual_window_primary_peak_A = peakPrimary;
report.actual_window_primary_peak_module = peakModule;
report.module4_level3 = table2struct(module4Level3);
report.parameters = parameters;
report.primary_secondary_mapping = [ ...
    'IdcL and Isec/nState are propagated independently to the same ' ...
    'module-local boundary; max() forms the primary-referred envelope ' ...
    'and nState*max() the secondary state envelope. The two measured ' ...
    'states are never added.'];
report.phase_normalization = [ ...
    'Every module follows its active SPS state only until its own next ' ...
    'carrier boundary. Candidate costs use the following fixed 50 us ' ...
    'module-local cycle, so latch delay is not part of candidate benefit.'];
report.peak_candidates_csv = normalize_path(peakFile);
report.module4_level_candidates_csv = normalize_path(module4File);
report.window_decisions_csv = normalize_path(decisionFile);
report.module_summary_csv = normalize_path(moduleFile);
write_json(reportFile,report);
report.report_json = normalize_path(reportFile);
disp(report);
end

function result = module_level_candidates(candidates,detail,module,parameters)
moveIndex = [3; 1; 2];
level = [detail.level_current(module)-1; detail.level_current(module); ...
    detail.level_current(module)+1];
action = ["decrease"; "hold"; "increase"];
sourceRow = zeros(3,1);
sourceRow(1) = find(candidates.module == module & ...
    candidates.candidate_action == "decrease",1);
sourceRow(2) = find(candidates.module == 0,1);
sourceRow(3) = find(candidates.module == module & ...
    candidates.candidate_action == "increase",1);
steady_primary_A = zeros(3,1);
state_primary_A = zeros(3,1);
fused_primary_A = zeros(3,1);
rms_primary_A = zeros(3,1);
steady_secondary_A = zeros(3,1);
state_secondary_A = zeros(3,1);
fused_secondary_A = zeros(3,1);
rms_secondary_A = zeros(3,1);
current_feasible = false(3,1);
old_total_cost = zeros(3,1);
s8_total_cost = zeros(3,1);
chosen_steady = false(3,1);
chosen_s8 = false(3,1);
for index = 1:3
    option = moveIndex(index);
    row = sourceRow(index);
    steady_primary_A(index) = ...
        detail.option_steady_primary_A(option,module);
    state_primary_A(index) = detail.option_state_primary_A(option,module);
    fused_primary_A(index) = detail.option_fused_primary_A(option,module);
    rms_primary_A(index) = detail.option_rms_primary_A(option,module);
    steady_secondary_A(index) = ...
        detail.option_steady_secondary_A(option,module);
    state_secondary_A(index) = ...
        detail.option_state_secondary_A(option,module);
    fused_secondary_A(index) = ...
        detail.option_fused_secondary_A(option,module);
    rms_secondary_A(index) = ...
        detail.option_rms_secondary_A(option,module);
    current_feasible(index) = fused_primary_A(index) <= ...
        parameters.primaryFeasibleLimit_A && ...
        fused_secondary_A(index) <= parameters.secondaryFeasibleLimit_A;
    old_total_cost(index) = candidates.total_cost(row);
    s8_total_cost(index) = candidates.total_cost_s8(row);
    chosen_steady(index) = candidates.chosen_steady(row);
    chosen_s8(index) = candidates.chosen_s8(row);
end
result = table(repmat(module,3,1),action,level,steady_primary_A, ...
    state_primary_A,fused_primary_A,rms_primary_A,steady_secondary_A, ...
    state_secondary_A,fused_secondary_A,rms_secondary_A, ...
    current_feasible,old_total_cost,s8_total_cost,chosen_steady,chosen_s8, ...
    'VariableNames',{'module','action','level','steady_primary_A', ...
    'state_primary_A','fused_primary_A','rms_primary_A', ...
    'steady_secondary_A','state_secondary_A','fused_secondary_A', ...
    'rms_secondary_A','current_feasible','old_total_cost', ...
    's8_total_cost','chosen_steady','chosen_s8'});
end

function parameters = replay_parameters(values,plant)
parameters = struct();
parameters.fs_Hz = values.V001_fsDab;
parameters.gateTimeStep_s = values.V003_PowerStep_s;
parameters.Ts_s = plant.Ts_ctrl_s;
parameters.Lsigma_H = plant.L_DAB_H;
parameters.nPriSec = plant.turns_ratio_pri_sec;
parameters.VlvRef_V = plant.Vlv_ref_V;
parameters.PmaxTotal_W = 2.8e6;
parameters.Kbal = 50.0;
parameters.pBalLimit_W = 0.45*(plant.P_rated_W/double(plant.Ndab));
parameters.phiLimit_rad = 0.30*pi;
parameters.pwmStage = 1.0;
parameters.C1_F = plant.C1_F;
parameters.lvCapEstimate_F = values.FF_LvCapEstimate;
parameters.wV = values.FF_VoltageMpcWeightV;
parameters.wP = values.FF_VoltageMpcWeightP;
parameters.wPhi = values.FF_VoltageMpcWeightPhi;
parameters.primaryCenter_A = 285.0;
parameters.primaryOverScale_A = 28.5;
parameters.secondaryCenter_A = 297.0;
parameters.secondaryOverScale_A = 29.7;
parameters.phaseSign = values.V001_DAB_PHASE_SIGN;
parameters.phiBias_rad = values.V001_DAB_PHI_BIAS;
parameters.secondaryShift_cycles = values.V001_DAB_SECONDARY_SHIFT;
parameters.nState = plant.DAB_transformer_primary_V/ ...
    plant.DAB_transformer_secondary_V;
parameters.Lstate_H = plant.DAB_external_inductance_H+ ...
    plant.DAB_primary_leakage_H+parameters.nState^2* ...
    plant.DAB_secondary_leakage_H;
parameters.Rstate_Ohm = plant.DAB_primary_resistance_Ohm+ ...
    2.0*plant.DAB_switch_on_resistance_Ohm+parameters.nState^2* ...
    (plant.DAB_secondary_resistance_Ohm+ ...
    2.0*plant.DAB_switch_on_resistance_Ohm);
parameters.primaryFeasibleLimit_A = ...
    1.20*sqrt(2.0)*plant.DAB_module_rated_VA/ ...
    plant.DAB_transformer_primary_V;
parameters.secondaryFeasibleLimit_A = ...
    1.20*sqrt(2.0)*plant.DAB_module_rated_VA/ ...
    plant.DAB_transformer_secondary_V;
end

function row = sample_at(time,data,target)
[~,index] = min(abs(time-target));
row = data(index,:);
end

function write_json(fileName,value)
fid = fopen(fileName,'w');
assert(fid >= 0,'V003:S8Replay:Json','Cannot open replay JSON.');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
clear cleanup
end

function value = normalize_path(value)
value = strrep(value,'\','/');
end
