classdef test_v003_e2_eps_recovery < matlab.unittest.TestCase
    %TEST_V003_E2_EPS_RECOVERY Isolated E2 algorithm and evidence tests.

    properties (SetAccess = private)
        RepoRoot
        Fixture
    end

    methods (TestClassSetup)
        function addRepository(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                repoRoot,IncludingSubfolders=true));
            testCase.RepoRoot = repoRoot;
            testCase.Fixture = readtable(fullfile(repoRoot,'tests', ...
                'fixtures','v003_dab_coupled_checkpoint_fixture.csv'), ...
                'TextType','string');
        end
    end

    methods (Test)
        function testS6PlanRealizationSelectsApprovedEps(testCase)
            scenario = s6_scenario(testCase.Fixture);
            selected = call_e2_selector(scenario,0.0,false);

            testCase.verifyEqual(selected.phiLevel,3.0);
            testCase.verifyEqual(selected.deltaLevel,2.0);
            testCase.verifyTrue(selected.feasible);
            testCase.verifyEqual(selected.IpkPrimary_A, ...
                234.587341108692,AbsTol=1.0e-9);
            testCase.verifyEqual(selected.IpkSecondary_A, ...
                227.101340945962,AbsTol=1.0e-9);
            testCase.verifyEqual(selected.Pprimary_W, ...
                139807.852868783,AbsTol=1.0e-6);
            testCase.verifyGreaterThan( ...
                scenario.planPrimary(scenario.module)- ...
                selected.Pprimary_W,2.8e3);
        end

        function testS8HealthyRecoveryDoesNotSelectZeroWaveform(testCase)
            scenario = s8_scenario(testCase.Fixture);
            selected = call_e2_selector(scenario,0.0,false);

            testCase.verifyEqual(selected.phiLevel,1.0);
            testCase.verifyEqual(selected.deltaLevel,0.0);
            testCase.verifyTrue(selected.feasible);
            testCase.verifyGreaterThan(selected.Pprimary_W,60.0e3);
            testCase.verifyEqual(selected.IpkPrimary_A, ...
                279.327241806593,AbsTol=1.0e-9);
            testCase.verifyEqual(selected.IpkSecondary_A, ...
                265.988266690827,AbsTol=1.0e-9);
        end

        function testOtherModuleViolationDoesNotPoisonLocalCandidate(testCase)
            scenario = s8_scenario(testCase.Fixture);
            selectedReference = call_e2_selector(scenario,0.0,false);
            selectedOtherOver = call_e2_selector(scenario,0.0,true);

            testCase.verifyTrue(selectedOtherOver.feasible);
            testCase.verifyEqual(selectedOtherOver.phiLevel, ...
                selectedReference.phiLevel);
            testCase.verifyEqual(selectedOtherOver.deltaLevel, ...
                selectedReference.deltaLevel);
            testCase.verifyEqual(selectedOtherOver.currentViolation,0.0, ...
                AbsTol=1.0e-12);
        end

        function testAllInfeasibleFallbackContractsFutureTrajectory(testCase)
            scenario = s8_scenario(testCase.Fixture);
            selected = call_e2_selector(scenario,800.0,false);
            chosen = cycle_recovery_metric(scenario,800.0, ...
                selected.phiLevel,selected.deltaLevel);
            highPower = cycle_recovery_metric(scenario,800.0,7.0,0.0);

            testCase.verifyFalse(selected.feasible);
            testCase.verifyGreaterThan(selected.currentViolation,0.0);
            testCase.verifyLessThanOrEqual(chosen.metric, ...
                highPower.metric+1.0e-12);
            testCase.verifyLessThan(chosen.futurePrimary_A, ...
                highPower.futurePrimary_A);
            testCase.verifyGreaterThan(selected.Pprimary_W,0.0);
            testCase.verifyFalse(selected.phiLevel == 0.0 && ...
                selected.deltaLevel == 0.0);
        end

        function testFallbackHasNoPersistentZeroPhaseLock(testCase)
            scenario = s8_scenario(testCase.Fixture);
            overloaded = call_e2_selector(scenario,800.0,false);
            recovered = call_e2_selector(scenario,0.0,false);

            testCase.verifyFalse(overloaded.feasible);
            testCase.verifyEqual(recovered.phiLevel,1.0);
            testCase.verifyGreaterThan(recovered.Pprimary_W,60.0e3);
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

        function testE1FailureReplayCapturesEarliestCausalActions(testCase)
            fileName = fullfile(testCase.RepoRoot,'results','repaired_v003', ...
                'E2_ac2_eps_recovery_offline', ...
                'E1_decision_replay_0p080_0p106.csv');
            decisions = readtable(fileName);
            reverse = decision_at(decisions,0.082400);
            high = decision_at(decisions,0.082650);
            globalOnly = decision_at(decisions,0.083050);
            localRecovery = decision_at(decisions,0.083850);

            testCase.verifyEqual(reverse.module,11);
            testCase.verifyEqual([reverse.selected_phi_level ...
                reverse.selected_delta_level],[-2 0]);
            testCase.verifyEqual([reverse.e2_selected_phi_level ...
                reverse.e2_selected_delta_level],[0 2]);
            testCase.verifyLessThan(abs(reverse.e2_selected_primary_power_W), ...
                1.0e3);
            testCase.verifyEqual([high.selected_phi_level ...
                high.selected_delta_level],[3 4]);
            testCase.verifyEqual([high.e2_selected_phi_level ...
                high.e2_selected_delta_level],[1 0]);
            testCase.verifyEqual(globalOnly.global_feasible_count,0);
            testCase.verifyGreaterThan(globalOnly.local_feasible_count,0);
            testCase.verifyTrue(logical( ...
                globalOnly.e2_selected_local_feasible));
            testCase.verifyFalse(logical( ...
                localRecovery.e2_selected_local_feasible));
            testCase.verifyGreaterThan( ...
                localRecovery.e2_selected_primary_power_W,40.0e3);
            testCase.verifyLessThan( ...
                localRecovery.e2_selected_future_secondary_peak_A, ...
                localRecovery.predicted_future_secondary_peak_A);
        end

        function testReplayProvesSharedPrefixAndPredictorTiming(testCase)
            evidenceDir = fullfile(testCase.RepoRoot,'results', ...
                'repaired_v003','E2_ac2_eps_recovery_offline');
            candidates = readtable(fullfile(evidenceDir, ...
                'E1_key_candidate_replay.csv'));
            runaway = candidates(abs(candidates.event_time_s-0.104900) < ...
                1.0e-12 & logical(candidates.grid_eligible),:);
            summary = jsondecode(fileread(fullfile(evidenceDir, ...
                'E1_failure_window_replay.json')));

            testCase.verifyEqual(height(runaway),195);
            primaryPrefixRange = max(runaway.prefix_peak_primary_A)- ...
                min(runaway.prefix_peak_primary_A);
            secondaryPrefixRange = max(runaway.prefix_peak_secondary_A)- ...
                min(runaway.prefix_peak_secondary_A);
            testCase.verifyEqual(primaryPrefixRange,0,AbsTol=1.0e-12);
            testCase.verifyEqual(secondaryPrefixRange,0,AbsTol=1.0e-12);
            prefixDominated = abs(runaway.full_peak_primary_A- ...
                runaway.prefix_peak_primary_A) <= 1.0e-9 & ...
                abs(runaway.full_peak_secondary_A- ...
                runaway.prefix_peak_secondary_A) <= 1.0e-9;
            testCase.verifyEqual(nnz(prefixDominated),165);
            futureViolationRange = max(runaway.future_violation)- ...
                min(runaway.future_violation);
            testCase.verifyGreaterThan(futureViolationRange,1.0);
            testCase.verifyEqual( ...
                summary.predictor_gap.online_primary_underestimate_percent, ...
                8.721309787710856,AbsTol=1.0e-12);
            observedGap = ...
                summary.predictor_gap.observed_action_primary_underestimate_percent;
            testCase.verifyLessThan(observedGap,3.0);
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

