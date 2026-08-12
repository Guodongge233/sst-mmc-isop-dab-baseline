classdef test_v003_repaired_w0 < matlab.unittest.TestCase
    %TEST_V003_REPAIRED_W0 Production AC path and continuous-run contract.

    methods (TestClassSetup)
        function addRepositoryPaths(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                repoRoot,IncludingSubfolders=true));
        end
    end

    methods (Test)
        function testProductionControllerHasOnlyA2Path(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            text = fileread(fullfile(repoRoot,'controllers', ...
                'SST_Controller_v003_repaired.m'));

            testCase.verifyTrue(contains(text, ...
                '[ea,eb,ec,vllClosure] = ...'));
            testCase.verifyTrue(contains(text, ...
                'pGridTrue = ea*iA + eb*iB + ec*iC;'));
            testCase.verifyTrue(contains(text, ...
                'current_ref_pq_abc( ...'));
            testCase.verifyTrue(contains(text, ...
                'ea,eb,ec,currentRamp*pGridToMmc,0.0,Imax)'));
            testCase.verifyFalse(contains(text,'V003_AcVoltageMode'));
            testCase.verifyFalse(contains(text,'eaLegacy'));
            testCase.verifyFalse(contains(text,'eaAnalytical'));
            testCase.verifyFalse(contains(text,'pGridPseudoRaw'));
        end

        function testSinglePreviewSwitchAndFixedDbgWidth(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            text = fileread(fullfile(repoRoot,'controllers', ...
                'SST_Controller_v003_repaired.m'));

            testCase.verifyTrue(contains(text,'V003_TaskPreviewEnable'));
            testCase.verifyFalse(contains(text,'FF_EnableMmcLongPreview'));
            testCase.verifyTrue(contains(text,'DBG = zeros(256,1);'));
        end

        function testContinuousRunnerCannotLoadOperatingPoint(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            text = fileread(fullfile(repoRoot,'scripts', ...
                'run_v003_repaired_case.m'));

            testCase.verifyTrue(contains(text,"'StartTime','0'"));
            testCase.verifyTrue(contains(text,"'LoadInitialState','off'"));
            testCase.verifyFalse(contains(text,"'LoadInitialState','on'"));
            testCase.verifyFalse(contains(lower(text),'commonop'));
        end

        function testPhysicalPlantConstants(testCase)
            cfg = v003_repaired_plant();

            testCase.verifyEqual(cfg.C0_F,1.8e-3,AbsTol=1e-15);
            testCase.verifyEqual(cfg.C1_F,720e-6,AbsTol=1e-15);
            testCase.verifyEqual(cfg.C2_F,720e-6,AbsTol=1e-15);
            testCase.verifyEqual(cfg.Clv_eq_F,720e-6*24,AbsTol=1e-15);
            testCase.verifyFalse(isfield(cfg,'Cmvdc_F'));
            testCase.verifyEqual(cfg.Lac_equivalent_H,8.299e-3,AbsTol=1e-15);
            testCase.verifyEqual(cfg.Rac_series_Ohm,1.0,AbsTol=1e-15);
        end

        function testRecordedSmokeCasePassesAcTruth(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            metricsFile = fullfile(repoRoot,'results','repaired_v003', ...
                'W0_ac_truth_smoke','W0_ac_truth_smoke_metrics.csv');
            metrics = readtable(metricsFile,TextType='string');

            testCase.verifyEqual(metrics.ac_truth_pass(1),1);
            testCase.verifyEqual(metrics.P_physical_bound_pass(1),1);
            testCase.verifyEqual(metrics.P_block_agreement_pass(1),1);
            testCase.verifyEqual(metrics.P_clarke_agreement_pass(1),1);
            testCase.verifyEqual(metrics.PF_bound_pass(1),1);
            testCase.verifyEqual(metrics.arm_current_raw_peak_time_s(1), ...
                2e-6,AbsTol=1e-12);
            testCase.verifyGreaterThan(metrics.arm_current_raw_peak_A(1),2400);
        end
    end
end
