function audit = audit_v003_e4_dynamic_rootcause()
%AUDIT_V003_E4_DYNAMIC_ROOTCAUSE Reconstruct the failed E4 DAB trajectory.
% This is an offline checkpoint audit. It never calls sim().

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
caseId = 'E4_ac2_eps_allocator_0p52s_520uF_fixed_forecast';
caseDir = fullfile(repoRoot,'results','repaired_v003',caseId);
checkpointFile = fullfile(caseDir,[caseId '_raw_checkpoint.mat']);
manifestFile = fullfile(caseDir,[caseId '_manifest.json']);
assert(isfile(checkpointFile),'V003:E4Audit:Checkpoint', ...
    'Missing E4 checkpoint: %s',checkpointFile);

loaded = load(checkpointFile,'out','values');
out = loaded.out;
values = loaded.values;
manifest = jsondecode(fileread(manifestFile));

[tDbg,dbg] = ts_matrix(out.log_DBG);
[t,Vpri] = ts_matrix(out.log_Vpri);
[~,Vlv] = ts_matrix(out.log_Vlv);
[~,IdcL] = ts_matrix(out.log_IdcL);
[~,Isec] = ts_matrix(out.log_IdcSec);
[~,IpriDc] = ts_matrix(out.log_IpriDcDab);
[~,IsecDc] = ts_matrix(out.log_IsecDcDab);
[dbgSample,uniqueDbgRows] = unique(round(tDbg/1.0e-6),'last');
dbg = dbg(uniqueDbgRows,:);
measurementSample = round(t/1.0e-6);
[matched,dbgRows] = ismember(measurementSample,dbgSample);
assert(all(matched),'V003:E4Audit:Timebase', ...
    'Every DAB measurement sample must have a final DBG evaluation.');
dbg = dbg(dbgRows,:);

dt = 1.0e-6;
fs = values.V001_fsDab;
periodSamples = round(1.0/(fs*dt));
moduleCount = size(Vpri,2);
primaryLimit = 1.20*sqrt(2.0)*140.0e3/833.0;
secondaryLimit = 1.20*sqrt(2.0)*140.0e3/800.0;
phiQuantum = 2.0*pi*fs*dt;

controlTime = dbg(:,137);
newDecision = [true;diff(controlTime) > 0.5*dt];
decisionRows = find(newDecision & controlTime >= 0.080-0.5*dt & ...
    controlTime <= 0.520+0.5*dt);
decisionRows = unique_decisions(decisionRows,controlTime);

