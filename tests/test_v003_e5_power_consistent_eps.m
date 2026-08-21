classdef test_v003_e5_power_consistent_eps < matlab.unittest.TestCase
    % Tests for the isolated E5 power-consistent EPS realization.

    properties
        RepoRoot
        PrimaryLimit = 1.20*sqrt(2.0)*140.0e3/833.0
        SecondaryLimit = 1.20*sqrt(2.0)*140.0e3/800.0
    end

    methods (TestClassSetup)
        function addRepository(testCase)
            testCase.RepoRoot = fileparts(fileparts(mfilename('fullpath')));
            addpath(genpath(testCase.RepoRoot));
        end
    end

    methods (Test)
        function s6Module4UsesPowerConsistentPhiThreeDeltaTwo(testCase)
            row = s6_module4_fixture(testCase.RepoRoot);
            outputs = cell(1,15);
            [outputs{:}] = v003_dab_e5_select_one_codegen( ...
                row.time_s,4,row.IdcL_A,row.Isec_A,row.Vpri_V,row.Vlv_V, ...
                2,0,3,7,0:2:46,testCase.PrimaryLimit, ...
                testCase.SecondaryLimit);
            testCase.verifyEqual(outputs{1},3);
            testCase.verifyEqual(outputs{2},2);
            testCase.verifyEqual(outputs{3},226.964564915591, ...
                'AbsTol',1.0e-9);
            testCase.verifyEqual(outputs{4},220.969111684014, ...
                'AbsTol',1.0e-9);
            testCase.verifyEqual(outputs{5},138819.732646181, ...
                'AbsTol',1.0e-6);
            testCase.verifyEqual(outputs{6},138347.028602262, ...
                'AbsTol',1.0e-6);
            testCase.verifyEqual(outputs{7},291.916721445512, ...
                'AbsTol',1.0e-9);
            testCase.verifyEqual(outputs{8},286.133613343971, ...
                'AbsTol',1.0e-9);
            testCase.verifyEqual(outputs{9},140985.523513789, ...
                'AbsTol',1.0e-6);
            testCase.verifyEqual(outputs{10},140500.784696648, ...
                'AbsTol',1.0e-6);
            testCase.verifyEqual(outputs{11},17);
            testCase.verifyEqual(outputs{12},1);
            testCase.verifyEqual(outputs{13},0);
            testCase.verifyEqual(outputs{14},195);
            testCase.verifyEqual(outputs{15},3054.392803213, ...
                'AbsTol',1.0e-6);
        end

        function healthySpsPathIsExactAndResetsDelta(testCase)
            outputs = cell(1,15);
            [outputs{:}] = v003_dab_e5_select_one_codegen(0.30,4, ...
                50.0,50.0,833.0,800.0,3,2,3,7,0:2:46, ...
                testCase.PrimaryLimit,testCase.SecondaryLimit);
            testCase.verifyEqual(outputs{1},3);
            testCase.verifyEqual(outputs{2},0);
            testCase.verifyEqual(outputs{12},0);
            testCase.verifyEqual(outputs{13},0);
            testCase.verifyEqual(outputs{14},0);

            offsets = 0:2:46;
            phiLevel = [-3 -2 -1 0 1 2 3 0 1 2 3 2 1 0 -1 -2 -3 0 1 2 3 2 1 0];
            phi = phiLevel*(2.0*pi/50.0);
            delta = zeros(1,24);
            for sample = 0:149
                t = sample*1.0e-6;
                [e1,e2,e3,e4] = v003_dab_eps_gates_n_codegen( ...
                    t,24,20.0e3,phi,delta,0.0,1.0e-6,50.0,offsets);
                [s1,s2,s3,s4] = sps_reference_gates(t,phi,offsets);
                testCase.verifyEqual([e1;e2;e3;e4],[s1;s2;s3;s4]);
            end
        end

        function noFeasibleWaveformReturnsOriginalSps(testCase)
            outputs = cell(1,15);
            [outputs{:}] = v003_dab_e5_select_one_codegen(0.30,7, ...
                400.0,420.0,833.0,800.0,2,8,3,7,0:2:46, ...
                testCase.PrimaryLimit,testCase.SecondaryLimit);
            testCase.verifyEqual(outputs{1},3);
            testCase.verifyEqual(outputs{2},0);
            testCase.verifyEqual(outputs{3},outputs{7});
            testCase.verifyEqual(outputs{4},outputs{8});
            testCase.verifyEqual(outputs{5},outputs{9});
            testCase.verifyEqual(outputs{6},outputs{10});
            testCase.verifyEqual(outputs{11},0);
            testCase.verifyEqual(outputs{12},0);
            testCase.verifyEqual(outputs{13},1);
            testCase.verifyEqual(outputs{14},195);
        end

        function epsBridgeIsSymmetricAndFluxBalanced(testCase)
            for phi = -7:7
                for delta = 0:2:24
                    primary = zeros(50,1);
                    secondary = zeros(50,1);
                    legA = zeros(50,1);
                    legB = zeros(50,1);
                    for slot = 0:49
                        [primary(slot+1),secondary(slot+1), ...
                            legA(slot+1),legB(slot+1)] = ...
                            v003_dab_eps_bridge_state(slot,phi,delta,50);
                    end
                    testCase.verifyEqual(sum(primary),0);
                    testCase.verifyEqual(sum(secondary),0);
                    testCase.verifyEqual(sum(legA),25);
                    testCase.verifyEqual(sum(legB),25);
                end
            end
        end

        function caseAndProductionRemainIsolated(testCase)
            e5Case = v003_ac2_minimal_cases( ...
                'E5_ac2_power_consistent_eps_0p52s_520uF_fixed_forecast');
            s6Case = v003_ac2_minimal_cases( ...
                'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast');
            e5Plant = v003_e5_joint_eps_plant();
            s6Plant = v003_ac2_energy_trajectory_plant();
            testCase.verifyEqual(e5Case.candidateVariant, ...
                'e5_power_consistent_eps');
            testCase.verifyEqual(rmfield(e5Case, ...
                {'id','label','candidateVariant'}),rmfield(s6Case, ...
                {'id','label','candidateVariant'}));
            testCase.verifyNotEqual(e5Plant.modelFile,s6Plant.modelFile);
            testCase.verifyNotEqual(e5Plant.controllerFile, ...
                s6Plant.controllerFile);
            testCase.verifyLessThanOrEqual( ...
                strlength(string(e5Plant.modelName)),58);
            e5 = fileread(e5Plant.controllerFile);
            s6 = fileread(s6Plant.controllerFile);
            testCase.verifyTrue(contains(e5, ...
                'v003_dab_e5_joint_selector_codegen'));
            testCase.verifyFalse(contains(s6, ...
                'v003_dab_e5_joint_selector_codegen'));
            testCase.verifyTrue(contains(e5, ...
                'phiPlanNext = phiBest;'));
            testCase.verifyEqual(extract_dbg_legacy(e5), ...
                extract_dbg_legacy(s6));
            e5Outer = extract_outer_sps_plan(e5,'phiPlanNext = phiBest;');
            e5Outer = strrep(e5Outer,'phiPlanNext','phiNext');
            e5Outer = regexprep(e5Outer, ...
                '[ \t]*% Keep the original S6 SPS planner state separate from the\r?\n','');
            e5Outer = regexprep(e5Outer, ...
                '[ \t]*% waveform that realizes its per-module power target\.\r?\n','');
            s6Outer = extract_outer_sps_plan(s6,'phiNext = phiBest;');
            testCase.verifyEqual(e5Outer,s6Outer);
            testCase.verifyFalse(contains(e5,'epsUpdateCursor'));
            testCase.verifyFalse(contains(s6,'epsUpdateCursor'));
        end

        function chartSourceAndPhysicalPortsMatch(testCase)
            plant = v003_e5_joint_eps_plant();
            info = sync_v003_ac2_minimal_readonly(plant);
            testCase.verifyTrue(info.chart_matches_source);
            testCase.verifyFalse(info.dedicated_mvdc_capacitor_present);
            testCase.verifyEqual(info.C1_per_module_F,720.0e-6);
            testCase.verifyEqual(info.dbg_size,'[286 1]');
        end

        function reducedSchedulerCoversFutureInterleavedBoundaries(testCase)
            offsets = [0 1 25 49];
            [controlCycle,carrierCycle,steps] = ...
                v003_dab_schedule_indices_codegen(0.0,4,offsets);
            testCase.verifyEqual(controlCycle,0);
            testCase.verifyEqual(carrierCycle(1:4),[0 0 0 0]);
            testCase.verifyEqual(steps(1:4),[0 49 25 1]);
            testCase.verifyEqual(min(steps(steps > 0)),1);
            testCase.verifyEqual(max(steps),49);
        end

        function futurePlanComesFromNextModuleLatch(testCase)
            [time,controlTime,phiActive,deltaActive,offsets] = ...
                synthetic_future_plan_fixture();
            [phiNext,deltaNext,steps] = ...
                reconstruct_v003_future_latch_commands( ...
                time,controlTime,phiActive,deltaActive,offsets);
            testCase.verifyEqual(phiNext(1,:),[1 2 3 4]);
            testCase.verifyEqual(deltaNext(1,:),[2 4 6 8]);
            testCase.verifyEqual(steps(1,:),[0 49 25 1]);
        end

        function reducedControllerMatchesProductionSchedulingOrder(testCase)
            bench = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'ISOP_DAB_Controller_v003_e45_4cell.m'));
            production = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'SST_Controller_v003_e5_joint_eps.m'));
            updateIndex = strfind(bench, ...
                'controlUpdate = controlCycle > controlCycleLast;');
            latchIndex = strfind(bench, ...
                'if carrierCycle(module) > carrierCycleLast(module)');
            testCase.verifyLessThan(updateIndex,latchIndex);
            testCase.verifyTrue(contains(bench, ...
                'futureSpsPlan = commandReplay(17:20);'));
            testCase.verifyTrue(contains(bench, ...
                'v003_dab_eps_to_boundary_n_codegen'));
            testCase.verifyTrue(contains(production, ...
                'if t+1.0e-12 >= tControlLast+0.99*Ts'));
            testCase.verifyTrue(contains(production, ...
                'if cycleNow > carrierCycleLast(j)'));
        end

        function reducedMetricsUsePrimaryChannelAndPhysicalRon(testCase)
            runner = fileread(fullfile(testCase.RepoRoot,'scripts', ...
                'run_v003_e45_4cell_switched_case.m'));
            testCase.verifyTrue(contains(runner, ...
                'dbg(taskDbg,3)-dbg(taskDbg,1)'));
            testCase.verifyFalse(contains(runner, ...
                'dbg(taskDbg,3)-dbg(taskDbg,2)'));
            testCase.verifyTrue(contains(runner, ...
                "'switch_Ron_Ohm',1.0e-3"));
            plant = v003_e45_4cell_switched_plant();
            testCase.verifyGreaterThanOrEqual(plant.replayDuration_s,0.195);
        end

        function reducedChartAndFuturePlanFixtureMatch(testCase)
            plant = v003_e45_4cell_switched_plant();
            load_system(plant.modelFile);
            testCase.addTeardown(@() close_system(plant.modelName,0));
            root = sfroot;
            chart = find(root,'-isa','Stateflow.EMChart','Path', ...
                [plant.modelName '/ISOP_DAB_Controller']);
            testCase.verifyEqual(chart.Script,fileread(plant.controllerFile));
            command = readtable(plant.commandReplayS6File);
            testCase.verifyTrue(ismember('phi_sps_plan_next_01_rad', ...
                command.Properties.VariableNames));
            testCase.verifyFalse(ismember('phi_01_rad', ...
                command.Properties.VariableNames));
            testCase.verifyEqual(command{1,22:25},[44 40 23 17]);
            testCase.verifyEqual(command{1,2:5},command{1,18:21});
        end

        function metadataDescribesActualMechanism(testCase)
            cfg = v003_ac2_minimal_cases( ...
                'E5_ac2_power_consistent_eps_0p52s_520uF_fixed_forecast');
            plant = v003_e5_joint_eps_plant();
            values = init_v003_ac2_golden_defaults();
            [plant,values,mechanism] = configure_v003_ac2_minimal_case( ...
                plant,values,cfg);
            testCase.verifyEqual(mechanism, ...
                ['Realize each existing S6 SPS module-power target ' ...
                'with a power-consistent symmetric EPS waveform.']);
            testCase.verifyEqual(plant.C2_F,520.0e-6);
            testCase.verifyEqual(plant.Clv_eq_F,12.48e-3, ...
                'AbsTol',1.0e-15);
            testCase.verifyEqual(values.FF_LvCapEstimate,12.48e-3, ...
                'AbsTol',1.0e-15);
        end

        function e4MetadataCorrectionIsScoped(testCase)
            cfg = v003_ac2_minimal_cases( ...
                'E4_ac2_eps_allocator_0p52s_520uF_fixed_forecast');
            plant = v003_e4_eps_allocator_plant();
            values = init_v003_ac2_golden_defaults();
            [~,~,mechanism] = configure_v003_ac2_minimal_case( ...
                plant,values,cfg);
            testCase.verifyEqual(mechanism, ...
                ['Replace a predicted-overcurrent SPS waveform ' ...
                'with a symmetric fixed-phi EPS waveform when one is feasible.']);
        end
    end
