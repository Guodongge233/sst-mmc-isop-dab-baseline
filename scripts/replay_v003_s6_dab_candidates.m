function report = replay_v003_s6_dab_candidates(checkpointFile,outputDir)
%REPLAY_V003_S6_DAB_CANDIDATES Replay the S6 peak without a model run.

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
addpath(genpath(repoRoot));
caseId = 'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast';
caseDir = fullfile(repoRoot,'results','repaired_v003',caseId);
if nargin < 1 || strlength(string(checkpointFile)) == 0
    checkpointFile = fullfile(caseDir,[caseId '_raw_checkpoint.mat']);
end
if nargin < 2 || strlength(string(outputDir)) == 0
    outputDir = caseDir;
end
checkpointFile = char(string(checkpointFile));
outputDir = char(string(outputDir));
loaded = load(checkpointFile,'out','values','plant','caseConfig');
out = loaded.out;
windowStart = 0.452;
windowEnd = 0.461;

[tDbg,dbg] = v003_logged_signal(out,'log_DBG');
[tVpri,vpri] = v003_logged_signal(out,'log_Vpri');
[tIdcL,idcL] = v003_logged_signal(out,'log_IdcL');
[tIsec,iSec] = v003_logged_signal(out,'log_IdcSec');
parameters = replay_parameters(loaded.values,loaded.plant);
phiQuantum = 2.0*pi*parameters.fs_Hz*parameters.gateTimeStep_s;

primaryWindow = find(tIdcL >= windowStart & tIdcL <= windowEnd);
[primaryPeakA,linearPeak] = max(abs(idcL(primaryWindow,:)),[],'all','linear');
[peakRowLocal,peakModule] = ind2sub( ...
    [numel(primaryWindow),size(idcL,2)],linearPeak);
peakRow = primaryWindow(peakRowLocal);
peakTime = tIdcL(peakRow);
activeLevel = round(dbg(:,112+peakModule)/phiQuantum);
latchRows = find([false; diff(activeLevel) ~= 0] & tDbg <= peakTime & ...
    tDbg >= windowStart);
latchRow = latchRows(end);
latchTime = tDbg(latchRow);
decisionRows = find(tDbg <= latchTime & ...
    abs(tDbg-dbg(:,137)) <= 0.25*parameters.gateTimeStep_s);
decisionRow = decisionRows(end);
decisionTime = tDbg(decisionRow);
preDecisionRow = decisionRow-1;

snapshot = struct();
snapshot.time_s = decisionTime;
snapshot.Vpri_V = sample_at(tVpri,vpri,decisionTime);
snapshot.Vlv_V = dbg(decisionRow,138);
snapshot.IdcL_A = sample_at(tIdcL,idcL,decisionTime);
snapshot.Isec_A = sample_at(tIsec,iSec,decisionTime);
snapshot.phiActive_rad = dbg(preDecisionRow,113:136);
snapshot.phiNext_rad = snapshot.phiActive_rad;
snapshot.pMeasuredPrimary_W = dbg(preDecisionRow,45);
snapshot.pMeasuredSecondary_W = dbg(preDecisionRow,48);
snapshot.ILoad_A = dbg(decisionRow,15);

[candidates,detail] = ...
    v003_dab_sps_candidate_replay_core(snapshot,parameters);
summary = module_window_summary(tDbg,dbg,tVpri,vpri,tIdcL,idcL, ...
    tIsec,iSec,windowStart,windowEnd,snapshot,detail,parameters);
chosen = candidates(candidates.chosen,:);
decisionPrediction = chosen.Ipk_steady_A;
decisionError = primaryPeakA-decisionPrediction;
decisionErrorPct = 100.0*decisionError/primaryPeakA;

candidateFile = fullfile(outputDir, ...
    'S6_sps_candidate_replay_peak_decision.csv');
summaryFile = fullfile(outputDir, ...
    'S6_sps_candidate_replay_module_summary.csv');
reportFile = fullfile(outputDir,'S6_sps_candidate_replay_report.json');
writetable(candidates,candidateFile);
writetable(summary,summaryFile);

report = struct();
report.schema = 'v003_s6_sps_candidate_replay_v1';
report.case_id = caseId;
report.source_checkpoint = normalize_path(checkpointFile);
report.source_window_s = [windowStart windowEnd];
report.dynamic_simulation_run = false;
report.raw_cycle_csv_used = false;
report.peak_module = peakModule;
report.decision_time_s = decisionTime;
report.latch_time_s = latchTime;
report.peak_time_s = peakTime;
report.decision_to_latch_us = 1.0e6*(latchTime-decisionTime);
report.latch_to_peak_us = 1.0e6*(peakTime-latchTime);
report.level_before = activeLevel(latchRow-1);
report.level_after = activeLevel(latchRow);
report.primary_actual_peak_A = primaryPeakA;
report.primary_steady_prediction_at_decision_A = decisionPrediction;
report.primary_underprediction_A = decisionError;
report.primary_underprediction_pct_actual = decisionErrorPct;
report.recomputed_chosen_cost = chosen.total_cost;
report.production_dbg60_logged_at_decision = dbg(decisionRow,60);
report.production_dbg60_semantics = [ ...
    'The logged value may reflect a repeated same-time algebraic call. ' ...
    'The replay recomputes all 49 candidates at the DBG137 decision edge.'];
report.phi_next_semantics = [ ...
    'phiNext_rad is the held pre-decision selection state; ' ...
    'phi_selected_rad is the newly selected state awaiting module latch.'];
report.state_corrected_prediction = 'not_available';
report.snapshot = snapshot;
report.parameters = parameters;
report.selection = detail;
report.chosen_candidate = table2struct(chosen);
report.candidate_csv = normalize_path(candidateFile);
report.module_summary_csv = normalize_path(summaryFile);
write_json(reportFile,report);
report.report_json = normalize_path(reportFile);
disp(report);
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
end

