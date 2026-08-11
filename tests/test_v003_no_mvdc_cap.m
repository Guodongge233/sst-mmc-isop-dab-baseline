function tests = test_v003_no_mvdc_cap
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
testCase.TestData.repoRoot = repoRoot;
end

function testExperimentConfiguration(testCase)
cfg = v003_repaired_cases('E1_no_mvdc_cap_preview_full');
testCase.verifyEqual(cfg.modelName, ...
    'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap');
testCase.verifyEqual(cfg.parameterOverrides.FF_MvdcBufferCap,0.0, ...
    'AbsTol',eps);
testCase.verifyEqual(cfg.previewEnable,1.0,'AbsTol',eps);
testCase.verifyEqual(cfg.constraintOverrides.Vlv_min_V,760.0, ...
    'AbsTol',eps);
testCase.verifyEqual(cfg.constraintOverrides.Vlv_max_V,840.0, ...
    'AbsTol',eps);
end

function testControllerUsesConfiguredMvdcCapacitance(testCase)
controllerFile = fullfile(testCase.TestData.repoRoot,'controllers', ...
    'SST_Controller_v003_repaired.m');
controllerText = fileread(controllerFile);
testCase.verifyNotEmpty(regexp(controllerText, ...
    'Cmvdc\s*=\s*max\(real\(FF_MvdcBufferCap\),0\.0\);','once'));
testCase.verifyEmpty(regexp(controllerText, ...
    'Cmvdc\s*=\s*4\.0e-3;','once'));
end

function testExperimentalModelRemovesOnlyDedicatedBuffer(testCase)
productionName = 'TFFMMC_fullMMC_ISOPDAB_v003_repaired';
experimentName = ...
    'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
productionFile = fullfile(testCase.TestData.repoRoot,'models', ...
    [productionName '.slx']);
experimentFile = fullfile(testCase.TestData.repoRoot,'models', ...
    [experimentName '.slx']);
load_system(productionFile);
load_system(experimentFile);
cleanup = onCleanup(@() close_models(productionName,experimentName));

productionBuffer = find_system([productionName '/Solid-state Transformer'], ...
    'SearchDepth',1,'LookUnderMasks','all','FollowLinks','on', ...
    'Name','MVDC_Buffer_Capacitor');
experimentBuffer = find_system([experimentName '/Solid-state Transformer'], ...
    'SearchDepth',1,'LookUnderMasks','all','FollowLinks','on', ...
    'Name','MVDC_Buffer_Capacitor');
testCase.verifyNumElements(productionBuffer,1);
testCase.verifyEmpty(experimentBuffer);
clear cleanup
end

function testEveryFullTaskCaseUsesCompleteGate(testCase)
runnerFile = fullfile(testCase.TestData.repoRoot,'scripts', ...
    'run_v003_repaired_case.m');
runnerText = fileread(runnerFile);
testCase.verifyNotEmpty(regexp(runnerText, ...
    'isFullTask\s*=\s*logical\(cfg\.taskMetricsEnable\);','once'));
testCase.verifyEmpty(regexp(runnerText, ...
    'isW7\s*=\s*startsWith','once'));
end

function testZeroCapacitanceGetsZeroMvdcAllocation(testCase)
clear v003_task_energy_manager_core
predTime = zeros(1,128);
predPower = zeros(1,128);
predSigma = zeros(1,128);
predTime(1:2) = [0.0 1.0];
predPower(1:2) = [2.4e6 2.4e6];
vcap = 1097.0*ones(1,132);
vpri = (20.0e3/24.0)*ones(1,24);
Csm = 1.8e-3;
Cpri = 720e-6;
wFbsm = 0.5*Csm*sum(vcap.^2);
wVpri = 0.5*Cpri*sum(vpri.^2);

[reserve,~,~,dEMvdc] = v003_task_energy_manager_core( ...
    0.0,1.0,predTime,predPower,predSigma,2.0,1.0,0.0,0.0,1.0e9, ...
    0.0,0.0,0.0,0.0,wFbsm,wVpri,20.0e3,vcap,vpri,0.0,Csm,Cpri, ...
    1097.0,20.0e3/24.0,8.0e6);

testCase.verifyGreaterThan(reserve,0.0);
testCase.verifyEqual(dEMvdc,0.0,'AbsTol',1.0e-9);
end

function close_models(productionName,experimentName)
if bdIsLoaded(experimentName)
    close_system(experimentName,0);
end
if bdIsLoaded(productionName)
    close_system(productionName,0);
end
end
