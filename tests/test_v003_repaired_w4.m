classdef test_v003_repaired_w4 < matlab.unittest.TestCase
    %TEST_V003_REPAIRED_W4 Physical power and energy ledger contract.

    methods (TestClassSetup)
        function addRepositoryPaths(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                repoRoot,IncludingSubfolders=true));
        end
    end

    methods (Test)
        function testControllerUsesIndependentDabPowerTruth(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            text = fileread(fullfile(repoRoot,'controllers', ...
                'SST_Controller_v003_repaired.m'));

            testCase.verifyTrue(contains(text,'dab_dc_terminal_power'));
            testCase.verifyTrue(contains(text, ...
                'pPri = dot_vec(vp,ip,n);'));
            testCase.verifyTrue(contains(text, ...
                'pSec = dot_vec(vs,is,n);'));
            testCase.verifyTrue(contains(text,'dab_bridge_power_truth'));
            testCase.verifyFalse(contains(text, ...
                'pDabPhysicalRaw = dot_vec(VdcL,IdcL,Ndab);'));

            runnerText = fileread(fullfile(repoRoot,'scripts', ...
                'run_v003_repaired_case.m'));
            testCase.verifyTrue(contains(runnerText, ...
                "sqrt(mean(iabcTruth.*iabcTruth,'all'))"));
            testCase.verifyTrue(contains(runnerText, ...
                'sPhysical = sqrt(3.0)*vllRms*ilineRms;'));
        end

        function testEnergyHierarchyIsExplicit(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            text = fileread(fullfile(repoRoot,'controllers', ...
                'SST_Controller_v003_repaired.m'));

            required = {'wAP','wAL','wBP','wBL','wCP','wCL', ...
                'wPhaseA','wPhaseB','wPhaseC','wFbsm','wUlA','wUlB', ...
                'wUlC','wVpri','wLv','wArmL','wDabL'};
            for k = 1:numel(required)
                testCase.verifyTrue(contains(text,required{k}));
            end
            testCase.verifyFalse(contains(text,'wMvdc'));
            testCase.verifyTrue(contains(text, ...
                'DBG(225) = 0.0; % no dedicated MVDC capacitor'));
        end

        function testPlantCapacitanceAndInductanceTruth(testCase)
            plant = v003_repaired_plant();
            testCase.verifyEqual(plant.C0_F,1.8e-3,AbsTol=1e-15);
            testCase.verifyEqual(plant.C1_F,720e-6,AbsTol=1e-15);
            testCase.verifyEqual(plant.Clv_eq_F,24*720e-6,AbsTol=1e-15);
            testCase.verifyFalse(isfield(plant,'Cmvdc_F'));
        end

        function testRecordedPhysicalLedgerPasses(testCase)
            metrics = readRecordedMetrics('W5_M0_dab_load_off_50ms_r5');
            testCase.verifyEqual(metrics.power_ledger_pass(1),1);
            testCase.verifyLessThan(metrics.whole_sst_residual_rms_W(1),72e3);
            testCase.verifyLessThan(abs(metrics.whole_sst_residual_mean_W(1)),48e3);
            testCase.verifyEqual(metrics.power_sign_consistent(1),1);
        end

        function testEnergyWindowAuditAccountsForTbeNumericalLoss(testCase)
            limits = v003_repaired_constraints();
            t = (0:50e-6:0.020).';
            loadPower = 2.4e6*ones(size(t));
            componentLoss = 120e3*ones(size(t));
            dabCopperLoss = 6e3*ones(size(t));
            numericalLoss = 64e3*ones(size(t));
            storedPower = 25e3;
            storedEnergy = 140e3+storedPower*t;
            acPower = loadPower+componentLoss+dabCopperLoss+ ...
                numericalLoss+storedPower;
            trace = table(t,acPower,loadPower,componentLoss,dabCopperLoss, ...
                storedEnergy,numericalLoss, ...
                'VariableNames',{'time_s','P_ac_true_W', ...
                'P_load_W','P_loss_total_est_W','P_DAB_copper_W','W_total_J', ...
                'P_DAB_tbe_module_event_W'});
            result = struct('ledger_normal_start_s',0.005, ...
                'whole_sst_residual_rms_W',300e3, ...
                'whole_sst_residual_mean_W',64e3, ...
                'power_sign_consistent',true);
            cfg = struct('powerguiSolver', ...
                'Tustin/Backward Euler (TBE)');

            [audited,auditedTrace] = ...
                finalize_v003_whole_sst_energy_audit( ...
                result,trace,cfg,limits);

            testCase.verifyEqual(audited.whole_sst_energy_audit_window_s, ...
                1e-3,AbsTol=eps);
            testCase.verifyLessThan(audited.whole_sst_residual_rms_W,1e-6);
            testCase.verifyLessThan(abs( ...
                audited.whole_sst_residual_mean_W),1e-6);
            testCase.verifyEqual(audited.whole_sst_numerical_loss_mean_W, ...
                64e3,AbsTol=1e-9);
            testCase.verifyEqual(audited.whole_sst_dab_copper_loss_mean_W, ...
                6e3,AbsTol=1e-9);
            testCase.verifyTrue(audited.power_ledger_pass);
            testCase.verifyTrue(ismember( ...
                'r_whole_SST_energy_window_W', ...
                auditedTrace.Properties.VariableNames));
        end

        function testWholeSstDeductsDabCopperExactlyOnce(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            finalizer = fileread(fullfile(repoRoot,'scripts', ...
                'finalize_v003_whole_sst_energy_audit.m'));
            controller = fileread(fullfile(repoRoot,'controllers', ...
                'SST_Controller_v003_ac2_energy_trajectory.m'));

            testCase.verifyEqual(count(finalizer,'-pDabCopper'),1);
            testCase.verifyTrue(contains(finalizer, ...
                'trace.P_loss_total_est_W-pDabCopper-pNumerical'));
            testCase.verifyTrue(contains(controller, ...
                'pLossSample = limit_scalar(pGridFilt-pDabFilt-dWMeasured'));
            testCase.verifyTrue(contains(controller,'DBG(249) = pTotalLossEstimate;'));
            testCase.verifyTrue(contains(controller,'DBG(238) = pDabCopperLossRaw;'));
        end
    end
end

function metrics = readRecordedMetrics(caseId)
repoRoot = fileparts(fileparts(mfilename('fullpath')));
metrics = readtable(fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '_metrics.csv']),TextType='string');
end
