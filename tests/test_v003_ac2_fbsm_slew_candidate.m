function tests = test_v003_ac2_fbsm_slew_candidate
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(repoRoot,'scripts'));
addpath(fullfile(repoRoot,'controllers'));
testCase.TestData.repoRoot = repoRoot;
testCase.TestData.golden = fullfile(repoRoot,'controllers', ...
    'SST_Controller_v003_E1_stable_embedded.m');
testCase.TestData.candidate = fullfile(repoRoot,'controllers', ...
    'SST_Controller_v003_ac2_fbsm_slew.m');
end

function testOnlyAllowedProtectedFunctionBodiesRemainExact(testCase)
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

function testMvdcCompatibilityInputCannotCreateEnergy(testCase)
text = fileread(testCase.TestData.candidate);
testCase.verifyTrue(contains(text, ...
    'Cmvdc = 0.0; % compatibility input cannot create fictitious MVDC energy'));
testCase.verifyFalse(contains(text,'Cmvdc = max(real(FF_MvdcBufferCap)'));
end

function testChargeGovernorLimitsOnlyPositiveAccumulation(testCase)
clear v003_fbsm_reserve_charge_governor_core
limit = 200.0e3;
[energy,power] = v003_fbsm_reserve_charge_governor_core( ...
    0.0,5000.0,4500.0,800.0e3,limit);
testCase.verifyEqual(energy,0.0,'AbsTol',eps);
testCase.verifyEqual(power,limit/(4500.0/5000.0),'AbsTol',1.0e-9);

[energy,power] = v003_fbsm_reserve_charge_governor_core( ...
    1.0e-3,5000.0,4500.0,800.0e3,limit);
testCase.verifyEqual(energy,200.0,'AbsTol',1.0e-9);
testCase.verifyEqual(power,limit/(4500.0/5000.0),'AbsTol',1.0e-9);

[energy,power] = v003_fbsm_reserve_charge_governor_core( ...
    2.0e-3,-1000.0,-900.0,-200.0e3,limit);
testCase.verifyEqual(energy,-900.0,'AbsTol',1.0e-9);
testCase.verifyEqual(power,-200.0e3,'AbsTol',1.0e-9);
end

function testCandidateContainsOneMechanismAndOneParameter(testCase)
golden = fileread(testCase.TestData.golden);
candidate = fileread(testCase.TestData.candidate);
testCase.verifyFalse(contains(golden,'FbsmReserveChargeLimit'));
testCase.verifyTrue(contains(candidate, ...
    'FbsmReserveChargeLimit = 200.0e3;'));
testCase.verifyEqual(count(candidate, ...
    'v003_fbsm_reserve_charge_governor_core('),1);
end

function testCandidateModelRemainsIsolatedAndNoMvdc(testCase)
info = sync_v003_ac2_minimal_readonly();
testCase.verifyTrue(info.chart_matches_source);
testCase.verifyTrue(info.load_chart_matches_source);
testCase.verifyFalse(info.dedicated_mvdc_capacitor_present);
testCase.verifyEqual(info.dbg_size,'[256 1]');
testCase.verifyEqual(info.C1_per_module_F,720e-6,'AbsTol',eps);
testCase.verifyEqual(info.C2_per_module_F,720e-6,'AbsTol',eps);
end

function testShortCaseMatchesGoldenE1Trajectory(testCase)
cfg = v003_ac2_minimal_cases( ...
    'S2_ac2_fbsm_slew_200kW_0p32s_fixed_forecast');
fullCfg = v003_ac2_minimal_cases( ...
    'F2_ac2_fbsm_slew_200kW_full_720uF_fixed_forecast');
limits = v003_repaired_constraints();
testCase.verifyEqual(cfg.stopTime_s,0.32,'AbsTol',eps);
testCase.verifyEqual(cfg.previewEnable,1.0,'AbsTol',eps);
testCase.verifyEqual(cfg.C2_F,720e-6,'AbsTol',eps);
testCase.verifyEqual(cfg.shortArmTarget_A,1180.0,'AbsTol',eps);
testCase.verifyEqual(cfg.actual.breakTime_s, ...
    [0.210 0.300 0.380 0.680],'AbsTol',eps);
testCase.verifyEqual(cfg.actual.breakRamp_s, ...
    [0.010 0.010 0.100 0.040],'AbsTol',eps);
testCase.verifyEqual(cfg.actual.breakPower_W, ...
    [0.30e6 1.20e6 2.40e6 1.60e6],'AbsTol',eps);
testCase.verifyEqual(cfg.forecast.breakTime_s,cfg.actual.breakTime_s);
testCase.verifyEqual(cfg.forecast.breakRamp_s,cfg.actual.breakRamp_s);
testCase.verifyEqual(cfg.forecast.breakPower_W,cfg.actual.breakPower_W);
testCase.verifyEqual(cfg.forecast.predTime_s,fullCfg.forecast.predTime_s);
testCase.verifyEqual(cfg.forecast.predPower_W,fullCfg.forecast.predPower_W);
testCase.verifyEqual(cfg.forecast.predSigma_W,fullCfg.forecast.predSigma_W);
testCase.verifyEqual(numel(cfg.forecast.predTime_s),112);
testCase.verifyEqual(cfg.forecast.predTime_s(1),0.0,'AbsTol',eps);
testCase.verifyEqual(cfg.forecast.predTime_s(end),0.9,'AbsTol',eps);
testCase.verifyEqual(cfg.forecastFixtureSha256, ...
    '2d7d6c64c5215be4766ab88d8631d089e31d5ca31751ea8ed2151708d8214bc3');
testCase.verifyEqual(limits.Vlv_min_V,792.0,'AbsTol',eps);
testCase.verifyEqual(limits.Vlv_max_V,808.0,'AbsTol',eps);
testCase.verifyEqual(limits.raw_current_ignore_time_s,0.0,'AbsTol',eps);
end

function testRunnerCannotEnterLaterRepairedControlChain(testCase)
runner = fileread(fullfile(testCase.TestData.repoRoot,'scripts', ...
    'run_v003_ac2_minimal_case.m'));
testCase.verifyTrue(contains(runner,'v003_ac2_minimal_plant()'));
testCase.verifyTrue(contains(runner,'sync_v003_ac2_minimal_readonly()'));
testCase.verifyTrue(contains(runner,'init_v003_ac2_golden_defaults()'));
testCase.verifyFalse(contains(runner,'sync_v003_repaired('));
testCase.verifyFalse(contains(runner,'v003_repaired_plant()'));
testCase.verifyFalse(contains(runner,'init_v003_repaired_defaults()'));
end
