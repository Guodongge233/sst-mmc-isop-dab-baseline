classdef test_v003_e2_eps_recovery < matlab.unittest.TestCase
    %TEST_V003_E2_EPS_RECOVERY Isolated E2 algorithm and evidence tests.

    properties (SetAccess = private)
        RepoRoot
        Fixture
        FixtureMetadata
        EvidenceDir
    end

    methods (TestClassSetup)
        function addRepository(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                repoRoot,IncludingSubfolders=true));
            testCase.RepoRoot = repoRoot;
            testCase.Fixture = readtable(fullfile(repoRoot,'tests', ...
                'fixtures','v003_e2_full_selector_fixture.csv'), ...
                'TextType','string');
            testCase.FixtureMetadata = jsondecode(fileread(fullfile( ...
                repoRoot,'tests','fixtures', ...
                'v003_e2_full_selector_fixture.json')));
            testCase.EvidenceDir = fullfile(repoRoot,'results', ...
                'repaired_v003','E2_ac2_eps_recovery_offline');
        end
    end

    methods (Test)
        function testFixturesContainTwoRealTwentyFourModuleStates(testCase)
            s6 = fixture_rows(testCase.Fixture,"s6_module4_full_state");
            s8 = fixture_rows(testCase.Fixture,"s8_module14_full_state");

            testCase.verifyEqual(s6.module,(1:24).');
            testCase.verifyEqual(s8.module,(1:24).');
            testCase.verifyGreaterThan(max(s6.Vpri_V)-min(s6.Vpri_V),1.0);
            testCase.verifyGreaterThan(max(s8.Vpri_V)-min(s8.Vpri_V),1.0);
            testCase.verifyGreaterThan(max(s6.IdcL_A)-min(s6.IdcL_A),100.0);
            testCase.verifyGreaterThan(max(s8.Isec_A)-min(s8.Isec_A),100.0);
            testCase.verifyEqual(sum(s6.p_balance_W),0.0,AbsTol=1.0e-9);
            testCase.verifyEqual(sum(s8.p_balance_W),0.0,AbsTol=1.0e-9);
            testCase.verifyTrue(contains( ...
                testCase.FixtureMetadata.bias_evidence_boundary, ...
                'not claimed bit-exact'));
        end

        function testS6FullOnlineSelectorAndRanking(testCase)
            rows = fixture_rows(testCase.Fixture, ...
                "s6_module4_full_state");
            scenario = scenario_from_rows(rows);
            selected = call_e2_selector(scenario);
            summary = fixture_summary(testCase.EvidenceDir, ...
                "s6_module4_full_state");
            candidates = fixture_candidates(testCase.EvidenceDir, ...
                "s6_module4_full_state","reconstructed_checkpoint_bias");
            zeroBiasCandidates = fixture_candidates(testCase.EvidenceDir, ...
                "s6_module4_full_state","zero_bias_sensitivity");
            zeroBiasChosen = zeroBiasCandidates( ...
                logical(zeroBiasCandidates.online_chosen),:);

            testCase.verifyEqual([selected.phi_level selected.delta_level], ...
                [3 2]);
            testCase.verifyTrue(selected.feasible);
            testCase.verifyEqual(selected.primary_peak_A, ...
                226.964564915591,AbsTol=1.0e-9);
            testCase.verifyEqual(selected.secondary_peak_A, ...
                220.969111684014,AbsTol=1.0e-9);
            testCase.verifyEqual(selected.primary_power_W, ...
                139003.524151425,AbsTol=1.0e-6);
            testCase.verifyEqual(selected.secondary_power_W, ...
                138495.301257419,AbsTol=1.0e-6);
            testCase.verifyEqual(summary.reference_primary_W, ...
                141909.646301030,AbsTol=1.0e-6);
            testCase.verifyEqual(summary.reference_secondary_W, ...
                141186.316271154,AbsTol=1.0e-6);
            verify_candidate_enumeration(testCase,candidates,summary);
            testCase.verifyEqual(summary.total_cost, ...
                0.0709635311343411,AbsTol=1.0e-12);
            testCase.verifyEqual(summary.plan_tracking_cost, ...
                0.00115252220223000,AbsTol=1.0e-12);
            testCase.verifyEqual(summary.bias_condition, ...
                "reconstructed_checkpoint_bias");
            testCase.verifyEqual(summary.bias_primary_W, ...
                -87523.6457841024,AbsTol=1.0e-6);
            testCase.verifyEqual(summary.bias_secondary_W, ...
                -141398.427163528,AbsTol=1.0e-6);
            testCase.verifyEqual(height(zeroBiasCandidates),195);
            testCase.verifyEqual( ...
                [zeroBiasChosen.phi_level zeroBiasChosen.delta_level],[3 4]);
            testCase.verifyEqual(summary.zero_bias_selected_phi_level,3);
            testCase.verifyEqual(summary.zero_bias_selected_delta_level,4);
        end

        function testS8ZeroPlanIsRolledBackOuterEvidenceOnly(testCase)
            rows = fixture_rows(testCase.Fixture, ...
                "s8_module14_full_state");
            scenario = scenario_from_rows(rows);
            selected = call_e2_selector(scenario);
            summary = fixture_summary(testCase.EvidenceDir, ...
                "s8_module14_full_state");
            candidates = fixture_candidates(testCase.EvidenceDir, ...
                "s8_module14_full_state","reconstructed_checkpoint_bias");
            report = jsondecode(fileread(fullfile(testCase.EvidenceDir, ...
                'E2_checkpoint_fixture_replay.json')));

            testCase.verifyEqual(scenario.phi_plan_level(14),0.0);
            testCase.verifyEqual([selected.phi_level selected.delta_level], ...
                [0 0]);
            testCase.verifyTrue(selected.feasible);
            testCase.verifyEqual(selected.primary_peak_A, ...
                215.647488137271,AbsTol=1.0e-9);
            testCase.verifyEqual(selected.secondary_peak_A, ...
                203.661967624730,AbsTol=1.0e-9);
            testCase.verifyEqual(summary.reference_primary_W, ...
                681.729014900045,AbsTol=1.0e-6);
            testCase.verifyEqual(summary.reference_secondary_W, ...
                548.220883392484,AbsTol=1.0e-6);
            verify_candidate_enumeration(testCase,candidates,summary);
            testCase.verifyEqual(summary.total_cost, ...
                5.47761799110786,AbsTol=1.0e-12);
            testCase.verifyEqual(summary.outer_plan_source, ...
                "rolled_back_S8_outer_controller");
            testCase.verifyEqual(summary.outer_level1_total_cost, ...
                5.18378322470787,AbsTol=1.0e-12);
            testCase.verifyEqual(summary.outer_level0_total_cost, ...
                5.69461353022167,AbsTol=1.0e-12);
            testCase.verifyLessThan(summary.outer_level1_total_cost, ...
                summary.outer_level0_total_cost);
            testCase.verifyTrue(contains( ...
                report.s8_outer_cost_comparison.interpretation, ...
                'does not prove an E2-reachable zero-phase lock'));
        end

        function testSpsReferenceIsIndependentOfActualEpsDelta(testCase)
            decisions = readtable(fullfile(testCase.EvidenceDir, ...
                'E1_decision_replay_0p080_0p106.csv'));
            first = decision_at(decisions,0.083150);
            second = decision_at(decisions,0.083850);
            selector = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'v003_dab_eps_select_e2_codegen.m'));

            testCase.verifyEqual(first.actual_eps_plan_primary_power_W, ...
                84709.3897589614,AbsTol=1.0e-6);
            testCase.verifyEqual(first.actual_eps_plan_secondary_power_W, ...
                84492.7021759148,AbsTol=1.0e-6);
            testCase.verifyEqual(first.plan_primary_power_W, ...
                94161.7378196235,AbsTol=1.0e-6);
            testCase.verifyEqual(first.plan_secondary_power_W, ...
                93828.6024612467,AbsTol=1.0e-6);
            testCase.verifyEqual(second.actual_eps_plan_primary_power_W, ...
                38619.2055929093,AbsTol=1.0e-6);
            testCase.verifyEqual(second.actual_eps_plan_secondary_power_W, ...
                38444.7776088236,AbsTol=1.0e-6);
            testCase.verifyEqual(second.plan_primary_power_W, ...
                51108.5804809382,AbsTol=1.0e-6);
            testCase.verifyEqual(second.plan_secondary_power_W, ...
                50905.5180568780,AbsTol=1.0e-6);
            testCase.verifyTrue(contains(selector, ...
                'phiReferenceElectrical,0.0'));
            testCase.verifyFalse(contains(selector, ...
                'deltaPlanLevel(moduleIndex), ...'));
            replaySource = fileread(fullfile(testCase.RepoRoot,'scripts', ...
                'replay_v003_e1_failure_window.m'));
            testCase.verifyTrue(contains(replaySource, ...
                'v003_dab_eps_cycle_e2_codegen'));
            testCase.verifyTrue(contains(replaySource, ...
                'parameters.online_eps_turns_ratio = 833/800'));
            testCase.verifyTrue(contains(replaySource, ...
                'parameters.turns_ratio = 25/24'));
        end

        function testReplayLabelsFirstRecordedVsReconstructedMismatch(testCase)
            decisions = readtable(fullfile(testCase.EvidenceDir, ...
                'E1_decision_replay_0p080_0p106.csv'));
            report = jsondecode(fileread(fullfile(testCase.EvidenceDir, ...
                'E1_failure_window_replay.json')));
            previous = decision_at(decisions,0.080350);
            divergence = decision_at(decisions,0.080400);
            conditioned = decision_at(decisions,0.080450);
            replaySource = fileread(fullfile(testCase.RepoRoot,'scripts', ...
                'replay_v003_e1_failure_window.m'));

            testCase.verifyTrue(logical(previous. ...
                recorded_e1_vs_reconstructed_e2_command_match));
            testCase.verifyEqual(previous.observed_module,4);
            testCase.verifyFalse(logical(divergence. ...
                recorded_e1_vs_reconstructed_e2_command_match));
            testCase.verifyEqual(divergence.module,24);
            testCase.verifyEqual(divergence.observed_module,5);
            testCase.verifyEqual(divergence. ...
                recorded_e1_vs_reconstructed_e2_first_diff_module,5);
            testCase.verifyFalse(logical( ...
                divergence.observed_command_conditioned_one_step));
            testCase.verifyTrue(logical( ...
                conditioned.observed_command_conditioned_one_step));
            testCase.verifyEqual( ...
                report.first_recorded_e1_vs_reconstructed_e2_command_mismatch. ...
                time_s,0.080400, ...
                AbsTol=1.0e-12);
            testCase.verifyEqual( ...
                report.first_recorded_e1_vs_reconstructed_e2_command_mismatch. ...
                recorded_e1_update_module,5);
            testCase.verifyEqual( ...
                report.first_recorded_e1_vs_reconstructed_e2_command_mismatch. ...
                reconstructed_outer_update_module,24);
            testCase.verifyTrue(contains( ...
                report.first_recorded_e1_vs_reconstructed_e2_command_mismatch. ...
                classification,'not an identified inner-recovery divergence'));
            testCase.verifyFalse(contains(replaySource, ...
                'infer_observed_selection'));
        end

        function testReplayProvesSharedPrefixAndPredictorTiming(testCase)
            candidates = readtable(fullfile(testCase.EvidenceDir, ...
                'E1_key_candidate_replay.csv'));
            runaway = candidates(abs(candidates.event_time_s-0.104900) < ...
                1.0e-12 & logical(candidates.grid_eligible),:);
            summary = jsondecode(fileread(fullfile(testCase.EvidenceDir, ...
                'E1_failure_window_replay.json')));

            testCase.verifyEqual(height(runaway),195);
            testCase.verifyEqual(max(runaway.prefix_peak_primary_A)- ...
                min(runaway.prefix_peak_primary_A),0,AbsTol=1.0e-12);
            testCase.verifyEqual(max(runaway.prefix_peak_secondary_A)- ...
                min(runaway.prefix_peak_secondary_A),0,AbsTol=1.0e-12);
            prefixDominated = abs(runaway.full_peak_primary_A- ...
                runaway.prefix_peak_primary_A) <= 1.0e-9 & ...
                abs(runaway.full_peak_secondary_A- ...
                runaway.prefix_peak_secondary_A) <= 1.0e-9;
            testCase.verifyEqual(nnz(prefixDominated),165);
            testCase.verifyGreaterThan(max(runaway.future_violation)- ...
                min(runaway.future_violation),1.0);
            testCase.verifyEqual( ...
                summary.predictor_gap.online_primary_underestimate_percent, ...
                8.721309787710856,AbsTol=1.0e-12);
            testCase.verifyLessThan( ...
                summary.predictor_gap. ...
                observed_action_primary_underestimate_percent,3.0);
        end

        function testCandidateComparatorUsesLocalRecoveryResidual(testCase)
            feasibleWins = v003_dab_eps_candidate_better_e2( ...
                1.0,10.0,4.0,1.0,0.0,0.1,0.2);
            lowerRecoveryWins = v003_dab_eps_candidate_better_e2( ...
                0.0,5.0,0.3,1.0,0.0,1.0,0.4);
            higherRecoveryLoses = v003_dab_eps_candidate_better_e2( ...
                0.0,0.1,0.5,1.0,0.0,10.0,0.4);

            testCase.verifyTrue(feasibleWins);
            testCase.verifyTrue(lowerRecoveryWins);
            testCase.verifyFalse(higherRecoveryLoses);
        end

        function testCaseIdentityRunnerAndProductionIsolation(testCase)
            e2 = v003_e2_eps_case();
            s6 = v003_ac2_minimal_cases( ...
                'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast');
            comparable = e2;
            comparable.id = s6.id;
            comparable.label = s6.label;
            comparable.candidateVariant = s6.candidateVariant;
            runner = fileread(fullfile(testCase.RepoRoot,'scripts', ...
                'run_v003_ac2_minimal_case.m'));
            e1Source = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'SST_Controller_v003_e1_eps.m'));
            e2Source = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'SST_Controller_v003_e2_eps_recovery.m'));

            testCase.verifyEqual(comparable,s6);
            testCase.verifyEqual(e2.candidateVariant,'e2_eps_recovery');
            testCase.verifyEqual(e2.C2_F,520e-6,AbsTol=eps);
            testCase.verifyTrue(contains(runner, ...
                "strcmp(caseConfig.candidateVariant,'e2_eps_recovery')"));
            testCase.verifyEqual(dbg_lines(e2Source,256), ...
                dbg_lines(e1Source,256));
            testCase.verifyTrue(contains(e2Source, ...
                'v003_dab_eps_select_e2_codegen'));
        end

        function testGridWeightsAndNoSpecialCases(testCase)
            selector = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'v003_dab_eps_select_e2_codegen.m'));

            testCase.verifyTrue(contains(selector, ...
                'for deltaLevel = 0:2:24'));
            testCase.verifyTrue(contains(selector,'for phiLevel = -7:7'));
            testCase.verifyTrue(contains(selector, ...
                'max(wP,0.0)*planResidual^2'));
            testCase.verifyTrue(contains(selector, ...
                'iFuturePeakPrimary/primaryLimit'));
            testCase.verifyFalse(contains(selector,'moduleIndex =='));
            testCase.verifyFalse(contains(selector,'t >'));
            testCase.verifyFalse(contains(selector,'1.0e30'));
        end

        function testChartSyncNoMvdcAndDbgExtension(testCase)
            info = sync_v003_ac2_minimal_readonly(v003_e2_eps_plant());

            testCase.verifyTrue(info.chart_matches_source);
            testCase.verifyEqual(info.dbg_size,'[286 1]');
            testCase.verifyFalse(info.dedicated_mvdc_capacitor_present);
            testCase.verifyEqual(info.C1_per_module_F,720e-6,AbsTol=eps);
        end
    end