end

function [time,controlTime,phiActive,deltaActive,offsets] = ...
    synthetic_future_plan_fixture()
time = (0:100).'*1.0e-6;
controlTime = zeros(size(time));
offsets = [0 1 25 49];
steps = [0 49 25 1];
phiActive = zeros(numel(time),4);
deltaActive = zeros(numel(time),4);
for module = 1:4
    firstActiveRow = steps(module)+1;
    phiActive(firstActiveRow:end,module) = module;
    deltaActive(firstActiveRow:end,module) = 2*module;
end
end

function row = s6_module4_fixture(repoRoot)
fixture = readtable(fullfile(repoRoot,'tests','fixtures', ...
    'v003_dab_coupled_checkpoint_fixture.csv'),'TextType','string');
row = fixture(fixture.fixture_id == "s6_module4_level3" & ...
    fixture.event_role == "decision",:);
assert(height(row) == 1,'V003:E5Test:Fixture','S6 module-4 fixture missing.');
end

function [g1,g2,g3,g4] = sps_reference_gates(t,phi,offsets)
N = numel(phi);
sample = floor(t/1.0e-6+0.25);
quantum = 2.0*pi/50.0;
g1 = zeros(1,N); g2 = zeros(1,N);
g3 = zeros(1,N); g4 = zeros(1,N);
for module = 1:N
    primarySlot = sample+round(offsets(module));
    secondarySlot = primarySlot-round(phi(module)/quantum);
    primary = square_state(primarySlot);
    secondary = square_state(secondarySlot);
    g1(module) = double(primary > 0.0);
    g2(module) = double(primary < 0.0);
    g3(module) = double(secondary > 0.0);
    g4(module) = double(secondary < 0.0);
end
end

function state = square_state(slot)
state = 1.0;
if mod(slot,50) >= 25
    state = -1.0;
end
end

function block = extract_dbg_legacy(source)
match = regexp(source,'DBG\(1\)\s*=.*?DBG\(256\)[^\n]*', ...
    'match','once');
assert(~isempty(match),'V003:E5Test:Dbg','Legacy DBG block not found.');
block = match;
end

function block = extract_outer_sps_plan(source,endToken)
startToken = '        levelStep = 1.0+0.0*dphiBase;';
startIndex = strfind(source,startToken);
endIndex = strfind(source,endToken);
assert(isscalar(startIndex) && isscalar(endIndex), ...
    'V003:E5Test:OuterPlan','Outer SPS planning block was not unique.');
block = source(startIndex:endIndex+strlength(endToken)-1);
end
