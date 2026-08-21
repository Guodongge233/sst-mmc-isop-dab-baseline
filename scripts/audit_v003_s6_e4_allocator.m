function report = audit_v003_s6_e4_allocator(outputDir)
%AUDIT_V003_S6_E4_ALLOCATOR Audit fixed-phi EPS substitutions on S6 logs.
% This function reads the saved S6 checkpoint. It never calls sim.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
caseId = 'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast';
caseDir = fullfile(repoRoot,'results','repaired_v003',caseId);
if nargin < 1 || strlength(string(outputDir)) == 0
    outputDir = fullfile(repoRoot,'results','repaired_v003', ...
        'S6_E4_fixed_phi_allocator_offline');
end
if ~exist(outputDir,'dir')
    mkdir(outputDir);
end

manifestFile = fullfile(caseDir,[caseId '_manifest.json']);
checkpointFile = fullfile(caseDir,[caseId '_raw_checkpoint.mat']);
manifest = jsondecode(fileread(manifestFile));
saved = load(checkpointFile,'out','values','plant','caseConfig', ...
    'checkpointIdentity','checkpointSavedUtc');
verify_identity(saved,manifest,caseId);

parameters = v003_dab_physical_parameters_from_model( ...
    saved.plant.modelFile);
parameters.C2_runtime_per_module_F = saved.plant.C2_F;
parameters.Clv_equivalent_F = 24.0*saved.plant.C2_F;
parameters.phase_sign = saved.values.V001_DAB_PHASE_SIGN;
parameters.secondary_shift = saved.values.V001_DAB_SECONDARY_SHIFT;
parameters.phi_bias_rad = saved.values.V001_DAB_PHI_BIAS;
parameters.phi_quantum_rad = 2.0*pi*parameters.fs_Hz* ...
    parameters.time_step_s;

trace = load_trace(saved.out);
scan = scan_full_history(trace,parameters);
[eventRows,candidateRows] = evaluate_fixed_phi_substitutions( ...
    scan,parameters);
moduleSummary = summarize_modules(scan,eventRows,parameters);
decisionSummary = summarize_decisions(scan,eventRows);
transition = replay_peak_transition(scan,trace,eventRows,parameters);
[sequentialSummary,sequentialEvents] = replay_full_counterfactual( ...
    scan,trace,parameters);

eventFile = fullfile(outputDir,'S6_E4_predicted_violation_events.csv');
candidateFile = fullfile(outputDir,'S6_E4_fixed_phi_candidates.csv');
module4CandidateFile = fullfile(outputDir, ...
    'S6_E4_module4_0p456700_candidates.csv');
actualFile = fullfile(outputDir,'S6_E4_actual_violation_events.csv');
moduleFile = fullfile(outputDir,'S6_E4_module_summary.csv');
decisionFile = fullfile(outputDir,'S6_E4_decision_summary.csv');
transitionFile = fullfile(outputDir,'S6_E4_four_cycle_transition.csv');
sequentialFile = fullfile(outputDir, ...
    'S6_E4_sequential_counterfactual_events.csv');
writetable(eventRows,eventFile);
writetable(candidateRows,candidateFile);
writetable(candidateRows(abs(candidateRows.decision_time_s-0.456700) ...
    <= 0.1e-9 & candidateRows.module == 4,:),module4CandidateFile);
writetable(scan(scan.actual_horizon_violation,:),actualFile);
writetable(moduleSummary,moduleFile);
writetable(decisionSummary,decisionFile);
writetable(transition,transitionFile);
writetable(sequentialEvents,sequentialFile);

report = build_report(saved,manifest,parameters,scan,eventRows, ...
    candidateRows,transition,sequentialSummary,manifestFile, ...
    checkpointFile,outputDir);
jsonFile = fullfile(outputDir,'S6_E4_fixed_phi_allocator_audit.json');
write_json(jsonFile,report);
report.json = normalize_path(jsonFile);
disp(report.summary);
end

function verify_identity(saved,manifest,caseId)
assert(strcmp(saved.checkpointIdentity.case_id,caseId), ...
    'V003:E4Audit:CheckpointCase','Checkpoint case identity changed.');
assert(strcmp(saved.checkpointIdentity.model_sha256, ...
    manifest.model_sha256), ...
    'V003:E4Audit:ModelHash','Checkpoint and manifest model hashes differ.');
assert(strcmp(saved.checkpointIdentity.controller_sha256, ...
    manifest.controller_sha256), ...
    'V003:E4Audit:ControllerHash', ...
    'Checkpoint and manifest controller hashes differ.');
assert(strcmp(saved.checkpointIdentity.initializer_sha256, ...
    manifest.initializer_sha256), ...
    'V003:E4Audit:InitializerHash', ...
    'Checkpoint and manifest initializer hashes differ.');
assert(strcmp(saved.checkpointIdentity.load_trace_sha256, ...
    manifest.load_trace_sha256), ...
    'V003:E4Audit:LoadHash', ...
    'Checkpoint and manifest load hashes differ.');
assert(strcmp(manifest.case_config.candidateVariant,'energy_trajectory'), ...
    'V003:E4Audit:Variant','S6 is not the production SPS route.');
assert(abs(manifest.case_config.C2_F-520.0e-6) <= eps, ...
    'V003:E4Audit:C2','S6 C2 is not 520 uF per module.');
assert(manifest.case_config.parameterOverrides.FF_MvdcBufferCap == 0.0, ...
    'V003:E4Audit:Mvdc','S6 unexpectedly enables the MVDC capacitor.');
end

function trace = load_trace(out)
[trace.t,trace.iPrimary] = v003_logged_signal(out,'log_IdcL');
[tSecondary,trace.iSecondary] = ...
    v003_logged_signal(out,'log_IdcSec');