module = 14;
records = repmat(empty_record(),numel(decisionRows),1);
candidateRows = table();
for index = 1:numel(decisionRows)
    row = decisionRows(index);
    decisionTime = controlTime(row);
    latchRow = next_latch_row(decisionTime,module,moduleCount, ...
        periodSamples,dt,numel(t));
    endRow = min(latchRow+periodSamples,numel(t));
    phiActiveLevel = round(dbg(row,112+module)/phiQuantum);
    deltaActiveLevel = round(dbg(row,256+module));
    phiPlanLevel = round(dbg(latchRow,112+module)/phiQuantum);
    deltaLatchedLevel = round(dbg(latchRow,256+module));

    [deltaSelected,predictedPrimaryPeak,predictedSecondaryPeak, ...
        predictedPrimaryPower,predictedSecondaryPower, ...
        basePrimaryPeak,baseSecondaryPeak,basePrimaryPower, ...
        baseSecondaryPower,baseViolation,feasibleCount,unresolved] = ...
        v003_dab_e4_fixed_phi_allocator_codegen(decisionTime,module, ...
        IdcL(row,module),Isec(row,module),Vpri(row,module),Vlv(row), ...
        phiActiveLevel,deltaActiveLevel,phiPlanLevel, ...
        values.V001_DAB_PHASE_SIGN,values.V001_DAB_SECONDARY_SHIFT, ...
        values.V001_DAB_PHI_BIAS,fs);

    actualPrimaryPeak = max(abs(IdcL(latchRow:endRow,module)));
    actualSecondaryPeak = max(abs(Isec(latchRow:endRow,module)));
    actualPrimaryPower = mean(Vpri(latchRow:endRow,module).* ...
        IpriDc(latchRow:endRow,module));
    actualSecondaryPower = mean(Vlv(latchRow:endRow).* ...
        IsecDc(latchRow:endRow,module));
    record = empty_record();
    record.sample_time_s = t(row);
    record.control_time_s = decisionTime;
    record.latch_time_s = t(latchRow);
    record.module = module;
    record.Vpri_V = Vpri(row,module);
    record.Vlv_V = Vlv(row);
    record.IdcL_A = IdcL(row,module);
    record.Isec_A = Isec(row,module);
    record.phi_active_level = phiActiveLevel;
    record.phi_plan_level = phiPlanLevel;
    record.delta_active_level = deltaActiveLevel;
    record.delta_selected_level = deltaSelected;
    record.delta_latched_level = deltaLatchedLevel;
    record.base_Ipk_primary_A = basePrimaryPeak;
    record.base_Ipk_secondary_A = baseSecondaryPeak;
    record.selected_Ipk_primary_A = predictedPrimaryPeak;
    record.selected_Ipk_secondary_A = predictedSecondaryPeak;
    record.actual_Ipk_primary_A = actualPrimaryPeak;
    record.actual_Ipk_secondary_A = actualSecondaryPeak;
    record.base_Ppri_W = basePrimaryPower;
    record.base_Psec_W = baseSecondaryPower;
    record.selected_Ppri_W = predictedPrimaryPower;
    record.selected_Psec_W = predictedSecondaryPower;
    record.actual_Ppri_W = actualPrimaryPower;
    record.actual_Psec_W = actualSecondaryPower;
    record.Pdab_ref_W = dbg(row,31);
    record.Pload_W = dbg(row,32);
    record.Pmodel_sps_active_W = dbg(row,40);
    record.Pprimary_measured_filter_W = dbg(row,45);
    record.Psecondary_measured_filter_W = dbg(row,48);
    record.primary_bias_W = dbg(row,45)-dbg(row,40);
    record.secondary_bias_W = dbg(row,48)-dbg(row,40);
    record.observed_substitution_count = dbg(row,281);
    record.observed_unresolved_count = dbg(row,282);
    record.base_violation = baseViolation;
    record.feasible_count = feasibleCount;
    record.substitution = double(baseViolation > 0.5 && deltaSelected > 0.5);
    record.unresolved = unresolved;
    record.predictor_error_primary_A = actualPrimaryPeak- ...
        predictedPrimaryPeak;
    record.predictor_error_secondary_A = actualSecondaryPeak- ...
        predictedSecondaryPeak;
    record.simultaneous_phi_delta_change = double( ...
        phiPlanLevel ~= phiActiveLevel && ...
        deltaSelected ~= deltaActiveLevel);
    records(index) = record;

    if should_capture_candidates(decisionTime)
        one = enumerate_candidates(decisionTime,module,row, ...
            phiActiveLevel,deltaActiveLevel,phiPlanLevel, ...
            IdcL,Isec,Vpri,Vlv,values,primaryLimit,secondaryLimit);
        one.event_control_time_s(:) = decisionTime;
        candidateRows = [candidateRows;one]; %#ok<AGROW>
    end
end
cycleTable = struct2table(records);
focus = cycleTable.control_time_s >= 0.455-0.5*dt & ...
    cycleTable.control_time_s <= 0.482+0.5*dt;
focusTable = cycleTable(focus,:);

eventTimes = identify_event_times(cycleTable,IdcL,Isec,t, ...
    primaryLimit,secondaryLimit);
candidateRows = capture_named_event_candidates(candidateRows,eventTimes, ...
    cycleTable,IdcL,Isec,Vpri,Vlv,values,primaryLimit,secondaryLimit);
candidateRows = unique(candidateRows,'rows','stable');

errorSummary = predictor_error_summary(cycleTable);
audit = build_audit(manifest,values,cycleTable,eventTimes,errorSummary, ...
    primaryLimit,secondaryLimit);

outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'E4_dynamic_rootcause_offline');
if ~exist(outDir,'dir')
    mkdir(outDir);
end
writetable(focusTable,fullfile(outDir,'E4_m14_0p455_0p482_cycles.csv'));
writetable(event_rows(cycleTable,eventTimes), ...
    fullfile(outDir,'E4_key_causal_events.csv'));
writetable(candidateRows,fullfile(outDir,'E4_key_event_candidates.csv'));
writetable(errorSummary,fullfile(outDir,'E4_predictor_error_summary.csv'));
write_json(fullfile(outDir,'E4_dynamic_rootcause_audit.json'),audit);
plot_rootcause(cycleTable,primaryLimit,secondaryLimit, ...
    fullfile(outDir,'E4_m14_dynamic_feedback.png'));

fprintf(['E4 audit: first substitution %.6f s, first unresolved %.6f s, ' ...
    'first actual primary exceed %.6f s, peak-cycle decision %.6f s.\n'], ...
    eventTimes.first_substitution_s,eventTimes.first_unresolved_s, ...
    eventTimes.first_actual_primary_exceed_s,eventTimes.peak_cycle_decision_s);
fprintf(['m14 decisions=%d, substitutions=%d, unresolved=%d, ' ...
    'simultaneous phi/delta changes=%d.\n'],height(cycleTable), ...
    sum(cycleTable.observed_substitution_count), ...
    sum(cycleTable.observed_unresolved_count), ...
    sum(cycleTable.simultaneous_phi_delta_change));
end

function rows = unique_decisions(rows,controlTime)
[~,keep] = unique(controlTime(rows),'stable');
rows = rows(keep);
end

function record = empty_record()
names = {'sample_time_s','control_time_s','latch_time_s','module', ...
    'Vpri_V','Vlv_V','IdcL_A','Isec_A','phi_active_level', ...
    'phi_plan_level','delta_active_level','delta_selected_level', ...
    'delta_latched_level','base_Ipk_primary_A','base_Ipk_secondary_A', ...
    'selected_Ipk_primary_A','selected_Ipk_secondary_A', ...
    'actual_Ipk_primary_A','actual_Ipk_secondary_A','base_Ppri_W', ...
    'base_Psec_W','selected_Ppri_W','selected_Psec_W','actual_Ppri_W', ...
    'actual_Psec_W','Pdab_ref_W','Pload_W','Pmodel_sps_active_W', ...
    'Pprimary_measured_filter_W','Psecondary_measured_filter_W', ...
    'primary_bias_W','secondary_bias_W','observed_substitution_count', ...
    'observed_unresolved_count','base_violation', ...
    'feasible_count','substitution','unresolved', ...
    'predictor_error_primary_A','predictor_error_secondary_A', ...
    'simultaneous_phi_delta_change'};
record = cell2struct(num2cell(nan(size(names))),names,2);
end

function row = next_latch_row(decisionTime,module,moduleCount, ...
    periodSamples,dt,rowCount)
sampleIndex = floor(decisionTime/dt+0.25);
offset = round((module-1)*periodSamples/moduleCount);
steps = mod(-(sampleIndex+offset),periodSamples);
latchSample = sampleIndex+steps;
row = min(max(latchSample+1,1),rowCount);
end

function capture = should_capture_candidates(decisionTime)
capture = abs(decisionTime-0.31355) < 0.25e-6 || ...
    abs(decisionTime-0.41545) < 0.25e-6 || ...
    abs(decisionTime-0.45595) < 0.25e-6 || ...
    abs(decisionTime-0.48175) < 0.25e-6;
end

function tableOut = enumerate_candidates(t,module,row,phiActive,deltaActive, ...
    phiPlan,IdcL,Isec,Vpri,Vlv,~,primaryLimit,secondaryLimit)
[boundaryPrimary,boundarySecondary,prefixPrimary,prefixSecondary] = ...
    v003_dab_eps_to_boundary_codegen(t,module,IdcL(row,module), ...
    Isec(row,module),Vpri(row,module),Vlv(row),phiActive,deltaActive);
