classdef test_v003_4cell_solver_convergence < matlab.unittest.TestCase
    % Static and compile-time tests for the isolated four-solver bench.

    properties
        RepoRoot
        Plant
        Fixture
    end

    methods (TestClassSetup)
        function loadRepository(testCase)
            testCase.RepoRoot = fileparts(fileparts(mfilename('fullpath')));
            addpath(genpath(testCase.RepoRoot));
            testCase.Plant = v003_4cell_solver_convergence_plant();
            loaded = load(testCase.Plant.fixtureFile,'fixture');
            testCase.Fixture = loaded.fixture;
        end
    end

    methods (Test)
        function fixtureIdentifiesApprovedE6Action(testCase)
            fixture = testCase.Fixture;
            testCase.verifyEqual(fixture.source_start_s,0.498800, ...
                'AbsTol',1.0e-15);
            testCase.verifyEqual(fixture.source_target_decision_s, ...
                0.498900,'AbsTol',1.0e-15);
            testCase.verifyEqual(fixture.target.steps_to_boundary,23);
            testCase.verifyEqual([fixture.target.held_phi_level ...
                fixture.target.held_delta_level],[3 2]);
            testCase.verifyEqual([fixture.target.selected_phi_level ...
                fixture.target.selected_delta_level],[3 0]);
            testCase.verifyEqual(fixture.target.latch_time_s, ...
                testCase.Plant.targetLatch_s,'AbsTol',1.0e-15);
            testCase.verifyEqual(fixture.target.decision_time_s,100.0e-6, ...
                'AbsTol',1.0e-15);
            testCase.verifyEqual(testCase.Plant.initializationCycles,2);
            testCase.verifyEqual(fixture.preheat_switching_cycles,2);
        end

        function fixtureContainsExactTargetPrestateAndEnergy(testCase)
            target = testCase.Fixture.target_prestate;
            testCase.verifyEqual(target.Vlv_V,800.269887357309, ...
                'AbsTol',1.0e-12);
            testCase.verifyEqual(target.Vpri_V,[819.814443333987 ...
                847.842764473370 876.766843709564 822.655938675124], ...
                'AbsTol',1.0e-12);
            testCase.verifyEqual(target.IdcL_A,[122.275287844012 ...
                115.712700555781 16.4960690337917 -139.119811410446], ...
                'AbsTol',1.0e-12);
            testCase.verifyEqual(target.Isec_A,[139.848853206802 ...
                127.531435445898 2.87315322873709 -154.228986882413], ...
                'AbsTol',1.0e-12);
            testCase.verifyEqual(target.energy.Wc1_J, ...
                1021.109747916507,'AbsTol',1.0e-12);
            testCase.verifyEqual(target.energy.Wlv_J, ...
                666.049168315315,'AbsTol',1.0e-12);
            testCase.verifyEqual(target.energy.Wmag_J, ...
                0.451181510555976,'AbsTol',1.0e-15);
            testCase.verifyEqual(target.energy.Wstored_total_J, ...
                target.energy.Wc1_J+target.energy.Wlv_J+ ...
                target.energy.Wmag_J,'AbsTol',1.0e-12);
            testCase.verifyTrue(isfield(testCase.Fixture.initial,'energy'));
        end

        function centralStateMapIsCompleteAndPhysical(testCase)
            state = testCase.Fixture.initial;
            map = state.central_state;
            n = 833.0/800.0;
            testCase.verifyTrue(map.complete);
            testCase.verifyEqual(map.independent_state_count,17);
            testCase.verifyEqual(map.dependent_state_count,7);
            testCase.verifyEqual(map.state_values(1),state.Vlv_V, ...
                'AbsTol',0.0);
            testCase.verifyEqual(map.state_values(2:5), ...
                state.Vpri_V(:),'AbsTol',0.0);
            for module = 1:4
                base = 6+3*(module-1);
                testCase.verifyEqual(map.state_values(base:base+2), ...
                    [state.IdcL_A(module);-state.Isec_A(module); ...
                    state.IdcL_A(module)-state.Isec_A(module)/n], ...
                    'AbsTol',1.0e-12);
                testCase.verifyTrue(contains(map.state_names{base}, ...
                    'Il_winding_1'));
                testCase.verifyTrue(contains(map.state_names{base+1}, ...
                    'Il_winding_2'));
                testCase.verifyTrue(contains(map.state_names{base+2}, ...
                    'Il_Lm'));
            end
            testCase.verifyEqual(map.injection_api(1:5),repmat( ...
                {'RLC mask Setx0/InitialVoltage'},5,1));
            testCase.verifyEqual(map.injection_api(6:17),repmat( ...
                {'powergui UserData.BlockInitialState'},12,1));
        end

        function solverMatrixIsFixedAndMinuteScale(testCase)
            cases = v003_4cell_solver_convergence_cases();
            testCase.verifyEqual([cases.id], ...
                ["tbe_1us" "tbe_0p5us" "tbe_0p25us" ...
                "continuous_ode23tb"]);
            testCase.verifyEqual([cases.powergui_sample_time_s], ...
                [1.0e-6 0.5e-6 0.25e-6 0.05e-6], ...
                'AbsTol',1.0e-18);
            testCase.verifyEqual(cases(4).model_solver,"ode23tb");
            testCase.verifyLessThanOrEqual(cases(4).max_step_s,0.05e-6);
            testCase.verifyLessThan( ...
                sum([cases.nominal_minimum_steps]),6.0e5);
            testCase.verifyGreaterThan( ...
                sum([cases.raw_logged_payload_estimate_MiB]),0.0);
            testCase.verifyEqual([cases.gate_step_s], ...
                repmat(1.0e-6,1,4),'AbsTol',1.0e-18);
        end

        function allModesUseIdenticalExplicitPhysicalInitialState(testCase)
            values = init_v003_4cell_solver_convergence_defaults(false);
            testCase.verifyEqual(values.SOLVER_CONV_INITIAL_VPRI_V, ...
                testCase.Fixture.initial.Vpri_V,'AbsTol',0.0);
            testCase.verifyEqual(values.SOLVER_CONV_INITIAL_IDCL_A, ...
                testCase.Fixture.initial.IdcL_A,'AbsTol',0.0);
            testCase.verifyEqual(values.SOLVER_CONV_INITIAL_ISEC_A, ...
                testCase.Fixture.initial.Isec_A,'AbsTol',0.0);
            testCase.verifyEqual(values.SOLVER_CONV_INITIAL_IMAG_A, ...
                testCase.Fixture.initial.Imag_A,'AbsTol',0.0);
            testCase.verifyEqual(values.SOLVER_CONV_CENTRAL_X0, ...
                testCase.Fixture.initial.central_state.state_values, ...
                'AbsTol',0.0);
            testCase.verifyEqual(values.E45TB_LvInitial_V, ...
                testCase.Fixture.initial.Vlv_V,'AbsTol',0.0);
            testCase.verifyEqual(values.E45TB_InitialControllerState(53:56), ...
                testCase.Fixture.initial.phi_active_level,'AbsTol',0.0);
            testCase.verifyEqual(values.E45TB_InitialControllerState(57:60), ...
                testCase.Fixture.initial.delta_active_level,'AbsTol',0.0);
            testCase.verifyEqual(values.E45TB_InitialControllerState(61:64), ...
                testCase.Fixture.carrier_offset_samples,'AbsTol',0.0);
            testCase.verifyTrue(contains( ...
                testCase.Fixture.transformer_initialization, ...
                'UserData.BlockInitialState'));
            testCase.verifyTrue(contains( ...
                testCase.Fixture.transformer_initialization,'no SimState'));
        end

        function openLoopGateScheduleChangesOnlyOnOneMicrosecondGrid(testCase)
            fixture = testCase.Fixture;
            dt = 1.0e-6;
            time = (0.0:dt:testCase.Plant.stopTime_s).';
            phiActive = fixture.initial.phi_active_level*2.0*pi/50.0;
            deltaActive = fixture.initial.delta_active_level;
            phiNext = phiActive;
            deltaNext = deltaActive;
            offsets = fixture.carrier_offset_samples;
            [controlLast,carrierLast] = schedule( ...
                fixture.source_start_s,time(1),offsets);
            controlLast = controlLast-1;
            previousGates = nan(16,1);
            edgeTimes = zeros(0,1);
            targetActive = nan(1,2);
            targetNext = nan(1,2);
            targetLatched = nan(1,2);
            for row = 1:numel(time)
                [controlCycle,carrierCycle] = schedule( ...
                    fixture.source_start_s,time(row),offsets);
                if controlCycle > controlLast
                    commandRow = find(fixture.command.time_s <= ...
                        time(row)+1.0e-15,1,'last');
                    phiNext = fixture.command.matrix(commandRow,1:4);
                    deltaNext = fixture.command.matrix(commandRow,5:8);
                    controlLast = controlCycle;
                end
                for module = 1:4
                    if carrierCycle(module) > carrierLast(module)
                        phiActive(module) = phiNext(module);
                        deltaActive(module) = deltaNext(module);
                        carrierLast(module) = carrierCycle(module);
                    end
                end
                if abs(time(row)-testCase.Plant.targetDecision_s) < 1.0e-15
                    targetActive = [round(phiActive(3)/(2.0*pi/50.0)) ...
                        deltaActive(3)];
                    targetNext = [round(phiNext(3)/(2.0*pi/50.0)) ...
                        deltaNext(3)];
                end
                if abs(time(row)-testCase.Plant.targetLatch_s) < 1.0e-15
                    targetLatched = [round(phiActive(3)/(2.0*pi/50.0)) ...
                        deltaActive(3)];
                end
                [g1,g2,g3,g4] = v003_dab_eps_gates_n_codegen( ...
                    fixture.source_start_s+time(row),4,20.0e3, ...
                    phiActive,deltaActive,0.0,dt,50.0,offsets);
                gates = [g1 g2 g3 g4].';
                if row > 1 && any(gates ~= previousGates)
                    edgeTimes(end+1,1) = time(row); %#ok<AGROW>
                end
                previousGates = gates;
            end
            testCase.verifyNotEmpty(edgeTimes);
            gridError_s = max(abs(edgeTimes-round(edgeTimes/dt)*dt));
            testCase.verifyLessThan(gridError_s,1.0e-15);
            testCase.verifyEqual(targetActive,[3 2]);
            testCase.verifyEqual(targetNext,[3 0]);
            testCase.verifyEqual(targetLatched,[3 0]);
        end

        function modelUsesDiscreteOneMicrosecondCommandBlock(testCase)
            load_system(testCase.Plant.modelFile);
            testCase.addTeardown(@() close_system(testCase.Plant.modelName,0));
            controller = [testCase.Plant.modelName '/ISOP_DAB_Controller'];
            testCase.verifyEqual(get_param(controller,'SystemSampleTime'),'1e-6');
            root = sfroot;
            chart = find(root,'-isa','Stateflow.EMChart','Path',controller);
            testCase.verifyEqual(chart.Script, ...
                fileread(testCase.Plant.controllerFile));
            for gate = 1:4
                block = sprintf('%s/log_solver_gate%d', ...
                    testCase.Plant.modelName,gate);
                testCase.verifyGreaterThan(getSimulinkBlockHandle(block),0);
            end
        end

        function solverConfigurationWritesPowerguiAndModel(testCase)
            init_v003_4cell_solver_convergence_defaults(true);
            testCase.addTeardown(@() close_system(testCase.Plant.modelName,0));
            cases = v003_4cell_solver_convergence_cases();
            for index = 1:numel(cases)
                if bdIsLoaded(testCase.Plant.modelName)
                    close_system(testCase.Plant.modelName,0);
                end
                load_system(testCase.Plant.modelFile);
                audit = v003_apply_4cell_solver_configuration( ...
                    testCase.Plant.modelName,cases(index), ...
                    testCase.Plant,testCase.Fixture);
                testCase.verifyEqual(string(audit.powergui_mode), ...
                    cases(index).powergui_mode);
                testCase.verifyEqual(string(audit.model_solver_type), ...
                    cases(index).model_solver_type);
                testCase.verifyEqual(string(audit.model_solver), ...
                    cases(index).model_solver);
                testCase.verifyEqual(audit.load_initial_state,'off');
                testCase.verifyEqual(audit.save_final_state,'off');
                testCase.verifyEqual(audit.controller_sample_time,'1e-6');
                testCase.verifyTrue( ...
                    audit.central_initial_state.readback_pass);
                testCase.verifyEqual( ...
                    audit.central_initial_state.independent_state_count,17);
                testCase.verifyEqual( ...
                    audit.central_initial_state.readback_max_error,0.0, ...
                    'AbsTol',0.0);
                testCase.verifyEqual(get_param( ...
                    [testCase.Plant.modelName '/powergui'],'x0status'), ...
                    'blocks');
                lvdc = [testCase.Plant.modelName '/' ...
                    audit.central_initial_state.lvdc_independent_block];
                testCase.verifyEqual(get_param(lvdc,'Setx0'),'on');
                testCase.verifyEqual(str2double(get_param( ...
                    lvdc,'InitialVoltage')), ...
                    testCase.Fixture.initial.Vlv_V,'AbsTol',1.0e-12);
                for module = 1:4
                    base = sprintf('%s/ISOP_DAB_4/DAB%d', ...
                        testCase.Plant.modelName,module);
                    testCase.verifyEqual(str2double(get_param( ...
                        [base '/Series RLC Branch2'],'InitialVoltage')), ...
                        testCase.Fixture.initial.Vpri_V(module), ...
                        'AbsTol',1.0e-12);
                    testCase.verifyEqual(get_param( ...
                        [base '/Series RLC Branch2'],'Setx0'),'on');
                    testCase.verifyEqual(get_param( ...
                        [base '/Series RLC Branch'],'SetiL0'),'off');
                    branch = [base '/Series RLC Branch1'];
                    testCase.verifyEqual(get_param(branch,'Setx0'),'on');
                    testCase.verifyEqual(str2double(get_param( ...
                        branch,'InitialVoltage')), ...
                        testCase.Fixture.initial.Vlv_V,'AbsTol',1.0e-12);
                end
                userData = get_param( ...
                    [testCase.Plant.modelName '/powergui'],'UserData');
                expected = testCase.Fixture.initial.central_state;
                testCase.verifyEqual( ...
                    userData.BlockInitialState.state, ...
                    reshape(expected.state_names(6:17),1,[]));
                testCase.verifyEqual(cell2mat( ...
                    userData.BlockInitialState.value).', ...
                    expected.state_values(6:17),'AbsTol',0.0);
            end
        end

        function isolatedModelRetainsApprovedPhysicalTopology(testCase)
            load_system(testCase.Plant.modelFile);
            testCase.addTeardown(@() close_system(testCase.Plant.modelName,0));
            modules = find_system([testCase.Plant.modelName '/ISOP_DAB_4'], ...
                'SearchDepth',1,'BlockType','SubSystem');
            isModule = cellfun(@(path) ~isempty(regexp( ...
                get_param(path,'Name'),'^DAB\d+$','once')),modules);
            switches = find_system([testCase.Plant.modelName '/ISOP_DAB_4'], ...
                'LookUnderMasks','all','FollowLinks','on', ...
                'MaskType','IGBT/Diode');
            testCase.verifyEqual(sum(isModule),4);
            testCase.verifyEqual(numel(switches),32);
            for module = 1:4
                transformer = sprintf( ...
                    '%s/ISOP_DAB_4/DAB%d/Linear Transformer', ...
                    testCase.Plant.modelName,module);
                testCase.verifyEqual(get_param( ...
                    transformer,'Measurements'),'Magnetization current');
            end
            testCase.verifyNotEqual(testCase.Plant.modelFile, ...
                testCase.Plant.parentModelFile);
            testCase.verifyFalse(contains(fileread(fullfile( ...
                testCase.RepoRoot,'controllers', ...
                'ISOP_DAB_Controller_v003_e6_4cell.m')), ...
                'solver_openloop'));
        end

        function runnerPlansCompactOutputsAndNoStateReuse(testCase)
            runner = fileread(fullfile(testCase.RepoRoot,'scripts', ...
                'run_v003_4cell_solver_convergence.m'));
            helper = fileread(fullfile(testCase.RepoRoot,'scripts', ...
                'v003_apply_4cell_solver_configuration.m'));
            testCase.verifyTrue(contains(runner,'native_window.csv'));
            testCase.verifyTrue(contains(runner,'common_1us_window.csv'));
            testCase.verifyTrue(contains(runner, ...
                'target_native_IdcL_bench_m03_peak_A'));
            testCase.verifyTrue(contains(runner, ...
                'target_edge_IdcL_adjacent_sample_delta_A'));
            testCase.verifyFalse(contains(runner,"unique(time,'last')"));
            testCase.verifyTrue(contains(helper,"'LoadInitialState','off'"));
            testCase.verifyTrue(contains(helper, ...
                'v003_apply_powergui_central_initial_state'));
            testCase.verifyTrue(contains(runner,'close_system'));
            testCase.verifyFalse(contains(helper,"'LoadInitialState','on'"));
        end


        function targetSensitivitySetsSubMarginTolerances(testCase)
            value = v003_4cell_target_peak_sensitivity( ...
                testCase.Fixture,testCase.Plant);
            testCase.verifyEqual(value.base_primary_peak_A, ...
                274.643412486354,'AbsTol',1.0e-9);
            testCase.verifyEqual(value.primary_gradient_A_per_unit, ...
                [0.975123889248 -0.024883515437 ...
                0.193979025312 0.110656191197], ...
                'AbsTol',1.0e-9);
            testCase.verifyLessThan(value.state_uncertainty_budget_A, ...
                testCase.Plant.referenceMargin_A);
            testCase.verifyLessThan(value.derived_state_tolerance(1),0.03);
            testCase.verifyLessThan(value.derived_state_tolerance(3),0.15);
        end

        function fairnessRejectsCommonTargetOffset(testCase)
            [initialStates,targetStates] = fixture_states(testCase.Fixture);
            targetStates = offset_all_targets(targetStates,'IdcL_A',0.1);
            [fairness,~] = v003_4cell_solver_fairness_metrics( ...
                testCase.Fixture,initialStates,targetStates,true, ...
                testCase.Plant,4);
            testCase.verifyFalse(fairness.pass);
            testCase.verifyFalse(fairness.target_prestate_vs_fixture_pass);
            testCase.verifyTrue(fairness.target_prestate_cross_solver_pass);
        end

        function fairnessRejectsSingleSolverOffset(testCase)
            [initialStates,targetStates] = fixture_states(testCase.Fixture);
            targetStates = offset_one_target( ...
                targetStates,2,'Vpri_V',1.0);
            [fairness,~] = v003_4cell_solver_fairness_metrics( ...
                testCase.Fixture,initialStates,targetStates,true, ...
                testCase.Plant,4);
            testCase.verifyFalse(fairness.pass);
            testCase.verifyFalse(fairness.target_prestate_vs_fixture_pass);
            testCase.verifyFalse(fairness.target_prestate_cross_solver_pass);
        end

        function fairnessRejectsIgnoredExplicitInitialState(testCase)
            [initialStates,targetStates] = fixture_states(testCase.Fixture);
            initialStates = offset_one_target( ...
                initialStates,1,'Vpri_V',1.0e-3);
            [fairness,~] = v003_4cell_solver_fairness_metrics( ...
                testCase.Fixture,initialStates,targetStates,true, ...
                testCase.Plant,4);
            testCase.verifyFalse(fairness.pass);
            testCase.verifyFalse( ...
                fairness.explicit_initial_state_identity_pass);
            testCase.verifyTrue(fairness.target_prestate_vs_fixture_pass);
        end

        function fairnessRejectsInjectedSecondaryCurrentOffset(testCase)
            [initialStates,targetStates] = fixture_states(testCase.Fixture);
            initialStates = offset_one_target( ...
                initialStates,3,'Isec_A',1.0e-3);
            [fairness,details] = v003_4cell_solver_fairness_metrics( ...
                testCase.Fixture,initialStates,targetStates,true, ...
                testCase.Plant,4);
            testCase.verifyFalse(fairness.pass);
            testCase.verifyFalse( ...
                fairness.explicit_initial_state_identity_pass);
            testCase.verifyGreaterThan(details.initial_Imag_error_A(3),0.0);
        end

        function uncertaintyBudgetResolvesSmallError(testCase)
            input = budget_input(testCase.Plant,0.01,0.01);
            result = v003_4cell_peak_uncertainty_budget(input);
            testCase.verifyLessThan(result.total_uncertainty_A, ...
                testCase.Plant.referenceMargin_A);
            testCase.verifyEqual(result.status,'ABOVE_LIMIT');
            testCase.verifyTrue(result.conclusion_applicable);
        end

        function uncertaintyBudgetReturnsIndeterminate(testCase)
            input = budget_input(testCase.Plant,0.50,0.01);
            result = v003_4cell_peak_uncertainty_budget(input);
            testCase.verifyGreaterThanOrEqual(result.total_uncertainty_A, ...
                testCase.Plant.referenceMargin_A);
            testCase.verifyEqual(result.status,'INDETERMINATE');
            testCase.verifyFalse(result.conclusion_applicable);
        end

        function peakMetricsKeepFixedAndGlobalModule(testCase)
            time = [0.0;1.0;2.0];
            data = [0 0 0 0;1 10 8 3;2 4 7 1];
            value = v003_4cell_peak_metrics( ...
                time,data,true(size(time)),3);
            testCase.verifyEqual(value.global_peak_A,10.0);
            testCase.verifyEqual(value.global_peak_module,2);
            testCase.verifyEqual(value.bench_module,3);
            testCase.verifyEqual(value.bench_peak_A,8.0);
            testCase.verifyEqual(value.per_module_peak_A,[2 10 8 3]);
        end

        function edgeMetricsPreserveDuplicateSamples(testCase)
            nativeTime = [0.0;1.0e-6;1.0e-6;2.0e-6];
            primary = [0.0;2.0;5.0;6.0];
            secondary = [0.0;3.0;7.0;8.0];
            commonTime = [0.0;1.0e-6;2.0e-6];
            value = v003_4cell_edge_metrics(nativeTime,primary, ...
                nativeTime,secondary,commonTime,[0.0;5.0;6.0], ...
                [0.0;7.0;8.0],1.0e-6,1,1.0e-6);
            testCase.verifyEqual( ...
                value.primary_adjacent_sample_delta_A,3.0);
            testCase.verifyEqual(value.primary_adjacent_sample_dt_s,0.0);
            testCase.verifyTrue( ...
                value.primary_duplicate_timestamp_state_available);
            testCase.verifyEqual(value.common_1us_primary_increment_A,5.0);
            testCase.verifyEqual(value.common_grid_step_s,1.0e-6);
        end

        function compactWindowCoversPrefixAndCandidateCycle(testCase)
            plant = testCase.Plant;
            testCase.verifyEqual(plant.targetWindowStart_s, ...
                plant.targetDecision_s-10.0e-6,'AbsTol',1.0e-15);
            testCase.verifyGreaterThanOrEqual(plant.targetWindowEnd_s, ...
                plant.targetLatch_s+plant.Ts_control_s);
            testCase.verifyEqual(plant.targetLatch_s- ...
                plant.targetDecision_s,23.0e-6,'AbsTol',1.0e-15);
        end
    end