function scenario = s6_scenario(fixture)
row = fixture_latch(fixture,"s6_module4_level3");
scenario = base_scenario(row,4);
scenario.vPrimary(4) = row.Vpri_V;
scenario.phiPlan = 2.0*ones(1,24);
scenario.phiPlan(4) = 3.0;
scenario.phiActive = scenario.phiPlan;
scenario.planPrimary = 100.0e3*ones(1,24);
scenario.planSecondary = 99.0e3*ones(1,24);
scenario.peakPrimary = 200.0*ones(1,24);
scenario.peakSecondary = 205.0*ones(1,24);
[scenario.peakPrimary(4),scenario.peakSecondary(4), ...
    scenario.planPrimary(4),scenario.planSecondary(4)] = ...
    v003_dab_eps_candidate_predict_codegen(row.time_s,4,row.IdcL_A, ...
    row.Isec_A,row.Vpri_V,row.Vlv_V,3,0,3,0);
scenario.pBalance = (-41.0e3/23.0)*ones(1,24);
scenario.pBalance(4) = 41.0e3;
scenario.pLoad_W = 2.4e6;
scenario.pMeasuredSecondary_W = 2.4e6;
scenario.measuredLoss_W = 100.0e3;
end

function scenario = s8_scenario(fixture)
row = fixture_latch(fixture,"s8_module14_level0");
scenario = base_scenario(row,14);
scenario.vPrimary(14) = row.Vpri_V;
scenario.phiPlan = ones(1,24);
scenario.phiActive = scenario.phiPlan;
scenario.planPrimary = 90.0e3*ones(1,24);
scenario.planSecondary = 89.0e3*ones(1,24);
scenario.peakPrimary = 200.0*ones(1,24);
scenario.peakSecondary = 205.0*ones(1,24);
[scenario.peakPrimary(14),scenario.peakSecondary(14), ...
    scenario.planPrimary(14),scenario.planSecondary(14)] = ...
    v003_dab_eps_candidate_predict_codegen(row.time_s,14,row.IdcL_A, ...
    row.Isec_A,row.Vpri_V,row.Vlv_V,1,0,1,0);