[tVpri,trace.vPrimary] = v003_logged_signal(out,'log_Vpri');
[tVlv,trace.vLv] = v003_logged_signal(out,'log_Vlv');
[tPriDc,trace.iPrimaryDc] = v003_logged_signal(out,'log_IpriDcDab');
[tSecDc,trace.iSecondaryDc] = v003_logged_signal(out,'log_IsecDcDab');
[trace.tDbg,trace.dbg] = v003_logged_signal(out,'log_DBG');
reference = trace.t;
assert(max(abs(tSecondary-reference)) <= 0.1e-9 && ...
    max(abs(tVpri-reference)) <= 0.1e-9 && ...
    max(abs(tVlv-reference)) <= 0.1e-9 && ...
    max(abs(tPriDc-reference)) <= 0.1e-9 && ...
    max(abs(tSecDc-reference)) <= 0.1e-9, ...
    'V003:E4Audit:TimeAlignment','Raw DAB logs are not aligned.');
assert(size(trace.iPrimary,2) == 24 && ...
    size(trace.iSecondary,2) == 24 && ...
    size(trace.vPrimary,2) == 24, ...
    'V003:E4Audit:TraceShape','S6 DAB logs are not 1x24 signals.');
end

function scan = scan_full_history(trace,p)
dt = p.time_step_s;
sampleCount = p.samples_per_period;
firstDecision = 0.080000;
lastDecision = trace.t(end)-2.0*sampleCount*dt;
decisionSample = round(firstDecision/dt):sampleCount: ...
    floor(lastDecision/dt+1.0e-9);
decisionTime = decisionSample(:)*dt;
decisionIndex = decisionSample(:)+1;
moduleCount = 24;
decisionCount = numel(decisionTime);
rowCount = decisionCount*moduleCount;

moduleOffset = round((0:(moduleCount-1))*sampleCount/moduleCount);
stepsToBoundary = mod(-moduleOffset,sampleCount);
dbgDecisionIndex = nearest_indices(trace.tDbg,decisionTime);
phiActive = round(trace.dbg(dbgDecisionIndex,113:136)/ ...
    p.phi_quantum_rad);
phiPlan = zeros(decisionCount,moduleCount);
for module = 1:moduleCount
    latchTime = decisionTime+stepsToBoundary(module)*dt;
    latchDbgIndex = nearest_indices(trace.tDbg,latchTime);
    phiPlan(:,module) = round(trace.dbg(latchDbgIndex,112+module)/ ...
        p.phi_quantum_rad);
end

