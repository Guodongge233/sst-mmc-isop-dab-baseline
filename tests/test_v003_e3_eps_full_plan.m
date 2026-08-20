classdef test_v003_e3_eps_full_plan < matlab.unittest.TestCase
    properties
        RepoRoot
        FailureFixture
    end

    methods (TestClassSetup)
        function addRepository(testCase)
            testCase.RepoRoot = fileparts(fileparts(mfilename('fullpath')));
            addpath(genpath(testCase.RepoRoot));
            testCase.FailureFixture = readtable(fullfile( ...
                testCase.RepoRoot,'tests','fixtures', ...
                'v003_e3_full_plan_failure_fixture.csv'), ...
                'TextType','string');
        end
    end

    methods (Test)
        function testFirstViolationIsForeignModuleAndE3RepairsPlan(testCase)
            s = failure_scenario(testCase.FailureFixture,0.319800);
            selected = call_hybrid(s,s.outer_changed_module, ...
                s.cursor_before);
            candidates = v003_dab_eps_enumerate_full_plan_offline( ...
                s,1:24,14);
            e2 = candidates(candidates.module == 12 & ...
                candidates.e2_chosen,:);

            testCase.verifyEqual(base_worst_module(s),14);
            testCase.verifyEqual(e2.module,12);
            testCase.verifyTrue(logical(e2.local_feasible));
            testCase.verifyEqual(e2.full_plan_violation, ...
                0.300310094169898,AbsTol=1.0e-12);
            testCase.verifyEqual(nnz(candidates.full_plan_feasible),16);
            testCase.verifyEqual(selected.module,14);
            testCase.verifyEqual(selected.phi,2);
            testCase.verifyEqual(selected.delta,4);
            testCase.verifyTrue(selected.recovery_active);
            testCase.verifyEqual(selected.active_module_count,1);
            testCase.verifyEqual(selected.candidate_count,195);
            testCase.verifyEqual(selected.cursor_next,s.cursor_before);
            testCase.verifyTrue(selected.full_feasible);
            testCase.verifyEqual(selected.full_violation,0,AbsTol=1.0e-12);
        end

        function testAllInfeasibleUsesCandidateSpecificPlanRecovery(testCase)
            s = failure_scenario(testCase.FailureFixture,0.459700);
            selected = call_hybrid(s,s.outer_changed_module, ...
                s.cursor_before);
            baseViolation = full_plan_violation(s.peak_primary_plan_A, ...
                s.peak_secondary_plan_A,s);

            testCase.verifyEqual(base_worst_module(s),14);
            testCase.verifyEqual(selected.full_feasible_count,0);
            testCase.verifyEqual(selected.module,14);
            testCase.verifyEqual(selected.phi,2);
            testCase.verifyEqual(selected.delta,2);
            testCase.verifyTrue(selected.recovery_active);
            testCase.verifyEqual(selected.active_module_count,1);
            testCase.verifyEqual(selected.candidate_count,195);
            testCase.verifyEqual(future_active_modules(s),14);
            testCase.verifyFalse(selected.full_feasible);
            testCase.verifyEqual(baseViolation,0.090623731332542, ...
                AbsTol=1.0e-12);
            testCase.verifyEqual(selected.full_violation, ...
                0.009824821243560,AbsTol=1.0e-12);
            testCase.verifyEqual(selected.controllable_violation,0, ...
                AbsTol=1.0e-12);
        end

        function testHealthyPathIsBitEquivalentToE2(testCase)
            s = failure_scenario(testCase.FailureFixture,0.083150);
            selected = call_hybrid(s,s.outer_changed_module, ...
                s.cursor_before);
            expected = call_e2(s,23);
            expectedPhi = s.phi_plan_level;
            expectedDelta = s.delta_plan_level;
            expectedPhi(23) = expected.phi;
            expectedDelta(23) = expected.delta;

            testCase.verifyFalse(selected.recovery_active);
            testCase.verifyEqual(selected.active_module_count,0);
            testCase.verifyEqual(selected.candidate_count,117);
            testCase.verifyEqual(selected.module,23);
            testCase.verifyEqual(selected.phi,0);
            testCase.verifyEqual(selected.delta,2);
            testCase.verifyEqual(selected.cursor_next,23);
            testCase.verifyEqual(selected.phi_vector,expectedPhi);
            testCase.verifyEqual(selected.delta_vector,expectedDelta);
            verify_selector_identity(testCase,selected,expected);
            verify_plan_identity(testCase,s);
        end

        function testPrefixOnlyViolationUsesE2Path(testCase)
            s = failure_scenario(testCase.FailureFixture,0.459650);
            selected = call_hybrid(s,s.outer_changed_module, ...
                s.cursor_before);
            expected = call_e2(s,s.outer_changed_module);

            testCase.verifyEmpty(future_active_modules(s));
            testCase.verifyFalse(selected.recovery_active);
            testCase.verifyEqual(selected.module,14);
            testCase.verifyEqual(selected.phi,3);
            testCase.verifyEqual(selected.delta,8);
            testCase.verifyEqual(selected.cursor_next,s.cursor_before);
            verify_selector_identity(testCase,selected,expected);
        end

        function testS6Module4StateUsesHealthyFullPlanCandidate(testCase)
            fixture = readtable(fullfile(testCase.RepoRoot,'tests', ...
                'fixtures','v003_e2_full_selector_fixture.csv'), ...
                'TextType','string');
            rows = sortrows(fixture(fixture.fixture_id == ...
                "s6_module4_full_state",:),'module');
            s = s6_scenario(rows);
            selected = call_hybrid(s,4,0);

            testCase.verifyEqual(selected.module,4);
            testCase.verifyEqual(selected.phi,3);
            testCase.verifyEqual(selected.delta,2);
            testCase.verifyTrue(selected.full_feasible);
            testCase.verifyEqual(selected.full_feasible_count,17);
            testCase.verifyEqual(selected.primary_peak, ...
                226.964564916,AbsTol=1.0e-9);
            testCase.verifyEqual(selected.secondary_peak, ...
                220.969111684,AbsTol=1.0e-9);
        end

        function testTwoActiveModulesAreBothScanned(testCase)
            s = failure_scenario(testCase.FailureFixture,0.457200);
            active = future_active_modules(s);
            selected = call_hybrid(s,s.outer_changed_module, ...
                s.cursor_before);
            candidates = v003_dab_eps_enumerate_full_plan_offline( ...
                s,1:24,active);
            expected = candidates(candidates.e3_chosen,:);

            testCase.verifyEqual(active,[2 14]);
            testCase.verifyEqual(selected.active_module_count,2);
            testCase.verifyEqual(selected.candidate_count,390);
            testCase.verifyEqual(nnz( ...
                candidates.recovery_active_module),390);
            testCase.verifyEqual(selected.module,expected.module);
            testCase.verifyEqual(selected.phi,expected.phi_level);
            testCase.verifyEqual(selected.delta,expected.delta_level);
            testCase.verifyEqual(selected.module,14);
            testCase.verifyEqual(selected.phi,2);
            testCase.verifyEqual(selected.delta,4);
            testCase.verifyEqual(selected.full_violation, ...
                0.029094768434542,AbsTol=1.0e-12);
            testCase.verifyEqual(selected.controllable_violation, ...
                0.000581318741331,AbsTol=1.0e-12);
            testCase.verifyEqual(selected.full_violation, ...
                expected.full_plan_violation,AbsTol=1.0e-12);
        end

        function testComparatorDiffersFromSharedGlobalBoolean(testCase)
            lowerPlanViolationWins = v003_dab_eps_candidate_better_e3( ...
                0,9.0,0.10,0.50,1,0,0.1,0.20,0.10);
            higherPlanViolationLoses = v003_dab_eps_candidate_better_e3( ...
                0,0.01,0.30,0.01,1,0,9.0,0.20,9.0);
            feasibleWins = v003_dab_eps_candidate_better_e3( ...
                1,10.0,0.0,3.0,1,0,0.01,0.001,0.001);

            testCase.verifyTrue(lowerPlanViolationWins);
            testCase.verifyFalse(higherPlanViolationLoses);
            testCase.verifyTrue(feasibleWins);
        end

        function testCaseIdentityProductionIsolationAndDebug(testCase)
            e3 = v003_e3_eps_case();
            e2 = v003_e2_eps_case();
            e3Comparable = e3;
            e3Comparable.id = e2.id;
            e3Comparable.label = e2.label;
            e3Comparable.candidateVariant = e2.candidateVariant;
            e3Source = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'SST_Controller_v003_e3_eps_full_plan.m'));
            e2Source = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'SST_Controller_v003_e2_eps_recovery.m'));
            selector = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'v003_dab_eps_select_e3_codegen.m'));

            testCase.verifyEqual(e3Comparable,e2);
            testCase.verifyEqual(e3.candidateVariant,'e3_eps_full_plan');
            testCase.verifyEqual(e3.C2_F,520e-6,AbsTol=eps);
            testCase.verifyEqual(dbg_lines(e3Source,286), ...
                dbg_lines(e2Source,286));
            testCase.verifyTrue(contains(e3Source, ...
                'v003_dab_eps_select_e3_hybrid_codegen'));
            testCase.verifyTrue(contains(selector, ...
                'baseHardViolationSquared-'));
            testCase.verifyTrue(contains(selector, ...
                'baseFutureViolationSquared-'));
            testCase.verifyFalse(contains(selector,'moduleIndex =='));
            testCase.verifyFalse(contains(selector,'t >'));
            testCase.verifyFalse(contains(selector,'1.0e30'));
            testCase.verifyTrue(contains(selector, ...
                'baseFutureContribution(moduleIndex) > 0.0'));
        end

        function testChartSyncNoMvdcAndDebugExtension(testCase)
            info = sync_v003_ac2_minimal_readonly(v003_e3_eps_plant());

            testCase.verifyTrue(info.chart_matches_source);
            testCase.verifyEqual(info.dbg_size,'[290 1]');
            testCase.verifyFalse(info.dedicated_mvdc_capacitor_present);
            testCase.verifyEqual(info.C1_per_module_F,720e-6,AbsTol=eps);
        end
    end