scenario.pBalance = (-7.0e3/23.0)*ones(1,24);
scenario.pBalance(14) = 7.0e3;
scenario.pLoad_W = 1.98e6;
scenario.pMeasuredSecondary_W = 1.98e6;
scenario.measuredLoss_W = 80.0e3;
end

function scenario = base_scenario(row,module)
scenario = struct('row',row,'module',module, ...
    'vPrimary',833.0*ones(1,24),'phiPlan',zeros(1,24), ...
    'phiActive',zeros(1,24),'deltaPlan',zeros(1,24), ...
    'planPrimary',zeros(1,24),'planSecondary',zeros(1,24), ...
    'peakPrimary',zeros(1,24),'peakSecondary',zeros(1,24), ...
    'pBalance',zeros(1,24),'pLoad_W',0.0, ...
    'pMeasuredSecondary_W',0.0,'measuredLoss_W',0.0);
end

function selected = call_e2_selector(scenario,currentShift,otherOver)
peakPrimary = scenario.peakPrimary;
peakSecondary = scenario.peakSecondary;
if otherOver
    other = setdiff(1:24,scenario.module);
    peakPrimary(other) = 400.0;
    peakSecondary(other) = 420.0;
end
row = scenario.row;
module = scenario.module;
[phi,delta,pk1,pk2,p1,p2,feasible,violation,recovery,cost,vPred] = ...
    v003_dab_eps_select_e2_codegen(row.time_s,module, ...
    row.IdcL_A+currentShift,row.Isec_A+currentShift,scenario.vPrimary, ...
    row.Vlv_V,800.0,scenario.phiActive(module),0.0, ...
    scenario.phiPlan,scenario.deltaPlan,scenario.planPrimary, ...
    scenario.planSecondary,peakPrimary,peakSecondary, ...
    scenario.pBalance,7,1,0,0,20e3, ...
    scenario.pMeasuredSecondary_W,scenario.pLoad_W, ...
    scenario.measuredLoss_W,800.0,2.8e6,12.48e-3,50e-6, ...
    1,2,0.002,0,0,60.0e3);
selected = struct('phiLevel',phi,'deltaLevel',delta, ...
    'IpkPrimary_A',pk1,'IpkSecondary_A',pk2, ...
    'Pprimary_W',p1,'Psecondary_W',p2,'feasible',logical(feasible), ...
    'currentViolation',violation,'recoveryResidual',recovery, ...
    'cost',cost,'vPred_V',vPred);
end

function value = cycle_recovery_metric(scenario,currentShift,phi,delta)
row = scenario.row;
module = scenario.module;
[boundaryPrimary,boundarySecondary,prefixPrimary,prefixSecondary] = ...
    v003_dab_eps_to_boundary_codegen(row.time_s,module, ...
    row.IdcL_A+currentShift,row.Isec_A+currentShift, ...
    scenario.vPrimary(module),row.Vlv_V,scenario.phiActive(module),0.0);
[~,~,pPrimary,pSecondary,futurePrimary,futureSecondary, ...
    terminalPrimary,terminalSecondary] = v003_dab_eps_cycle_e2_codegen( ...
    boundaryPrimary,boundarySecondary,prefixPrimary,prefixSecondary, ...
    scenario.vPrimary(module),row.Vlv_V,phi,delta);
primaryLimit = 1.20*sqrt(2.0)*140.0e3/833.0;
secondaryLimit = 1.20*sqrt(2.0)*140.0e3/800.0;
futureViolation = hypot(max(futurePrimary/primaryLimit-1.0,0.0), ...
    max(futureSecondary/secondaryLimit-1.0,0.0));
terminalNorm = hypot(terminalPrimary/primaryLimit, ...
    terminalSecondary/secondaryLimit)/sqrt(2.0);
planResidual = hypot( ...
    (pPrimary-scenario.planPrimary(module))/(2.8e6/24), ...
    (pSecondary-scenario.planSecondary(module))/(2.8e6/24))/sqrt(2.0);
value = struct('metric',sqrt(futureViolation^2+terminalNorm^2+ ...
    2.0*planResidual^2),'futurePrimary_A',futurePrimary, ...
    'futureSecondary_A',futureSecondary);
end

function row = fixture_latch(fixture,id)
row = fixture(fixture.fixture_id == id & fixture.event_role == "latch",:);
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
