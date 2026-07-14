classdef test_v003_repaired_w5 < matlab.unittest.TestCase
    %TEST_V003_REPAIRED_W5 Hierarchical MMC energy-control gate.

    methods (TestClassSetup)
        function addRepositoryPaths(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                repoRoot,IncludingSubfolders=true));
        end
    end

    methods (Test)
        function testPhysicalFiniteCandidateControllerReplacedLegacyModel(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            text = fileread(fullfile(repoRoot,'controllers', ...
                'SST_Controller_v003_repaired.m'));

            testCase.verifyTrue(contains(text,'mmc_physical_energy_fcs_mpc'));
            testCase.verifyTrue(contains(text, ...
                'joint_predictive_circulating_voltage'));
            testCase.verifyTrue(contains(text,'common_energy_current_mpc'));
            testCase.verifyFalse(contains(text,'tauGrid = 37.0e-3'));
            testCase.verifyFalse(contains(text,'0.80*energyDelta'));
            testCase.verifyFalse(contains(text,'circ_pr_2w'));
        end

        function testRecordedM0Passes(testCase)
            metrics = readRecordedMetrics('W5_M0_dab_load_off_50ms_r5');

            testCase.verifyEqual(metrics.pass(1),1);
            testCase.verifyEqual(metrics.mmc_energy_stability_pass(1),1);
            testCase.verifyEqual(metrics.current_balance_pass(1),1);
            testCase.verifyLessThan(metrics.arm_current_raw_peak_A(1),1200);
            testCase.verifyLessThan(abs(metrics.W_fbsm_slope_W(1)),24e3);
            testCase.verifyLessThan(metrics.iCirc_control_rms_max_A(1),40);
            testCase.verifyGreaterThan(metrics.iCirc_rms_max_A(1), ...
                metrics.iCirc_control_rms_max_A(1));
        end
    end
end

function metrics = readRecordedMetrics(caseId)
repoRoot = fileparts(fileparts(mfilename('fullpath')));
metrics = readtable(fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '_metrics.csv']),TextType='string');
end
