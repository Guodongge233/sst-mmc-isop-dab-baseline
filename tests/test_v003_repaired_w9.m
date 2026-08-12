classdef test_v003_repaired_w9 < matlab.unittest.TestCase
    % W9 robust task-energy manager and production integration contract.

    properties
        RepoRoot
    end

    methods (TestClassSetup)
        function addRepositoryToPath(testCase)
            testCase.RepoRoot = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                testCase.RepoRoot,IncludingSubfolders=true));
        end
    end

    methods (Test)
        function testNoPreviewProducesExactlyZeroReserveAction(testCase)
            trace = run_manager_trace(false,0.10,inf,inf);

            testCase.verifyEqual(trace.reserve_J,zeros(height(trace),1));
            testCase.verifyEqual(trace.reserveRate_W,zeros(height(trace),1));
            testCase.verifyEqual(trace.deltaFbsm_J,zeros(height(trace),1));
            testCase.verifyEqual(trace.deltaVpri_J,zeros(height(trace),1));
            testCase.verifyEqual(trace.infeasible,zeros(height(trace),1));
            testCase.verifyEqual(trace.slack_J,zeros(height(trace),1));
        end

        function testPreviewBuildsThenRestoresFiniteReserve(testCase)
            trace = run_manager_trace(true,0.10,inf,inf);
            before = trace.time_s < 0.10;

            testCase.verifyGreaterThan(max(trace.reserve_J(before)),500.0);
            testCase.verifyLessThan(max(trace.reserve_J(before)),10.0e3);
            testCase.verifyGreaterThan(max(trace.reserveRate_W(before)),0.0);
            testCase.verifyLessThan(abs(trace.reserve_J(end)),500.0);
            testCase.verifyEqual(max(trace.infeasible),0.0);
            testCase.verifyEqual(trace.reserve_J,trace.deltaFbsm_J+ ...
                trace.deltaVpri_J,AbsTol=1e-9);
        end

        function testCancellationAndDropoutRemoveOvercharge(testCase)
            cancelled = run_manager_trace(true,0.095,0.085,inf);
            dropped = run_manager_trace(true,0.095,inf,0.085);
            beforeCancel = cancelled.time_s < 0.085;
            beforeDrop = dropped.time_s < 0.085;

            testCase.verifyGreaterThan(max(cancelled.reserve_J(beforeCancel)),100.0);
            testCase.verifyLessThan(cancelled.reserve_J(end), ...
                max(cancelled.reserve_J(beforeCancel)));
            testCase.verifyLessThan(min(cancelled.reserveRate_W( ...
                cancelled.time_s >= 0.085)),0.0);
            testCase.verifyGreaterThan(max(dropped.reserve_J(beforeDrop)),100.0);
            testCase.verifyLessThan(abs(dropped.reserve_J(end)),500.0);
            testCase.verifyLessThan(min(dropped.reserveRate_W( ...
                dropped.time_s >= 0.085)),0.0);
        end

        function testHeadroomComesFromActualCapacitorVoltages(testCase)
            nominal = manager_headroom(1097.0,833.333333333333);
            high = manager_headroom(1.095*1097.0,1.295*833.333333333333);
            low = manager_headroom(0.905*1097.0,0.705*833.333333333333);

            testCase.verifyGreaterThan(nominal(1),high(1));
            testCase.verifyGreaterThan(nominal(2),low(2));
            testCase.verifyGreaterThan(high(2),nominal(2));
            testCase.verifyGreaterThan(low(1),nominal(1));
        end

        function testProductionUsesRobustMmcOnlyEnergyTrajectory(testCase)
            controller = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'SST_Controller_v003_repaired.m'));
            manager = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'v003_no_mvdc_task_energy_manager_core.m'));
            dabStart = strfind(controller,'dab_lv_voltage_fcs_mpc(');
            dabEnd = strfind(controller,'dab_bridge_power_truth(');
            dabCall = controller(dabStart(1):dabEnd(1)-1);

            testCase.verifyTrue(contains(controller, ...
                'wMmcTarget,pMmcPreview,PgridLimit'));
            testCase.verifyFalse(contains(dabCall,'FF_Pred'));
            testCase.verifyTrue(contains(controller, ...
                'DBG(58) = pDabShortPreview'));
            testCase.verifyTrue(contains(manager,'rhoReserve = 0.70'));
            testCase.verifyTrue(contains(manager,'pathTau = 4.3579e-3'));
            testCase.verifyTrue(contains(manager, ...
                'pathGain = min(max(pathGainInput,0.80),1.20)'));
            testCase.verifyTrue(contains(manager,'for s1 = -1:1'));
            testCase.verifyTrue(contains(manager,'for s2 = -1:1'));
            testCase.verifyTrue(contains(manager,'for s3 = -1:1'));
            testCase.verifyTrue(contains(manager,'for s4 = -1:1'));
            testCase.verifyFalse(contains(manager,'Kff'));
            testCase.verifyFalse(contains(controller,'future_task_energy_delta'));
            testCase.verifyFalse(contains(controller,'ff_task_power'));
        end

        function testForecastInterfaceHasFixedCodegenDimensions(testCase)
            cfg = init_v003_repaired_defaults();

            testCase.verifySize(cfg.FF_PredTime,[1 128]);
            testCase.verifySize(cfg.FF_PredPower,[1 128]);
            testCase.verifySize(cfg.FF_PredSigma,[1 128]);
            testCase.verifyEqual(cfg.FF_PredN,0.0);
            testCase.verifyEqual(cfg.FF_PredValid,0.0);
            testCase.verifyEqual(cfg.FF_TaskCancel,0.0);
        end
    end
