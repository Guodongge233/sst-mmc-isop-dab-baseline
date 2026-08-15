function evidence = replay_v003_e29_dab_candidate_repair(repoRoot,caseId)
%REPLAY_V003_E29_DAB_CANDIDATE_REPAIR Replay the recorded collapse state.

if nargin < 1 || strlength(string(repoRoot)) == 0
    repoRoot = fileparts(fileparts(mfilename('fullpath')));
end
if nargin < 2 || strlength(string(caseId)) == 0
    caseId = 'E29_no_mvdc_repaired_no_preview_full_720uF';
end
caseId = char(string(caseId));
resultFile = fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '.mat']);
assert(isfile(resultFile),'V003:E29Replay:MissingResult', ...
    'Missing completed E29 result %s.',resultFile);

loaded = load(resultFile,'data','manifest');
trace = loaded.data.dabTrace;
targetTime = 0.408939;
[timeError,index] = min(abs(trace.time_s-targetTime));
assert(timeError <= 0.5e-6,'V003:E29Replay:TargetSample', ...
    'The recorded DAB trace has no sample at the failure timestamp.');

names = trace.Properties.VariableNames;
vpri = trace{index,startsWith(names,'Vpri_')};
idc = trace{index,startsWith(names,'IdcL_')};
isec = trace{index,startsWith(names,'Isec_')};
phi = trace{index,startsWith(names,'phi_')};
vlv = trace.Vlv_V(index);

module = 2;
fs = 20.0e3;
gateStep = 1.0e-6;
periodSteps = 50;
nps = 25.0/24.0;
leakage = 13.225347e-6;
seriesResistance = (5.0e-3+2.0e-3)+ ...
    nps*nps*(4.8e-3+2.0e-3);
phiQuantum = 2.0*pi*fs*gateStep;
activeLevel = round(phi(module)/phiQuantum);
candidateLevel = max(activeLevel+[-1 0 1],0);
sampleIndex = floor(trace.time_s(index)/gateStep+0.25);
carrierOffset = round((module-1)*periodSteps/24);
carrierSlot = sampleIndex+carrierOffset;

oldPeakPrimary = zeros(3,1);
oldPeakSecondary = zeros(3,1);
oldRecoveryPrimary = zeros(3,1);
oldRecoverySecondary = zeros(3,1);
oldTerminalPrimary = zeros(3,1);
oldTerminalSecondary = zeros(3,1);
newPeakPrimary = zeros(3,1);
newPeakSecondary = zeros(3,1);
newTerminalPrimary = zeros(3,1);
newTerminalSecondary = zeros(3,1);
for k = 1:3
    phiCandidate = candidateLevel(k)*phiQuantum;
    [oldPeakPrimary(k),oldPeakSecondary(k),~,~, ...
        oldRecoveryPrimary(k),oldRecoverySecondary(k), ...
        oldTerminalPrimary(k),oldTerminalSecondary(k)] = ...
        v003_dab_state_current_peak_core( ...
        idc(module),isec(module),vpri(module),vlv,phi(module), ...
        phiCandidate,nps,leakage,0.0,fs,carrierSlot,periodSteps, ...
        gateStep,0);
    [newPeakPrimary(k),newPeakSecondary(k),~,~,~,~, ...
        newTerminalPrimary(k),newTerminalSecondary(k)] = ...
        v003_dab_state_current_peak_core( ...
        idc(module),isec(module),vpri(module),vlv,phi(module), ...
        phiCandidate,nps,leakage,seriesResistance,fs,carrierSlot, ...
        periodSteps,gateStep,0);
end

action = ["down";"hold";"up"];
candidate_level = candidateLevel(:);
candidate_phi_rad = candidate_level*phiQuantum;
replay = table(action,candidate_level,candidate_phi_rad, ...
    oldPeakPrimary,oldPeakSecondary,oldRecoveryPrimary, ...
    oldRecoverySecondary,oldTerminalPrimary,oldTerminalSecondary, ...
    newPeakPrimary,newPeakSecondary,newTerminalPrimary, ...
    newTerminalSecondary);

outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'E29_full_failure_audit');
if ~isfolder(outDir)
    mkdir(outDir);
end
csvFile = fullfile(outDir,'E29_dab_candidate_replay.csv');
jsonFile = fullfile(outDir,'E29_dab_candidate_replay.json');
writetable(replay,csvFile);

audit = struct();
audit.schema = 'v003_e29_dab_candidate_replay_v1';
audit.case_id = caseId;
audit.controller_sha256_at_run = loaded.manifest.controller_sha256;
audit.no_additional_simulation = true;
audit.recorded_time_s = trace.time_s(index);
audit.module = module;
audit.Vlv_V = vlv;
audit.Vpri_V = vpri(module);
audit.IdcL_A = idc(module);
audit.Isec_A = isec(module);
audit.active_phi_rad = phi(module);
audit.active_level = activeLevel;
audit.equivalent_primary_series_resistance_ohm = seriesResistance;
audit.old_terminal_primary_action_span_A = ...
    max(oldTerminalPrimary)-min(oldTerminalPrimary);
audit.old_terminal_secondary_action_span_A = ...
    max(oldTerminalSecondary)-min(oldTerminalSecondary);
audit.new_terminal_primary_action_span_A = ...
    max(newTerminalPrimary)-min(newTerminalPrimary);
audit.new_terminal_secondary_action_span_A = ...
    max(newTerminalSecondary)-min(newTerminalSecondary);
audit.up_primary_peak_A = newPeakPrimary(3);
audit.up_secondary_peak_A = newPeakSecondary(3);
audit.up_primary_limit_A = 285.0;
audit.up_secondary_limit_A = 297.0;
audit.up_candidate_violates_current_limit = ...
    newPeakPrimary(3) > 285.0 || newPeakSecondary(3) > 297.0;
audit.repair_interpretation = [ ...
    'The ideal-L terminal current is action invariant at the recorded ' ...
    'state. Physical RL decay makes recovery action-sensitive; aggregate ' ...
    'per-module violation and Vpri bounds are separately unit tested.'];
write_json(jsonFile,audit);

evidence = struct('replay',replay,'audit',audit, ...
    'csv_file',csvFile,'json_file',jsonFile);
disp(replay);
end

function write_json(fileName,value)
fid = fopen(fileName,'wt');
assert(fid >= 0,'V003:E29Replay:Write','Cannot write %s.',fileName);
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
end
