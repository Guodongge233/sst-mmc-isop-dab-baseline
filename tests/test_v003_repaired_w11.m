classdef test_v003_repaired_w11 < matlab.unittest.TestCase
    % Final same-controller full-switching and claim-scope checks.

    properties
        RepoRoot
        ResultRoot
        R0Root
        R5Root
    end

    methods (TestClassSetup)
        function locateEvidence(testCase)
            testCase.RepoRoot = fileparts(fileparts(mfilename('fullpath')));
            testCase.ResultRoot = fullfile(testCase.RepoRoot,'results', ...
                'repaired_v003','W11_final');
            testCase.R0Root = fullfile(testCase.RepoRoot,'results', ...
                'repaired_v003','R0_same_controller_no_preview_full', ...
                'R0_same_controller_no_preview_full');
            testCase.R5Root = fullfile(testCase.RepoRoot,'results', ...
                'repaired_v003','R5_robust_task_energy_full', ...
                'R5_robust_task_energy_full');
        end
    end

    methods (Test)
        function testOnlyPreviewToggleDiffersInCaseConfig(testCase)
            cfg0 = v003_repaired_cases( ...
                'R0_same_controller_no_preview_full');
            cfg5 = v003_repaired_cases('R5_robust_task_energy_full');
            core0 = rmfield(cfg0,{'id','label','previewEnable'});
            core5 = rmfield(cfg5,{'id','label','previewEnable'});

            testCase.verifyEqual(cfg0.previewEnable,0.0);
            testCase.verifyEqual(cfg5.previewEnable,1.0);
            testCase.verifyEqual(core0,core5);
        end

        function testProductionAndLoadHashesAreIdentical(testCase)
            m0 = jsondecode(fileread(testCase.R0Root+"_manifest.json"));
            m5 = jsondecode(fileread(testCase.R5Root+"_manifest.json"));
            ignored = {'id','label','previewEnable'};
            testCase.verifyEqual(rmfield(m0.case_config,ignored), ...
                rmfield(m5.case_config,ignored));
            testCase.verifyEqual([m0.case_config.previewEnable, ...
                m5.case_config.previewEnable],[0 1]);
            fields = {'model_sha256','controller_sha256', ...
                'initializer_sha256','chart_text_sha256', ...
                'load_trace_sha256','load_chart_text_sha256', ...
                'load_chart_body_sha256'};
            for k = 1:numel(fields)
                testCase.verifyEqual(string(m0.(fields{k})), ...
                    string(m5.(fields{k})),fields{k});
            end
        end

        function testBothPhysicalCasesPassHardConstraints(testCase)
            r0 = readtable(testCase.R0Root+"_metrics.csv",TextType="string");
            r5 = readtable(testCase.R5Root+"_metrics.csv",TextType="string");
            rows = [r0;r5];

            testCase.verifyEqual(rows.continuous_from_zero,[1;1]);
            testCase.verifyEqual(rows.operating_point_used,[0;0]);
            testCase.verifyEqual(rows.pass,[1;1]);
            testCase.verifyEqual(rows.task_hard_constraints_pass,[1;1]);
            testCase.verifyGreaterThanOrEqual(min(rows.task_vlv_min_V),792.0);
            testCase.verifyLessThanOrEqual(max(rows.task_vlv_max_V),808.0);
            testCase.verifyLessThan(max(rows.arm_current_raw_peak_A),1200.0);
            testCase.verifyGreaterThanOrEqual( ...
                min(rows.arm_current_raw_peak_time_s),0.0);
        end

        function testTaskFailuresAreReportedWithOrWithoutPreview(testCase)
            for base = [string(testCase.R0Root),string(testCase.R5Root)]
                run = jsondecode(fileread(base + "_manifest.json"));
                [passed,reason] = v003_repaired_case_status(run.case_config,run.result);
                testCase.verifyTrue(passed);
                testCase.verifyEqual(reason,"none");

                % Simulate a failed voltage check without changing either archive.
                failed = run.result;
                failed.task_vlv_constraint_pass = false;
                failed.task_hard_constraints_pass = false;
                failed.task_failure_class = "LVdc normal-operation constraint";
                [passed,reason] = v003_repaired_case_status(run.case_config,failed);
                testCase.verifyFalse(passed);
                testCase.verifyEqual(reason,failed.task_failure_class);
            end
        end

        function testNoPreviewIsZeroAndDabIsForecastIsolated(testCase)
            r0 = readtable(testCase.R0Root+"_metrics.csv",TextType="string");
            r5 = readtable(testCase.R5Root+"_metrics.csv",TextType="string");

            testCase.verifyEqual(r0.task_manager_reserve_max_J,0.0, ...
                AbsTol=1e-9);
            testCase.verifyEqual(r0.task_manager_reserve_min_J,0.0, ...
                AbsTol=1e-9);
            testCase.verifyEqual(r0.task_manager_no_preview_zero_pass,1.0);
            testCase.verifyEqual(r5.task_manager_dab_preview_abs_max_W,0.0);
            testCase.verifyEqual(r5.task_manager_dab_isolation_pass,1.0);
        end

        function testPathBPassesWithoutFalsePathAClaim(testCase)
            gate = readtable(fullfile(testCase.ResultRoot, ...
                'W11_claim_gate_summary.csv'),TextType="string");
            cost = readtable(fullfile(testCase.ResultRoot, ...
                'W11_path_B_cost_evidence.csv'),TextType="string");

            testCase.verifyEqual(gate.path_A_gate_pass,0.0);
            testCase.verifyGreaterThanOrEqual( ...
                gate.path_B_storage_reduction_ratio,0.25);
            testCase.verifyEqual(gate.path_B_gate_pass,1.0);
            testCase.verifyEqual(cost.cost_gate_pass,1.0);
            testCase.verifyLessThanOrEqual(cost.arm_rms_increase_ratio,0.05);
            testCase.verifyLessThanOrEqual(cost.arm_peak_increase_ratio,0.10);
            testCase.verifyLessThanOrEqual(cost.loss_increase_ratio,0.10);
        end

        function testClaimMatrixKeepsEvidenceLevelsExplicit(testCase)
            claims = readtable(fullfile(testCase.ResultRoot, ...
                'W11_claim_evidence_matrix.csv'),TextType="string");
            c5 = claims(claims.claim_id=="C5",:);
            c6 = claims(claims.claim_id=="C6",:);
            c9 = claims(claims.claim_id=="C9",:);

            testCase.verifyEqual(c5.status,"NOT_SUPPORTED");
            testCase.verifyEqual(c6.status,"SUPPORTED_LEVEL2");
            testCase.verifyEqual(c9.status,"NOT_SUPPORTED");
        end

        function testCompactTraceAndFigureIndexAreComplete(testCase)
            tr = readtable(fullfile(testCase.ResultRoot, ...
                'W11_physical_trace_500us.csv'));
            index = readtable(fullfile(testCase.ResultRoot, ...
                'W11_figure_index.csv'),TextType="string");

            testCase.verifyEqual(tr.time_s(1),0.0,AbsTol=1e-12);
            testCase.verifyEqual(tr.time_s(end),0.9,AbsTol=1e-12);
            testCase.verifyEqual(height(index),13);
            for k = 1:height(index)
                testCase.verifyTrue(isfile(fullfile(testCase.ResultRoot, ...
                    index.file(k))),index.file(k));
            end
        end

        function testRawFirst2msAndCurrentQualityAreReported(testCase)
            arm = readtable(fullfile(testCase.ResultRoot, ...
                'W11_raw_arm_current_audit.csv'),TextType="string");
            quality = readtable(fullfile(testCase.ResultRoot, ...
                'W11_current_quality.csv'),TextType="string");

            testCase.verifyLessThan(max(arm.raw_peak_0_to_2ms_A),1200.0);
            testCase.verifyEqual(arm.first_2ms_gate_pass,[1;1]);
            testCase.verifyLessThan(max(quality.THD_ratio),0.05);
            testCase.verifyGreaterThan(min(quality.fundamental_rms_A),90.0);
        end
    end
end
