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
testCase.verifyEqual(cfg.previewEnable,1.0,'AbsTol',eps);
testCase.verifyFalse(isfield(cfg.constraintOverrides,'Vlv_min_V'));
testCase.verifyFalse(isfield(cfg.constraintOverrides,'Vlv_max_V'));
end

function testSingleValidationCandidateIsContinuousNoMvdc720uF(testCase)
cfg = v003_repaired_cases( ...
    'E29_no_mvdc_repaired_no_preview_full_720uF');
testCase.verifyEqual(cfg.modelName, ...
    'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap');
testCase.verifyEqual(cfg.stopTime_s,0.900,'AbsTol',1e-12);
testCase.verifyEqual(cfg.C2_F,720.0e-6,'AbsTol',1e-15);
testCase.verifyEqual(cfg.previewEnable,0.0,'AbsTol',eps);
testCase.verifyTrue(cfg.taskMetricsEnable);
testCase.verifyEqual(cfg.taskEvaluationStart_s,0.220,'AbsTol',1e-12);
testCase.verifyEqual(cfg.qualityEvaluationWindow_s,[0.560 0.660], ...
    'AbsTol',1e-12);
testCase.verifyEqual(cfg.actual.breakTime_s, ...
    [0.210 0.300 0.380 0.680],'AbsTol',1e-12);
testCase.verifyEqual(cfg.actual.breakPower_W, ...
    [0.30e6 1.20e6 2.40e6 0.0],'AbsTol',1e-6);
testCase.verifyEqual(cfg.actual.breakRamp_s, ...
    [0.010 0.010 0.100 0.100],'AbsTol',1e-12);
end

function testNoPreviewAndPreviewFullCasesOnlyTogglePreview(testCase)
cfg0 = v003_repaired_cases( ...
    'E29_no_mvdc_repaired_no_preview_full_720uF');
cfg1 = v003_repaired_cases( ...
    'E30_no_mvdc_repaired_preview_full_720uF');
core0 = rmfield(cfg0,{'id','label','previewEnable'});
core1 = rmfield(cfg1,{'id','label','previewEnable'});
testCase.verifyEqual(cfg0.previewEnable,0.0,'AbsTol',eps);
testCase.verifyEqual(cfg1.previewEnable,1.0,'AbsTol',eps);
testCase.verifyEqual(core0,core1);
end

function testTargetedRepairGateCrossesOriginalCollapseTime(testCase)
cfg = v003_repaired_cases('E31_no_mvdc_structural_repair_0p42s');
testCase.verifyEqual(cfg.previewEnable,0.0,'AbsTol',eps);
testCase.verifyEqual(cfg.stopTime_s,0.420,'AbsTol',1e-12);
testCase.verifyGreaterThan(cfg.stopTime_s,0.411);
testCase.verifyEqual(cfg.C2_F,720.0e-6,'AbsTol',1e-15);
testCase.verifyFalse(cfg.taskMetricsEnable);
testCase.verifyEqual(cfg.actual.breakTime_s, ...
    [0.210 0.300 0.380 0.680],'AbsTol',1e-12);
end

function testIndependentAcAuditLogsRetainFullRecord(testCase)
modelName = 'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
modelFile = fullfile(testCase.TestData.repoRoot,'models',[modelName '.slx']);
load_system(modelFile);
cleanup = onCleanup(@() close_system(modelName,0));
info = sync_v003_repaired(false,modelName);
variables = {'log_Vabc_raw','log_Iabc_raw', ...
    'log_Pgrid_block','log_Qgrid_block'};
for k = 1:numel(variables)
    block = find_system(modelName,'LookUnderMasks','all', ...
        'FollowLinks','on','BlockType','ToWorkspace', ...
        'VariableName',variables{k});
    testCase.verifyNumElements(block,1);
    testCase.verifyEqual(get_param(block{1},'MaxDataPoints'),'inf');
end
testCase.verifyEqual(info.ac_audit_logging.max_data_points,'inf');
clear cleanup
end

function testRunnerPreservesCompletedSolverOutputBeforeMetrics(testCase)
runnerText = fileread(fullfile(testCase.TestData.repoRoot,'scripts', ...
    'run_v003_repaired_case.m'));
checkpointSave = strfind(runnerText, ...
    "save(checkpointFile,'out','caseConfig','plant','values','syncInfo'");
metricsCall = strfind(runnerText, ...
    '[result,data] = compute_metrics(out,caseConfig,plant,elapsed);');
testCase.verifyNotEmpty(checkpointSave);
testCase.verifyNotEmpty(metricsCall);
testCase.verifyLessThan(checkpointSave(1),metricsCall(1));
testCase.verifyTrue(contains(runnerText, ...
    "if exist(checkpointFile,'file') == 2"));
testCase.verifyTrue(contains(runnerText,'checkpointReused = true;'));
end