end

function [controlCycle,carrierCycle] = schedule(sourceStart,time,offsets)
sampleIndex = floor((sourceStart+time)/1.0e-6+0.25);
controlCycle = floor(sampleIndex/50);
carrierCycle = floor((sampleIndex+offsets)/50);
end

function [initialStates,targetStates] = fixture_states(fixture)
initial = fixture.initial;
initial.interpolation_uncertainty = zeros(1,4);
target = fixture.target_prestate;
target.interpolation_uncertainty = zeros(1,4);
initialStates = repmat({initial},1,4);
targetStates = repmat({target},1,4);
end

function states = offset_all_targets(states,field,value)
for index = 1:numel(states)
    states{index}.(field) = states{index}.(field)+value;
end
end

function states = offset_one_target(states,index,field,value)
states{index}.(field) = states{index}.(field)+value;
end

function input = budget_input(plant,sampling,interpolation)
input = struct('hardware_limit_A',plant.primary_limit_A, ...
    'approved_peak_A',plant.referencePeak_A, ...
    'continuous_peak_A',285.680, ...
    'small_step_peak_A',285.670, ...
    'richardson_peak_A',285.675, ...
    'state_mismatch',zeros(1,4), ...
    'sensitivity_A_per_unit',ones(1,4), ...
    'sampling_uncertainty_A',sampling, ...
    'interpolation_uncertainty_A',interpolation, ...
    'fairness_pass',true);
end