end

function s = failure_scenario(fixture,time)
rows = sortrows(fixture(abs(fixture.time_s-time) < 1.0e-12,:),'module');
assert(height(rows) == 24);
s = common_scenario(rows);
s.time_s = rows.time_s(1);
s.i_primary_A = rows.IdcL_A.';
s.i_secondary_A = rows.Isec_A.';
s.v_primary_V = rows.Vpri_V.';
s.v_lv_raw_V = rows.Vlv_raw_V(1);
s.v_lv_control_V = rows.Vlv_control_V(1);
s.phi_active_level = rows.phi_active_level.';
s.delta_active_level = rows.delta_active_level.';
s.phi_plan_level = rows.phi_outer_plan_level.';
s.delta_plan_level = rows.delta_plan_level.';
s.p_primary_plan_W = rows.plan_primary_W.';
s.p_secondary_plan_W = rows.plan_secondary_W.';
s.peak_primary_plan_A = rows.plan_peak_primary_A.';
s.peak_secondary_plan_A = rows.plan_peak_secondary_A.';
s.future_primary_plan_A = rows.plan_future_primary_A.';
s.future_secondary_plan_A = rows.plan_future_secondary_A.';
s.terminal_primary_plan_A = rows.plan_terminal_primary_A.';
s.terminal_secondary_plan_A = rows.plan_terminal_secondary_A.';
s.p_balance_W = rows.p_balance_W.';
s.outer_changed_module = rows.outer_changed_module(1);
s.cursor_before = rows.e2_cursor_before(1);
end