function testLvCapSequenceIsStrictlyOneCaseAtATime(testCase)
plan = run_v003_no_mvdc_lv_cap_sequence('plan');
testCase.verifyEqual(plan.c2_per_module_uF, ...
    [720 620 520 420 320 220 120 20]);
testCase.verifyEqual(plan.baseline_case_id, ...
    'E30_no_mvdc_repaired_preview_full_720uF');
testCase.verifyEqual(plan.lvdc_band_V,[792 808]);
testCase.verifyTrue(plan.one_case_at_a_time);
testCase.verifyEqual(plan.max_cases_per_invocation,1);
testCase.verifyTrue(plan.stop_on_first_failure);
testCase.verifyTrue(plan.continuous_from_zero);
testCase.verifyFalse(plan.operating_point_used);
end

function testProductionInterfaceHasNoMvdcCapacitance(testCase)
controllerFile = fullfile(testCase.TestData.repoRoot,'controllers', ...
    'SST_Controller_v003_repaired.m');
controllerText = fileread(controllerFile);
testCase.verifyFalse(contains(controllerText,'FF_MvdcBufferCap'));
testCase.verifyFalse(contains(controllerText,'Cmvdc'));
testCase.verifyFalse(contains(controllerText,'wMvdc'));
testCase.verifyFalse(contains(controllerText,'dEMvdc'));
testCase.verifyTrue(contains(controllerText, ...
    'DBG(225) = 0.0; % no dedicated MVDC capacitor'));

defaults = init_v003_repaired_defaults();
testCase.verifyFalse(isfield(defaults,'FF_MvdcBufferCap'));
plant = v003_repaired_plant();
testCase.verifyFalse(isfield(plant,'Cmvdc_F'));
testCase.verifyEqual(plant.modelName, ...
    'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap');
end

function testRetiredNoOpParametersAreAbsent(testCase)
controllerText = fileread(fullfile(testCase.TestData.repoRoot, ...
    'controllers','SST_Controller_v003_repaired.m'));
defaults = init_v003_repaired_defaults();
retired = {'V001_KphaseEnergy','V001_KulEnergy2w','V001_KulDc', ...
    'FF_TaskP0','FF_TaskP1','FF_TaskStart','FF_TaskRamp', ...
    'FF_TaskStepTime','FF_TaskStepWidth','FF_TaskStepPower', ...
    'FF_VoltageMpcStep','V003_StartupInsertionStep'};
for k = 1:numel(retired)
    testCase.verifyFalse(contains(controllerText,retired{k}));
    testCase.verifyFalse(isfield(defaults,retired{k}));
end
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

mask = Simulink.Mask.get([experimentName '/Solid-state Transformer']);
testCase.verifyEqual(mask.getParameter('C1').Prompt, ...
    'DAB primary capacitor C1 per module');
testCase.verifyEqual(mask.getParameter('C2').Prompt, ...
    'Parallel LVdc capacitor C2 per module');
testCase.verifyEqual(get_param([experimentName ...
    '/Solid-state Transformer/DAB1/DAB1/Series RLC Branch2'], ...
    'Capacitance'),'C1');
testCase.verifyEqual(get_param([experimentName ...
    '/Solid-state Transformer/DAB1/DAB1/Series RLC Branch1'], ...
    'Capacitance'),'C2');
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
clear v003_no_mvdc_task_energy_manager_core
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

[reserve,~,~,dEFbsm,dEVpri] = v003_no_mvdc_task_energy_manager_core( ...
    0.0,1.0,predTime,predPower,predSigma,2.0,1.0,0.0,0.0,1.0e9, ...
    0.0,0.0,0.0,wFbsm,wVpri,vcap,vpri,Csm,Cpri, ...
    1097.0,20.0e3/24.0,0.024,0.024,0.99677,8.0e6);

testCase.verifyGreaterThan(reserve,0.0);
testCase.verifyEqual(dEFbsm+dEVpri,reserve,'AbsTol',1.0e-9);
end

function testTwoBufferAllocationHonorsIndividualHeadroom(testCase)
managerFile = fullfile(testCase.TestData.repoRoot,'controllers', ...
    'v003_no_mvdc_task_energy_manager_core.m');
managerText = fileread(managerFile);
testCase.verifyTrue(contains(managerText, ...
    'dEFbsmPreferred = reserve*capacities(1)/total;'));
testCase.verifyTrue(contains(managerText,'reserve-vpriLimit'));
testCase.verifyTrue(contains(managerText,'reserve+vpriLimit'));
end

function testLvCapacitanceHasOneRuntimeSource(testCase)
controllerFile = fullfile(testCase.TestData.repoRoot,'controllers', ...
    'SST_Controller_v003_repaired.m');
controllerText = fileread(controllerFile);
testCase.verifyTrue(contains(controllerText, ...
    'ClvEq = max(abs(real(FF_LvCapEstimate)),1.0e-6);'));
