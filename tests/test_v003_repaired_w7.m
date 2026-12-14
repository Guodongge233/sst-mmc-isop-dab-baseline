classdef test_v003_repaired_w7 < matlab.unittest.TestCase
    % W7 strong no-preview scenario and hard-gate contract.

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
        function testR0UsesFullIndependentTaskProfile(testCase)
            cfg = v003_repaired_cases('R0_repaired_no_preview');

            testCase.verifyEqual(cfg.previewEnable,0.0);
            testCase.verifyEqual(cfg.stopTime_s,0.900,AbsTol=eps);
            testCase.verifyTrue(cfg.taskMetricsEnable);
            testCase.verifyEqual(cfg.taskEvaluationStart_s,0.220,AbsTol=eps);
            testCase.verifyTrue(cfg.actual.profileEnable);
            testCase.verifyEqual(cfg.actual.breakCount,4.0);
            testCase.verifyEqual(cfg.actual.breakTime_s, ...
                [0.210 0.300 0.380 0.680],AbsTol=eps);
            testCase.verifyEqual(cfg.actual.breakRamp_s, ...
                [0.010 0.010 0.100 0.040],AbsTol=eps);
            testCase.verifyEqual(cfg.actual.breakPower_W, ...
                [0.30e6 1.20e6 2.40e6 1.60e6]);
        end

        function testPhysicalLoadDoesNotReadForecast(testCase)
            source = fileread(fullfile(testCase.RepoRoot,'loads', ...
                'Actual_Load_Trace_v003_phase01.m'));

            testCase.verifyFalse(contains(source,'FF_Task'));
            testCase.verifyTrue(contains(source,'staged_task_power'));
            testCase.verifyTrue(contains(source,'V003_ActualBreakTime'));
            testCase.verifyTrue(contains(source,'V003_ActualBreakPower'));
        end

        function testRunnerAppliesWholeTaskHardGate(testCase)
            source = fileread(fullfile(testCase.RepoRoot,'scripts', ...
                'run_v003_repaired_case.m'));
            status = fileread(fullfile(testCase.RepoRoot,'scripts', ...
                'v003_repaired_case_status.m'));

            testCase.verifyTrue(contains(source, ...
                'values.V003_ActualProfileEnable'));
            testCase.verifyTrue(contains(source,'task_scenario_metrics'));
            testCase.verifyTrue(contains(source, ...
                'v003_repaired_case_status(cfg,result)'));
            testCase.verifyTrue(contains(status, ...
                'result.task_hard_constraints_pass'));
            testCase.verifyTrue(contains(source, ...
                'task_final_total_energy_slope_W'));
            testCase.verifyTrue(contains(source, ...
                'task_vlv_rms_error_V'));
        end

        function testLoadChartIsHashSynchronized(testCase)
            plant = v003_repaired_plant();
            info = sync_v003_repaired(false,plant.modelName);
            testCase.addTeardown(@() close_system(plant.modelName,0));
            root = sfroot;
            chart = find(root,'-isa','Stateflow.EMChart', ...
                'Path',[plant.modelName '/CPL_Load_Current_Ref']);
            timeData = find(chart,'-isa','Stateflow.Data', ...
                'Name','V003_ActualBreakTime');
            powerData = find(chart,'-isa','Stateflow.Data', ...
                'Name','V003_ActualBreakPower');

            testCase.verifyEqual(info.load_source_body_sha256, ...
                info.load_chart_body_sha256_after);
            testCase.verifyEqual(timeData.Props.Array.Size,'[1 4]');
            testCase.verifyEqual(powerData.Props.Array.Size,'[1 4]');
        end

        function testTaskConstraintsAreShared(testCase)
            limits = v003_repaired_constraints();

            testCase.verifyEqual(limits.Vlv_min_V,792.0);
            testCase.verifyEqual(limits.Vlv_max_V,808.0);
            testCase.verifyEqual(limits.Vdc_bus_min_V,18.0e3);
            testCase.verifyEqual(limits.Vdc_bus_max_V,22.0e3);
            testCase.verifyEqual(limits.final_buffer_energy_slope_max_W,48e3);
            testCase.verifyEqual(limits.final_total_energy_slope_max_W,72e3);
        end

        function testCurrentReferenceSlewUsesSynchronousFrame(testCase)
            source = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'SST_Controller_v003_repaired.m'));

            testCase.verifyTrue(contains(source, ...
                'slew_current_reference_dq(tAbs,theta'));
            testCase.verifyFalse(contains(source, ...
                'slew_vector3(tAbs,iArefRaw'));
            report = audit_v003_reference_slew(false);
            testCase.verifyGreaterThan(report.new_vector_mean_A,419.0);
            testCase.verifyLessThan(report.new_tracking_rms_A,0.5);
            testCase.verifyGreaterThan(report.old_tracking_rms_A,100.0);
        end
    end
end
