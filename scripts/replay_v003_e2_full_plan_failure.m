function report = replay_v003_e2_full_plan_failure(outputDir)
%REPLAY_V003_E2_FULL_PLAN_FAILURE Offline E2 decision reconstruction.
% Reads the saved 0.52 s checkpoint. It never calls sim or advances plant
% state. The two requested windows are replayed at every 50 us decision.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
caseId = 'E2_ac2_eps_recovery_0p52s_520uF_fixed_forecast';
if nargin < 1 || strlength(string(outputDir)) == 0
    outputDir = fullfile(repoRoot,'results','repaired_v003', ...
        'E3_e2_full_plan_offline');
end
if ~exist(outputDir,'dir')
    mkdir(outputDir);
end
checkpoint = fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '_raw_checkpoint.mat']);
saved = load(checkpoint,'out','values','plant','caseConfig');
logs = load_logs(saved.out);
params = replay_parameters(saved);

firstSelectedRow = find(logs.dbg(:,284) > 1.0e-12,1);
firstSelectedViolationTime = logs.t_dbg(firstSelectedRow);
firstSelectedSourceDecision = logs.dbg(firstSelectedRow,137);
primaryOver = abs(logs.i_primary(:,14)) > params.primary_limit_A;
secondaryOver = abs(logs.i_secondary(:,14)) > params.secondary_limit_A;
firstModule14Row = find(primaryOver | secondaryOver,1);
firstModule14ViolationTime = logs.t_physical(firstModule14Row);
firstModule14SourceDecision = floor( ...
    firstModule14ViolationTime/params.control_period_s+1.0e-9)* ...
    params.control_period_s;

decisionRows = find([true;diff(logs.dbg(:,137)) > 1.0e-12]);
decisionTimes = unique(logs.dbg(decisionRows,137),'stable');
decisionTimes = decisionTimes(decisionTimes > params.power_start_s+ ...
    1.0e-12 & decisionTimes <= 0.462+1.0e-12);
windows = [0.318 0.322;0.455 0.462];
keyTimes = unique([firstSelectedSourceDecision; ...
    firstModule14SourceDecision-params.control_period_s; ...
    firstModule14SourceDecision;0.083150;0.318000;0.457200]);

