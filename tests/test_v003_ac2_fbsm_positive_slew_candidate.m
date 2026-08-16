function tests = test_v003_ac2_fbsm_positive_slew_candidate
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(repoRoot,'scripts'));
addpath(fullfile(repoRoot,'controllers'));
addpath(fullfile(repoRoot,'configs'));
testCase.TestData.repoRoot = repoRoot;
testCase.TestData.golden = fullfile(repoRoot,'controllers', ...
    'SST_Controller_v003_E1_stable_embedded.m');
testCase.TestData.candidate = fullfile(repoRoot,'controllers', ...
    'SST_Controller_v003_ac2_fbsm_positive_slew.m');
end

function testProtectedControllerFunctionsRemainGolden(testCase)
protected = {'dab_lv_voltage_fcs_mpc','arm_order_prefix', ...
    'phase_arm_pair_fcs','joint_alpha_beta_current_mpc', ...
    'joint_predictive_circulating_voltage', ...
    'joint_absolute_arm_energy_mpc'};
for k = 1:numel(protected)
    goldenHash = v003_controller_function_hash( ...
        testCase.TestData.golden,protected{k});
    candidateHash = v003_controller_function_hash( ...
        testCase.TestData.candidate,protected{k});
    testCase.verifyEqual(candidateHash,goldenHash,protected{k});
end
end

function testPositiveTrajectoryMatchesRejectedGovernorExactly(testCase)
time = (0:8)*1.0e-3;
reserve = [1000 1500 2200 3000 2600 1800 2500 3200 2800];
fbsm = [900 1300 2000 2800 2400 1600 2300 3000 2600];
power = 800.0e3*ones(size(time));
limit = 200.0e3;
clear v003_fbsm_reserve_charge_governor_core
oldEnergy = zeros(size(time));
oldPower = zeros(size(time));
for k = 1:numel(time)
    [oldEnergy(k),oldPower(k)] = ...
        v003_fbsm_reserve_charge_governor_core( ...
        time(k),reserve(k),fbsm(k),power(k),limit);
end
clear v003_fbsm_positive_reserve_charge_governor_core
newEnergy = zeros(size(time));
newPower = zeros(size(time));
for k = 1:numel(time)
    [newEnergy(k),newPower(k)] = ...
        v003_fbsm_positive_reserve_charge_governor_core( ...
        time(k),reserve(k),fbsm(k),power(k),limit);
end
testCase.verifyEqual(newEnergy,oldEnergy,'AbsTol',eps);
testCase.verifyEqual(newPower,oldPower,'AbsTol',eps);
end

function testNegativeTargetAndRecoveryBypassGovernor(testCase)
clear v003_fbsm_positive_reserve_charge_governor_core
limit = 200.0e3;
raw = [-1000 -1000 -900 -500 -50 0];
time = (0:numel(raw)-1)*1.0e-3;
energy = zeros(size(raw));
for k = 1:numel(raw)
    [energy(k),~] = v003_fbsm_positive_reserve_charge_governor_core( ...
        time(k),raw(k),raw(k),-300.0e3,limit);
end
testCase.verifyEqual(energy(2:end),raw(2:end),'AbsTol',eps);
testCase.verifyGreaterThan((energy(4)-energy(3))/1.0e-3,limit);
end

function testNegativeToPositiveCrossingStartsFromZero(testCase)
clear v003_fbsm_positive_reserve_charge_governor_core
limit = 200.0e3;
v003_fbsm_positive_reserve_charge_governor_core( ...
    0.0,-1000.0,-1000.0,-200.0e3,limit);
[negative,~] = v003_fbsm_positive_reserve_charge_governor_core( ...
    1.0e-3,-1000.0,-1000.0,-200.0e3,limit);
[positive,~] = v003_fbsm_positive_reserve_charge_governor_core( ...
    2.0e-3,500.0,500.0,800.0e3,limit);
testCase.verifyEqual(negative,-1000.0,'AbsTol',eps);
testCase.verifyEqual(positive,200.0,'AbsTol',1.0e-9);
end

function testPowerCapAppliesOnlyToPositiveFbsmShare(testCase)
clear v003_fbsm_positive_reserve_charge_governor_core
limit = 200.0e3;
[~,negativePower] = v003_fbsm_positive_reserve_charge_governor_core( ...
    0.0,-1000.0,-900.0,600.0e3,limit);
[~,positivePower] = v003_fbsm_positive_reserve_charge_governor_core( ...
    1.0e-3,5000.0,4500.0,800.0e3,limit);
testCase.verifyEqual(negativePower,600.0e3,'AbsTol',eps);
testCase.verifyEqual(positivePower,limit/(4500.0/5000.0), ...
    'AbsTol',1.0e-9);
end

function testCandidateContainsOnlyNewPositiveDomainGovernor(testCase)
golden = fileread(testCase.TestData.golden);
candidate = fileread(testCase.TestData.candidate);
testCase.verifyFalse(contains(golden,'FbsmPositiveReserveChargeLimit'));
testCase.verifyTrue(contains(candidate, ...
    'FbsmPositiveReserveChargeLimit = 200.0e3;'));
testCase.verifyEqual(count(candidate, ...
    'v003_fbsm_positive_reserve_charge_governor_core('),1);
testCase.verifyFalse(contains(candidate, ...
    'v003_fbsm_reserve_charge_governor_core('));
end

function testCandidateModelIsGoldenDerivedAndNoMvdc(testCase)
info = sync_v003_ac2_positive_slew_readonly();
testCase.verifyTrue(info.chart_matches_source);
testCase.verifyTrue(info.load_chart_matches_source);
testCase.verifyFalse(info.dedicated_mvdc_capacitor_present);
testCase.verifyEqual(info.dbg_size,'[256 1]');
testCase.verifyEqual(info.C1_per_module_F,720e-6,'AbsTol',eps);
testCase.verifyEqual(info.C2_per_module_F,720e-6,'AbsTol',eps);
end

function testCandidateCasesUseExactFullHorizonFixture(testCase)
short = v003_ac2_minimal_cases( ...
    'S3_ac2_fbsm_positive_slew_200kW_0p32s_fixed_forecast');
full = v003_ac2_minimal_cases( ...
    'F3_ac2_fbsm_positive_slew_200kW_full_720uF_fixed_forecast');
testCase.verifyEqual(short.candidateVariant,'positive_domain');
testCase.verifyEqual(full.candidateVariant,'positive_domain');
testCase.verifyEqual(short.forecast.predTime_s,full.forecast.predTime_s);
testCase.verifyEqual(short.forecast.predPower_W,full.forecast.predPower_W);
testCase.verifyEqual(short.forecast.predSigma_W,full.forecast.predSigma_W);
testCase.verifyEqual(short.forecastFixtureSha256, ...
    'dedfef26974203fb6e506ba719b4dd214c23e995d9c1a141d380918c83d09a3b');
end

function testF2RegressionEvidenceTargetsSignDomain(testCase)
fileName = fullfile(testCase.TestData.repoRoot,'results','repaired_v003', ...
    'F2_ac2_fbsm_slew_200kW_full_720uF_fixed_forecast', ...
    'F2_ac2_fbsm_slew_200kW_full_720uF_fixed_forecast_regression_audit.json');
audit = jsondecode(fileread(fileName));
testCase.verifyTrue(audit.governor_code_misclassifies_negative_recovery);
testCase.verifyTrue(audit.root_cause_supported);
testCase.verifyTrue(audit.candidate_b_rejected);
end