timeColumn = repelem(decisionTime,moduleCount);
decisionIndexColumn = repelem(decisionIndex,moduleCount);
moduleColumn = repmat((1:moduleCount).',decisionCount,1);
delayColumn = repmat(stepsToBoundary(:),decisionCount,1);
scan = table(timeColumn,moduleColumn,decisionIndexColumn,delayColumn, ...
    'VariableNames',{'decision_time_s','module','decision_sample_index', ...
    'steps_to_latch'});
numericFields = {'latch_time_s','phi_active_level','phi_plan_level', ...
    'Vpri_V','Vlv_V','IdcL_A','Isec_A','boundary_IdcL_A', ...
    'boundary_Isec_referred_A','prefix_peak_primary_A', ...
    'prefix_peak_secondary_A','predicted_peak_primary_A', ...
    'predicted_peak_secondary_A','predicted_future_peak_primary_A', ...
    'predicted_future_peak_secondary_A','predicted_terminal_primary_A', ...
    'predicted_terminal_secondary_A','predicted_Pprimary_W', ...
    'predicted_Psecondary_W','actual_horizon_peak_primary_A', ...
    'actual_horizon_peak_secondary_A','actual_cycle_peak_primary_A', ...
    'actual_cycle_peak_secondary_A','actual_Pprimary_W', ...
    'actual_Psecondary_W','primary_peak_error_A', ...
    'secondary_peak_error_A'};
for field = numericFields
    scan.(field{1}) = zeros(rowCount,1);
end
scan.predicted_violation = false(rowCount,1);
scan.actual_horizon_violation = false(rowCount,1);
scan.actual_cycle_violation = false(rowCount,1);
scan.false_safe_horizon = false(rowCount,1);
scan.false_safe_cycle = false(rowCount,1);

row = 0;
for decision = 1:decisionCount
    sourceIndex = decisionIndex(decision);
    for module = 1:moduleCount
        row = row+1;
        delay = stepsToBoundary(module);
        latchIndex = sourceIndex+delay;
        endIndex = latchIndex+sampleCount;
        activeElectrical = electrical_phi(phiActive(decision,module),p);
        planElectrical = electrical_phi(phiPlan(decision,module),p);
        [boundaryPrimary,boundarySecondary,prefixPrimary,prefixSecondary] = ...
            v003_dab_eps_to_boundary_codegen(decisionTime(decision), ...
            module,trace.iPrimary(sourceIndex,module), ...
            trace.iSecondary(sourceIndex,module), ...
            trace.vPrimary(sourceIndex,module),trace.vLv(sourceIndex), ...
            activeElectrical,0.0);
        [peakPrimary,peakSecondary,pPrimary,pSecondary,futurePrimary, ...
            futureSecondary,terminalPrimary,terminalSecondary] = ...
            v003_dab_eps_cycle_e2_codegen(boundaryPrimary, ...
            boundarySecondary,prefixPrimary,prefixSecondary, ...
            trace.vPrimary(sourceIndex,module),trace.vLv(sourceIndex), ...
            planElectrical,0.0);

        horizon = sourceIndex:endIndex;
        cycle = latchIndex:endIndex;
        powerSamples = latchIndex:(endIndex-1);
        actualHorizonPrimary = max(abs(trace.iPrimary(horizon,module)));
        actualHorizonSecondary = max(abs(trace.iSecondary(horizon,module)));
        actualCyclePrimary = max(abs(trace.iPrimary(cycle,module)));
        actualCycleSecondary = max(abs(trace.iSecondary(cycle,module)));
        actualPrimaryPower = mean(trace.vPrimary(powerSamples,module).* ...
            trace.iPrimaryDc(powerSamples,module));
        actualSecondaryPower = mean(trace.vLv(powerSamples).* ...
            trace.iSecondaryDc(powerSamples,module));

        scan.latch_time_s(row) = trace.t(latchIndex);
        scan.phi_active_level(row) = phiActive(decision,module);
        scan.phi_plan_level(row) = phiPlan(decision,module);
        scan.Vpri_V(row) = trace.vPrimary(sourceIndex,module);
        scan.Vlv_V(row) = trace.vLv(sourceIndex);
        scan.IdcL_A(row) = trace.iPrimary(sourceIndex,module);
        scan.Isec_A(row) = trace.iSecondary(sourceIndex,module);
        scan.boundary_IdcL_A(row) = boundaryPrimary;
        scan.boundary_Isec_referred_A(row) = boundarySecondary;
        scan.prefix_peak_primary_A(row) = prefixPrimary;
        scan.prefix_peak_secondary_A(row) = prefixSecondary;
        scan.predicted_peak_primary_A(row) = peakPrimary;
        scan.predicted_peak_secondary_A(row) = peakSecondary;
        scan.predicted_future_peak_primary_A(row) = futurePrimary;
        scan.predicted_future_peak_secondary_A(row) = futureSecondary;
        scan.predicted_terminal_primary_A(row) = terminalPrimary;
        scan.predicted_terminal_secondary_A(row) = terminalSecondary;
        scan.predicted_Pprimary_W(row) = pPrimary;
        scan.predicted_Psecondary_W(row) = pSecondary;
        scan.actual_horizon_peak_primary_A(row) = actualHorizonPrimary;
        scan.actual_horizon_peak_secondary_A(row) = actualHorizonSecondary;
        scan.actual_cycle_peak_primary_A(row) = actualCyclePrimary;
        scan.actual_cycle_peak_secondary_A(row) = actualCycleSecondary;
        scan.actual_Pprimary_W(row) = actualPrimaryPower;
        scan.actual_Psecondary_W(row) = actualSecondaryPower;
        scan.primary_peak_error_A(row) = actualHorizonPrimary-peakPrimary;
        scan.secondary_peak_error_A(row) = actualHorizonSecondary-peakSecondary;
    end
end

scan.predicted_violation = ...
    scan.predicted_peak_primary_A > p.primary_peak_screen_A | ...
    scan.predicted_peak_secondary_A > p.secondary_peak_screen_A;
scan.actual_horizon_violation = ...
    scan.actual_horizon_peak_primary_A > p.primary_peak_screen_A | ...
    scan.actual_horizon_peak_secondary_A > p.secondary_peak_screen_A;
scan.actual_cycle_violation = ...
    scan.actual_cycle_peak_primary_A > p.primary_peak_screen_A | ...
    scan.actual_cycle_peak_secondary_A > p.secondary_peak_screen_A;
scan.false_safe_horizon = ~scan.predicted_violation & ...
    scan.actual_horizon_violation;
scan.false_safe_cycle = ~scan.predicted_violation & ...
    scan.actual_cycle_violation;
end

function [events,candidates] = evaluate_fixed_phi_substitutions(scan,p)
sourceRows = find(scan.predicted_violation);
eventTemplate = empty_event_row();
candidateTemplate = empty_candidate_row();
eventData = repmat(eventTemplate,numel(sourceRows),1);
candidateData = repmat(candidateTemplate,numel(sourceRows)*13,1);
candidateRow = 0;
for event = 1:numel(sourceRows)
    source = sourceRows(event);
    basePrimary = scan.predicted_Pprimary_W(source);
    baseSecondary = scan.predicted_Psecondary_W(source);
    local = repmat(candidateTemplate,13,1);
    localRow = 0;
    for delta = 0:2:24
        localRow = localRow+1;
        [peakPrimary,peakSecondary,pPrimary,pSecondary,futurePrimary, ...
            futureSecondary,terminalPrimary,terminalSecondary] = ...
            v003_dab_eps_cycle_e2_codegen( ...
            scan.boundary_IdcL_A(source), ...
            scan.boundary_Isec_referred_A(source), ...
            scan.prefix_peak_primary_A(source), ...
            scan.prefix_peak_secondary_A(source),scan.Vpri_V(source), ...
            scan.Vlv_V(source), ...
            electrical_phi(scan.phi_plan_level(source),p),double(delta));
        local(localRow) = make_candidate(scan,source,delta,peakPrimary, ...
            peakSecondary,pPrimary,pSecondary,futurePrimary, ...
            futureSecondary,terminalPrimary,terminalSecondary, ...
            basePrimary,baseSecondary,p);
    end
    feasible = find([local.feasible]);
    selectedIndex = 1;
    unresolved = isempty(feasible);
    if ~unresolved
        selectedIndex = feasible(1);
        bestKey = candidate_key(local(selectedIndex));
        for feasibleIndex = reshape(feasible(2:end),1,[])
            key = candidate_key(local(feasibleIndex));
            if lexicographic_less(key,bestKey)
                selectedIndex = feasibleIndex;
                bestKey = key;
            end
        end
    end
    local(selectedIndex).selected = true;
    for k = 1:13
        candidateRow = candidateRow+1;
        candidateData(candidateRow) = local(k);
    end
    selected = local(selectedIndex);
    eventData(event) = make_event(scan,source,selected, ...
        numel(feasible),unresolved);
end

function key = candidate_key(candidate)
key = [candidate.power_trajectory_error_W,candidate.normalized_peak, ...
    candidate.movement_level,candidate.delta_level];
end
events = struct2table(eventData);
candidates = struct2table(candidateData(1:candidateRow));
end

function row = make_candidate(scan,source,delta,peakPrimary, ...
    peakSecondary,pPrimary,pSecondary,futurePrimary,futureSecondary, ...
    terminalPrimary,terminalSecondary,basePrimary,baseSecondary,p)
row = empty_candidate_row();
row.decision_time_s = scan.decision_time_s(source);
row.module = scan.module(source);
row.phi_level = scan.phi_plan_level(source);
row.delta_level = delta;
row.Ipk_primary_A = peakPrimary;
row.Ipk_secondary_A = peakSecondary;
row.future_Ipk_primary_A = futurePrimary;
row.future_Ipk_secondary_A = futureSecondary;
row.terminal_primary_A = terminalPrimary;
row.terminal_secondary_A = terminalSecondary;
row.Pprimary_W = pPrimary;
row.Psecondary_W = pSecondary;
row.delta_Pprimary_W = pPrimary-basePrimary;
row.delta_Psecondary_W = pSecondary-baseSecondary;
row.power_trajectory_error_W = hypot(row.delta_Pprimary_W, ...
    row.delta_Psecondary_W);
row.normalized_peak = max(peakPrimary/p.primary_peak_screen_A, ...
    peakSecondary/p.secondary_peak_screen_A);
row.movement_level = abs(delta);
row.feasible = peakPrimary <= p.primary_peak_screen_A && ...
    peakSecondary <= p.secondary_peak_screen_A;
end

function row = make_event(scan,source,selected,feasibleCount,unresolved)
row = empty_event_row();
copyFields = event_copy_fields();
names = scan.Properties.VariableNames;
for k = 1:numel(names)
    name = names{k};
    if ismember(name,copyFields)
        row.(name) = scan.(name)(source);
    end
end
row.feasible_delta_count = feasibleCount;
row.selected_delta_level = selected.delta_level;
row.selected_peak_primary_A = selected.Ipk_primary_A;
row.selected_peak_secondary_A = selected.Ipk_secondary_A;
row.selected_Pprimary_W = selected.Pprimary_W;
row.selected_Psecondary_W = selected.Psecondary_W;
row.delta_Pprimary_W = selected.delta_Pprimary_W;
row.delta_Psecondary_W = selected.delta_Psecondary_W;
row.power_trajectory_error_W = selected.power_trajectory_error_W;
row.unresolved_violation = unresolved;
row.substitution_applied = ~unresolved && selected.delta_level > 0;
end

function summary = summarize_modules(scan,events,p)
rows = repmat(struct(),24,1);
for module = 1:24
    use = scan.module == module;
    useEvents = events.module == module;
    rows(module).module = module;
    rows(module).decision_count = nnz(use);
    rows(module).predicted_violation_count = nnz(scan.predicted_violation(use));
    rows(module).actual_horizon_violation_count = ...
        nnz(scan.actual_horizon_violation(use));
    rows(module).actual_cycle_violation_count = ...
        nnz(scan.actual_cycle_violation(use));
    rows(module).false_safe_horizon_count = nnz(scan.false_safe_horizon(use));
    rows(module).fixed_phi_substitution_count = ...
        nnz(events.substitution_applied(useEvents));
    rows(module).zero_feasible_count = ...
        nnz(events.unresolved_violation(useEvents));
    rows(module).max_predicted_primary_A = ...
        max(scan.predicted_peak_primary_A(use));
    rows(module).max_actual_primary_A = ...
        max(scan.actual_horizon_peak_primary_A(use));
    rows(module).max_predicted_secondary_A = ...
        max(scan.predicted_peak_secondary_A(use));
    rows(module).max_actual_secondary_A = ...
        max(scan.actual_horizon_peak_secondary_A(use));
    rows(module).primary_limit_A = p.primary_peak_screen_A;
    rows(module).secondary_limit_A = p.secondary_peak_screen_A;
end
summary = struct2table(rows);
end

function summary = summarize_decisions(scan,events)
[times,~,group] = unique(scan.decision_time_s,'stable');
rows = repmat(struct(),numel(times),1);
for k = 1:numel(times)
    use = group == k;
    useEvents = abs(events.decision_time_s-times(k)) <= 0.1e-9;
    rows(k).decision_time_s = times(k);
    rows(k).predicted_violation_modules = nnz(scan.predicted_violation(use));
    rows(k).actual_violation_modules = nnz(scan.actual_horizon_violation(use));
    rows(k).false_safe_modules = nnz(scan.false_safe_horizon(use));
    rows(k).substitution_modules = nnz(events.substitution_applied(useEvents));
    rows(k).unresolved_modules = nnz(events.unresolved_violation(useEvents));
    rows(k).max_predicted_primary_A = max(scan.predicted_peak_primary_A(use));
    rows(k).max_actual_primary_A = max(scan.actual_horizon_peak_primary_A(use));
    rows(k).max_predicted_secondary_A = max(scan.predicted_peak_secondary_A(use));
    rows(k).max_actual_secondary_A = max(scan.actual_horizon_peak_secondary_A(use));
end
summary = struct2table(rows);
end

function transition = replay_peak_transition(scan,trace,events,p)
eventIndex = find(abs(events.decision_time_s-0.456700) <= 0.1e-9 & ...
    events.module == 4,1);
assert(~isempty(eventIndex),'V003:E4Audit:S6Peak', ...
    'The S6 module-4 peak decision is absent from predicted violations.');
selectedDelta = events.selected_delta_level(eventIndex);
source = find(abs(scan.decision_time_s-0.456700) <= 0.1e-9 & ...
    scan.module == 4,1);
dt = p.time_step_s;
sampleCount = p.samples_per_period;
module = 4;
offset = round((module-1)*sampleCount/24);
startSample = round(scan.decision_time_s(source)/dt);
endSample = startSample+4*sampleCount+50;
sourceIndex = startSample+1;
x = [trace.iPrimary(sourceIndex,module); ...
    trace.iSecondary(sourceIndex,module)/p.n_primary_secondary];
activePhi = scan.phi_active_level(source);
activeDelta = 0.0;
nextPhi = activePhi;
nextDelta = activeDelta;
decisionNumber = 0;
cycleNumber = 0;
rows = repmat(empty_transition_row(),4,1);
rowCount = 0;
cyclePrimaryPeak = abs(x(1));
cycleSecondaryPeak = p.n_primary_secondary*abs(x(2));
for globalSample = startSample:endSample
    time = globalSample*dt;
    dataIndex = globalSample+1;
    if mod(globalSample-startSample,sampleCount) == 0
        decisionNumber = decisionNumber+1;
        decisionSource = find(abs(scan.decision_time_s-time) <= 0.1e-9 & ...
            scan.module == module,1);
        if isempty(decisionSource)
            break;
        end
        planPhi = scan.phi_plan_level(decisionSource);
        [nextDelta,~,~,~,~,baseViolation,unresolved] = ...
            fixed_phi_choice(time,module,x(1), ...
            p.n_primary_secondary*x(2),trace.vPrimary(dataIndex,module), ...
            trace.vLv(dataIndex),activePhi,activeDelta,planPhi,p);
        nextPhi = planPhi;
        if decisionNumber == 1
            assert(nextDelta == selectedDelta && ~unresolved && ...
                baseViolation,'V003:E4Audit:TransitionSelection', ...
                ['Sequential replay does not match the event scan: ' ...
                'event delta %.0f, replay delta %.0f, base %d, ' ...
                'unresolved %d.'],selectedDelta,nextDelta, ...
                baseViolation,unresolved);
        end
    end

    localSlot = globalSample+offset;
    if mod(localSlot,sampleCount) == 0
        if cycleNumber > 0
            rows(cycleNumber).end_primary_A = x(1);
            rows(cycleNumber).end_secondary_A = ...
                p.n_primary_secondary*x(2);
            rows(cycleNumber).Ipk_primary_A = cyclePrimaryPeak;
            rows(cycleNumber).Ipk_secondary_A = cycleSecondaryPeak;
            rows(cycleNumber).state_reset_jump_A = 0.0;
        end
        cycleNumber = cycleNumber+1;
        if cycleNumber > 4
            break;
        end
        activePhi = nextPhi;
        activeDelta = nextDelta;
        rowCount = cycleNumber;
        rows(cycleNumber).cycle = cycleNumber;
        rows(cycleNumber).boundary_time_s = time;
        rows(cycleNumber).phi_level = activePhi;
        rows(cycleNumber).delta_level = activeDelta;
        rows(cycleNumber).start_primary_A = x(1);
        rows(cycleNumber).start_secondary_A = ...
            p.n_primary_secondary*x(2);
        rows(cycleNumber).primary_volt_second_state_sum = 0.0;
        rows(cycleNumber).secondary_volt_second_state_sum = 0.0;
        cyclePrimaryPeak = abs(x(1));
        cycleSecondaryPeak = p.n_primary_secondary*abs(x(2));
    end
    [primaryState,secondaryState] = v003_dab_eps_bridge_state( ...
        localSlot,electrical_phi(activePhi,p),activeDelta,sampleCount);
    if rowCount > 0
        rows(rowCount).primary_volt_second_state_sum = ...
            rows(rowCount).primary_volt_second_state_sum+primaryState;
        rows(rowCount).secondary_volt_second_state_sum = ...
            rows(rowCount).secondary_volt_second_state_sum+secondaryState;
    end
    [x(1),x(2),~,~] = v003_dab_eps_step_codegen(x(1),x(2), ...
        trace.vPrimary(dataIndex,module), ...
        p.n_primary_secondary*trace.vLv(dataIndex), ...
        primaryState,secondaryState);
    cyclePrimaryPeak = max(cyclePrimaryPeak,abs(x(1)));
    cycleSecondaryPeak = max(cycleSecondaryPeak, ...
        p.n_primary_secondary*abs(x(2)));
end
transition = struct2table(rows(1:rowCount));
end

function [summary,events] = replay_full_counterfactual(scan,trace,p)
% Keep recorded S6 voltages and outer phiPlan; propagate only DAB currents.
moduleCount = 24;
sampleCount = p.samples_per_period;
dt = p.time_step_s;
decisionTimes = unique(scan.decision_time_s,'stable');
decisionCount = numel(decisionTimes);
startSample = round(decisionTimes(1)/dt);
endSample = round(trace.t(end)/dt)-1;
sourceIndex = startSample+1;
xPrimary = trace.iPrimary(sourceIndex,:);
xSecondaryRef = trace.iSecondary(sourceIndex,:)/p.n_primary_secondary;
activePhi = scan.phi_active_level(1:moduleCount).';
activeDelta = zeros(1,moduleCount);
nextPhi = activePhi;
nextDelta = activeDelta;
offset = round((0:(moduleCount-1))*sampleCount/moduleCount);
maxConsecutive = zeros(1,moduleCount);
consecutive = zeros(1,moduleCount);
nonzeroCycles = zeros(1,moduleCount);
maxPrimary = max(abs(xPrimary));
maxSecondary = max(p.n_primary_secondary*abs(xSecondaryRef));
maxPrimaryTime = decisionTimes(1);
[~,maxPrimaryModule] = max(abs(xPrimary));
maxSecondaryTime = decisionTimes(1);
[~,maxSecondaryModule] = max( ...
    p.n_primary_secondary*abs(xSecondaryRef));
primaryEnergyError = 0.0;
secondaryEnergyError = 0.0;
eventTemplate = empty_sequential_event_row();
eventData = repmat(eventTemplate,512,1);
eventCount = 0;

for globalSample = startSample:endSample
    time = globalSample*dt;
    dataIndex = globalSample+1;
    if mod(globalSample-startSample,sampleCount) == 0
        decision = (globalSample-startSample)/sampleCount+1;
        if decision > decisionCount
            break;
        end
        baseRow = (decision-1)*moduleCount;
        for module = 1:moduleCount
            source = baseRow+module;
            planPhi = scan.phi_plan_level(source);
            [selectedDelta,selectedPeakPrimary,selectedPeakSecondary, ...
                selectedPPrimary,selectedPSecondary,baseViolation, ...
                unresolved,basePeakPrimary,basePeakSecondary, ...
                basePPrimary,basePSecondary] = fixed_phi_choice( ...
                time,module,xPrimary(module), ...
                p.n_primary_secondary*xSecondaryRef(module), ...
                trace.vPrimary(dataIndex,module),trace.vLv(dataIndex), ...
                activePhi(module),activeDelta(module),planPhi,p);
            nextPhi(module) = planPhi;
            nextDelta(module) = selectedDelta;
            if baseViolation
                eventCount = eventCount+1;
                if eventCount > numel(eventData)
                    eventData = [eventData;repmat(eventTemplate,512,1)]; ...
                        %#ok<AGROW>
                end
                eventData(eventCount) = make_sequential_event( ...
                    time,module,activePhi(module),activeDelta(module), ...
                    planPhi,selectedDelta,basePeakPrimary, ...
                    basePeakSecondary,selectedPeakPrimary, ...
                    selectedPeakSecondary,basePPrimary,basePSecondary, ...
                    selectedPPrimary,selectedPSecondary,unresolved);
            end
            if selectedDelta > 0.0
                primaryEnergyError = primaryEnergyError+ ...
                    (selectedPPrimary-basePPrimary)/p.fs_Hz;
                secondaryEnergyError = secondaryEnergyError+ ...
                    (selectedPSecondary-basePSecondary)/p.fs_Hz;
            end
        end
    end

    for module = 1:moduleCount
        localSlot = globalSample+offset(module);
        if mod(localSlot,sampleCount) == 0
            activePhi(module) = nextPhi(module);
            activeDelta(module) = nextDelta(module);
            if activeDelta(module) > 0.0
                consecutive(module) = consecutive(module)+1;
                nonzeroCycles(module) = nonzeroCycles(module)+1;
            else
                consecutive(module) = 0;
            end
            maxConsecutive(module) = max(maxConsecutive(module), ...
                consecutive(module));
        end
        [primaryState,secondaryState] = v003_dab_eps_bridge_state( ...
            localSlot,electrical_phi(activePhi(module),p), ...
            activeDelta(module),sampleCount);
        [xPrimary(module),xSecondaryRef(module),~,~] = ...
            v003_dab_eps_step_codegen(xPrimary(module), ...
            xSecondaryRef(module),trace.vPrimary(dataIndex,module), ...
            p.n_primary_secondary*trace.vLv(dataIndex), ...
            primaryState,secondaryState);
    end
    [samplePrimary,samplePrimaryModule] = max(abs(xPrimary));
    if samplePrimary > maxPrimary
        maxPrimary = samplePrimary;
        maxPrimaryTime = time+dt;
        maxPrimaryModule = samplePrimaryModule;
    end
    [sampleSecondary,sampleSecondaryModule] = max( ...
        p.n_primary_secondary*abs(xSecondaryRef));
    if sampleSecondary > maxSecondary
        maxSecondary = sampleSecondary;
        maxSecondaryTime = time+dt;
        maxSecondaryModule = sampleSecondaryModule;
    end
end

events = struct2table(eventData(1:eventCount));
summary = struct();
summary.conditioning = [ ...
    'Recorded S6 Vpri/Vlv and outer phiPlan; coupled E4 current state is ' ...
    'propagated continuously from 0.08 to 0.52 s.'];
summary.decision_count = decisionCount;
summary.base_predicted_violation_count = eventCount;
summary.substitution_count = nnz(events.selected_delta_level > 0.0);
summary.unresolved_count = nnz(events.unresolved_violation);
summary.max_primary_A = maxPrimary;
summary.max_primary_time_s = maxPrimaryTime;
summary.max_primary_module = maxPrimaryModule;
summary.max_secondary_A = maxSecondary;
summary.max_secondary_time_s = maxSecondaryTime;
summary.max_secondary_module = maxSecondaryModule;
summary.primary_limit_A = p.primary_peak_screen_A;
summary.secondary_limit_A = p.secondary_peak_screen_A;
summary.nonzero_delta_cycles_by_module = nonzeroCycles;
summary.max_consecutive_nonzero_cycles_by_module = maxConsecutive;
summary.max_consecutive_nonzero_cycles = max(maxConsecutive);
summary.delta_active_final = activeDelta;
summary.primary_energy_error_signed_J = primaryEnergyError;
summary.secondary_energy_error_signed_J = secondaryEnergyError;
summary.state_finite = all(isfinite(xPrimary)) && ...
    all(isfinite(xSecondaryRef));
end

function [deltaSelected,peakPrimary,peakSecondary,pPrimary,pSecondary, ...
    baseViolation,unresolved,basePeakPrimary,basePeakSecondary, ...
    basePrimary,baseSecondary] = fixed_phi_choice(t,module,iPrimary, ...
    iSecondary,vPrimary,vLv,activePhi,activeDelta,planPhi,p)
[deltaSelected,peakPrimary,peakSecondary,pPrimary,pSecondary, ...
    basePeakPrimary,basePeakSecondary,basePrimary,baseSecondary, ...
    baseViolation,~,unresolved] = ...
    v003_dab_e4_fixed_phi_allocator_codegen(t,module,iPrimary, ...
    iSecondary,vPrimary,vLv,activePhi,activeDelta,planPhi, ...
    p.phase_sign,p.secondary_shift,p.phi_bias_rad,p.fs_Hz);
baseViolation = logical(baseViolation);
unresolved = logical(unresolved);
end

function value = electrical_phi(level,p)
value = round((p.phi_bias_rad+p.phase_sign*level* ...
    p.phi_quantum_rad)/p.phi_quantum_rad)- ...
    round(p.secondary_shift*p.samples_per_period);
end

function yes = lexicographic_less(left,right)
yes = false;
for k = 1:numel(left)
    tolerance = 1.0e-12*max([1.0 abs(left(k)) abs(right(k))]);
    if left(k) < right(k)-tolerance
        yes = true;
        return;
    elseif left(k) > right(k)+tolerance
        return;
    end
end
end

function report = build_report(saved,manifest,p,scan,events,candidates, ...
    transition,sequentialSummary,manifestFile,checkpointFile,outputDir)
replacement = events.substitution_applied;
unresolved = events.unresolved_violation;
energyPrimarySigned = sum(events.delta_Pprimary_W(replacement))* ...
    (1.0/p.fs_Hz);
energySecondarySigned = sum(events.delta_Psecondary_W(replacement))* ...
    (1.0/p.fs_Hz);
energySecondaryAbs = sum(abs(events.delta_Psecondary_W(replacement)))* ...
    (1.0/p.fs_Hz);
voltageUpperBound = sqrt(800.0^2+2.0*energySecondaryAbs/ ...
    p.Clv_equivalent_F)-800.0;
peakEvent = events(abs(events.decision_time_s-0.456700) <= 0.1e-9 & ...
    events.module == 4,:);
peakCandidates = candidates(abs(candidates.decision_time_s-0.456700) ...
    <= 0.1e-9 & candidates.module == 4,:);

summary = struct();
summary.decision_count = numel(unique(scan.decision_time_s));
summary.module_decision_count = height(scan);
summary.predicted_violation_count = nnz(scan.predicted_violation);
summary.actual_horizon_violation_count = ...
    nnz(scan.actual_horizon_violation);
summary.actual_cycle_violation_count = nnz(scan.actual_cycle_violation);
summary.false_safe_horizon_count = nnz(scan.false_safe_horizon);
summary.false_safe_cycle_count = nnz(scan.false_safe_cycle);
summary.fixed_phi_feasible_event_count = nnz(~unresolved);
summary.fixed_phi_substitution_count = nnz(replacement);
summary.zero_feasible_event_count = nnz(unresolved);
summary.feasible_replacement_ratio = nnz(~unresolved)/ ...
    max(height(events),1);
summary.primary_energy_error_signed_J = energyPrimarySigned;
summary.secondary_energy_error_signed_J = energySecondarySigned;
summary.secondary_energy_error_absolute_J = energySecondaryAbs;
summary.LVdc_voltage_error_upper_bound_V = voltageUpperBound;
summary.max_abs_primary_power_error_W = ...
    max(abs(events.delta_Pprimary_W(replacement)),[],'omitmissing');
summary.max_abs_secondary_power_error_W = ...
    max(abs(events.delta_Psecondary_W(replacement)),[],'omitmissing');

report = struct();
report.schema = 'v003_s6_e4_fixed_phi_allocator_audit_v1';
report.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
report.dynamic_switching_simulation_run = false;
report.source_identity = struct( ...
    'case_id',saved.checkpointIdentity.case_id, ...
    'checkpoint_saved_utc',saved.checkpointSavedUtc, ...
    'manifest_parent_commit',manifest.parent_commit, ...
    'model_path',normalize_path(saved.plant.modelFile), ...
    'model_sha256',saved.checkpointIdentity.model_sha256, ...
    'controller_path',normalize_path(saved.plant.controllerFile), ...
    'controller_sha256',saved.checkpointIdentity.controller_sha256, ...
    'initializer_sha256',saved.checkpointIdentity.initializer_sha256, ...
    'load_trace_sha256',saved.checkpointIdentity.load_trace_sha256, ...
    'manifest_file',normalize_path(manifestFile), ...
    'checkpoint_file',normalize_path(checkpointFile));
report.physics = struct( ...
    'state','x=[IdcL; Isec/n]', ...
    'model',p.coupled_equation, ...
    'fs_Hz',p.fs_Hz,'dt_s',p.time_step_s, ...
    'n_primary_secondary',p.n_primary_secondary, ...
    'primary_limit_A',p.primary_peak_screen_A, ...
    'secondary_limit_A',p.secondary_peak_screen_A, ...
    'C1_per_module_F',p.C1_per_module_F, ...
    'C2_per_module_F',p.C2_runtime_per_module_F, ...
    'Clv_equivalent_F',p.Clv_equivalent_F);
report.allocator_rule = struct( ...
    'outer_plan','unchanged S6 phiPlan', ...
    'candidate_grid','fixed phiPlan, delta=0:2:24', ...
    'healthy_rule','base SPS safe => delta=0', ...
    'feasible_ranking',[ ...
    'lexicographic: Euclidean [Ppri,Psec] error from base SPS; ' ...
    'normalized two-side peak; delta movement; delta level'], ...
    'no_feasible_rule','strict base SPS delta=0 with unresolved diagnostic');
report.summary = summary;
report.module4_0p456700 = table2struct(peakEvent);
report.module4_candidates = table2struct(peakCandidates);
report.four_cycle_transition = table2struct(transition);
report.sequential_counterfactual = sequentialSummary;
report.evidence_boundary = [ ...
    'The complete scan is one-step counterfactual and conditioned on the ' ...
    'recorded S6 state and outer phi plan. The four-cycle replay propagates ' ...
    'the coupled current state with recorded voltages, but it is not a ' ...
    'closed-loop switching simulation of E4.'];
report.output_directory = normalize_path(outputDir);
end

function row = empty_event_row()
copy = event_copy_fields();
row = struct();
for k = 1:numel(copy)
    row.(copy{k}) = 0.0;
end
row.feasible_delta_count = 0;
row.selected_delta_level = 0;
row.selected_peak_primary_A = 0.0;
row.selected_peak_secondary_A = 0.0;
row.selected_Pprimary_W = 0.0;
row.selected_Psecondary_W = 0.0;
row.delta_Pprimary_W = 0.0;
row.delta_Psecondary_W = 0.0;
row.power_trajectory_error_W = 0.0;
row.unresolved_violation = false;
row.substitution_applied = false;
end

function copy = event_copy_fields()
copy = {'decision_time_s','module','latch_time_s','phi_active_level', ...
    'phi_plan_level','Vpri_V','Vlv_V','IdcL_A','Isec_A', ...
    'boundary_IdcL_A','boundary_Isec_referred_A', ...
    'prefix_peak_primary_A','prefix_peak_secondary_A', ...
    'predicted_peak_primary_A','predicted_peak_secondary_A', ...
    'predicted_future_peak_primary_A','predicted_future_peak_secondary_A', ...
    'predicted_terminal_primary_A','predicted_terminal_secondary_A', ...
    'predicted_Pprimary_W','predicted_Psecondary_W', ...
    'actual_horizon_peak_primary_A','actual_horizon_peak_secondary_A', ...
    'actual_cycle_peak_primary_A','actual_cycle_peak_secondary_A', ...
    'actual_Pprimary_W','actual_Psecondary_W','primary_peak_error_A', ...
    'secondary_peak_error_A','actual_horizon_violation', ...
    'actual_cycle_violation','false_safe_horizon','false_safe_cycle'};
end

function row = empty_candidate_row()
row = struct('decision_time_s',0.0,'module',0,'phi_level',0.0, ...
    'delta_level',0.0,'Ipk_primary_A',0.0,'Ipk_secondary_A',0.0, ...
    'future_Ipk_primary_A',0.0,'future_Ipk_secondary_A',0.0, ...
    'terminal_primary_A',0.0,'terminal_secondary_A',0.0, ...
    'Pprimary_W',0.0,'Psecondary_W',0.0,'delta_Pprimary_W',0.0, ...
    'delta_Psecondary_W',0.0,'power_trajectory_error_W',0.0, ...
    'normalized_peak',0.0,'movement_level',0.0,'feasible',false, ...
    'selected',false);
end

function row = empty_transition_row()
row = struct('cycle',0,'boundary_time_s',0.0,'phi_level',0.0, ...
    'delta_level',0.0,'start_primary_A',0.0, ...
    'start_secondary_A',0.0,'end_primary_A',0.0, ...
    'end_secondary_A',0.0,'Ipk_primary_A',0.0, ...
    'Ipk_secondary_A',0.0,'primary_volt_second_state_sum',0.0, ...
    'secondary_volt_second_state_sum',0.0,'state_reset_jump_A',0.0);
end

function row = empty_sequential_event_row()
row = struct('decision_time_s',0.0,'module',0, ...
    'phi_active_level',0.0,'delta_active_level',0.0, ...
    'phi_plan_level',0.0,'selected_delta_level',0.0, ...
    'base_peak_primary_A',0.0,'base_peak_secondary_A',0.0, ...
    'selected_peak_primary_A',0.0,'selected_peak_secondary_A',0.0, ...
    'base_Pprimary_W',0.0,'base_Psecondary_W',0.0, ...
    'selected_Pprimary_W',0.0,'selected_Psecondary_W',0.0, ...
    'delta_Pprimary_W',0.0,'delta_Psecondary_W',0.0, ...
    'unresolved_violation',false);
end

function row = make_sequential_event(time,module,activePhi,activeDelta, ...
    planPhi,selectedDelta,basePeakPrimary,basePeakSecondary, ...
    selectedPeakPrimary,selectedPeakSecondary,basePPrimary, ...
    basePSecondary,selectedPPrimary,selectedPSecondary,unresolved)
row = empty_sequential_event_row();
row.decision_time_s = time;
row.module = module;
row.phi_active_level = activePhi;
row.delta_active_level = activeDelta;
row.phi_plan_level = planPhi;
row.selected_delta_level = selectedDelta;
row.base_peak_primary_A = basePeakPrimary;
row.base_peak_secondary_A = basePeakSecondary;
row.selected_peak_primary_A = selectedPeakPrimary;
row.selected_peak_secondary_A = selectedPeakSecondary;
row.base_Pprimary_W = basePPrimary;
row.base_Psecondary_W = basePSecondary;
row.selected_Pprimary_W = selectedPPrimary;
row.selected_Psecondary_W = selectedPSecondary;
row.delta_Pprimary_W = selectedPPrimary-basePPrimary;
row.delta_Psecondary_W = selectedPSecondary-basePSecondary;
row.unresolved_violation = unresolved;
end

function index = nearest_indices(sourceTime,targetTime)
index = round(interp1(sourceTime,(1:numel(sourceTime)).',targetTime, ...
    'nearest','extrap'));
assert(max(abs(sourceTime(index)-targetTime)) <= 0.1e-9, ...
    'V003:E4Audit:SampleAlignment','Requested trace sample is absent.');
end

function write_json(fileName,value)
fid = fopen(fileName,'wt');
assert(fid >= 0,'V003:E4Audit:Write','Cannot write %s.',fileName);
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
end

function value = normalize_path(value)
value = strrep(value,'\','/');
end