cursor = 0;
decisionSummary = table();
moduleSummary = table();
keyCandidates = table();
fixtureRows = table();
historyValidationCount = 0;
historyValidationMatch = 0;
for decisionIndex = 1:numel(decisionTimes)
    time = decisionTimes(decisionIndex);
    cursorBefore = cursor;
    scenario = scenario_at_time(logs,params,time);
    [outerPlan,outerChangedModule,outerCost] = outer_sps_plan( ...
        scenario,params);
    if outerChangedModule < 0.5
        cursor = mod(cursor,24)+1;
        e2UpdateModule = cursor;
    else
        e2UpdateModule = outerChangedModule;
    end
    scenario.phi_plan_level = outerPlan;
    [scenario.p_primary_plan_W,scenario.p_secondary_plan_W, ...
        scenario.peak_primary_plan_A,scenario.peak_secondary_plan_A, ...
        scenario.future_primary_plan_A,scenario.future_secondary_plan_A, ...
        scenario.terminal_primary_plan_A, ...
        scenario.terminal_secondary_plan_A] = plan_details(scenario);

    actualNextPhi = scenario.actual_next_phi_level;
    actualNextDelta = scenario.actual_next_delta_level;
    changed = find(actualNextPhi ~= scenario.phi_active_level | ...
        actualNextDelta ~= scenario.delta_active_level);
    if numel(changed) <= 1
        historyValidationCount = historyValidationCount+1;
        if isempty(changed) || changed == e2UpdateModule
            historyValidationMatch = historyValidationMatch+1;
        end
    end

    inWindow = any(time >= windows(:,1)-1.0e-12 & ...
        time <= windows(:,2)+1.0e-12) || ...
        any(abs(time-keyTimes) <= 1.0e-12);
    if ~inWindow
        continue;
    end
    activeModules = future_active_modules(scenario,params);
    candidates = v003_dab_eps_enumerate_full_plan_offline( ...
        scenario,1:24,activeModules);
    e2Chosen = candidates(candidates.module == e2UpdateModule & ...
        candidates.e2_chosen,:);
    if isempty(activeModules)
        e3Index = find(candidates.module == e2UpdateModule & ...
            candidates.e2_chosen,1);
        candidates.e3_chosen(e3Index) = true;
        candidates.e3_rank(e3Index) = 1;
        e3Chosen = candidates(e3Index,:);
        recoveryActive = false;
        scannedCandidateCount = nnz(candidates.module == ...
            e2UpdateModule & candidates.grid_eligible);
    else
        e3Chosen = candidates(candidates.e3_chosen,:);
        recoveryActive = true;
        scannedCandidateCount = nnz( ...
            candidates.recovery_active_module & candidates.grid_eligible);
    end
    assert(height(e2Chosen) == 1 && height(e3Chosen) == 1, ...
        'V003:E3Replay:UniqueChoice','Replay selection is not unique.');
    e2CommandMatch = e2Chosen.phi_level == ...
        actualNextPhi(e2UpdateModule) && e2Chosen.delta_level == ...
        actualNextDelta(e2UpdateModule);
    decisionSummary = [decisionSummary;decision_row(scenario,params, ...
        outerChangedModule,outerCost,e2UpdateModule,e2Chosen,e3Chosen, ...
        candidates,changed,e2CommandMatch,recoveryActive, ...
        activeModules,scannedCandidateCount,cursorBefore,cursor)]; %#ok<AGROW>
    moduleSummary = [moduleSummary;module_rows(scenario,params, ...
        e2UpdateModule,candidates)]; %#ok<AGROW>

    if any(abs(time-keyTimes) <= 1.0e-12)
        keepModules = unique([e2UpdateModule,14,e3Chosen.module, ...
            activeModules]);
        keep = ismember(candidates.module,keepModules) | ...
            candidates.e3_rank <= 20 | candidates.is_outer_plan_hold;
        selected = candidates(keep,:);
        selected.decision_time_s = repmat(time,height(selected),1);
        selected.e2_update_module = repmat(e2UpdateModule, ...
            height(selected),1);
        selected.outer_changed_module = repmat(outerChangedModule, ...
            height(selected),1);
        keyCandidates = [keyCandidates;selected]; %#ok<AGROW>
        fixtureRows = [fixtureRows;scenario_fixture_rows( ...
            scenario,e2UpdateModule,e2Chosen,e3Chosen, ...
            outerChangedModule,cursorBefore,cursor, ...
            activeModules)]; %#ok<AGROW>
    end
end

decisionFile = fullfile(outputDir, ...
    'E2_decision_replay_0p318_0p322_0p455_0p462.csv');
moduleFile = fullfile(outputDir,'E2_full_plan_module_summary.csv');
candidateFile = fullfile(outputDir,'E2_key_full_plan_candidates.csv');
fixtureFile = fullfile(outputDir,'E2_full_plan_snapshot_fixture.csv');
writetable(decisionSummary,decisionFile);
writetable(moduleSummary,moduleFile);
writetable(keyCandidates,candidateFile);
writetable(fixtureRows,fixtureFile);

firstSummary = decisionSummary(abs(decisionSummary.time_s- ...
    firstSelectedSourceDecision) <= 1.0e-12,:);
module14Summary = decisionSummary(abs(decisionSummary.time_s- ...
    firstModule14SourceDecision) <= 1.0e-12,:);
healthySummary = decisionSummary(abs(decisionSummary.time_s- ...
    0.083150) <= 1.0e-12,:);
prefixSummary = decisionSummary(abs(decisionSummary.time_s- ...
    0.459650) <= 1.0e-12,:);
twoActiveSummary = decisionSummary(abs(decisionSummary.time_s- ...
    0.457200) <= 1.0e-12,:);
assert(height(firstSummary) == 1 && height(module14Summary) == 1 && ...
    height(healthySummary) == 1 && height(prefixSummary) == 1 && ...
    height(twoActiveSummary) == 1, ...
    'V003:E3Replay:KeyRows','Key decision rows are missing.');
report = struct();
report.schema = 'v003_e2_full_plan_failure_replay_v2';
report.dynamic_switching_simulation_run = false;
report.source_checkpoint = normalize_path(checkpoint);
report.decision_windows_s = windows;
report.additional_one_step_evidence_times_s = [0.083150 0.318000 0.457200];
report.control_period_s = params.control_period_s;
report.primary_limit_A = params.primary_limit_A;
report.secondary_limit_A = params.secondary_limit_A;
report.full_plan_violation_equation = [ ...
    'sqrt(sum_j(max(IpkPri_j/IpriLim-1,0)^2+' ...
    'max(IpkSec_j/IsecLim-1,0)^2))'];
