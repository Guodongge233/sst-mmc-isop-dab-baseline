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
            testCase.verifyTrue(contains(text, ...
                'joint_absolute_arm_energy_mpc'));
            testCase.verifyTrue(contains(text, ...
                'startup_slew_absolute_circulating_reference'));
            testCase.verifyFalse(contains(text, ...
                'joint_arm_energy_distribution_mpc'));
            testCase.verifyFalse(contains(text,'tauGrid = 37.0e-3'));
            testCase.verifyFalse(contains(text,'0.80*energyDelta'));
            testCase.verifyFalse(contains(text,'circ_pr_2w'));
            testCase.verifyFalse(contains(text,'slew_vector3('));
            testCase.verifyTrue(contains(text, ...
                'commonCurrent+distribution(phase)'));
            testCase.verifyTrue(contains(text, ...
                '-2.0*ePhase(phase)*iCandidate'));
            testCase.verifyTrue(contains(text, ...
                '0.5*Vdc*iLine(phase)'));
        end

        function testArmEnergyAllocatorIsZeroSumAndConstraintFirst(testCase)
            report = audit_v003_arm_energy_allocator(false);

            testCase.verifyEqual(sum([report.selected_distribution_A, ...
                report.selected_distribution_B, ...
                report.selected_distribution_C]), ...
                0.0,AbsTol=1e-9);
            testCase.verifyLessThan(report.selected_hard_violation_J, ...
                report.hold_hard_violation_J);
            testCase.verifyLessThan(report.selected_arm_spread_J, ...
                report.hold_arm_spread_J);
            testCase.verifyGreaterThan(report.selected_arm_min_J, ...
                report.hold_arm_min_J);
            testCase.verifyLessThan(report.selected_arm_max_J, ...
                report.hold_arm_max_J);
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
