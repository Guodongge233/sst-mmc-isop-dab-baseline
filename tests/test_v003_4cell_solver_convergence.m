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
            testCase.verifyEqual(fixture.source_start_s,0.480000, ...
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
            testCase.verifyLessThan(sum([cases.estimated_steps]),6.0e5);
            testCase.verifyEqual([cases.gate_step_s], ...
                repmat(1.0e-6,1,4),'AbsTol',1.0e-18);
        end

        function allModesUseIdenticalExplicitPhysicalInitialState(testCase)
            values = init_v003_4cell_solver_convergence_defaults(false);
            testCase.verifyEqual(values.SOLVER_CONV_INITIAL_VPRI_V, ...
                testCase.Fixture.initial.Vpri_V,'AbsTol',0.0);
            testCase.verifyEqual(values.SOLVER_CONV_INITIAL_IDCL_A, ...
                testCase.Fixture.initial.IdcL_A,'AbsTol',0.0);
            testCase.verifyEqual(values.E45TB_LvInitial_V, ...
                testCase.Fixture.initial.Vlv_V,'AbsTol',0.0);
            testCase.verifyEqual(values.E45TB_InitialControllerState(53:56), ...
                testCase.Fixture.initial.phi_active_level,'AbsTol',0.0);
            testCase.verifyEqual(values.E45TB_InitialControllerState(57:60), ...
                testCase.Fixture.initial.delta_active_level,'AbsTol',0.0);
            testCase.verifyEqual(values.E45TB_InitialControllerState(61:64), ...
                testCase.Fixture.carrier_offset_samples,'AbsTol',0.0);
            testCase.verifyFalse(contains( ...
                testCase.Fixture.transformer_initialization,'SimState'));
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
            load_system(testCase.Plant.modelFile);
            testCase.addTeardown(@() close_system(testCase.Plant.modelName,0));
            cases = v003_4cell_solver_convergence_cases();
            for index = 1:numel(cases)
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
                for module = 1:4
                    base = sprintf('%s/ISOP_DAB_4/DAB%d', ...
                        testCase.Plant.modelName,module);
                    testCase.verifyEqual(str2double(get_param( ...
                        [base '/Series RLC Branch2'],'InitialVoltage')), ...
                        testCase.Fixture.initial.Vpri_V(module), ...
                        'AbsTol',1.0e-12);
                    testCase.verifyEqual(str2double(get_param( ...
                        [base '/Series RLC Branch'],'InitialCurrent')), ...
                        testCase.Fixture.initial.IdcL_A(module), ...
                        'AbsTol',1.0e-12);
                end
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
            testCase.verifyTrue(contains(helper,"'LoadInitialState','off'"));
            testCase.verifyTrue(contains(runner,'close_system'));
            testCase.verifyFalse(contains(helper,"'LoadInitialState','on'"));
        end
    end
end

function [controlCycle,carrierCycle] = schedule(sourceStart,time,offsets)
sampleIndex = floor((sourceStart+time)/1.0e-6+0.25);
controlCycle = floor(sampleIndex/50);
carrierCycle = floor((sampleIndex+offsets)/50);
end