report.recovery_activation_equation = [ ...
    'sum_j(max(IfuturePri_j/IpriLim-1,0)^2+' ...
    'max(IfutureSec_j/IsecLim-1,0)^2)>0'];
report.first_selected_violation = struct( ...
    'latch_time_s',firstSelectedViolationTime, ...
    'source_decision_s',firstSelectedSourceDecision, ...
    'source_replay',table2struct(firstSummary));
report.module14_first_physical_violation = struct( ...
    'time_s',firstModule14ViolationTime, ...
    'source_decision_s',firstModule14SourceDecision, ...
    'source_replay',table2struct(module14Summary));
report.healthy_fast_path = table2struct(healthySummary);
report.prefix_only_fast_path = table2struct(prefixSummary);
report.two_active_recovery = table2struct(twoActiveSummary);
report.outer_scheduler_history_validation = struct( ...
    'single_or_no_change_decision_count',historyValidationCount, ...
    'changed_module_matches_reconstructed_update_count', ...
    historyValidationMatch,'match_ratio',historyValidationMatch/ ...
    max(historyValidationCount,1));
report.row_counts = struct('decisions',height(decisionSummary), ...
    'module_rows',height(moduleSummary),'key_candidates', ...
    height(keyCandidates),'fixture_rows',height(fixtureRows));
report.decision_csv = normalize_path(decisionFile);
report.module_csv = normalize_path(moduleFile);
report.candidate_csv = normalize_path(candidateFile);
report.fixture_csv = normalize_path(fixtureFile);
jsonFile = fullfile(outputDir,'E2_full_plan_failure_replay.json');
write_json(jsonFile,report);
report.json = normalize_path(jsonFile);
disp(decisionSummary(ismember(decisionSummary.time_s,keyTimes),:));
clear saved
end

function rows = scenario_fixture_rows(s,e2Module,e2Chosen,e3Chosen, ...
    outerModule,cursorBefore,cursorAfter,activeModules)
rows = table();
rows.fixture_id = repmat("e2_t"+replace(sprintf('%.6f',s.time_s),'.','p'), ...
    24,1);