[basePrimary,baseSecondary,basePpri,basePsec] = ...
    v003_dab_eps_cycle_e2_codegen(boundaryPrimary,boundarySecondary, ...
    prefixPrimary,prefixSecondary,Vpri(row,module),Vlv(row),phiPlan,0);
n = 13;
event_control_time_s = zeros(n,1);
delta_level = (0:2:24).';
phi_level = repmat(phiPlan,n,1);
Ipk_primary_A = zeros(n,1);
Ipk_secondary_A = zeros(n,1);
Ppri_W = zeros(n,1);
Psec_W = zeros(n,1);
power_error_W = zeros(n,1);
normalized_peak = zeros(n,1);
movement_level = zeros(n,1);
feasible = zeros(n,1);
for k = 1:n
    [Ipk_primary_A(k),Ipk_secondary_A(k),Ppri_W(k),Psec_W(k)] = ...
        v003_dab_eps_cycle_e2_codegen(boundaryPrimary, ...
        boundarySecondary,prefixPrimary,prefixSecondary, ...
        Vpri(row,module),Vlv(row),phiPlan,delta_level(k));
    power_error_W(k) = hypot(Ppri_W(k)-basePpri,Psec_W(k)-basePsec);
    normalized_peak(k) = max(Ipk_primary_A(k)/primaryLimit, ...
        Ipk_secondary_A(k)/secondaryLimit);
    movement_level(k) = abs(delta_level(k)-deltaActive);
    feasible(k) = Ipk_primary_A(k) <= primaryLimit && ...
        Ipk_secondary_A(k) <= secondaryLimit;
end
rank = lexicographic_rank(power_error_W,normalized_peak,movement_level, ...
    delta_level,feasible);
chosen = double(rank == 1 & feasible > 0.5);
if ~any(feasible)
    chosen = double(delta_level == 0);
end
base_Ipk_primary_A = repmat(basePrimary,n,1);
base_Ipk_secondary_A = repmat(baseSecondary,n,1);
base_Ppri_W = repmat(basePpri,n,1);
base_Psec_W = repmat(basePsec,n,1);
tableOut = table(event_control_time_s,phi_level,delta_level, ...
    Ipk_primary_A,Ipk_secondary_A,Ppri_W,Psec_W,power_error_W, ...
    normalized_peak,movement_level,feasible,rank,chosen, ...
    base_Ipk_primary_A,base_Ipk_secondary_A,base_Ppri_W,base_Psec_W);
end

function rank = lexicographic_rank(pError,nPeak,movement,delta,feasible)
n = numel(delta);
rank = nan(n,1);
indices = find(feasible > 0.5);
if isempty(indices)
    rank(delta == 0) = 1;
    return;
end
keys = [pError(indices),nPeak(indices),movement(indices),delta(indices)];
[~,order] = sortrows(keys,[1 2 3 4]);
rank(indices(order)) = (1:numel(indices)).';
end

function rows = capture_named_event_candidates(rows,eventTimes,cycleTable, ...
    IdcL,Isec,Vpri,Vlv,values,primaryLimit,secondaryLimit)
times = [eventTimes.first_substitution_s,eventTimes.first_unresolved_s, ...
    eventTimes.pre_first_actual_exceed_decision_s, ...
    eventTimes.peak_cycle_decision_s];
for k = 1:numel(times)
    if any(abs(rows.event_control_time_s-times(k)) < 0.25e-6)
        continue;
    end
    [~,index] = min(abs(cycleTable.control_time_s-times(k)));
    row = round(cycleTable.sample_time_s(index)/1.0e-6)+1;
    one = enumerate_candidates(cycleTable.control_time_s(index),14,row, ...
        cycleTable.phi_active_level(index), ...
        cycleTable.delta_active_level(index), ...
        cycleTable.phi_plan_level(index),IdcL,Isec,Vpri,Vlv,values, ...
        primaryLimit,secondaryLimit);
    one.event_control_time_s(:) = cycleTable.control_time_s(index);
    rows = [rows;one]; %#ok<AGROW>
