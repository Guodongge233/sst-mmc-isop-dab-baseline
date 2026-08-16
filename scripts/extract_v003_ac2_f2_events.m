function report = extract_v003_ac2_f2_events()
%EXTRACT_V003_AC2_F2_EVENTS Extract exact F2 events from the raw checkpoint.

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
addpath(genpath(repoRoot));
caseId = 'F2_ac2_fbsm_slew_200kW_full_720uF_fixed_forecast';
caseDir = fullfile(repoRoot,'results','repaired_v003',caseId);
checkpointFile = fullfile(caseDir,[caseId '_raw_checkpoint.mat']);
saved = load(checkpointFile,'out');
out = saved.out;

armNames = {'log_iAP','log_iAL','log_iBP','log_iBL','log_iCP','log_iCL'};
armLabels = {'iAP','iAL','iBP','iBL','iCP','iCL'};
[tArm,firstArm] = v003_logged_signal(out,armNames{1});
arm = zeros(numel(tArm),numel(armNames));
arm(:,1) = firstArm;
for k = 2:numel(armNames)
    [tk,xk] = v003_logged_signal(out,armNames{k});
    assert(isequal(tArm,tk),'V003:Ac2Minimal:F2ArmTime', ...
        'Raw arm-current time bases differ.');
    arm(:,k) = xk;
end
armEnvelope = max(abs(arm),[],2);
[peakA,peakIndex] = max(armEnvelope);
[~,peakArmIndex] = max(abs(arm(peakIndex,:)));
peakTime = tArm(peakIndex);
common = 0.5*(arm(:,[1 3 5])+arm(:,[2 4 6]));
differential = arm(:,[2 4 6])-arm(:,[1 3 5]);

originalWindow = tArm >= 0.28 & tArm <= 0.32;
originalIndex = find(originalWindow);
[originalPeakA,originalLocal] = max(armEnvelope(originalWindow));
originalIndex = originalIndex(originalLocal);

[tDbg,dbg] = v003_logged_signal(out,'log_DBG');
limits = v003_constraint_config();
task = tDbg >= 0.22;
taskIndex = find(task);
[fbsmMinV,minLocal] = min(dbg(task,11));
minIndex = taskIndex(minLocal);
[fbsmMaxV,maxLocal] = max(dbg(task,10));
maxIndex = taskIndex(maxLocal);
firstLow = find(task & dbg(:,11) < limits.Vcap_min_V,1);
firstHigh = find(task & dbg(:,10) > limits.Vcap_max_V,1);
[~,dbgPeakIndex] = min(abs(tDbg-peakTime));

[tIdcL,idcL] = v003_logged_signal(out,'log_IdcL');
idcEnvelope = max(abs(idcL),[],2);
[idcPeakA,idcPeakIndex] = max(idcEnvelope);
[~,idcPeakModule] = max(abs(idcL(idcPeakIndex,:)));

window = tArm >= peakTime-250.0e-6 & tArm <= peakTime+250.0e-6;
peakTable = table(tArm(window),arm(window,1),arm(window,2), ...
    arm(window,3),arm(window,4),arm(window,5),arm(window,6), ...
    common(window,1),common(window,2),common(window,3), ...
    differential(window,1),differential(window,2), ...
    differential(window,3),armEnvelope(window), ...
    'VariableNames',{'time_s','iAP_A','iAL_A','iBP_A','iBL_A', ...
    'iCP_A','iCL_A','iCommonA_A','iCommonB_A','iCommonC_A', ...
    'iDifferentialA_A','iDifferentialB_A','iDifferentialC_A', ...
    'arm_envelope_A'});
writetable(peakTable,fullfile(caseDir,[caseId '_exact_peak_trace.csv']));

dabWindow = tIdcL >= tIdcL(idcPeakIndex)-250.0e-6 & ...
    tIdcL <= tIdcL(idcPeakIndex)+250.0e-6;
dabTable = array2table([tIdcL(dabWindow),idcL(dabWindow,:), ...
    idcEnvelope(dabWindow)]);
dabNames = [{'time_s'}, ...
    cellstr(compose('IdcL_%02d_A',1:size(idcL,2))), ...
    {'IdcL_envelope_A'}];
dabTable.Properties.VariableNames = dabNames;
writetable(dabTable,fullfile(caseDir,[caseId '_exact_dab_peak_trace.csv']));

report = struct();
report.schema = 'v003_ac2_f2_exact_events_v1';
report.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
report.source_checkpoint = strrep(checkpointFile,'\','/');
report.dynamic_simulation_run = false;
report.raw_arm_peak_A = peakA;
report.raw_arm_peak_time_s = peakTime;
report.peak_arm = armLabels{peakArmIndex};
report.peak_arm_currents_A = arm(peakIndex,:);
report.peak_common_currents_A = common(peakIndex,:);
report.peak_differential_currents_A = differential(peakIndex,:);
report.peak_fbsm_target_J = dbg(dbgPeakIndex,65);
report.peak_fbsm_min_V = dbg(dbgPeakIndex,11);
report.peak_fbsm_max_V = dbg(dbgPeakIndex,10);
report.peak_grid_command_W = dbg(dbgPeakIndex,69);
report.peak_grid_true_W = dbg(dbgPeakIndex,88);
report.original_window_peak_A = originalPeakA;
report.original_window_peak_time_s = tArm(originalIndex);
report.fbsm_min_V = fbsmMinV;
report.fbsm_min_time_s = tDbg(minIndex);
report.fbsm_max_V = fbsmMaxV;
report.fbsm_max_time_s = tDbg(maxIndex);
report.first_fbsm_low_violation_s = tDbg(firstLow);
report.first_fbsm_high_violation_s = tDbg(firstHigh);
report.DAB_primary_peak_A = idcPeakA;
report.DAB_primary_peak_time_s = tIdcL(idcPeakIndex);
report.DAB_primary_peak_module = idcPeakModule;

jsonFile = fullfile(caseDir,[caseId '_exact_events.json']);
fid = fopen(jsonFile,'w');
assert(fid >= 0,'V003:Ac2Minimal:F2EventJson', ...
    'Cannot open F2 event JSON.');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(report,'PrettyPrint',true));
clear cleanup
disp(report);
end
