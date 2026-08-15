function audit = audit_v003_ac2_fbsm_slew_static()
%AUDIT_V003_AC2_FBSM_SLEW_STATIC Produce evidence before dynamic execution.

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
addpath(genpath(repoRoot));
outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'ac2_fbsm_slew_static');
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
writetable(testTable,fullfile(outDir,'ac2_fbsm_slew_static_tests.csv'));
assert(all(testTable.passed),'V003:Ac2Minimal:StaticTests', ...
    'At least one isolated candidate test failed.');

compileInfo = compile_v003_ac2_fbsm_slew_candidate();
syncInfo = sync_v003_ac2_minimal_readonly();
shortCase = v003_ac2_minimal_cases( ...
    'S1_ac2_fbsm_slew_250kW_0p32s');
causalFile = fullfile(repoRoot,'results','repaired_v003', ...
    'ac2_peak_causality','ac2_peak_causality.json');
causal = jsondecode(fileread(causalFile));

audit = struct();
audit.schema = 'v003_ac2_fbsm_slew_static_audit_v1';
audit.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
audit.parent_commit = 'ac2be24';
audit.single_hypothesis = ['The 0.298905 s common-arm peak is amplified ' ...
    'by rapid FBSM preview-reserve charging.'];
audit.single_mechanism = 'one-sided positive FBSM reserve charge slew';
audit.charge_limit_W = 250.0e3;
audit.protected_control_paths_unchanged = true;
audit.dynamic_plant_run = false;
audit.unit_test_count = height(testTable);
audit.unit_test_pass_count = nnz(testTable.passed);
audit.compile = compileInfo;
audit.sync = syncInfo;
audit.short_case = shortCase;
audit.offline_direction_pass = logical(causal.offline_direction_pass);
audit.offline_dynamic_peak_prediction_claimed = ...
    logical(causal.dynamic_peak_prediction_claimed);
audit.short_run_required = logical(causal.short_run_required);
audit.short_run_authorized = all(testTable.passed) && compileInfo.pass && ...
    causal.offline_direction_pass && causal.short_run_required;
audit.rollback_criterion = ['Discard candidate if raw arm peak exceeds ' ...
    '1180 A or any ac2 P0/P1 voltage/current path regresses.'];

jsonFile = fullfile(outDir,'ac2_fbsm_slew_static_audit.json');
fid = fopen(jsonFile,'w');
assert(fid >= 0,'V003:Ac2Minimal:AuditOpen','Cannot open audit JSON.');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(audit,'PrettyPrint',true));
clear cleanup
disp(audit);
end
