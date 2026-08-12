function tests = test_v003_no_mvdc_lv_cap_screen
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
testCase.TestData.repoRoot = fileparts(fileparts(mfilename('fullpath')));
end

function testScreenHasNoDedicatedMvdcState(testCase)
source = fileread(fullfile(testCase.TestData.repoRoot,'scripts', ...
    'screen_v003_no_mvdc_lv_capacitance.m'));
retired = {'Cmvdc','wMvdc','dEMvdc','FF_MvdcBufferCap'};
for k = 1:numel(retired)
    testCase.verifyFalse(contains(source,retired{k}));
end
testCase.verifyTrue(contains(source, ...
    'manifest.dedicated_mvdc_capacitor_present = false;'));
end

function testScreenUsesRequestedCapacitanceSteps(testCase)
source = fileread(fullfile(testCase.TestData.repoRoot,'scripts', ...
    'screen_v003_no_mvdc_lv_capacitance.m'));
testCase.verifyTrue(contains(source,'capacitance_uF = (720:-100:20)'';'));
testCase.verifyTrue(contains(source,'cfg.Ndab*C2_F'));
testCase.verifyTrue(contains(source,'cfg.Vlv_min_V = 792.0;'));
testCase.verifyTrue(contains(source,'cfg.Vlv_max_V = 808.0;'));
end

function testScreenReusesIdentifiedPhysicalPaths(testCase)
source = fileread(fullfile(testCase.TestData.repoRoot,'scripts', ...
    'screen_v003_no_mvdc_lv_capacitance.m'));
testCase.verifyTrue(contains(source,'phi_to_P_dab_primary'));
testCase.verifyTrue(contains(source,'P_dab_to_E_LV'));
testCase.verifyTrue(contains(source,'E1_no_mvdc_cap_preview_full'));
testCase.verifyTrue(contains(source,'cfg.Ts_s = 50.0e-6;'));
testCase.verifyTrue(contains(source,'cfg.phi_quantum_rad'));
end

function testNoMvdcIdentificationUsesPhysicalC1Energy(testCase)
source = fileread(fullfile(testCase.TestData.repoRoot,'scripts', ...
    'identify_v003_repaired_natural_paths.m'));
testCase.verifyTrue(contains(source,"noMvdcPlant"));
testCase.verifyTrue(contains(source,"wAuxiliary = f(x(:,226));"));
testCase.verifyTrue(contains(source,"auxiliaryPath = 'uMMC_to_W_Vpri';"));
testCase.verifyTrue(contains(source, ...
    'manifest.dedicated_mvdc_capacitor_present = ~noMvdcPlant;'));
end

function testScreenRequiresResidualBoundAndFullSwitchingGate(testCase)
source = fileread(fullfile(testCase.TestData.repoRoot,'scripts', ...
    'screen_v003_no_mvdc_lv_capacitance.m'));
testCase.verifyTrue(contains(source,'residual_bounded_pass_1pct'));
testCase.verifyTrue(contains(source,'frozen_action_replay'));
testCase.verifyTrue(contains(source, ...
    'manifest.full_switching_validation_required = true;'));
testCase.verifyTrue(contains(source, ...
    'manifest.current_controller_switching_validated = false;'));
end