end

function rows = fixture_rows(fixture,id)
rows = sortrows(fixture(fixture.fixture_id == id,:),'module');
end

function scenario = scenario_from_rows(rows)
scenario = struct();
scenario.time_s = rows.decision_time_s(1);
scenario.module = rows.update_module(1);
scenario.i_primary_A = rows.IdcL_A.';
scenario.i_secondary_A = rows.Isec_A.';
scenario.v_primary_V = rows.Vpri_V.';
scenario.v_lv_raw_V = rows.Vlv_raw_V(1);
scenario.v_lv_control_V = rows.Vlv_control_V(1);
scenario.phi_active_level = rows.phi_active_level.';
scenario.delta_active_level = rows.delta_active_level.';
scenario.phi_plan_level = rows.phi_outer_plan_level.';
scenario.delta_actual_next_level = rows.delta_actual_next_level.';
scenario.p_primary_plan_W = rows.actual_plan_prediction_primary_W.';
scenario.p_secondary_plan_W = rows.actual_plan_prediction_secondary_W.';
scenario.peak_primary_plan_A = rows.actual_plan_peak_primary_A.';
scenario.peak_secondary_plan_A = rows.actual_plan_peak_secondary_A.';
scenario.p_balance_W = rows.p_balance_W.';
scenario.level_limit = rows.level_limit(1);
scenario.phase_sign = rows.phase_sign(1);
scenario.secondary_shift = rows.secondary_shift(1);
scenario.phi_bias_rad = rows.phi_bias_rad(1);
scenario.fs_Hz = rows.fs_Hz(1);
scenario.p_measured_secondary_W = rows.measured_secondary_W(1);
scenario.p_load_W = rows.load_power_W(1);
scenario.measured_loss_W = rows.measured_loss_W(1);
scenario.p_max_total_W = rows.Pmax_total_W(1);
scenario.lv_cap_estimate_F = rows.lv_cap_estimate_F(1);
scenario.weight_voltage = rows.weight_voltage(1);
scenario.weight_power = rows.weight_power(1);
scenario.weight_movement = rows.weight_movement(1);
scenario.bias_primary_W = rows.bias_primary_W(1);
scenario.bias_secondary_W = rows.bias_secondary_W(1);
scenario.balance_scale_W = rows.balance_scale_W(1);
end

