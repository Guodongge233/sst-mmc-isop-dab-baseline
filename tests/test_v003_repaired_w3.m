classdef test_v003_repaired_w3 < matlab.unittest.TestCase
    %TEST_V003_REPAIRED_W3 Current mapping and joint alpha-beta MPC gates.

    methods (TestClassSetup)
        function addRepositoryPaths(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                repoRoot,IncludingSubfolders=true));
        end
    end

    methods (Test)
        function testUniqueRecordedCurrentMapping(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            fileName = fullfile(repoRoot,'results','repaired_v003', ...
                'W3_current_mapping','mapping_summary.json');
            summary = jsondecode(fileread(fileName));

            testCase.verifyTrue(summary.unique_identity_mapping);
            testCase.verifyEqual(summary.phase_order(:).',[1 2 3]);
            testCase.verifyEqual(summary.signs(:).',[1 1 1]);
            testCase.verifyLessThan(summary.rms_error_A,1e-6);
            testCase.verifyGreaterThan(summary.second_best_rms_error_A,0.1);
        end

        function testProductionControllerUsesJointVectorPath(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            text = fileread(fullfile(repoRoot,'controllers', ...
                'SST_Controller_v003_repaired.m'));

            testCase.verifyTrue(contains(text,'joint_alpha_beta_current_mpc'));
            testCase.verifyTrue(contains(text,'current_ref_pq_abc'));
            testCase.verifyTrue(contains(text,'negative_sequence_to_stationary'));
            testCase.verifyTrue(contains(text, ...
                'iArmDerivedA = real(iAL) - real(iAP);'));
            testCase.verifyFalse(contains(text,'robust_predictive_phase_voltage'));
            testCase.verifyFalse(contains(text,'current_loop_voltage_stage3'));
            testCase.verifyFalse(contains(text,'max_abs(iabcMeas) > 1.0'));
        end

        function testRecordedNoLoadVectorMpcPasses(testCase)
            metrics = readRecordedMetrics('W3_joint_no_load_50ms');

            testCase.verifyEqual(metrics.pass(1),1);
            testCase.verifyEqual(metrics.current_balance_pass(1),1);
            testCase.verifyLessThan(metrics.phase_rms_mismatch_ratio(1),0.02);
            testCase.verifyLessThan(metrics.negative_sequence_ratio(1),0.02);
            testCase.verifyLessThan(metrics.arm_mapping_residual_max_A(1),1e-6);
            testCase.verifyLessThan(metrics.current_sum_max_A(1),1e-6);
            testCase.verifyLessThan(metrics.arm_current_raw_peak_A(1),1200);
            testCase.verifyEqual(metrics.ac_truth_pass(1),1);
        end

        function testCurrentReferenceAndMeasuredRmsAreSymmetric(testCase)
            metrics = readRecordedMetrics('W3_joint_no_load_50ms');
            measured = [metrics.iA_rms_A(1) metrics.iB_rms_A(1) ...
                metrics.iC_rms_A(1)];
            reference = [metrics.iRefA_rms_A(1) metrics.iRefB_rms_A(1) ...
                metrics.iRefC_rms_A(1)];

            testCase.verifyLessThan((max(measured)-min(measured))/ ...
                mean(measured),0.02);
            testCase.verifyEqual(reference,[0 0 0],AbsTol=1e-12);
        end
    end
end

function metrics = readRecordedMetrics(caseId)
repoRoot = fileparts(fileparts(mfilename('fullpath')));
metrics = readtable(fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '_metrics.csv']),TextType='string');
end
