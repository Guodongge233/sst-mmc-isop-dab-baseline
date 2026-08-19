classdef test_v003_s6_dab_candidate_replay < matlab.unittest.TestCase
    %TEST_V003_S6_DAB_CANDIDATE_REPLAY Pure S6 candidate replay tests.

    properties (SetAccess = private)
        RepoRoot
        Report
        CaseDir
    end

    methods (TestClassSetup)
        function loadReplayFixture(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(repoRoot,'scripts')));
            caseId = ...
                'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast';
            caseDir = fullfile(repoRoot,'results','repaired_v003',caseId);
            reportFile = fullfile(caseDir, ...
                'S6_sps_candidate_replay_report.json');
            testCase.RepoRoot = repoRoot;
            testCase.CaseDir = caseDir;
            testCase.Report = jsondecode(fileread(reportFile));
        end
    end

    methods (Test)
        function testPureCandidateReplayMatchesPeakDecision(testCase)
            [candidates,detail] = v003_dab_sps_candidate_replay_core( ...
                testCase.Report.snapshot,testCase.Report.parameters);
            chosen = candidates(candidates.chosen,:);

            testCase.verifyEqual(height(candidates),49);
            testCase.verifyEqual(sum(candidates.chosen),1);
            testCase.verifyEqual(chosen.module,4);
            testCase.verifyEqual(chosen.current_level,2);
            testCase.verifyEqual(chosen.candidate_level,3);
            testCase.verifyEqual(chosen.candidate_action,"increase");
            testCase.verifyEqual(chosen.Ipk_steady_A, ...
                206.497252201182,'AbsTol',1e-9);
            testCase.verifyEqual(chosen.total_cost, ...
                0.070562165669,'AbsTol',1e-12);
            testCase.verifyEqual(chosen.cost_hard_over,0,'AbsTol',eps);
            testCase.verifyTrue(isnan(chosen.Ipk_state_corrected_A));
            testCase.verifyEqual(chosen.state_corrected_status, ...
                "not_available");
            testCase.verifyEqual(detail.chosen_module,4);
        end

        function testRecordedActualPeakAndError(testCase)
            summary = readtable(fullfile(testCase.CaseDir, ...
                'S6_sps_candidate_replay_module_summary.csv'), ...
                'TextType','string');
            moduleFour = summary(summary.module == 4,:);

            testCase.verifyEqual(testCase.Report.decision_time_s, ...
                0.456700,'AbsTol',1e-12);
            testCase.verifyEqual(testCase.Report.latch_time_s, ...
                0.456744,'AbsTol',1e-12);
            testCase.verifyEqual(testCase.Report.peak_time_s, ...
                0.456769,'AbsTol',1e-12);
            testCase.verifyEqual(moduleFour.actual_primary_peak_A, ...
                287.791793186064,'AbsTol',1e-9);
            testCase.verifyEqual( ...
                testCase.Report.primary_underprediction_A, ...
                81.294540984883,'AbsTol',1e-9);
            testCase.verifyEqual( ...
                testCase.Report.primary_underprediction_pct_actual, ...
                28.2476925714,'AbsTol',1e-10);
        end

        function testReplayIsOfflineAndDoesNotUseRawCycleCsv(testCase)
            source = fileread(fullfile(testCase.RepoRoot,'scripts', ...
                'replay_v003_s6_dab_candidates.m'));

            testCase.verifyFalse(contains(source,'sim('));
            testCase.verifyFalse(contains(source, ...
                'S6_sps_steady_replay_0p452_0p461.csv'));
            testCase.verifyFalse(testCase.Report.dynamic_simulation_run);
            testCase.verifyFalse(testCase.Report.raw_cycle_csv_used);
            testCase.verifyEqual( ...
                testCase.Report.state_corrected_prediction, ...
                'not_available');
        end

        function testHeldAndSelectedSemanticsAreExplicit(testCase)
            testCase.verifyTrue(contains( ...
                testCase.Report.phi_next_semantics, ...
                'held pre-decision selection state'));
            testCase.verifyTrue(contains( ...
                testCase.Report.phi_next_semantics, ...
                'newly selected state awaiting module latch'));
            testCase.verifyTrue(contains( ...
                testCase.Report.production_dbg60_semantics, ...
                'repeated same-time algebraic call'));
            testCase.verifyEqual( ...
                testCase.Report.production_dbg60_logged_at_decision, ...
                0.0487756643391119,'AbsTol',1e-15);
        end
    end
end