function selected = call_e2_selector(s)
m = s.module;
[phi,delta,pkPri,pkSec,pPri,pSec,feasible,violation,recovery,cost,vPred] = ...
    v003_dab_eps_select_e2_codegen(s.time_s,m,s.i_primary_A(m), ...
    s.i_secondary_A(m),s.v_primary_V,s.v_lv_raw_V,s.v_lv_control_V, ...
    s.phi_active_level(m),s.delta_active_level(m),s.phi_plan_level, ...
    s.delta_actual_next_level,s.p_primary_plan_W,s.p_secondary_plan_W, ...
    s.peak_primary_plan_A,s.peak_secondary_plan_A,s.p_balance_W, ...
    s.level_limit,s.phase_sign,s.secondary_shift,s.phi_bias_rad,s.fs_Hz, ...
    s.p_measured_secondary_W,s.p_load_W,s.measured_loss_W,800.0, ...
    s.p_max_total_W,s.lv_cap_estimate_F,50.0e-6,s.weight_voltage, ...
    s.weight_power,s.weight_movement,s.bias_primary_W, ...
    s.bias_secondary_W,s.balance_scale_W);
selected = struct('phi_level',phi,'delta_level',delta, ...
    'primary_peak_A',pkPri,'secondary_peak_A',pkSec, ...
    'primary_power_W',pPri,'secondary_power_W',pSec, ...
    'feasible',logical(feasible),'violation',violation, ...
    'recovery',recovery,'cost',cost,'predicted_vlv_V',vPred);
