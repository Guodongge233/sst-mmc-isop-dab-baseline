classdef test_v003_e6_tbe_eps < matlab.unittest.TestCase
    % Tests for the isolated E6 Tustin-edge EPS candidate.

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
        function savedFalseSafeEventsAreCaught(testCase)
            fixture = event_fixture(testCase.RepoRoot);
            expected = [3 2 244.435572047 232.595423882 ...
                144133.387731 143648.905375 12; ...
                3 2 248.203069685 236.834568478 ...
                144925.538959 144438.121182 12];
            offsets = zeros(1,24);
            offsets(3) = 27;
            for row = 1:height(fixture)
                outputs = cell(1,15);
                [outputs{:}] = v003_dab_e6_select_one_codegen( ...
                    fixture.bench_decision_time_s(row),3, ...
                    fixture.IdcL_A(row),fixture.Isec_A(row), ...
                    fixture.Vpri_V(row),fixture.Vlv_V(row), ...
                    fixture.phi_active_level(row), ...
                    fixture.delta_active_level(row),3,7,offsets, ...
                    testCase.PrimaryLimit,testCase.SecondaryLimit);
                testCase.verifyEqual([outputs{1} outputs{2}], ...
                    expected(row,1:2));
                testCase.verifyEqual([outputs{3} outputs{4}], ...
                    expected(row,3:4),'AbsTol',1.0e-8);
                testCase.verifyEqual([outputs{5} outputs{6}], ...
                    expected(row,5:6),'AbsTol',2.0e-6);
                testCase.verifyEqual(outputs{11},expected(row,7));
                testCase.verifyEqual(outputs{12},1);
                testCase.verifyEqual(outputs{13},0);
                testCase.verifyEqual(outputs{14},195);
            end
        end

        function healthySpsPathRetainsPlanAndZeroDelta(testCase)
            offsets = 0:2:46;
            outputs = cell(1,15);
            [outputs{:}] = v003_dab_e6_select_one_codegen(0.300000,1, ...
                0.0,0.0,833.0,800.0,1,0,1,7,offsets, ...
                testCase.PrimaryLimit,testCase.SecondaryLimit);
            testCase.verifyEqual(outputs{1},1);
            testCase.verifyEqual(outputs{2},0);
            testCase.verifyEqual(outputs{12},0);
            testCase.verifyEqual(outputs{13},0);
            testCase.verifyEqual(outputs{14},0);

            phi = [-1 0 outputs{1} 2]*(2.0*pi/50.0);
            delta = zeros(1,4);
            gateOffsets = [0 1 25 49];
            for sample = 0:149
                t = sample*1.0e-6;
                [e1,e2,e3,e4] = v003_dab_eps_gates_n_codegen( ...
                    t,4,20.0e3,phi,delta,0.0,1.0e-6,50.0, ...
                    gateOffsets);
                [s1,s2,s3,s4] = sps_reference_gates(t,phi,gateOffsets);
                testCase.verifyEqual([e1;e2;e3;e4],[s1;s2;s3;s4]);
            end
        end

        function noFeasibleCandidateReturnsOriginalSps(testCase)
            outputs = cell(1,15);
            [outputs{:}] = v003_dab_e6_select_one_codegen(0.300000,7, ...
                480.0,500.0,833.0,800.0,2,8,3,7,0:2:46, ...
                testCase.PrimaryLimit,testCase.SecondaryLimit);
            testCase.verifyEqual(outputs{1},3);
            testCase.verifyEqual(outputs{2},0);
            testCase.verifyEqual(outputs{3},outputs{7});
            testCase.verifyEqual(outputs{4},outputs{8});
            testCase.verifyEqual(outputs{5},outputs{9});
            testCase.verifyEqual(outputs{6},outputs{10});
            testCase.verifyEqual(outputs{11},0);
            testCase.verifyEqual(outputs{13},1);
            testCase.verifyEqual(outputs{14},195);
        end

        function selectorCoversPositiveNegativePhiAndEps(testCase)
            offsets = 0:2:46;
            for phiActive = [-3 3]
                [boundaryPrimary,boundarySecondary,prefixPrimary, ...
                    prefixSecondary,lastPrimary,lastSecondary] = ...
                    v003_dab_eps_to_boundary_tbe_codegen(0.300001,2, ...
                    -72.0,-69.0,870.0,798.0,phiActive,6,offsets);
                outputs = cell(1,12);
                [outputs{:}] = v003_dab_eps_cycle_tbe_codegen( ...
                    boundaryPrimary,boundarySecondary,prefixPrimary, ...
                    prefixSecondary,lastPrimary,lastSecondary, ...
                    870.0,798.0,-phiActive,10);
                testCase.verifyTrue(all(isfinite(cell2mat(outputs))));
                testCase.verifyGreaterThan(outputs{9},0.0);
                testCase.verifyGreaterThan(outputs{10},0.0);
            end
        end

        function isolatedRouteLeavesS6AndE5SelectorsUntouched(testCase)
            cfg = v003_ac2_minimal_cases( ...
                'E6_ac2_tbe_eps_0p52s_520uF_fixed_forecast');
            plant = v003_e6_tbe_eps_plant();
            testCase.verifyEqual(cfg.candidateVariant,'e6_tbe_eps');
            testCase.verifyEqual(cfg.C2_F,520.0e-6);
            testCase.verifyLessThanOrEqual(strlength(plant.modelName),58);
            e6 = fileread(plant.controllerFile);
            e5 = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'SST_Controller_v003_e5_joint_eps.m'));
            s6 = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'SST_Controller_v003_ac2_energy_trajectory.m'));
            testCase.verifyTrue(contains(e6, ...
                'v003_dab_e6_joint_selector_codegen'));
            testCase.verifyFalse(contains(e5, ...
                'v003_dab_e6_joint_selector_codegen'));
            testCase.verifyFalse(contains(s6, ...
                'v003_dab_e6_joint_selector_codegen'));
        end

        function metadataNamesOnlyTheTustinMechanism(testCase)
            cfg = v003_ac2_minimal_cases( ...
                'E6_ac2_tbe_eps_0p52s_520uF_fixed_forecast');
            plant = v003_e6_tbe_eps_plant();
            values = init_v003_ac2_golden_defaults();
            [plant,values,mechanism] = configure_v003_ac2_minimal_case( ...
                plant,values,cfg);
            testCase.verifyEqual(mechanism, ...
                ['Replace the isolated E5 ZOH predictor with the ' ...
                'powergui Tustin adjacent-edge state and power propagation.']);
            testCase.verifyEqual(plant.Clv_eq_F,12.48e-3, ...
                'AbsTol',1.0e-15);
            testCase.verifyEqual(values.FF_LvCapEstimate,12.48e-3, ...
                'AbsTol',1.0e-15);
        end

        function chartSourcesAndPhysicalCopiesAreIsolated(testCase)
            fullPlant = v003_e6_tbe_eps_plant();
            reducedPlant = v003_e6_4cell_switched_plant();
            testCase.verifyTrue(isfile(fullPlant.modelFile));
            testCase.verifyTrue(isfile(reducedPlant.modelFile));
            fullInfo = sync_v003_ac2_minimal_readonly(fullPlant);
            testCase.verifyTrue(fullInfo.chart_matches_source);
            testCase.verifyFalse(fullInfo.dedicated_mvdc_capacitor_present);
            load_system(reducedPlant.modelFile);
            testCase.addTeardown(@() close_system(reducedPlant.modelName,0));
            root = sfroot;
            chart = find(root,'-isa','Stateflow.EMChart','Path', ...
                [reducedPlant.modelName '/ISOP_DAB_Controller']);
            testCase.verifyEqual(chart.Script, ...
                fileread(reducedPlant.controllerFile));
            testCase.verifyEqual(reducedPlant.N,4);
            testCase.verifyEqual(reducedPlant.C1_F,720.0e-6);
            testCase.verifyEqual(reducedPlant.C2_F,520.0e-6);
            testCase.verifyEqual(reducedPlant.Clv_eq_F,2.08e-3, ...
                'AbsTol',1.0e-15);
        end
    end
end

function fixture = event_fixture(repoRoot)
fixture = readtable(fullfile(repoRoot,'tests','fixtures', ...
    'v003_dab_e6_edge_events.csv'),'TextType','string');
end

function [g1,g2,g3,g4] = sps_reference_gates(t,phi,offsets)
sample = floor(t/1.0e-6+0.25);
quantum = 2.0*pi/50.0;
g1 = zeros(1,numel(phi)); g2 = zeros(1,numel(phi));
g3 = zeros(1,numel(phi)); g4 = zeros(1,numel(phi));
for module = 1:numel(phi)
    primary = square_state(sample+round(offsets(module)));
    secondary = square_state(sample+round(offsets(module))- ...
        round(phi(module)/quantum));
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