function s = s6_scenario(rows)
s = common_scenario(rows);
s.time_s = rows.decision_time_s(1);
s.i_primary_A = rows.IdcL_A.';
s.i_secondary_A = rows.Isec_A.';
s.v_primary_V = rows.Vpri_V.';
s.v_lv_raw_V = rows.Vlv_raw_V(1);
s.v_lv_control_V = rows.Vlv_control_V(1);
s.phi_active_level = rows.phi_active_level.';
s.delta_active_level = rows.delta_active_level.';
s.phi_plan_level = rows.phi_outer_plan_level.';
s.delta_plan_level = rows.delta_actual_next_level.';
s.p_balance_W = rows.p_balance_W.';
[s.p_primary_plan_W,s.p_secondary_plan_W,s.peak_primary_plan_A, ...
    s.peak_secondary_plan_A,s.future_primary_plan_A, ...
    s.future_secondary_plan_A,s.terminal_primary_plan_A, ...
    s.terminal_secondary_plan_A] = v003_dab_eps_plan_e3_codegen( ...
    s.time_s,s.i_primary_A,s.i_secondary_A,s.v_primary_V,s.v_lv_raw_V, ...
    s.phi_active_level,s.delta_active_level,s.phi_plan_level, ...
    s.delta_plan_level,s.phase_sign,s.secondary_shift,s.phi_bias_rad, ...
    s.fs_Hz);