testCase.verifyFalse(contains(controllerText, ...
    'ClvEq = double(Ndab)*720e-6;'));

runnerText = fileread(fullfile(testCase.TestData.repoRoot,'scripts', ...
    'run_v003_repaired_case.m'));
testCase.verifyTrue(contains(runnerText, ...
    'values.FF_LvCapEstimate = plant.Clv_eq_F;'));
testCase.verifyTrue(contains(runnerText, ...
    "[plant.modelName '/Solid-state Transformer'],'C2'"));
end

function testPhysicalDcTerminalRetainsNominalRestoringReference(testCase)
controllerText = fileread(fullfile(testCase.TestData.repoRoot, ...
    'controllers','SST_Controller_v003_repaired.m'));
testCase.verifyTrue(contains(controllerText, ...
    'VhalfCommand = VhalfNominal;'));
testCase.verifyTrue(contains(controllerText, ...
    'vArmRefAP = VhalfCommand - vAcmd'));
testCase.verifyFalse(contains(controllerText, ...
    'VhalfCommand = 0.5*vdcEst;'));
testCase.verifyTrue(contains(controllerText, ...
    'iCircRefA,iCircRefB,iCircRefC,LcircVoltage'));
end

function testProductionDabBalanceIsExactlyZeroSumAndBounded(testCase)
controllerText = fileread(fullfile(testCase.TestData.repoRoot, ...
    'controllers','SST_Controller_v003_repaired.m'));
testCase.verifyTrue(contains(controllerText, ...
    'pBal = project_zero_sum_box(pBalRaw,pBalLim,N);'));
testCase.verifyFalse(contains(controllerText,'pBal = pBal-mean(pBal);'));
testCase.verifyTrue(contains(controllerText, ...
    'function y = project_zero_sum_box(x,limit,N)'));
end

function testAcPredictionUsesPhysicalDifferentialParameters(testCase)
controllerText = fileread(fullfile(testCase.TestData.repoRoot, ...
    'controllers','SST_Controller_v003_repaired.m'));
testCase.verifyTrue(contains(controllerText, ...
    'LacDifferential = 0.5*(LarmSelf+LarmMutual);'));
testCase.verifyTrue(contains(controllerText, ...
    'LacEst = LacSeries+LacDifferential;'));
testCase.verifyTrue(contains(controllerText,'RacSeries = 1.0;'));
testCase.verifyFalse(contains(controllerText, ...
    'iModRefA,iCircRefA,13.0e-3'));

plant = v003_repaired_plant();
testCase.verifyEqual(plant.Lac_equivalent_H,8.299e-3, ...
    'AbsTol',1.0e-12);
testCase.verifyEqual(plant.Rac_series_Ohm,1.0,'AbsTol',eps);
end

function testPrimaryAndLvCapacitanceAreUnambiguous(testCase)
controllerText = fileread(fullfile(testCase.TestData.repoRoot, ...
    'controllers','SST_Controller_v003_repaired.m'));
testCase.verifyTrue(contains(controllerText, ...
    'Cpri,FF_LvCapEstimate,TsCtrl,powerStep'));
testCase.verifyFalse(contains(controllerText,'0.5*720e-6*vp(j)*vp(j)'));
end

function testRemovedCapacitorCannotAffectPerformanceGate(testCase)
runnerText = fileread(fullfile(testCase.TestData.repoRoot,'scripts', ...
    'run_v003_repaired_case.m'));
testCase.verifyFalse(contains(runnerText,'wRemovedMvdcSlope'));
testCase.verifyFalse(contains(runnerText,'Cmvdc_dedicated_F'));
testCase.verifyTrue(contains(runnerText, ...
    "'dedicated_mvdc_capacitor_present',false"));
end

function testArmMagneticEnergyIsNotAReserveError(testCase)
controllerText = fileread(fullfile(testCase.TestData.repoRoot, ...
    'controllers','SST_Controller_v003_repaired.m'));
testCase.verifyTrue(contains(controllerText, ...
    'wMmcBuffer = wFbsm+wVpri+wArmL;'));
testCase.verifyTrue(contains(controllerText, ...
    'wMmcTarget = wFbsmTarget+wVpriTarget+wArmL;'));
testCase.verifyTrue(contains(controllerText, ...
    'common_energy_current_mpc(tAbs,wFbsm+wArmL,wFbsmTarget+wArmL'));
testCase.verifyTrue(contains(controllerText, ...
    'LcircVoltage = LarmSelf-LarmMutual;'));
testCase.verifyTrue(contains(controllerText, ...
    'coupled_arm_energy(real(iAP),real(iAL),LarmSelf,LarmMutual)'));
end

function close_models(productionName,experimentName)
if bdIsLoaded(experimentName)
    close_system(experimentName,0);
end
if bdIsLoaded(productionName)
    close_system(productionName,0);
end
end