end
end

function events = identify_event_times(cycles,IdcL,Isec,t,priLim,secLim)
events = struct();
events.first_substitution_s = first_time(cycles, ...
    cycles.observed_substitution_count > 0.5);
events.first_unresolved_s = first_time(cycles, ...
    cycles.observed_unresolved_count > 0.5);
priPeakByTime = max(abs(IdcL),[],2);
secPeakByTime = max(abs(Isec),[],2);
firstPri = find(priPeakByTime > priLim,1);
firstSec = find(secPeakByTime > secLim,1);
events.first_actual_primary_exceed_s = t(firstPri);
events.first_actual_secondary_exceed_s = t(firstSec);
[~,peakRow] = max(abs(IdcL(:,14)));
events.actual_primary_peak_s = t(peakRow);
events.pre_first_actual_exceed_decision_s = cycles.control_time_s( ...
    find(cycles.control_time_s <= t(firstPri),1,'last'));
events.peak_cycle_decision_s = cycles.control_time_s( ...
    find(cycles.latch_time_s <= t(peakRow),1,'last'));
end

function value = first_time(tableIn,mask)
index = find(mask,1);
if isempty(index)
    value = NaN;
else
    value = tableIn.control_time_s(index);
end
end

function out = event_rows(cycles,events)
names = fieldnames(events);
out = table();
for k = 1:numel(names)
    target = events.(names{k});
    if ~isfinite(target)
        continue;
    end
    [~,index] = min(abs(cycles.control_time_s-target));
    row = cycles(index,:);
    row.Properties.RowNames = {};
    row = addvars(row,string(names{k}),'Before',1, ...
        'NewVariableNames','event');
    out = [out;row]; %#ok<AGROW>
end
end

function summary = predictor_error_summary(cycles)
phiChanged = cycles.phi_plan_level ~= cycles.phi_active_level;
deltaChanged = cycles.delta_selected_level ~= cycles.delta_active_level;
category = strings(height(cycles),1);
category(~phiChanged & ~deltaChanged) = "held";
category(phiChanged & ~deltaChanged) = "phi_only";
category(~phiChanged & deltaChanged) = "delta_only";
category(phiChanged & deltaChanged) = "phi_and_delta";
groups = ["held";"phi_only";"delta_only";"phi_and_delta"];
count = zeros(4,1);
primary_mean_error_A = zeros(4,1);
primary_max_error_A = zeros(4,1);
secondary_mean_error_A = zeros(4,1);
secondary_max_error_A = zeros(4,1);
for k = 1:4
    mask = category == groups(k);
    count(k) = sum(mask);
    primary_mean_error_A(k) = mean(cycles.predictor_error_primary_A(mask));
    primary_max_error_A(k) = max(cycles.predictor_error_primary_A(mask));
    secondary_mean_error_A(k) = mean(cycles.predictor_error_secondary_A(mask));
    secondary_max_error_A(k) = max(cycles.predictor_error_secondary_A(mask));
end
summary = table(groups,count,primary_mean_error_A,primary_max_error_A, ...
    secondary_mean_error_A,secondary_max_error_A, ...
    'VariableNames',{'transition','count','primary_mean_error_A', ...
    'primary_max_error_A','secondary_mean_error_A', ...
    'secondary_max_error_A'});
end

function audit = build_audit(manifest,values,cycles,events,errorSummary, ...
    priLim,secLim)
audit = struct();
audit.schema = 'v003_e4_dynamic_rootcause_offline_v1';
audit.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
audit.source_case = manifest.case_config.id;
audit.source_model_sha256 = manifest.model_sha256;
audit.source_controller_sha256 = manifest.controller_sha256;
audit.switching_simulation_run = false;
audit.primary_limit_A = priLim;
audit.secondary_limit_A = secLim;
audit.phase_sign = values.V001_DAB_PHASE_SIGN;
audit.secondary_shift = values.V001_DAB_SECONDARY_SHIFT;
audit.phi_bias = values.V001_DAB_PHI_BIAS;
audit.module = 14;
audit.decision_count = height(cycles);
audit.substitution_count = sum(cycles.observed_substitution_count);
audit.unresolved_count = sum(cycles.observed_unresolved_count);
audit.simultaneous_phi_delta_change_count = ...
    sum(cycles.simultaneous_phi_delta_change);