function summary = module_window_summary(tDbg,dbg,tVpri,vpri,tIdcL,idcL, ...
    tIsec,iSec,windowStart,windowEnd,snapshot,detail,parameters)
N = size(idcL,2);
module = (1:N).';
decision_Vpri_V = snapshot.Vpri_V(:);
decision_IdcL_A = snapshot.IdcL_A(:);
decision_Isec_A = snapshot.Isec_A(:);
decision_phi_active_rad = snapshot.phiActive_rad(:);
decision_phi_next_held_rad = snapshot.phiNext_rad(:);
decision_current_level = detail.level_current(:);
selected_phi_rad = detail.phi_selected_rad(:);
selected_level = round(selected_phi_rad/detail.phi_quantum_rad);
actual_primary_peak_A = zeros(N,1);
actual_primary_peak_time_s = zeros(N,1);
actual_secondary_peak_A = zeros(N,1);
actual_secondary_peak_time_s = zeros(N,1);
max_primary_steady_prediction_A = zeros(N,1);
max_primary_prediction_time_s = zeros(N,1);
max_secondary_steady_prediction_A = zeros(N,1);

primaryWindow = find(tIdcL >= windowStart & tIdcL <= windowEnd);
secondaryWindow = find(tIsec >= windowStart & tIsec <= windowEnd);
dbgWindow = find(tDbg >= windowStart & tDbg <= windowEnd);
tReplay = tDbg(dbgWindow);
vpriReplay = interp1(tVpri,vpri,tReplay,'nearest','extrap');
samplesPerPeriod = max(round(1.0/(parameters.fs_Hz* ...
    parameters.gateTimeStep_s)),4.0);
for index = 1:N
    [actual_primary_peak_A(index),localPrimary] = ...
        max(abs(idcL(primaryWindow,index)));
    actual_primary_peak_time_s(index) = tIdcL(primaryWindow(localPrimary));
    [actual_secondary_peak_A(index),localSecondary] = ...
        max(abs(iSec(secondaryWindow,index)));
    actual_secondary_peak_time_s(index) = ...
        tIsec(secondaryWindow(localSecondary));
    sampleIndex = floor(tReplay/parameters.gateTimeStep_s+0.25);
    carrierOffset = round((double(index)-1.0)*samplesPerPeriod/double(N));
    cycleIndex = floor((sampleIndex+carrierOffset)/samplesPerPeriod);
    cycleRows = [1; find(diff(cycleIndex) > 0)+1];
    predicted = zeros(numel(cycleRows),1);
    for cycle = 1:numel(cycleRows)
        row = cycleRows(cycle);
        phi = dbg(dbgWindow(row),112+index);
        vLv = dbg(dbgWindow(row),138);
        predicted(cycle) = sps_current_peak(phi,vpriReplay(row,index), ...
            vLv,parameters.nPriSec,parameters.Lsigma_H,parameters.fs_Hz);
        if abs(phi) > 0.5*detail.phi_quantum_rad
            edgeFloor = (abs(vpriReplay(row,index))+ ...
                abs(parameters.nPriSec*vLv))*parameters.gateTimeStep_s/ ...
                max(parameters.Lsigma_H,1.0e-9);
            predicted(cycle) = max(predicted(cycle),edgeFloor);
        end
    end
    [max_primary_steady_prediction_A(index),maxPredictionRow] = ...
        max(predicted);
    max_primary_prediction_time_s(index) = tReplay(cycleRows(maxPredictionRow));
    max_secondary_steady_prediction_A(index) = parameters.nPriSec* ...
        max_primary_steady_prediction_A(index);
end
primary_prediction_error_A = actual_primary_peak_A- ...
    max_primary_steady_prediction_A;
primary_prediction_error_pct_actual = 100.0*primary_prediction_error_A./ ...
    actual_primary_peak_A;
Ipk_state_corrected_A = nan(N,1);
state_corrected_status = repmat("not_available",N,1);
summary = table(module,decision_Vpri_V,decision_IdcL_A,decision_Isec_A, ...
    decision_phi_active_rad,decision_phi_next_held_rad, ...
    decision_current_level,selected_phi_rad,selected_level, ...
    actual_primary_peak_A,actual_primary_peak_time_s, ...
    max_primary_steady_prediction_A,max_primary_prediction_time_s, ...
    primary_prediction_error_A,primary_prediction_error_pct_actual, ...
    actual_secondary_peak_A,actual_secondary_peak_time_s, ...
    max_secondary_steady_prediction_A,Ipk_state_corrected_A, ...
    state_corrected_status);
end

function row = sample_at(time,data,target)
[~,index] = min(abs(time-target));
row = data(index,:);
end

function peak = sps_current_peak(phi,vPri,vLv,nps,Lsigma,fs)
vp = max(abs(vPri),10.0);
vs = max(abs(nps*vLv),10.0);
delta = min(abs(phi),0.499*pi);
omegaL = max(2.0*pi*fs*Lsigma,1.0e-9);
halfCycleDelta = (vp*pi+vs*(2.0*delta-pi))/omegaL;
iPrimaryEdge = -0.5*halfCycleDelta;
iShiftedEdge = iPrimaryEdge+(vp+vs)*delta/omegaL;
peak = max(abs(iPrimaryEdge),abs(iShiftedEdge));
end

function write_json(fileName,value)
fid = fopen(fileName,'w');
assert(fid >= 0,'V003:S6Replay:Json','Cannot open replay JSON.');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
clear cleanup
end

function value = normalize_path(value)
value = strrep(value,'\','/');
end
