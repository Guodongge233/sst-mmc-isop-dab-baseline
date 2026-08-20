function report = replay_v003_e2_eps_recovery_fixtures(outputDir)
%REPLAY_V003_E2_EPS_RECOVERY_FIXTURES Replay two full 24-module states.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
if nargin < 1 || strlength(string(outputDir)) == 0
    outputDir = fullfile(repoRoot,'results','repaired_v003', ...
        'E2_ac2_eps_recovery_offline');
end
if ~exist(outputDir,'dir')
    mkdir(outputDir);
end
fixtureFile = fullfile(repoRoot,'tests','fixtures', ...
    'v003_e2_full_selector_fixture.csv');
metadataFile = fullfile(repoRoot,'tests','fixtures', ...
    'v003_e2_full_selector_fixture.json');
fixture = readtable(fixtureFile,'TextType','string');
fixtureMetadata = jsondecode(fileread(metadataFile));
ids = unique(fixture.fixture_id,'stable');
summaryRows = repmat(empty_summary_row(),numel(ids),1);
allCandidates = table();
for fixtureIndex = 1:numel(ids)
    selectedRows = fixture(fixture.fixture_id == ids(fixtureIndex),:);
    scenario = scenario_from_rows(selectedRows);
    online = call_online_selector(scenario);
    candidates = enumerate_candidates(scenario);
    candidates.fixture_id = repmat(ids(fixtureIndex),height(candidates),1);
    candidates.online_chosen = candidates.phi_level == online.phi_level & ...
        candidates.delta_level == online.delta_level;
    assert(nnz(candidates.online_chosen) == 1, ...
        'V003:E2Replay:OnlineCandidate','Online selection is not unique.');
    offlineChosen = candidates(candidates.offline_chosen,:);
    assert(online.phi_level == offlineChosen.phi_level && ...
        online.delta_level == offlineChosen.delta_level, ...
        'V003:E2Replay:SelectorMismatch', ...
        'Offline enumeration does not match the online E2 selector.');
    assert(abs(online.cost-offlineChosen.total_cost) <= 1.0e-10, ...
        'V003:E2Replay:CostMismatch', ...
        'Offline cost does not match the online E2 selector.');
    summaryRows(fixtureIndex) = summary_row( ...
        ids(fixtureIndex),scenario,online,offlineChosen);
    allCandidates = [allCandidates;candidates]; %#ok<AGROW>
end

summary = struct2table(summaryRows);
summaryFile = fullfile(outputDir,'E2_checkpoint_fixture_replay.csv');
candidateFile = fullfile(outputDir, ...
    'E2_full_fixture_candidate_replay.csv');
writetable(summary,summaryFile);
writetable(allCandidates,candidateFile);
report = struct('schema','v003_e2_eps_full_fixture_replay_v2', ...
    'dynamic_switching_simulation_run',false, ...
    'source_fixture','tests/fixtures/v003_e2_full_selector_fixture.csv', ...
    'fixture_evidence_boundary',fixtureMetadata.bias_evidence_boundary, ...
    'candidate_grid','phi=-7:7, delta=0:2:24', ...
    'candidate_count_per_fixture',195,'result_count',height(summary), ...
    'results',summaryRows,'summary_csv',normalize_path(summaryFile), ...
    'candidate_csv',normalize_path(candidateFile));
jsonFile = fullfile(outputDir,'E2_checkpoint_fixture_replay.json');
write_json(jsonFile,report);
report.json = normalize_path(jsonFile);
disp(summary);
end

