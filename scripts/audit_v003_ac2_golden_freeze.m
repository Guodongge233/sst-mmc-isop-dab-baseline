function audit = audit_v003_ac2_golden_freeze(writeArtifacts)
%AUDIT_V003_AC2_GOLDEN_FREEZE Verify the ac2be24 near-pass evidence.

if nargin < 1
    writeArtifacts = true;
end
scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
modelFile = fullfile(repoRoot,'models', ...
    'TFFMMC_fullMMC_ISOPDAB_v003_ac2_golden_no_mvdc.slx');
controllerFile = fullfile(repoRoot,'controllers', ...
    'SST_Controller_v003_E1_stable_embedded.m');
caseDir = fullfile(repoRoot,'results','repaired_v003', ...
    'E1_no_mvdc_cap_preview_full');
manifestFile = fullfile(caseDir, ...
    'E1_no_mvdc_cap_preview_full_manifest.json');
metricsFile = fullfile(caseDir, ...
    'E1_no_mvdc_cap_preview_full_metrics.csv');

expectedModelHash = ...
    'd9abcd6c3cdc48efaab9f08ce92176e40b387f36da4de79d4162721ad73a571b';
expectedChartHash = ...
    'c73ba767245b8195a19fe15ab942644749bc5e54420b88337c574e603c0c9a8a';
manifest = jsondecode(fileread(manifestFile));
metrics = readtable(metricsFile,'VariableNamingRule','preserve');

audit = struct();
audit.schema = 'v003_ac2_golden_freeze_v1';
audit.golden_commit = 'ac2be24a702b2f11906d4f240b7c40b89233ae2d';
audit.classification = 'physically feasible near-pass baseline';
audit.model_file = relative_path(modelFile,repoRoot);
audit.controller_file = relative_path(controllerFile,repoRoot);
audit.source_manifest = relative_path(manifestFile,repoRoot);
audit.source_metrics = relative_path(metricsFile,repoRoot);
audit.model_sha256 = v003_sha256_file(modelFile);
audit.controller_sha256 = v003_sha256_file(controllerFile);
audit.expected_model_sha256 = expectedModelHash;
audit.expected_chart_sha256 = expectedChartHash;
audit.model_hash_pass = strcmp(audit.model_sha256,expectedModelHash) && ...
    strcmp(manifest.model_sha256,expectedModelHash);
audit.controller_hash_pass = strcmp(audit.controller_sha256,expectedChartHash) && ...
    strcmp(manifest.chart_text_sha256,expectedChartHash);
audit.initializer_manifest_sha256 = manifest.initializer_sha256;
audit.initializer_byte_snapshot_recovered = false;
audit.initializer_behavior_source = ...
    'E1 manifest case_config plus model runtime parameters';
audit.continuous_from_zero = logical(manifest.result.continuous_from_zero);
audit.operating_point_used = logical(manifest.operating_point_used);
audit.dedicated_mvdc_capacitance_F = ...
    manifest.case_config.parameterOverrides.FF_MvdcBufferCap;
audit.stop_time_s = manifest.stop_time_s;
audit.lvdc_min_V = manifest.result.task_vlv_min_V;
audit.lvdc_max_V = manifest.result.task_vlv_max_V;
audit.lvdc_pp_V = manifest.result.task_vlv_pp_V;
audit.mvdc_min_V = manifest.result.task_mvdc_min_V;
audit.mvdc_max_V = manifest.result.task_mvdc_max_V;
audit.vpri_min_V = manifest.result.task_vpri_min_V;
audit.vpri_max_V = manifest.result.task_vpri_max_V;
audit.fbsm_min_V = manifest.result.task_vcap_min_V;
audit.fbsm_max_V = manifest.result.task_vcap_max_V;
audit.raw_arm_peak_A = manifest.result.arm_current_raw_peak_A;
audit.raw_arm_peak_time_s = manifest.result.arm_current_raw_peak_time_s;
audit.arm_acceptance_limit_A = 1200.0;
audit.arm_near_miss_percent = 100.0* ...
    (audit.raw_arm_peak_A-audit.arm_acceptance_limit_A)/ ...
    audit.arm_acceptance_limit_A;
audit.lvdc_contract_pass = audit.lvdc_min_V >= 792.0 && ...
    audit.lvdc_max_V <= 808.0;
audit.vpri_health_pass = logical(manifest.result.task_vpri_constraint_pass);
audit.fbsm_health_pass = logical(manifest.result.task_fbsm_constraint_pass);
audit.dab_health_pass = logical(manifest.result.dab_control_pass);
audit.power_path_pass = logical(manifest.result.power_ledger_pass);
audit.only_current_blocker = ~logical(manifest.result.startup_current_pass) && ...
    audit.lvdc_contract_pass && audit.vpri_health_pass && ...
    audit.fbsm_health_pass && audit.dab_health_pass && audit.power_path_pass;
audit.dab_fcs_function_sha256 = v003_controller_function_hash( ...
    controllerFile,'dab_lv_voltage_fcs_mpc');
audit.vpri_balance_function_sha256 = audit.dab_fcs_function_sha256;
audit.fbsm_sorting_function_sha256 = v003_controller_function_hash( ...
    controllerFile,'arm_order_prefix');
audit.phase_arm_pair_function_sha256 = v003_controller_function_hash( ...
    controllerFile,'phase_arm_pair_fcs');
audit.ac_current_mpc_function_sha256 = v003_controller_function_hash( ...
    controllerFile,'joint_alpha_beta_current_mpc');
audit.pass = audit.model_hash_pass && audit.controller_hash_pass && ...
    audit.continuous_from_zero && ~audit.operating_point_used && ...
    audit.dedicated_mvdc_capacitance_F == 0.0 && ...
    abs(audit.stop_time_s-0.9) < 1.0e-12 && audit.only_current_blocker;

assert(height(metrics) == 1 && ...
    abs(metrics.arm_current_raw_peak_A-audit.raw_arm_peak_A) < 1.0e-9, ...
    'V003:GoldenFreeze:MetricsMismatch', ...
    'E1 CSV and manifest do not describe the same result.');

if writeArtifacts
    outDir = fullfile(repoRoot,'results','repaired_v003', ...
        'ac2_golden_freeze');
    if ~exist(outDir,'dir')
        mkdir(outDir);
    end
    fid = fopen(fullfile(outDir,'ac2_golden_freeze_audit.json'),'w');
    assert(fid >= 0,'V003:GoldenFreeze:Write','Cannot write audit JSON.');
    cleanup = onCleanup(@() fclose(fid));
    fprintf(fid,'%s\n',jsonencode(audit,'PrettyPrint',true));
    clear cleanup
    summary = struct2table(rmfield(audit,{ ...
        'dab_fcs_function_sha256','vpri_balance_function_sha256', ...
        'fbsm_sorting_function_sha256','phase_arm_pair_function_sha256', ...
        'ac_current_mpc_function_sha256'}),'AsArray',true);
    writetable(summary,fullfile(outDir,'ac2_golden_freeze_summary.csv'));
end
end

function value = relative_path(fileName,repoRoot)
value = strrep(fileName,[repoRoot filesep],'');
value = strrep(value,filesep,'/');
end
