function tests = test_v003_ac2_peak_causality
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(repoRoot,'scripts'));
testCase.TestData.audit = analyze_v003_ac2_peak_causality(false);
end

function testPeakIsCommonArmDominated(testCase)
audit = testCase.TestData.audit;
testCase.verifyEqual(audit.raw_arm_peak_A,1222.8599092194322, ...
    'AbsTol',1.0e-6);
testCase.verifyEqual(audit.raw_arm_peak_time_s,0.298905, ...
    'AbsTol',1.0e-12);
testCase.verifyGreaterThan(abs(audit.b_phase_common_current_A),1100.0);
testCase.verifyLessThan(abs(audit.b_phase_differential_current_A),50.0);
end

function testReserveIsUpstreamButNotDirectKiloampCommand(testCase)
audit = testCase.TestData.audit;
testCase.verifyGreaterThan(audit.fbsm_reserve_fraction,0.93);
testCase.verifyLessThan(audit.common_current_reference_max_A,25.0);
testCase.verifyLessThan(audit.reference_to_actual_common_ratio,0.02);
testCase.verifyTrue(audit.reserve_is_upstream_condition);
testCase.verifyFalse(audit.reserve_is_direct_1p16kA_command);
testCase.verifyTrue(audit.discrete_arm_voltage_execution_is_amplifier);
end

function testLargestReserveStepPrecedesPeakAtMmcTimeScale(testCase)
audit = testCase.TestData.audit;
testCase.verifyEqual(audit.largest_positive_step_time_s,0.282163, ...
    'AbsTol',1.0e-9);
testCase.verifyGreaterThan(audit.largest_positive_step_equivalent_power_W, ...
    2.0e6);
testCase.verifyGreaterThan(audit.step_to_peak_delay_s,0.015);
testCase.verifyLessThan(audit.step_to_peak_delay_s,0.018);
end

function testSingleCandidateHasUsefulOfflineDirection(testCase)
audit = testCase.TestData.audit;
testCase.verifyEqual(audit.candidate_charge_limit_W,250.0e3, ...
    'AbsTol',1.0);
testCase.verifyGreaterThan(audit.candidate_reserve_retention_ratio,0.60);
testCase.verifyLessThan(audit.candidate_reserve_retention_ratio,0.65);
testCase.verifyGreaterThan(audit.candidate_target_reduction_J,1.8e3);
testCase.verifyLessThan(audit.candidate_implied_common_current_A,5.0);
testCase.verifyTrue(audit.offline_direction_pass);
testCase.verifyFalse(audit.dynamic_peak_prediction_claimed);
testCase.verifyTrue(audit.short_run_required);
end
