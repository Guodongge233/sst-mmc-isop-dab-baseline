classdef test_v003_repaired_w2 < matlab.unittest.TestCase
    %TEST_V003_REPAIRED_W2 Synchronized, current-limited startup contract.

    methods (TestClassSetup)
        function addRepositoryPaths(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                repoRoot,IncludingSubfolders=true));
        end
    end

    methods (Test)
        function testStartupSupervisorAndPairFcsAreProductionPaths(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            text = fileread(fullfile(repoRoot,'controllers', ...
                'SST_Controller_v003_repaired.m'));

            testCase.verifyTrue(contains(text,'startup_breaker_supervisor'));
            testCase.verifyTrue(contains(text,'phase_arm_pair_fcs'));
            testCase.verifyTrue(contains(text,'currentRamp*pGridToMmc'));
            testCase.verifyFalse(contains(text,'phase_arm_ps_pwm'));
            testCase.verifyFalse(contains(text,'phase_arm_nlm_predictive'));
        end

        function testRecordedCloseCasePassesRawCurrentGate(testCase)
            metrics = readRecordedMetrics('W2_startup_ramp_35ms');

            testCase.verifyEqual(metrics.continuous_from_zero(1),1);
            testCase.verifyEqual(metrics.operating_point_used(1),0);
            testCase.verifyEqual(metrics.breaker_closed(1),1);
            testCase.verifyEqual(metrics.startup_current_pass(1),1);
            testCase.verifyLessThan(metrics.arm_current_raw_peak_A(1),1200);
            testCase.verifyLessThan(metrics.breaker_close_time_s(1),0.0101);
            testCase.verifyGreaterThan(metrics.breaker_close_time_s(1),0.0098);
            testCase.verifyLessThan( ...
                metrics.arm_voltage_match_error_at_close_V(1),1200);
        end

        function testRecordedRampCasePreservesEarlySamples(testCase)
            metrics = readRecordedMetrics('W2_startup_ramp_35ms');

            testCase.verifyEqual(metrics.pass(1),1);
            testCase.verifyEqual(metrics.ac_truth_pass(1),1);
            testCase.verifyEqual(metrics.current_reference_ramp_final(1),1, ...
                AbsTol=1e-12);
            testCase.verifyLessThan(metrics.arm_current_raw_peak_A(1),1200);
            testCase.verifyLessThan(metrics.arm_current_raw_peak_time_s(1),2e-3);
            testCase.verifyEqual(metrics.startup_state_final(1),5);
        end

        function testBreakerIsMonotonicAndInsertionStepIsBounded(testCase)
            trace = readRecordedTrace('W2_startup_ramp_35ms');
            breaker = trace.breakerCmd;

            testCase.verifyGreaterThanOrEqual(min(diff(breaker)),0);
            testCase.verifyEqual(unique(trace.startupState).',0:5);
            armed = trace.time_s > 3e-6;
            countNames = {'nAP','nAL','nBP','nBL','nCP','nCL'};
            for k = 1:numel(countNames)
                count = trace.(countNames{k})(armed);
                testCase.verifyLessThanOrEqual(max(abs(diff(count))),1, ...
                    sprintf('%s changes by more than one level after arming.', ...
                    countNames{k}));
            end
        end
    end
end

function metrics = readRecordedMetrics(caseId)
repoRoot = fileparts(fileparts(mfilename('fullpath')));
metrics = readtable(fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '_metrics.csv']),TextType='string');
end

function trace = readRecordedTrace(caseId)
repoRoot = fileparts(fileparts(mfilename('fullpath')));
trace = readtable(fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '_startup_trace.csv']));
end