end

function s = common_scenario(rows)
s = struct();
s.level_limit = rows.level_limit(1);
s.phase_sign = rows.phase_sign(1);
s.secondary_shift = rows.secondary_shift(1);
s.phi_bias_rad = rows.phi_bias_rad(1);
s.fs_Hz = rows.fs_Hz(1);
s.p_measured_primary_W = rows.measured_primary_W(1);
s.p_measured_secondary_W = rows.measured_secondary_W(1);
s.p_load_W = rows.load_power_W(1);
s.measured_loss_W = rows.measured_loss_W(1);
s.p_max_total_W = rows.Pmax_total_W(1);
s.lv_cap_estimate_F = rows.lv_cap_estimate_F(1);
s.control_period_s = 50.0e-6;
s.weight_voltage = rows.weight_voltage(1);
s.weight_power = rows.weight_power(1);
s.weight_movement = rows.weight_movement(1);
s.bias_primary_W = rows.bias_primary_W(1);
s.bias_secondary_W = rows.bias_secondary_W(1);
s.balance_scale_W = rows.balance_scale_W(1);
s.primary_limit_A = 1.20*sqrt(2.0)*140.0e3/833.0;
s.secondary_limit_A = 1.20*sqrt(2.0)*140.0e3/800.0;
end

function selected = call_hybrid(s,changedModule,cursor)
[phiVector,deltaVector,cursorNext,module,primaryPeak,secondaryPeak, ...
    pPrimary,pSecondary,localFeasible,localViolation,fullFeasible, ...
    fullFeasibleCount,fullViolation,controllableViolation,recovery, ...
    cost,vPred,recoveryActive,activeModuleCount,candidateCount] = ...
    v003_dab_eps_select_e3_hybrid_codegen(s.time_s,changedModule,cursor, ...
    s.i_primary_A, ...
    s.i_secondary_A,s.v_primary_V,s.v_lv_raw_V,s.v_lv_control_V, ...
    s.phi_active_level,s.delta_active_level,s.phi_plan_level, ...
    s.delta_plan_level,s.p_primary_plan_W,s.p_secondary_plan_W, ...
    s.peak_primary_plan_A,s.peak_secondary_plan_A, ...
    s.future_primary_plan_A,s.future_secondary_plan_A, ...
    s.terminal_primary_plan_A,s.terminal_secondary_plan_A, ...
    s.p_balance_W,s.level_limit,s.phase_sign,s.secondary_shift, ...
    s.phi_bias_rad,s.fs_Hz,s.p_measured_secondary_W,s.p_load_W, ...
    s.measured_loss_W,800.0,s.p_max_total_W,s.lv_cap_estimate_F, ...
    s.control_period_s,s.weight_voltage,s.weight_power, ...
    s.weight_movement,s.bias_primary_W,s.bias_secondary_W, ...
    s.balance_scale_W);
phi = phiVector(module);
delta = deltaVector(module);
selected = struct('module',module,'phi',phi,'delta',delta, ...
    'phi_vector',phiVector,'delta_vector',deltaVector, ...
    'cursor_next',cursorNext, ...
    'primary_peak',primaryPeak,'secondary_peak',secondaryPeak, ...
    'primary_power',pPrimary,'secondary_power',pSecondary, ...
    'local_feasible',logical(localFeasible), ...
    'local_violation',localViolation,'full_feasible', ...
    logical(fullFeasible),'full_feasible_count',fullFeasibleCount, ...
    'full_violation',fullViolation,'controllable_violation', ...
    controllableViolation,'recovery',recovery,'cost',cost, ...
    'predicted_vlv',vPred,'recovery_active',logical(recoveryActive), ...
    'active_module_count',activeModuleCount, ...
    'candidate_count',candidateCount);
end

