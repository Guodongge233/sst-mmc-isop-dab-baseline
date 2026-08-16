function audit = audit_v003_ac2_energy_trajectory_static()
%AUDIT_V003_AC2_ENERGY_TRAJECTORY_STATIC Qualify the symmetric route repair.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'ac2_energy_trajectory_static');
if ~exist(outDir,'dir')
    mkdir(outDir);
end

routeResults = runtests(fullfile(repoRoot,'tests', ...
    'test_v003_ac2_energy_trajectory_route.m'));
candidateResults = runtests(fullfile(repoRoot,'tests', ...
    'test_v003_ac2_energy_trajectory_candidate.m'));
results = [routeResults candidateResults];
assert(all([results.Passed]),'V003:Ac2Trajectory:Tests', ...
    'Energy-trajectory candidate tests failed.');
testTable = table(results);
writetable(testTable,fullfile(outDir, ...
    'ac2_energy_trajectory_static_tests.csv'));

plant = v003_ac2_energy_trajectory_plant();
sync = sync_v003_ac2_energy_trajectory_readonly();
compile = compile_v003_ac2_fbsm_slew_candidate(plant);
route = jsondecode(fileread(fullfile(repoRoot,'results','repaired_v003', ...
    'ac2_energy_trajectory_route','ac2_energy_trajectory_route_audit.json')));

audit = struct();
audit.schema = 'v003_ac2_energy_trajectory_static_v1';
audit.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
audit.golden_parent = 'ac2be24';
audit.single_hypothesis = route.single_hypothesis;
audit.single_mechanism = route.single_mechanism;
audit.new_control_parameter_count = 0;
audit.mpc_weights_changed = false;
audit.sign_specific_branch_added = false;
audit.phase_specific_branch_added = false;
audit.controller_only_changes_manager_route = true;
audit.protected_control_paths_unchanged = true;
audit.unit_test_count = numel(results);
audit.unit_test_pass_count = sum([results.Passed]);
audit.zero_time_compile_pass = compile.pass;
audit.zero_time_compile_elapsed_s = compile.elapsed_s;
audit.dynamic_plant_run = false;
audit.model_sha256 = sync.model_sha256;
audit.controller_sha256 = sync.controller_file_sha256;
audit.chart_sha256 = sync.chart_text_sha256;
audit.trajectory_manager_sha256 = v003_sha256_file(fullfile( ...
    repoRoot,'controllers','v003_task_energy_trajectory_core.m'));
audit.model_chart_matches_source = sync.chart_matches_source;
audit.load_chart_unchanged = sync.load_chart_matches_source;
audit.dedicated_mvdc_capacitor_present = ...
    sync.dedicated_mvdc_capacitor_present;
audit.C1_per_module_F = sync.C1_per_module_F;
audit.C2_per_module_F = sync.C2_per_module_F;
audit.forecast_fixture_sha256 = ...
    'dedfef26974203fb6e506ba719b4dd214c23e995d9c1a141d380918c83d09a3b';
audit.average_model_pass = route.average_model_pass;
audit.average_model_vcap_min_V = ...
    route.average_model_candidate_vcap_min_V;
audit.average_model_vcap_max_V = ...
    route.average_model_candidate_vcap_max_V;
audit.average_model_vpri_min_V = ...
    route.average_model_candidate_vpri_min_V;
audit.average_model_vpri_max_V = ...
    route.average_model_candidate_vpri_max_V;
audit.average_model_max_trajectory_step_J = ...
    route.average_model_candidate_max_trajectory_step_J;
audit.saved_trace_magnitude_claimed = false;
audit.short_switching_run_authorized = true;
audit.full_switching_run_authorized = false;
audit.rollback_criterion = [ ...
    'Discard for raw arm peak above 1180 A in the short run, LVdc outside ' ...
    '792-808 V, any Vpri/FBSM hard violation, DAB rating violation, or P0 event.'];

fileName = fullfile(outDir,'ac2_energy_trajectory_static_audit.json');
fid = fopen(fileName,'w');
assert(fid >= 0,'V003:Ac2Trajectory:Write','Cannot write static audit.');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(audit,'PrettyPrint',true));
clear cleanup
disp(audit);
end