audit.events = events;
audit.max_actual_primary_A = max(cycles.actual_Ipk_primary_A);
audit.max_actual_secondary_A = max(cycles.actual_Ipk_secondary_A);
audit.max_primary_underprediction_A = ...
    max(cycles.predictor_error_primary_A);
audit.max_secondary_underprediction_A = ...
    max(cycles.predictor_error_secondary_A);
audit.final_delta_level = cycles.delta_latched_level(end);
audit.predictor_error_by_transition = table2struct(errorSummary);
audit.evidence_scope = struct( ...
    'aggregate_action_counts','exact final DBG281/DBG282 per decision', ...
    'module14_candidate_replay',[ ...
    'final-recorded-sample-conditioned one-step replay; repeated chart ' ...
    'calls at one timestamp overwrite the first-call DBG state'], ...
    'closed_loop_claim',false);
audit.hypothesis = struct( ...
    'outer_power_model','dab_power_sps(phi) ignores active delta', ...
    'actual_gate_model','dab_eps_gates(phi,delta)', ...
    'consequence',['measured bias corrects only the previous waveform; ' ...
    'a new fixed-phi delta changes power after the outer SPS choice, so ' ...
    'the next outer decision can increase phi while the allocator expands delta'], ...
    'classification','model inconsistency followed by empty feasible sets');
end

function plot_rootcause(cycles,priLim,secLim,path)
mask = cycles.control_time_s >= 0.455 & cycles.control_time_s <= 0.482;
x = cycles(mask,:);
figure('Visible','off','Color','w','Position',[100 100 1200 850]);
tiledlayout(3,1,'TileSpacing','compact','Padding','compact');
nexttile;
stairs(x.control_time_s,x.phi_plan_level,'LineWidth',1.2); hold on;
stairs(x.control_time_s,x.delta_selected_level,'LineWidth',1.2);
ylabel('level'); legend('phi plan','delta selected','Location','best'); grid on;
nexttile;
plot(x.control_time_s,x.actual_Ipk_primary_A,'LineWidth',1.2); hold on;
plot(x.control_time_s,x.selected_Ipk_primary_A,'LineWidth',1.2);
yline(priLim,'--');
plot(x.control_time_s,x.actual_Ipk_secondary_A,'LineWidth',1.2);
plot(x.control_time_s,x.selected_Ipk_secondary_A,'LineWidth',1.2);
yline(secLim,'--'); ylabel('current peak (A)'); grid on;
legend('IdcL actual','IdcL predicted','IdcL limit', ...
    'Isec actual','Isec predicted','Isec limit','Location','best');
nexttile;
plot(x.control_time_s,x.base_Ppri_W/1e3,'LineWidth',1.2); hold on;
plot(x.control_time_s,x.selected_Ppri_W/1e3,'LineWidth',1.2);
plot(x.control_time_s,x.actual_Ppri_W/1e3,'LineWidth',1.2);
ylabel('module Ppri (kW)'); xlabel('time (s)'); grid on;
legend('SPS base','EPS selected','actual cycle','Location','best');
exportgraphics(gcf,path,'Resolution',160);
close(gcf);
end

function [t,data] = ts_matrix(signal)
t = signal.Time(:);
data = signal.Data;
if ndims(data) == 3 && size(data,3) == numel(t)
    data = squeeze(data(:,1,:)).';
elseif isvector(data)
    data = data(:);
else
    data = reshape(data,numel(t),[]);
end
end

function write_json(path,value)
textValue = jsonencode(value,'PrettyPrint',true);
fid = fopen(path,'w');
assert(fid >= 0,'V003:E4Audit:JsonOpen','Cannot write %s.',path);
cleanup = onCleanup(@() fclose(fid));
fwrite(fid,textValue,'char');
clear cleanup
end