end

function row = fixture_summary(evidenceDir,id)
summary = readtable(fullfile(evidenceDir, ...
    'E2_checkpoint_fixture_replay.csv'),'TextType','string');
row = summary(summary.fixture_id == id,:);
end

function rows = fixture_candidates(evidenceDir,id,biasCondition)
candidates = readtable(fullfile(evidenceDir, ...
    'E2_full_fixture_candidate_replay.csv'),'TextType','string');
rows = candidates(candidates.fixture_id == id & ...
    candidates.bias_condition == biasCondition,:);
end

function verify_candidate_enumeration(testCase,candidates,summary)
testCase.verifyEqual(height(candidates),195);
testCase.verifyEqual(nnz(candidates.online_chosen),1);
testCase.verifyEqual(nnz(candidates.offline_chosen),1);
chosen = candidates(logical(candidates.online_chosen),:);
testCase.verifyTrue(logical(chosen.offline_chosen));
testCase.verifyEqual(chosen.rank,1);
testCase.verifyEqual(chosen.total_cost,summary.total_cost,AbsTol=1.0e-12);
testCase.verifyEqual(chosen.lv_voltage_cost,summary.lv_voltage_cost, ...
    AbsTol=1.0e-12);
testCase.verifyEqual(chosen.power_cost,summary.power_cost,AbsTol=1.0e-12);
testCase.verifyEqual(chosen.movement_cost,summary.movement_cost, ...
    AbsTol=1.0e-12);
testCase.verifyEqual(chosen.vpri_cost,summary.vpri_cost,AbsTol=1.0e-12);
testCase.verifyEqual(chosen.balance_cost,summary.balance_cost, ...
    AbsTol=1.0e-12);
testCase.verifyEqual(chosen.current_center_cost, ...
    summary.current_center_cost,AbsTol=1.0e-12);
end

function row = decision_at(decisions,time)
[distance,index] = min(abs(decisions.time_s-time));
assert(distance < 1.0e-12);
row = decisions(index,:);
end

function lines = dbg_lines(source,maxIndex)
allLines = splitlines(string(source));
tokens = regexp(allLines,'DBG\((\d+)\)','tokens','once');
indices = cellfun(@token_index,tokens);
lines = allLines(indices >= 1 & indices <= maxIndex);
end

function value = token_index(token)
value = NaN;
if ~isempty(token)
    value = str2double(token{1});
end
end