function scenario = scenario_from_rows(rows)
rows = sortrows(rows,'module');
assert(height(rows) == 24 && isequal(rows.module,(1:24).'), ...
    'V003:E2Replay:FixtureShape','Fixture must contain modules 1:24.');
scenario = struct();
scenario.id = rows.fixture_id(1);
scenario.time_s = rows.decision_time_s(1);
scenario.module = rows.update_module(1);
scenario.i_primary_A = rows.IdcL_A.';
scenario.i_secondary_A = rows.Isec_A.';
scenario.v_primary_V = rows.Vpri_V.';
scenario.v_lv_raw_V = rows.Vlv_raw_V(1);
scenario.v_lv_control_V = rows.Vlv_control_V(1);
scenario.phi_active_level = rows.phi_active_level.';
scenario.delta_active_level = rows.delta_active_level.';
scenario.phi_plan_level = rows.phi_outer_plan_level.';
scenario.delta_actual_next_level = rows.delta_actual_next_level.';
scenario.p_primary_plan_W = rows.actual_plan_prediction_primary_W.';
scenario.p_secondary_plan_W = rows.actual_plan_prediction_secondary_W.';
scenario.peak_primary_plan_A = rows.actual_plan_peak_primary_A.';
scenario.peak_secondary_plan_A = rows.actual_plan_peak_secondary_A.';
scenario.p_balance_W = rows.p_balance_W.';
scenario.level_limit = rows.level_limit(1);
scenario.phase_sign = rows.phase_sign(1);
scenario.secondary_shift = rows.secondary_shift(1);
scenario.phi_bias_rad = rows.phi_bias_rad(1);
scenario.fs_Hz = rows.fs_Hz(1);
scenario.p_measured_secondary_W = rows.measured_secondary_W(1);
scenario.p_load_W = rows.load_power_W(1);
scenario.measured_loss_W = rows.measured_loss_W(1);
scenario.p_max_total_W = rows.Pmax_total_W(1);
scenario.lv_cap_estimate_F = rows.lv_cap_estimate_F(1);
scenario.weight_voltage = rows.weight_voltage(1);
scenario.weight_power = rows.weight_power(1);
scenario.weight_movement = rows.weight_movement(1);
scenario.bias_primary_W = rows.bias_primary_W(1);
scenario.bias_secondary_W = rows.bias_secondary_W(1);
scenario.balance_scale_W = rows.balance_scale_W(1);
end

function selected = call_online_selector(s)
m = s.module;
[phi,delta,pkPri,pkSec,pPri,pSec,feasible,violation,recovery,cost,vPred] = ...
    v003_dab_eps_select_e2_codegen(s.time_s,m,s.i_primary_A(m), ...
    s.i_secondary_A(m),s.v_primary_V,s.v_lv_raw_V,s.v_lv_control_V, ...
    s.phi_active_level(m),s.delta_active_level(m),s.phi_plan_level, ...
    s.delta_actual_next_level,s.p_primary_plan_W,s.p_secondary_plan_W, ...
    s.peak_primary_plan_A,s.peak_secondary_plan_A,s.p_balance_W, ...
    s.level_limit,s.phase_sign,s.secondary_shift,s.phi_bias_rad,s.fs_Hz, ...
    s.p_measured_secondary_W,s.p_load_W,s.measured_loss_W,800.0, ...
    s.p_max_total_W,s.lv_cap_estimate_F,50.0e-6,s.weight_voltage, ...
    s.weight_power,s.weight_movement,s.bias_primary_W, ...
    s.bias_secondary_W,s.balance_scale_W);
selected = struct('phi_level',phi,'delta_level',delta, ...
    'primary_peak_A',pkPri,'secondary_peak_A',pkSec, ...
    'primary_power_W',pPri,'secondary_power_W',pSec, ...
    'feasible',logical(feasible),'violation',violation, ...
    'recovery',recovery,'cost',cost,'predicted_vlv_V',vPred);
end

function candidates = enumerate_candidates(s)
m = s.module;
q = 2.0*pi*s.fs_Hz*1.0e-6;
offset = round(s.secondary_shift*50.0);
phiActive = round((s.phi_bias_rad+s.phase_sign* ...
    s.phi_active_level(m)*q)/q)-offset;
phiReference = round((s.phi_bias_rad+s.phase_sign* ...
    s.phi_plan_level(m)*q)/q)-offset;
[boundaryPri,boundarySec,prefixPri,prefixSec] = ...
    v003_dab_eps_to_boundary_codegen(s.time_s,m,s.i_primary_A(m), ...
    s.i_secondary_A(m),s.v_primary_V(m),s.v_lv_raw_V,phiActive, ...
    s.delta_active_level(m));
[~,~,referencePri,referenceSec] = v003_dab_eps_cycle_e2_codegen( ...
    boundaryPri,boundarySec,prefixPri,prefixSec,s.v_primary_V(m), ...
    s.v_lv_raw_V,phiReference,0.0);
rows = repmat(empty_candidate_row(),195,1);
rowIndex = 0;
for delta = 0:2:24
    for phi = -7:7
        rowIndex = rowIndex+1;
        rows(rowIndex) = candidate_row(s,boundaryPri,boundarySec, ...
            prefixPri,prefixSec,referencePri,referenceSec,phi,delta);
    end
end
candidates = struct2table(rows);
eligible = find(candidates.grid_eligible);
best = eligible(1);
initialized = false;
for index = reshape(eligible,1,[])
    better = v003_dab_eps_candidate_better_e2( ...
        double(candidates.local_feasible(index)), ...
        candidates.total_cost(index),candidates.recovery_residual(index), ...
        double(initialized),double(candidates.local_feasible(best)), ...
        candidates.total_cost(best),candidates.recovery_residual(best));
    if better
        best = index;
        initialized = true;
    end
end
candidates.offline_chosen = false(height(candidates),1);
candidates.offline_chosen(best) = true;
candidates.rank = candidate_rank(candidates);
end

function row = candidate_row(s,boundaryPri,boundarySec,prefixPri, ...
    prefixSec,referencePri,referenceSec,phi,delta)
m = s.module;
q = 2.0*pi*s.fs_Hz*1.0e-6;
offset = round(s.secondary_shift*50.0);
phiElectrical = round((s.phi_bias_rad+s.phase_sign*double(phi)*q)/q)- ...
    offset;
[pkPri,pkSec,pPri,pSec,futurePri,futureSec,terminalPri,terminalSec] = ...
    v003_dab_eps_cycle_e2_codegen(boundaryPri,boundarySec,prefixPri, ...
    prefixSec,s.v_primary_V(m),s.v_lv_raw_V,phiElectrical,double(delta));
pPriModules = s.p_primary_plan_W;
pSecModules = s.p_secondary_plan_W;
peakPriModules = s.peak_primary_plan_A;
peakSecModules = s.peak_secondary_plan_A;
pPriModules(m) = pPri;
pSecModules(m) = pSec;
peakPriModules(m) = pkPri;
peakSecModules(m) = pkSec;
pPriTotal = sum(pPriModules);
pSecTotal = sum(pSecModules);
move = abs(double(phi)-s.phi_plan_level(m))+ ...
    0.5*abs(double(delta)-s.delta_actual_next_level(m));
[baseCost,vPred,vCost,pCost,moveCost,pOverCost] = lv_cost( ...
    pSecTotal+s.bias_secondary_W,pPriTotal+s.bias_primary_W, ...
    s.p_measured_secondary_W,s.p_load_W,s.measured_loss_W, ...
    s.v_lv_control_V,move,s);
vpriSum = max(sum(abs(s.v_primary_V)),100.0);
iSeries = pPriTotal/vpriSum;
pInput = s.v_primary_V*iSeries;
wNow = 0.5*720e-6*s.v_primary_V.^2;
wPred = wNow+50.0e-6*(pInput-pPriModules);
vpriMetric = std(wPred,1)/max(0.02*mean(wNow),1.0);
balanceError = (pPriModules-pInput-s.p_balance_W)/ ...
    max(s.balance_scale_W,1.0);
vpriCost = 0.10*vpriMetric^2;
balanceCost = 0.50*mean(balanceError.^2);
primaryLimit = 1.20*sqrt(2.0)*140.0e3/833.0;
secondaryLimit = 1.20*sqrt(2.0)*140.0e3/800.0;
currentCost = 0.02*(mean((peakPriModules/primaryLimit).^2)+ ...
    mean((peakSecModules/secondaryLimit).^2));
moduleScale = max(abs(s.p_max_total_W)/24.0,1.0);
planResidual = hypot((pPri-referencePri)/moduleScale, ...
    (pSec-referenceSec)/moduleScale)/sqrt(2.0);
trajectoryCost = max(s.weight_power,0.0)*planResidual^2;
totalCost = baseCost+vpriCost+balanceCost+currentCost+trajectoryCost;
localViolation = hypot(max(pkPri/primaryLimit-1.0,0.0), ...
    max(pkSec/secondaryLimit-1.0,0.0));
futureViolation = hypot(max(futurePri/primaryLimit-1.0,0.0), ...
    max(futureSec/secondaryLimit-1.0,0.0));
terminalNorm = hypot(terminalPri/primaryLimit, ...
    terminalSec/secondaryLimit)/sqrt(2.0);
recovery = sqrt(futureViolation^2+terminalNorm^2+trajectoryCost);
row = empty_candidate_row();
row.phi_level = phi;
row.delta_level = delta;
row.grid_eligible = abs(phi) <= s.level_limit;
row.reference_primary_W = referencePri;
row.reference_secondary_W = referenceSec;
row.primary_power_W = pPri;
row.secondary_power_W = pSec;
row.full_peak_primary_A = pkPri;
row.full_peak_secondary_A = pkSec;
row.future_peak_primary_A = futurePri;
row.future_peak_secondary_A = futureSec;
row.terminal_primary_A = terminalPri;
row.terminal_secondary_A = terminalSec;
row.predicted_vlv_V = vPred;
row.lv_voltage_cost = vCost;
row.power_cost = pCost;
row.movement_cost = moveCost;
row.power_over_cost = pOverCost;
row.vpri_cost = vpriCost;
row.balance_cost = balanceCost;
row.current_center_cost = currentCost;
row.plan_tracking_cost = trajectoryCost;
row.total_cost = totalCost;
row.local_violation = localViolation;
row.future_violation = futureViolation;
row.terminal_norm = terminalNorm;
row.recovery_residual = recovery;
row.local_feasible = localViolation <= 1.0e-12;
end

function [cost,vPred,vCost,pCost,moveCost,overCost] = lv_cost( ...
    pSec,pPri,pDelayed,pLoad,pLoss,vLv,move,s)
ceq = max(abs(s.lv_cap_estimate_F),1.0e-6);
eNow = 0.5*ceq*max(abs(vLv),10.0)^2;
ePred = max(eNow+50.0e-6*(pDelayed-pLoad)+ ...
    3.0*50.0e-6*(pSec-pLoad),0.0);
vPred = sqrt(2.0*ePred/ceq);
vError = (vPred-800.0)/4.0;
pOut = (pSec-pLoad)/max(abs(s.p_max_total_W),1.0);
pIn = (pPri-pLoad-pLoss)/max(abs(s.p_max_total_W),1.0);
pOver = max((max(abs(pPri),abs(pSec))-s.p_max_total_W)/ ...
    max(abs(s.p_max_total_W),1.0),0.0);
vCost = s.weight_voltage*vError^2;
pCost = s.weight_power*0.5*(pOut^2+pIn^2);
moveCost = s.weight_movement*move^2;
overCost = 100.0*pOver^2;
cost = vCost+pCost+moveCost+overCost;
end

function rank = candidate_rank(candidates)
rank = nan(height(candidates),1);
eligible = find(candidates.grid_eligible);
feasible = eligible(candidates.local_feasible(eligible));
infeasible = eligible(~candidates.local_feasible(eligible));
[~,orderFeasible] = sort(candidates.total_cost(feasible),'ascend');
[~,orderInfeasible] = sortrows( ...
    [candidates.recovery_residual(infeasible), ...
    candidates.total_cost(infeasible)],[1 2]);
order = [feasible(orderFeasible);infeasible(orderInfeasible)];
rank(order) = (1:numel(order)).';
end

function row = summary_row(id,s,online,chosen)
row = empty_summary_row();
row.fixture_id = id;
row.module = s.module;
row.time_s = s.time_s;
row.phi_active_level = s.phi_active_level(s.module);
row.delta_active_level = s.delta_active_level(s.module);
row.outer_phi_plan_level = s.phi_plan_level(s.module);
row.actual_delta_next_level = s.delta_actual_next_level(s.module);
row.reference_primary_W = chosen.reference_primary_W;
row.reference_secondary_W = chosen.reference_secondary_W;
row.selected_phi_level = online.phi_level;
row.selected_delta_level = online.delta_level;
row.selected_primary_W = online.primary_power_W;
row.selected_secondary_W = online.secondary_power_W;
row.predicted_primary_peak_A = online.primary_peak_A;
row.predicted_secondary_peak_A = online.secondary_peak_A;
row.selected_feasible = online.feasible;
row.current_violation = online.violation;
row.recovery_residual = online.recovery;
row.lv_voltage_cost = chosen.lv_voltage_cost;
row.power_cost = chosen.power_cost;
row.movement_cost = chosen.movement_cost;
row.vpri_cost = chosen.vpri_cost;
row.balance_cost = chosen.balance_cost;
row.current_center_cost = chosen.current_center_cost;
row.plan_tracking_cost = chosen.plan_tracking_cost;
row.total_cost = chosen.total_cost;
row.final_rank = chosen.rank;
row.bias_primary_W = s.bias_primary_W;
row.bias_secondary_W = s.bias_secondary_W;
end

function row = empty_candidate_row()
row = struct('phi_level',0,'delta_level',0,'grid_eligible',false, ...
    'reference_primary_W',0.0,'reference_secondary_W',0.0, ...
    'primary_power_W',0.0,'secondary_power_W',0.0, ...
    'full_peak_primary_A',0.0,'full_peak_secondary_A',0.0, ...
    'future_peak_primary_A',0.0,'future_peak_secondary_A',0.0, ...
    'terminal_primary_A',0.0,'terminal_secondary_A',0.0, ...
    'predicted_vlv_V',0.0,'lv_voltage_cost',0.0,'power_cost',0.0, ...
    'movement_cost',0.0,'power_over_cost',0.0,'vpri_cost',0.0, ...
    'balance_cost',0.0,'current_center_cost',0.0, ...
    'plan_tracking_cost',0.0,'total_cost',0.0,'local_violation',0.0, ...
    'future_violation',0.0,'terminal_norm',0.0, ...
    'recovery_residual',0.0,'local_feasible',false);
end

function row = empty_summary_row()
row = struct('fixture_id',"",'module',0,'time_s',0.0, ...
    'phi_active_level',0,'delta_active_level',0, ...
    'outer_phi_plan_level',0,'actual_delta_next_level',0, ...
    'reference_primary_W',0.0,'reference_secondary_W',0.0, ...
    'selected_phi_level',0,'selected_delta_level',0, ...
    'selected_primary_W',0.0,'selected_secondary_W',0.0, ...
    'predicted_primary_peak_A',0.0,'predicted_secondary_peak_A',0.0, ...
    'selected_feasible',false,'current_violation',0.0, ...
    'recovery_residual',0.0,'lv_voltage_cost',0.0,'power_cost',0.0, ...
    'movement_cost',0.0,'vpri_cost',0.0,'balance_cost',0.0, ...
    'current_center_cost',0.0,'plan_tracking_cost',0.0, ...
    'total_cost',0.0,'final_rank',0,'bias_primary_W',0.0, ...
    'bias_secondary_W',0.0);
end

function write_json(fileName,value)
fid = fopen(fileName,'w');
assert(fid >= 0,'V003:E2Replay:JsonOpen','Unable to open JSON output.');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
clear cleanup
end

function value = normalize_path(value)
value = strrep(value,'\','/');
end
