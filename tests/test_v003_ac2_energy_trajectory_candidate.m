function tests = test_v003_ac2_energy_trajectory_candidate
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
testCase.TestData.repoRoot = repoRoot;
testCase.TestData.golden = fullfile(repoRoot,'controllers', ...
    'SST_Controller_v003_E1_stable_embedded.m');
testCase.TestData.candidate = fullfile(repoRoot,'controllers', ...
    'SST_Controller_v003_ac2_energy_trajectory.m');
end

function testControllerOnlyChangesManagerRoute(testCase)
golden = normalize(fileread(testCase.TestData.golden));
candidate = normalize(fileread(testCase.TestData.candidate));
candidate = strrep(candidate, ...
    '% ac2be24 controller with the existing MPC energy trajectory routed to plant.', ...
    '% Production controller for the repaired full MMC-ISOP-DAB model.');
candidate = strrep(candidate,'v003_task_energy_trajectory_core(', ...
    'v003_task_energy_manager_core(');
candidate = strrep(candidate, ...
    'ClvEq = max(real(FF_LvCapEstimate),1.0e-12);', ...
    'ClvEq = double(Ndab)*720e-6;');
testCase.verifyEqual(candidate,golden);
end

function testProtectedControllerFunctionsRemainGolden(testCase)
protected = {'dab_lv_voltage_fcs_mpc','arm_order_prefix', ...
    'phase_arm_pair_fcs','joint_alpha_beta_current_mpc', ...
    'joint_predictive_circulating_voltage', ...
    'joint_absolute_arm_energy_mpc','common_energy_current_mpc'};
for k = 1:numel(protected)
    testCase.verifyEqual(v003_controller_function_hash( ...
        testCase.TestData.candidate,protected{k}), ...
        v003_controller_function_hash( ...
        testCase.TestData.golden,protected{k}),protected{k});
end
end

function testCandidateCallsTrajectoryCoreExactlyOnce(testCase)
source = fileread(testCase.TestData.candidate);
testCase.verifyEqual(count(source, ...
    'v003_task_energy_trajectory_core('),1);
testCase.verifyFalse(contains(source,'v003_task_energy_manager_core('));
end

function testCandidateModelRemainsGoldenNoMvdcPlant(testCase)
info = sync_v003_ac2_energy_trajectory_readonly();
testCase.verifyTrue(info.chart_matches_source);
testCase.verifyTrue(info.load_chart_matches_source);
testCase.verifyFalse(info.dedicated_mvdc_capacitor_present);
testCase.verifyEqual(info.dbg_size,'[256 1]');
testCase.verifyEqual(info.C1_per_module_F,720e-6,'AbsTol',eps);
testCase.verifyEqual(info.C2_per_module_F,720e-6,'AbsTol',eps);
end

function testCandidateCasesUseSameFullHorizonFixture(testCase)
short = v003_ac2_minimal_cases( ...
    'S4_ac2_energy_trajectory_0p32s_fixed_forecast');
full = v003_ac2_minimal_cases( ...
    'F4_ac2_energy_trajectory_full_720uF_fixed_forecast');
testCase.verifyEqual(short.candidateVariant,'energy_trajectory');
testCase.verifyEqual(full.candidateVariant,'energy_trajectory');
testCase.verifyEqual(short.forecast.predTime_s,full.forecast.predTime_s);
testCase.verifyEqual(short.forecast.predPower_W,full.forecast.predPower_W);
testCase.verifyEqual(short.forecast.predSigma_W,full.forecast.predSigma_W);
testCase.verifyEqual(short.forecastFixtureSha256, ...
    'dedfef26974203fb6e506ba719b4dd214c23e995d9c1a141d380918c83d09a3b');
end

function testOfflineAverageGatePassed(testCase)
fileName = fullfile(testCase.TestData.repoRoot,'results','repaired_v003', ...
    'ac2_energy_trajectory_route','ac2_energy_trajectory_route_audit.json');
audit = jsondecode(fileread(fileName));
testCase.verifyTrue(audit.normalized_source_equal_except_route);
testCase.verifyTrue(audit.average_model_pass);
testCase.verifyTrue(audit.short_switching_run_authorized);
testCase.verifyFalse(audit.full_switching_run_authorized);
testCase.verifyFalse(audit.sign_specific_branch_added);
testCase.verifyEqual(audit.new_control_parameter_count,0);
end

function value = normalize(value)
value = strrep(value,sprintf('\r\n'),sprintf('\n'));
value = strrep(value,sprintf('\r'),sprintf('\n'));
end
