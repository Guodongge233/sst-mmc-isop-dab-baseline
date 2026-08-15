function report = extract_v003_ac2_f1_peak()
%EXTRACT_V003_AC2_F1_PEAK Extract the exact F1 event without another run.

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
addpath(genpath(repoRoot));
caseId = 'F1_ac2_fbsm_slew_250kW_full_720uF';
caseDir = fullfile(repoRoot,'results','repaired_v003',caseId);
checkpointFile = fullfile(caseDir,[caseId '_raw_checkpoint.mat']);
saved = load(checkpointFile,'out');
out = saved.out;

armNames = {'log_iAP','log_iAL','log_iBP','log_iBL','log_iCP','log_iCL'};
armLabels = {'iAP','iAL','iBP','iBL','iCP','iCL'};
arm = [];
tArm = [];
for k = 1:numel(armNames)
    [tk,xk] = v003_logged_signal(out,armNames{k});
    if k == 1
        tArm = tk;
        arm = zeros(numel(tk),numel(armNames));
    else
        assert(isequal(tArm,tk),'V003:Ac2Minimal:ArmTime', ...
            'Raw arm-current time bases differ.');
    end
    arm(:,k) = xk;
end
armEnvelope = max(abs(arm),[],2);
[peakA,peakIndex] = max(armEnvelope);
[~,peakArmIndex] = max(abs(arm(peakIndex,:)));
peakTime = tArm(peakIndex);
common = 0.5*(arm(:,[1 3 5])+arm(:,[2 4 6]));
differential = arm(:,[2 4 6])-arm(:,[1 3 5]);

[tDbg,dbg] = v003_logged_signal(out,'log_DBG');
[~,dbgIndex] = min(abs(tDbg-peakTime));
dbgAtPeak = dbg(dbgIndex,:);
prior = tDbg >= peakTime-30e-3 & tDbg <= peakTime;
priorTime = tDbg(prior);
priorFbsm = dbg(prior,65);
positiveRate = diff(priorFbsm)./diff(priorTime);
[maxPositiveRate,rateIndex] = max(positiveRate);

window = tArm >= peakTime-250e-6 & tArm <= peakTime+250e-6;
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

targetUse = tDbg >= 0.27 & tDbg <= 0.32;
targetIndex = find(targetUse);
keep = unique(round(linspace(1,numel(targetIndex),min(2500, ...
    numel(targetIndex)))));
targetIndex = targetIndex(keep);
targetTable = table(tDbg(targetIndex),dbg(targetIndex,54), ...
    dbg(targetIndex,57),dbg(targetIndex,65),dbg(targetIndex,30), ...
    dbg(targetIndex,88),dbg(targetIndex,236),dbg(targetIndex,243), ...
    dbg(targetIndex,188), ...
    'VariableNames',{'time_s','forecast_long_W','reserve_total_J', ...
    'reserve_fbsm_J','P_mmc_command_W','P_ac_true_W','P_load_W', ...
    'MVDC_V','arm_voltage_mismatch_V'});
writetable(targetTable,fullfile(caseDir,[caseId '_peak_target_trace.csv']));

eventCount = 12;
eventRows = repmat(event_row_template(),eventCount,1);
searchEnvelope = armEnvelope;
for eventIndex = 1:eventCount
    [eventPeak,eventSample] = max(searchEnvelope);
    [~,eventArmIndex] = max(abs(arm(eventSample,:)));
    [~,eventDbgIndex] = min(abs(tDbg-tArm(eventSample)));
    eventRows(eventIndex).rank = eventIndex;
    eventRows(eventIndex).time_s = tArm(eventSample);
    eventRows(eventIndex).peak_A = eventPeak;
    eventRows(eventIndex).peak_arm = string(armLabels{eventArmIndex});
    eventRows(eventIndex).common_A = common(eventSample,ceil(eventArmIndex/2));
    eventRows(eventIndex).differential_A = ...
        differential(eventSample,ceil(eventArmIndex/2));
    eventRows(eventIndex).load_power_W = dbg(eventDbgIndex,236);
    eventRows(eventIndex).grid_power_W = dbg(eventDbgIndex,88);
    eventRows(eventIndex).reserve_fbsm_J = dbg(eventDbgIndex,65);
    eventRows(eventIndex).arm_voltage_mismatch_V = dbg(eventDbgIndex,188);
    exclude = abs(tArm-tArm(eventSample)) <= 2.0e-3;
    searchEnvelope(exclude) = -inf;
end
eventTable = struct2table(eventRows);
writetable(eventTable,fullfile(caseDir, ...
    [caseId '_independent_raw_peaks.csv']));

report = struct();
report.schema = 'v003_ac2_f1_exact_peak_v1';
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
report.nearest_debug_time_s = tDbg(dbgIndex);
report.load_power_W = dbgAtPeak(236);
report.grid_power_W = dbgAtPeak(88);
report.reserve_total_J = dbgAtPeak(57);
report.reserve_fbsm_J = dbgAtPeak(65);
report.reserve_vpri_J = dbgAtPeak(57)-dbgAtPeak(64)-dbgAtPeak(65);
report.circulating_currents_A = dbgAtPeak(73:75);
report.common_current_reference_max_A = dbgAtPeak(19);
report.arm_voltage_mismatch_V = dbgAtPeak(188);
report.inserted_module_counts = dbgAtPeak(97:102);
report.max_positive_fbsm_target_rate_W = maxPositiveRate;
report.max_positive_rate_start_s = priorTime(rateIndex);
report.max_positive_rate_end_s = priorTime(rateIndex+1);
report.charge_limit_W = 250.0e3;
report.charge_limiter_rate_consistent = maxPositiveRate <= 250.0e3+1.0;
report.next_independent_peak_A = eventRows(2).peak_A;
report.peak_is_isolated = eventRows(2).peak_A < 0.80*peakA;

jsonFile = fullfile(caseDir,[caseId '_exact_peak.json']);
fid = fopen(jsonFile,'w');
assert(fid >= 0,'V003:Ac2Minimal:PeakJson','Cannot open peak JSON.');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(report,'PrettyPrint',true));
clear cleanup
disp(report);
end

function row = event_row_template()
row = struct('rank',0,'time_s',0.0,'peak_A',0.0,'peak_arm',"", ...
    'common_A',0.0,'differential_A',0.0,'load_power_W',0.0, ...
    'grid_power_W',0.0,'reserve_fbsm_J',0.0, ...
    'arm_voltage_mismatch_V',0.0);
end
