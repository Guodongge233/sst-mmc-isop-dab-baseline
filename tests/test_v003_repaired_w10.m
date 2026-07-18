classdef test_v003_repaired_w10 < matlab.unittest.TestCase
    % W10 fair ablation, storage boundary, and robustness evidence.

    properties
        RepoRoot
        ResultRoot
    end

    methods (TestClassSetup)
        function locateEvidence(testCase)
            testCase.RepoRoot = fileparts(fileparts(mfilename('fullpath')));
            testCase.ResultRoot = fullfile(testCase.RepoRoot,'results', ...
                'repaired_v003','W10_average_screening');
        end
    end

    methods (Test)
        function testAblationContainsAllDeclaredMethods(testCase)
            rows = readtable(fullfile(testCase.ResultRoot, ...
                'W10_average_metrics.csv'),TextType='string');
            expected = ["R0_no_preview","R1_realtime_mmc", ...
                "R2_direct_predicted_dab","R3_fixed_60kJ", ...
                "R4_deterministic_headroom","R5_robust_task_energy", ...
                "R6_oracle_upper_bound"];

            testCase.verifyEqual(sort(unique(rows.method)),sort(expected'));
        end

        function testDirectPredictedDabIsDocumentedNegativeControl(testCase)
            rows = readtable(fullfile(testCase.ResultRoot, ...
                'W10_average_metrics.csv'),TextType='string');
            [baseline,direct] = select_fast_fullscale_pair(rows, ...
                "R0_no_preview","R2_direct_predicted_dab");

            testCase.verifyGreaterThan(direct.Vlv_pp_V,5.0*baseline.Vlv_pp_V);
            testCase.verifyEqual(direct.hard_pass,0.0);
        end

        function testProposedReducesMinimumTestedStorage(testCase)
            gate = readtable(fullfile(testCase.ResultRoot, ...
                'W10_cmvdc_only_gate_summary.csv'),TextType='string');
            fast = gate(gate.scenario=="fast_5ms",:);

            testCase.verifyGreaterThanOrEqual( ...
                fast.storage_reduction_lower_bound,0.25);
            testCase.verifyEqual(fast.path_B_gate_pass,1.0);
        end

        function testAnnouncedForecastStressCasesRemainFeasible(testCase)
            rows = readtable(fullfile(testCase.ResultRoot, ...
                'W10_forecast_robustness_metrics.csv'),TextType='string');
            selected = announced_r5_cases(rows);

            testCase.verifyEqual(all(selected.hard_pass),true);
            testCase.verifyGreaterThanOrEqual(min(selected.Vlv_min_V),792.0);
            testCase.verifyLessThanOrEqual(max(selected.Vlv_max_V),808.0);
        end

        function testUnexpectedInsertionIsNotHidden(testCase)
            rows = readtable(fullfile(testCase.ResultRoot, ...
                'W10_forecast_robustness_metrics.csv'),TextType='string');
            unexpected = rows(rows.scenario=="unexpected_insertion" & ...
                rows.method=="R5_robust_task_energy",:);

            testCase.verifyEqual(unexpected.hard_pass,0.0);
            testCase.verifyLessThan(unexpected.Vdc_min_V,19.0e3);
        end

        function testProposedProductionKeepsDabPredictionAtZero(testCase)
            controller = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'SST_Controller_v003_repaired.m'));
            dabStart = strfind(controller,'dab_lv_voltage_fcs_mpc(');
            dabEnd = strfind(controller,'dab_bridge_power_truth(');
            dabCall = controller(dabStart(1):dabEnd(1)-1);

            testCase.verifyFalse(contains(dabCall,'FF_Pred'));
            testCase.verifyTrue(contains(controller, ...
                'pDabShortPreview = 0.0'));
        end
    end
end

function [first,second] = select_fast_fullscale_pair(rows,firstMethod,secondMethod)
selected = rows(rows.scenario=="fast_5ms" & rows.storage_scale==1.0,:);
first = selected(selected.method==firstMethod,:);
second = selected(selected.method==secondMethod,:);
end

function selected = announced_r5_cases(rows)
announced = ["sigma10","amplitude_plus20","amplitude_minus20", ...
    "timing_late_10ms","timing_early_10ms", ...
    "dropout_10ms_before","task_cancel_15ms_before"];
selected = rows(rows.method=="R5_robust_task_energy" & ...
    ismember(rows.scenario,announced),:);
end
