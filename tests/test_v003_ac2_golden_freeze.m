function tests = test_v003_ac2_golden_freeze
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(repoRoot,'scripts'));
testCase.TestData.repoRoot = repoRoot;
testCase.TestData.audit = audit_v003_ac2_golden_freeze(false);
end

function testExactModelAndExecutedChartHashes(testCase)
audit = testCase.TestData.audit;
testCase.verifyTrue(audit.model_hash_pass);
testCase.verifyTrue(audit.controller_hash_pass);
testCase.verifyEqual(audit.model_sha256,audit.expected_model_sha256);
testCase.verifyEqual(audit.controller_sha256,audit.expected_chart_sha256);
end

function testGoldenRunIsContinuousNoCapNearPass(testCase)
audit = testCase.TestData.audit;
testCase.verifyTrue(audit.continuous_from_zero);
testCase.verifyFalse(audit.operating_point_used);
testCase.verifyEqual(audit.stop_time_s,0.9,'AbsTol',1.0e-12);
testCase.verifyEqual(audit.dedicated_mvdc_capacitance_F,0.0,'AbsTol',eps);
testCase.verifyTrue(audit.lvdc_contract_pass);
testCase.verifyTrue(audit.vpri_health_pass);
testCase.verifyTrue(audit.fbsm_health_pass);
testCase.verifyTrue(audit.dab_health_pass);
testCase.verifyTrue(audit.power_path_pass);
testCase.verifyTrue(audit.only_current_blocker);
testCase.verifyGreaterThan(audit.raw_arm_peak_A,1200.0);
testCase.verifyLessThan(audit.arm_near_miss_percent,2.0);
testCase.verifyTrue(audit.pass);
end

function testDedicatedBufferBlockIsPhysicallyAbsent(testCase)
modelFile = fullfile(testCase.TestData.repoRoot,'models', ...
    'TFFMMC_fullMMC_ISOPDAB_v003_ac2_golden_no_mvdc.slx');
[~,modelName] = fileparts(modelFile);
load_system(modelFile);
cleanup = onCleanup(@() close_system(modelName,0));
blocks = find_system(modelName,'LookUnderMasks','all', ...
    'FollowLinks','on','Name','MVDC_Buffer_Capacitor');
testCase.verifyEmpty(blocks);
clear cleanup
end

function testFrozenControllerContainsRequiredHealthyPaths(testCase)
controllerFile = fullfile(testCase.TestData.repoRoot,'controllers', ...
    'SST_Controller_v003_E1_stable_embedded.m');
text = fileread(controllerFile);
testCase.verifyTrue(contains(text,'vll_to_virtual_phase'));
testCase.verifyTrue(contains(text,'joint_alpha_beta_current_mpc'));
testCase.verifyTrue(contains(text,'dab_lv_voltage_fcs_mpc'));
testCase.verifyTrue(contains(text,'Active-power regulation contains no PI path'));
testCase.verifyFalse(contains(text,'pInt ='));
end

function testInitializerSnapshotLimitationIsExplicit(testCase)
audit = testCase.TestData.audit;
testCase.verifyFalse(audit.initializer_byte_snapshot_recovered);
testCase.verifyNotEmpty(audit.initializer_manifest_sha256);
testCase.verifyNotEmpty(audit.initializer_behavior_source);
end