end

function trace = run_manager_trace(enable,eventTime,cancelTime,dropTime)
clear v003_no_mvdc_task_energy_manager_core
t = (0:1e-3:0.16)';
predTime = linspace(0.0,0.20,128);
xPred = min(max((predTime-eventTime)/5.0e-3,0.0),1.0);
predPower = 1.2e6+1.2e6*(xPred.^2.*(3.0-2.0*xPred));
predSigma = zeros(1,128);
data = zeros(numel(t),8);
for k = 1:numel(t)
    xLoad = min(max((t(k)-eventTime)/5.0e-3,0.0),1.0);
    loadPower = 1.2e6+1.2e6*xLoad*xLoad*(3.0-2.0*xLoad);
    valid = double(t(k) < dropTime);
    cancel = double(t(k) >= cancelTime);
    [e,~,~,dFbsm,dVpri,pRate,infeasible,slack] = ...
        manager_call(t(k),double(enable),predTime,predPower,predSigma, ...
        valid,cancel,cancelTime,loadPower,1097.0, ...
        833.333333333333);
    data(k,:) = [e,pRate,dFbsm,dVpri,infeasible,slack,valid,cancel];
end
trace = array2table([t data],'VariableNames',{'time_s','reserve_J', ...
    'reserveRate_W','deltaFbsm_J','deltaVpri_J', ...
    'infeasible','slack_J','predValid','taskCancel'});
end

function headroom = manager_headroom(vcapValue,vpriValue)
clear v003_no_mvdc_task_energy_manager_core
predTime = linspace(0.0,0.20,128);
predPower = 1.2e6*ones(1,128);
predSigma = zeros(1,128);
[~,~,~,~,~,~,~,~,~,~,~,~,~,up,down] = manager_call( ...
    0.0,1.0,predTime,predPower,predSigma,1.0,0.0,inf,1.2e6, ...
    vcapValue,vpriValue);
headroom = [up down];
end

function varargout = manager_call(t,enable,predTime,predPower,predSigma, ...
    valid,cancel,cancelTime,pLoad,vcapValue,vpriValue)
Csm = 1.8e-3;
Cpri = 720e-6;
VcapNom = 1097.0;
VpriNom = 833.333333333333;
vcap = vcapValue*ones(1,132);
vpri = vpriValue*ones(1,24);
wFbsm = 0.5*Csm*sum(vcap.^2);
wVpri = 0.5*Cpri*sum(vpri.^2);
[varargout{1:nargout}] = v003_no_mvdc_task_energy_manager_core( ...
    t,enable,predTime,predPower,predSigma,128.0,valid,0.0, ...
    cancel,cancelTime,pLoad,pLoad,pLoad,wFbsm,wVpri, ...
    vcap,vpri,Csm,Cpri,VcapNom,VpriNom,0.024,0.024,0.99677,8.0e6);
end
