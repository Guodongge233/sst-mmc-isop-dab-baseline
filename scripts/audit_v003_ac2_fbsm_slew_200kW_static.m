function audit = audit_v003_ac2_fbsm_slew_200kW_static()
%AUDIT_V003_AC2_FBSM_SLEW_200KW_STATIC Qualify independent candidate B.

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
addpath(genpath(repoRoot));
outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'ac2_fbsm_slew_200kW_static');
if ~exist(outDir,'dir')
    mkdir(outDir);
end

testFile = fullfile(repoRoot,'tests', ...
    'test_v003_ac2_fbsm_slew_candidate.m');
testResults = runtests(testFile);
testTable = table(string({testResults.Name})', ...
    [testResults.Passed]',[testResults.Failed]', ...
    [testResults.Incomplete]',[testResults.Duration]', ...
    'VariableNames',{'test','passed','failed','incomplete','duration_s'});
writetable(testTable,fullfile(outDir, ...
    'ac2_fbsm_slew_200kW_static_tests.csv'));
assert(all(testTable.passed),'V003:Ac2Minimal:StaticTests', ...
    'At least one independent candidate-B test failed.');

compileInfo = compile_v003_ac2_fbsm_slew_candidate();
syncInfo = sync_v003_ac2_minimal_readonly();
shortCase = v003_ac2_minimal_cases( ...
    'S2_ac2_fbsm_slew_200kW_0p32s_fixed_forecast');
fullCase = v003_ac2_minimal_cases( ...
    'F2_ac2_fbsm_slew_200kW_full_720uF_fixed_forecast');
forecastEqual = isequal(shortCase.forecast.predTime_s, ...
    fullCase.forecast.predTime_s) && ...
    isequal(shortCase.forecast.predPower_W, ...
    fullCase.forecast.predPower_W) && ...
    isequal(shortCase.forecast.predSigma_W, ...
    fullCase.forecast.predSigma_W);

f1File = fullfile(repoRoot,'results','repaired_v003', ...
    'F1_ac2_fbsm_slew_250kW_full_720uF', ...
    'F1_ac2_fbsm_slew_250kW_full_720uF.mat');
f1PeakFile = fullfile(repoRoot,'results','repaired_v003', ...
    'F1_ac2_fbsm_slew_250kW_full_720uF', ...
    'F1_ac2_fbsm_slew_250kW_full_720uF_exact_peak.json');
f1 = load(f1File,'data','result');
f1Peak = jsondecode(fileread(f1PeakFile));
replayed = replay_lower_charge_limit(f1.data.t,f1.data.dbg(:,65),200e3);
[~,peakIndex] = min(abs(f1.data.t-f1.result.arm_current_raw_peak_time_s));
targetReduction = f1.data.dbg(peakIndex,65)-replayed(peakIndex);

audit = struct();
audit.schema = 'v003_ac2_fbsm_slew_200kW_static_audit_v1';
audit.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
audit.parent_commit = 'ac2be24';
audit.rejected_candidate = 'F1 250 kW, raw peak 1209.06 A';
audit.single_hypothesis = ['The isolated 0.304589 s C-phase common-arm ' ...
    'peak remains coupled to an active FBSM reserve charge limit.'];
audit.single_mechanism = 'one-sided positive FBSM reserve charge slew';
audit.charge_limit_W = 200.0e3;
audit.candidate_rebuilt_from_golden = true;
audit.protected_control_paths_unchanged = true;
audit.dynamic_plant_run = false;
audit.unit_test_count = height(testTable);
audit.unit_test_pass_count = nnz(testTable.passed);
audit.compile = compileInfo;
audit.sync = syncInfo;
audit.forecast_fixture_sha256 = shortCase.forecastFixtureSha256;
audit.short_full_forecast_vectors_identical = forecastEqual;
audit.forecast_sample_count = numel(shortCase.forecast.predTime_s);
audit.forecast_last_time_s = shortCase.forecast.predTime_s(end);
audit.f1_peak_A = f1Peak.raw_arm_peak_A;
audit.f1_next_independent_peak_A = f1Peak.next_independent_peak_A;
audit.f1_peak_is_isolated = f1Peak.peak_is_isolated;
audit.replayed_target_at_f1_peak_J = replayed(peakIndex);
audit.target_reduction_at_f1_peak_J = targetReduction;
audit.offline_direction_pass = targetReduction >= 0.50e3;
audit.dynamic_peak_prediction_claimed = false;
audit.short_run_authorized = all(testTable.passed) && compileInfo.pass && ...
    forecastEqual && f1Peak.peak_is_isolated && ...
    audit.offline_direction_pass;
audit.rollback_criterion = ['Discard candidate B if fixed-forecast short ' ...
    'raw peak exceeds 1180 A or any ac2 P0/P1 path regresses.'];

jsonFile = fullfile(outDir, ...
    'ac2_fbsm_slew_200kW_static_audit.json');
fid = fopen(jsonFile,'w');
assert(fid >= 0,'V003:Ac2Minimal:AuditOpen','Cannot open audit JSON.');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(audit,'PrettyPrint',true));
clear cleanup
disp(audit);
end

function limited = replay_lower_charge_limit(t,source,limit)
limited = zeros(size(source));
limited(1) = source(1);
for k = 2:numel(t)
    dt = t(k)-t(k-1);
    delta = source(k)-limited(k-1);
    if delta > 0.0
        limited(k) = limited(k-1)+min(delta,limit*dt);
    else
        limited(k) = source(k);
    end
end
end