rows.time_s = repmat(s.time_s,24,1);
rows.module = (1:24).';
rows.IdcL_A = s.i_primary_A(:);
rows.Isec_A = s.i_secondary_A(:);
rows.Vpri_V = s.v_primary_V(:);
rows.Vlv_raw_V = repmat(s.v_lv_raw_V,24,1);
rows.Vlv_control_V = repmat(s.v_lv_control_V,24,1);
rows.phi_active_level = s.phi_active_level(:);
rows.delta_active_level = s.delta_active_level(:);
rows.phi_outer_plan_level = s.phi_plan_level(:);
rows.delta_plan_level = s.delta_plan_level(:);
rows.plan_primary_W = s.p_primary_plan_W(:);
rows.plan_secondary_W = s.p_secondary_plan_W(:);
rows.plan_peak_primary_A = s.peak_primary_plan_A(:);
rows.plan_peak_secondary_A = s.peak_secondary_plan_A(:);
rows.plan_future_primary_A = s.future_primary_plan_A(:);
rows.plan_future_secondary_A = s.future_secondary_plan_A(:);
rows.plan_terminal_primary_A = s.terminal_primary_plan_A(:);
rows.plan_terminal_secondary_A = s.terminal_secondary_plan_A(:);
rows.p_balance_W = s.p_balance_W(:);
rows.level_limit = repmat(s.level_limit,24,1);
rows.phase_sign = repmat(s.phase_sign,24,1);
rows.secondary_shift = repmat(s.secondary_shift,24,1);
rows.phi_bias_rad = repmat(s.phi_bias_rad,24,1);
rows.fs_Hz = repmat(s.fs_Hz,24,1);
rows.measured_primary_W = repmat(s.p_measured_primary_W,24,1);
rows.measured_secondary_W = repmat(s.p_measured_secondary_W,24,1);
rows.load_power_W = repmat(s.p_load_W,24,1);
rows.measured_loss_W = repmat(s.measured_loss_W,24,1);
rows.Pmax_total_W = repmat(s.p_max_total_W,24,1);
rows.lv_cap_estimate_F = repmat(s.lv_cap_estimate_F,24,1);
rows.control_period_s = repmat(s.control_period_s,24,1);
rows.weight_voltage = repmat(s.weight_voltage,24,1);
rows.weight_power = repmat(s.weight_power,24,1);
rows.weight_movement = repmat(s.weight_movement,24,1);
rows.bias_primary_W = repmat(s.bias_primary_W,24,1);
rows.bias_secondary_W = repmat(s.bias_secondary_W,24,1);
rows.balance_scale_W = repmat(s.balance_scale_W,24,1);
rows.primary_limit_A = repmat(s.primary_limit_A,24,1);
rows.secondary_limit_A = repmat(s.secondary_limit_A,24,1);
rows.expected_e2_module = repmat(e2Module,24,1);
rows.outer_changed_module = repmat(outerModule,24,1);
rows.e2_cursor_before = repmat(cursorBefore,24,1);
rows.e2_cursor_after = repmat(cursorAfter,24,1);
rows.recovery_active_module = ismember((1:24).',activeModules);
rows.expected_e2_phi_level = repmat(e2Chosen.phi_level,24,1);
rows.expected_e2_delta_level = repmat(e2Chosen.delta_level,24,1);
rows.expected_e3_module = repmat(e3Chosen.module,24,1);
rows.expected_e3_phi_level = repmat(e3Chosen.phi_level,24,1);
rows.expected_e3_delta_level = repmat(e3Chosen.delta_level,24,1);
rows.expected_e3_full_violation = repmat( ...
    e3Chosen.full_plan_violation,24,1);
rows.expected_e3_controllable_violation = repmat( ...
    e3Chosen.controllable_plan_violation,24,1);
end

function logs = load_logs(out)
[logs.t_dbg,logs.dbg] = v003_logged_signal(out,'log_DBG');
[logs.t_physical,logs.v_primary] = v003_logged_signal(out,'log_Vpri');
[~,logs.v_lv] = v003_logged_signal(out,'log_Vlv');
[~,logs.i_primary] = v003_logged_signal(out,'log_IdcL');
[~,logs.i_secondary] = v003_logged_signal(out,'log_IdcSec');
end

function p = replay_parameters(saved)
p.control_period_s = 50.0e-6;
p.sample_period_s = saved.values.V003_PowerStep_s;
p.fs_Hz = saved.values.V001_fsDab;
p.power_start_s = 0.08+4.0/p.fs_Hz;
p.ramp_time_s = saved.values.V001_DabRampTime;
p.phase_sign = saved.values.V001_DAB_PHASE_SIGN;
p.secondary_shift = saved.values.V001_DAB_SECONDARY_SHIFT;
p.phi_bias_rad = saved.values.V001_DAB_PHI_BIAS;
p.primary_limit_A = 1.20*sqrt(2.0)*140.0e3/833.0;
p.secondary_limit_A = 1.20*sqrt(2.0)*140.0e3/800.0;
p.p_max_total_W = 2.8e6;
p.lv_cap_estimate_F = saved.values.FF_LvCapEstimate;
p.weight_voltage = saved.values.FF_VoltageMpcWeightV;
p.weight_power = saved.values.FF_VoltageMpcWeightP;
p.weight_movement = saved.values.FF_VoltageMpcWeightPhi;
p.level_max = max(floor(0.30*pi/(2.0*pi*p.fs_Hz* ...
    p.sample_period_s)+1.0e-9),1.0);
end

function s = scenario_at_time(logs,p,time)
% The saved electrical traces are post-step values. The chart decision at
% time t consumes the state at the end of the preceding 1 us interval; the
% newly selected gate state acts over [t,t+1 us].
measurementTime = time-p.sample_period_s;
row = exact_row(logs.t_physical,measurementTime);
dbgRow = exact_row(logs.t_dbg,time);
preDbgRow = find(logs.t_dbg < time-0.25*p.sample_period_s,1,'last');
postTime = time+p.control_period_s-p.sample_period_s;
postDbgRow = exact_row(logs.t_dbg,postTime);
q = 2.0*pi*p.fs_Hz*p.sample_period_s;
s = struct();
s.time_s = time;
s.measurement_time_s = measurementTime;
s.i_primary_A = logs.i_primary(row,:);
s.i_secondary_A = logs.i_secondary(row,:);
s.v_primary_V = logs.v_primary(row,:);
s.v_lv_raw_V = logs.v_lv(row,1);
s.v_lv_control_V = logs.dbg(dbgRow,138);
s.phi_active_level = round(logs.dbg(preDbgRow,113:136)/q);
s.delta_active_level = round(logs.dbg(preDbgRow,257:280)/q);
s.delta_plan_level = s.delta_active_level;
s.actual_next_phi_level = round(logs.dbg(postDbgRow,113:136)/q);
s.actual_next_delta_level = round(logs.dbg(postDbgRow,257:280)/q);
s.p_measured_primary_W = logs.dbg(preDbgRow,45);
s.p_measured_secondary_W = logs.dbg(preDbgRow,48);
s.p_pred_active_primary_W = logs.dbg(preDbgRow,285);
s.p_pred_active_secondary_W = logs.dbg(preDbgRow,286);
biasLimit = 0.25*p.p_max_total_W;
s.bias_primary_W = min(max(s.p_measured_primary_W- ...
    s.p_pred_active_primary_W,-biasLimit),biasLimit);
s.bias_secondary_W = min(max(s.p_measured_secondary_W- ...
    s.p_pred_active_secondary_W,-biasLimit),biasLimit);
s.measured_loss_W = min(max(s.p_measured_primary_W- ...
    s.p_measured_secondary_W,0.0),0.10*p.p_max_total_W);
s.p_load_W = max(logs.dbg(dbgRow,15),0.0)* ...
    max(s.v_lv_control_V,10.0);
s.p_controller_ref_W = logs.dbg(dbgRow,31);
s.logged_selected_feasible_fraction = logs.dbg(dbgRow,283);
s.logged_selected_violation = logs.dbg(dbgRow,284);
s.p_balance_W = balance_power(s.v_primary_V);
s.balance_scale_W = max(abs(sps_power(q, ...
    mean(abs(s.v_primary_V)),s.v_lv_raw_V,p.fs_Hz)),1.0e3);
s.level_limit = stage_level_limit(time,p);
s.phase_sign = p.phase_sign;
s.secondary_shift = p.secondary_shift;
s.phi_bias_rad = p.phi_bias_rad;
s.fs_Hz = p.fs_Hz;
s.p_max_total_W = p.p_max_total_W;
s.lv_cap_estimate_F = p.lv_cap_estimate_F;
s.control_period_s = p.control_period_s;
s.weight_voltage = p.weight_voltage;
s.weight_power = p.weight_power;
s.weight_movement = p.weight_movement;
s.primary_limit_A = p.primary_limit_A;
s.secondary_limit_A = p.secondary_limit_A;
s.scheduled_latch_time_s = nan(1,24);
for module = 1:24
    s.scheduled_latch_time_s(module) = next_latch_time(time,module,p);
end
end

function [bestLevel,bestModule,bestCost] = outer_sps_plan(s,p)
levelCurrent = s.phi_active_level;
bestLevel = levelCurrent;
bestModule = 0;
bestCost = inf;
q = 2.0*pi*p.fs_Hz*p.sample_period_s;
for action = 0:48
    levelCandidate = levelCurrent;
    changedModule = 0;
    valid = true;
    if action > 0
        changedModule = ceil(action/2);
        direction = 1.0-2.0*double(mod(action,2) == 0);
        levelCandidate(changedModule) = ...
            levelCandidate(changedModule)+direction;
        valid = levelCandidate(changedModule) >= 0 && ...
            levelCandidate(changedModule) <= s.level_limit;
    end
    if ~valid
        continue;
    end
    pModules = zeros(1,24);
    primaryPeak = zeros(1,24);
    secondaryPeak = zeros(1,24);
    for module = 1:24
        phi = levelCandidate(module)*q;
        pModules(module) = sps_power(phi,s.v_primary_V(module), ...
            s.v_lv_raw_V,p.fs_Hz);
        primaryPeak(module) = sps_peak(phi,s.v_primary_V(module), ...
            s.v_lv_raw_V,p.fs_Hz,p.sample_period_s, ...
            levelCandidate(module));
        secondaryPeak(module) = (25.0/24.0)*primaryPeak(module);
    end
    pTotal = sum(pModules);
    move = sum(abs(levelCandidate-levelCurrent));
    [baseCost,~] = lv_cost_outer(pTotal+s.bias_secondary_W, ...
        pTotal+s.bias_primary_W,s.p_measured_secondary_W,s.p_load_W, ...
        s.measured_loss_W,s.v_lv_control_V,move,s);
    vpriSum = max(sum(abs(s.v_primary_V)),100.0);
    pInput = s.v_primary_V*(pTotal/vpriSum);
    wNow = 0.5*720e-6*s.v_primary_V.^2;
    wPred = wNow+p.control_period_s*(pInput-pModules);
    vpriMetric = std(wPred,0)/max(0.02*mean(wNow),1.0);
    balanceError = (pModules-pInput-s.p_balance_W)/ ...
        max(s.balance_scale_W,1.0);
    primaryCenter = mean((primaryPeak/285.0).^2);
    secondaryCenter = mean((secondaryPeak/297.0).^2);
    primaryOver = max(max((primaryPeak-285.0)/28.5,0.0));
    secondaryOver = max(max((secondaryPeak-297.0)/29.7,0.0));
    cost = baseCost+0.10*vpriMetric^2+0.50*mean(balanceError.^2)+ ...
        0.02*(primaryCenter+secondaryCenter)+ ...
        80.0*(primaryOver^2+secondaryOver^2);
    if cost < bestCost
        bestCost = cost;
        bestLevel = levelCandidate;
        bestModule = changedModule;
    end
end
end

function [pPri,pSec,peakPri,peakSec,futurePri,futureSec,termPri, ...
    termSec] = plan_details(s)
pPri = zeros(1,24); pSec = zeros(1,24);
peakPri = zeros(1,24); peakSec = zeros(1,24);
futurePri = zeros(1,24); futureSec = zeros(1,24);
termPri = zeros(1,24); termSec = zeros(1,24);
q = 2.0*pi*s.fs_Hz*1.0e-6;
offset = round(s.secondary_shift*50.0);
for module = 1:24
    activeElectrical = round((s.phi_bias_rad+s.phase_sign* ...
        s.phi_active_level(module)*q)/q)-offset;
    planElectrical = round((s.phi_bias_rad+s.phase_sign* ...
        s.phi_plan_level(module)*q)/q)-offset;
    [boundaryPri,boundarySec,prefixPri,prefixSec] = ...
        v003_dab_eps_to_boundary_codegen(s.time_s,module, ...
        s.i_primary_A(module),s.i_secondary_A(module), ...
        s.v_primary_V(module),s.v_lv_raw_V,activeElectrical, ...
        s.delta_active_level(module));
    [peakPri(module),peakSec(module),pPri(module),pSec(module), ...
        futurePri(module),futureSec(module),termPri(module), ...
        termSec(module)] = v003_dab_eps_cycle_e2_codegen( ...
        boundaryPri,boundarySec,prefixPri,prefixSec, ...
        s.v_primary_V(module),s.v_lv_raw_V,planElectrical, ...
        s.delta_plan_level(module));
end
end

function row = decision_row(s,p,outerModule,outerCost,e2Module,e2,e3, ...
    candidates,actualChanged,e2Match,recoveryActive,activeModules, ...
    scannedCandidateCount,cursorBefore,cursorAfter)
baseViolation = module_violation(s.peak_primary_plan_A, ...
    s.peak_secondary_plan_A,p);
[baseWorst,baseWorstModule] = max(baseViolation);
if isempty(actualChanged)
    actualChangedModule = 0;
elseif isscalar(actualChanged)
    actualChangedModule = actualChanged;
else
    actualChangedModule = -numel(actualChanged);
end
row = table(s.time_s,outerModule,e2Module,actualChangedModule, ...
    s.scheduled_latch_time_s(e2Module),outerCost,s.v_lv_raw_V, ...
    s.v_lv_control_V,s.p_load_W,s.p_controller_ref_W, ...
    s.p_measured_primary_W,s.p_measured_secondary_W, ...
    s.bias_primary_W,s.bias_secondary_W,sum(s.p_primary_plan_W), ...
    sum(s.p_secondary_plan_W),baseWorstModule,baseWorst, ...
    norm(baseViolation,2),nnz(candidates.full_plan_feasible & ...
    candidates.recovery_active_module), ...
    nnz(candidates.module == e2Module & candidates.local_feasible), ...
    e2.phi_level,e2.delta_level,e2.full_peak_primary_A, ...
    e2.full_peak_secondary_A,e2.future_peak_primary_A, ...
    e2.future_peak_secondary_A,e2.terminal_primary_A, ...
    e2.terminal_secondary_A,e2.primary_power_W,e2.secondary_power_W, ...
    e2.total_cost,e2.local_violation,e2.full_plan_violation, ...
    logical(e2Match),e3.module,e3.phi_level,e3.delta_level, ...
    e3.full_peak_primary_A,e3.full_peak_secondary_A, ...
    e3.future_peak_primary_A,e3.future_peak_secondary_A, ...
    e3.terminal_primary_A,e3.terminal_secondary_A,e3.primary_power_W, ...
    e3.secondary_power_W,e3.total_cost,e3.full_plan_violation, ...
    e3.controllable_plan_violation,e3.full_plan_recovery_residual, ...
    logical(e3.full_plan_feasible),logical(recoveryActive), ...
    numel(activeModules),scannedCandidateCount,cursorBefore,cursorAfter, ...
    s.logged_selected_feasible_fraction,s.logged_selected_violation, ...
    'VariableNames',{'time_s','outer_changed_module','e2_update_module', ...
    'actual_changed_module','scheduled_latch_time_s','outer_cost', ...
    'Vlv_raw_V','Vlv_control_V','Pload_W','controller_Pref_W', ...
    'measured_primary_W','measured_secondary_W','primary_bias_W', ...
    'secondary_bias_W','base_plan_primary_W','base_plan_secondary_W', ...
    'base_worst_module','base_worst_violation','base_plan_violation', ...
    'full_plan_feasible_candidate_count','e2_local_feasible_count', ...
    'e2_phi_level','e2_delta_level','e2_peak_primary_A', ...
    'e2_peak_secondary_A','e2_future_primary_A', ...
    'e2_future_secondary_A','e2_terminal_primary_A', ...
    'e2_terminal_secondary_A','e2_primary_W','e2_secondary_W', ...
    'e2_total_cost','e2_local_violation','e2_full_plan_violation', ...
    'e2_command_matches_log','e3_module','e3_phi_level', ...
    'e3_delta_level','e3_peak_primary_A','e3_peak_secondary_A', ...
    'e3_future_primary_A','e3_future_secondary_A', ...
    'e3_terminal_primary_A','e3_terminal_secondary_A','e3_primary_W', ...
    'e3_secondary_W','e3_total_cost','e3_full_plan_violation', ...
    'e3_controllable_plan_violation','e3_recovery_residual', ...
    'e3_full_plan_feasible','e3_recovery_active', ...
    'e3_active_module_count','e3_scanned_candidate_count', ...
    'e2_cursor_before','e2_cursor_after', ...
    'logged_selected_feasible_fraction','logged_selected_violation'});
end

function modules = future_active_modules(s,p)
primary = max(s.future_primary_plan_A/p.primary_limit_A-1.0,0.0);
secondary = max( ...
    s.future_secondary_plan_A/p.secondary_limit_A-1.0,0.0);
modules = find(primary.^2+secondary.^2 > 0.0);
end

function rows = module_rows(s,p,e2Module,candidates)
count = 24;
rows = table();
rows.time_s = repmat(s.time_s,count,1);
rows.module = (1:24).';
rows.is_e2_update_module = rows.module == e2Module;
rows.held_phi_level = s.phi_active_level(:);
rows.held_delta_level = s.delta_active_level(:);
rows.outer_phi_plan_level = s.phi_plan_level(:);
rows.Vpri_V = s.v_primary_V(:);
rows.IdcL_A = s.i_primary_A(:);
rows.Isec_A = s.i_secondary_A(:);
rows.p_balance_W = s.p_balance_W(:);
rows.base_primary_W = s.p_primary_plan_W(:);
rows.base_secondary_W = s.p_secondary_plan_W(:);
rows.base_peak_primary_A = s.peak_primary_plan_A(:);
rows.base_peak_secondary_A = s.peak_secondary_plan_A(:);
rows.base_future_primary_A = s.future_primary_plan_A(:);
rows.base_future_secondary_A = s.future_secondary_plan_A(:);
rows.base_terminal_primary_A = s.terminal_primary_plan_A(:);
rows.base_terminal_secondary_A = s.terminal_secondary_plan_A(:);
rows.base_violation = module_violation(s.peak_primary_plan_A, ...
    s.peak_secondary_plan_A,p).';
rows.local_feasible_candidate_count = zeros(count,1);
rows.best_e2_phi_level = zeros(count,1);
rows.best_e2_delta_level = zeros(count,1);
rows.best_e2_local_violation = zeros(count,1);
rows.best_post_full_plan_violation = zeros(count,1);
for module = 1:24
    use = candidates.module == module;
    chosen = candidates(use & candidates.e2_chosen,:);
    rows.local_feasible_candidate_count(module) = ...
        nnz(candidates.local_feasible(use));
    rows.best_e2_phi_level(module) = chosen.phi_level;
    rows.best_e2_delta_level(module) = chosen.delta_level;
    rows.best_e2_local_violation(module) = chosen.local_violation;
    rows.best_post_full_plan_violation(module) = ...
        min(candidates.full_plan_violation(use));
end
rows.primary_bias_W = repmat(s.bias_primary_W,count,1);
rows.secondary_bias_W = repmat(s.bias_secondary_W,count,1);
rows.Pload_W = repmat(s.p_load_W,count,1);
end

function violation = module_violation(primaryPeak,secondaryPeak,p)
violation = hypot(max(primaryPeak/p.primary_limit_A-1.0,0.0), ...
    max(secondaryPeak/p.secondary_limit_A-1.0,0.0));
end

function pBal = balance_power(vPrimary)
energy = 0.5*720e-6*vPrimary.^2;
pBal = min(max(50.0*(energy-mean(energy)),-45.0e3),45.0e3);
pBal = pBal-mean(pBal);
end

function level = stage_level_limit(time,p)
stage = smooth01((time-p.power_start_s)/max(p.ramp_time_s,1.0e-6));
level = 1.0+floor((p.level_max-1.0)*stage);
level = min(max(level,1.0),p.level_max);
end

function value = smooth01(value)
value = min(max(value,0.0),1.0);
value = value*value*(3.0-2.0*value);
end

function power = sps_power(phi,vPrimary,vLv,fs)
n = 25.0/24.0;
L = 13.225347e-6;
scale = max(abs(vPrimary),10.0)*max(abs(n*vLv),10.0)/(2.0*fs*L);
duty = min(abs(phi)/pi,0.499);
power = sign(phi)*scale*duty*(1.0-duty);
end

function peak = sps_peak(phi,vPrimary,vLv,fs,dt,level)
n = 25.0/24.0;
L = 13.225347e-6;
vp = max(abs(vPrimary),10.0);
vs = max(abs(n*vLv),10.0);
delta = min(abs(phi),0.499*pi);
omegaL = max(2.0*pi*fs*L,1.0e-9);
edge = -0.5*(vp*pi+vs*(2.0*delta-pi))/omegaL;
shifted = edge+(vp+vs)*delta/omegaL;
peak = max(abs(edge),abs(shifted));
if level > 0.5
    peak = max(peak,(vp+vs)*dt/max(L,1.0e-9));
end
end

function [cost,vPred] = lv_cost_outer(pSec,pPri,pDelayed,pLoad,pLoss, ...
    vLv,move,s)
ceq = max(abs(s.lv_cap_estimate_F),1.0e-6);
eNow = 0.5*ceq*max(abs(vLv),10.0)^2;
ePred = max(eNow+s.control_period_s*(pDelayed-pLoad)+ ...
    3.0*s.control_period_s*(pSec-pLoad),0.0);
vPred = sqrt(2.0*ePred/ceq);
vError = (vPred-800.0)/4.0;
pOut = (pSec-pLoad)/max(abs(s.p_max_total_W),1.0);
pIn = (pPri-pLoad-pLoss)/max(abs(s.p_max_total_W),1.0);
pOver = max((max(abs(pPri),abs(pSec))-s.p_max_total_W)/ ...
    max(abs(s.p_max_total_W),1.0),0.0);
cost = s.weight_voltage*vError^2+s.weight_power*0.5* ...
    (pOut^2+pIn^2)+s.weight_movement*move^2+100.0*pOver^2;
end

function time = next_latch_time(decisionTime,module,p)
sample = round(decisionTime/p.sample_period_s);
offset = round((module-1)*50/24);
steps = mod(-(sample+offset),50);
time = decisionTime+steps*p.sample_period_s;
end

function row = exact_row(time,target)
[distance,row] = min(abs(time-target));
assert(distance <= 0.1e-9,'V003:E3Replay:Alignment', ...
    'Log signal is not aligned at %.9f s.',target);
end

function write_json(fileName,value)
fid = fopen(fileName,'w');
assert(fid >= 0,'V003:E3Replay:JsonOpen','Unable to open JSON output.');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
clear cleanup
end

function value = normalize_path(value)
value = strrep(value,'\','/');
end