function selected = call_e2(s,module)
[phi,delta,primaryPeak,secondaryPeak,pPrimary,pSecondary,feasible, ...
    violation,recovery,cost,vPred] = v003_dab_eps_select_e2_codegen( ...
    s.time_s,module,s.i_primary_A(module),s.i_secondary_A(module), ...
    s.v_primary_V,s.v_lv_raw_V,s.v_lv_control_V, ...
    s.phi_active_level(module),s.delta_active_level(module), ...
    s.phi_plan_level,s.delta_plan_level,s.p_primary_plan_W, ...
    s.p_secondary_plan_W,s.peak_primary_plan_A, ...
    s.peak_secondary_plan_A,s.p_balance_W,s.level_limit,s.phase_sign, ...
    s.secondary_shift,s.phi_bias_rad,s.fs_Hz,s.p_measured_secondary_W, ...
    s.p_load_W,s.measured_loss_W,800.0,s.p_max_total_W, ...
    s.lv_cap_estimate_F,s.control_period_s,s.weight_voltage, ...
    s.weight_power,s.weight_movement,s.bias_primary_W, ...
    s.bias_secondary_W,s.balance_scale_W);
selected = struct('phi',phi,'delta',delta,'primary_peak',primaryPeak, ...
    'secondary_peak',secondaryPeak,'primary_power',pPrimary, ...
    'secondary_power',pSecondary,'local_feasible',logical(feasible), ...
    'local_violation',violation,'recovery',recovery,'cost',cost, ...
    'predicted_vlv',vPred);
end

function verify_selector_identity(testCase,actual,expected)
testCase.verifyEqual(actual.phi,expected.phi);
testCase.verifyEqual(actual.delta,expected.delta);
testCase.verifyEqual(actual.primary_peak,expected.primary_peak);
testCase.verifyEqual(actual.secondary_peak,expected.secondary_peak);
testCase.verifyEqual(actual.primary_power,expected.primary_power);
testCase.verifyEqual(actual.secondary_power,expected.secondary_power);
testCase.verifyEqual(actual.local_feasible,expected.local_feasible);
testCase.verifyEqual(actual.local_violation,expected.local_violation);
testCase.verifyEqual(actual.recovery,expected.recovery);
testCase.verifyEqual(actual.cost,expected.cost);
testCase.verifyEqual(actual.predicted_vlv,expected.predicted_vlv);
end

function verify_plan_identity(testCase,s)
[pPriE2,pSecE2,peakPriE2,peakSecE2,feasibleE2,violationE2] = ...
    v003_dab_eps_plan_codegen(s.time_s,s.i_primary_A,s.i_secondary_A, ...
    s.v_primary_V,s.v_lv_raw_V,s.phi_active_level, ...
    s.delta_active_level,s.phi_plan_level,s.delta_plan_level, ...
    s.phase_sign,s.secondary_shift,s.phi_bias_rad,s.fs_Hz);
[pPriE3,pSecE3,peakPriE3,peakSecE3,~,~,~,~,feasibleE3,violationE3] = ...
    v003_dab_eps_plan_e3_codegen(s.time_s,s.i_primary_A, ...
    s.i_secondary_A,s.v_primary_V,s.v_lv_raw_V,s.phi_active_level, ...
    s.delta_active_level,s.phi_plan_level,s.delta_plan_level, ...
    s.phase_sign,s.secondary_shift,s.phi_bias_rad,s.fs_Hz);
testCase.verifyEqual(pPriE3,pPriE2);
testCase.verifyEqual(pSecE3,pSecE2);
testCase.verifyEqual(peakPriE3,peakPriE2);
testCase.verifyEqual(peakSecE3,peakSecE2);
testCase.verifyEqual(feasibleE3,feasibleE2);
testCase.verifyEqual(violationE3,violationE2);
end

function modules = future_active_modules(s)
primary = max(s.future_primary_plan_A/s.primary_limit_A-1.0,0.0);
secondary = max( ...
    s.future_secondary_plan_A/s.secondary_limit_A-1.0,0.0);
modules = find(primary.^2+secondary.^2 > 0.0);
end

function module = base_worst_module(s)
primary = max(s.peak_primary_plan_A/s.primary_limit_A-1.0,0.0);
secondary = max(s.peak_secondary_plan_A/s.secondary_limit_A-1.0,0.0);
[~,module] = max(hypot(primary,secondary));
end

function value = full_plan_violation(primaryPeak,secondaryPeak,s)
primary = max(primaryPeak/s.primary_limit_A-1.0,0.0);
secondary = max(secondaryPeak/s.secondary_limit_A-1.0,0.0);
value = norm(hypot(primary,secondary),2);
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
