classdef test_v003_e7_tbe_companion < matlab.unittest.TestCase
    % Regression tests for the isolated E7 topology-change companion map.

    properties
        RepoRoot
        N = 833.0/800.0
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
        function codegenMatchesIndependentMatrixReference(testCase)
            p = physical_parameters();
            xMeasured = [154.845436251025;138.620233795706/testCase.N];
            uBefore = [-1033.9;-testCase.N*797.44];
            uPrevious = [-1033.9;-testCase.N*797.44];
            uCurrent = [0.0;testCase.N*797.44];
            reference = v003_dab_tbe_companion_reference(xMeasured, ...
                uBefore,uPrevious,uCurrent,false,true,p,1.0e-6);
            [zPrimary,zSecondary] = ...
                v003_dab_tbe_companion_init_codegen(xMeasured(1), ...
                xMeasured(2),1033.9,testCase.N*797.44, ...
                -1,-1,-1,-1);
            [zPrimaryNext,zSecondaryNext,iPrimaryNext,iSecondaryNext] = ...
                v003_dab_tbe_companion_edge_codegen(zPrimary,zSecondary, ...
                xMeasured(1),xMeasured(2),1033.9,testCase.N*797.44, ...
                -1,-1,0,1);
            testCase.verifyEqual([zPrimaryNext;zSecondaryNext], ...
                reference.companion_next,'AbsTol',2.0e-12);
            testCase.verifyEqual([iPrimaryNext;iSecondaryNext], ...
                reference.x_next,'AbsTol',2.0e-12);
        end

        function checkpointEdgesHaveOnePhysicalMap(testCase)
            fixture = topology_fixture(testCase.RepoRoot);
            transitions = fixture(2:end,:);
            previous = fixture(1:end-1,:);
            changed = previous.primary_bridge_state ~= ...
                transitions.primary_bridge_state | ...
                previous.secondary_bridge_state ~= ...
                transitions.secondary_bridge_state;
            testCase.verifyGreaterThanOrEqual(nnz(changed),14);
            testCase.verifyTrue(any(previous.primary_bridge_state(changed) == 0));
            testCase.verifyTrue(any(transitions.primary_bridge_state(changed) == 0));
            testCase.verifyTrue(any(abs(previous.primary_bridge_state(changed)- ...
                transitions.primary_bridge_state(changed)) == 2));
            testCase.verifyTrue(any(abs(previous.secondary_bridge_state(changed)- ...
                transitions.secondary_bridge_state(changed)) == 2));

            oneStep = readtable(fullfile(testCase.RepoRoot,'results', ...
                'repaired_v003','E7_4cell_switched','offline', ...
                'E7_topology_edge_1us.csv'));
            edges = oneStep.topology_changed > 0.5;
            testCase.verifyEqual(nnz(edges),14);
            testCase.verifyLessThanOrEqual(max( ...
                oneStep.companion_primary_error_A(edges)),0.027515);
            testCase.verifyLessThanOrEqual(max( ...
                oneStep.companion_secondary_error_A(edges)),0.028707);
            testCase.verifyGreaterThan(max( ...
                oneStep.tustin_primary_error_A(edges)),47.0);
        end

        function recoveredSwitchSampleContinuesOnCompanion(testCase)
            p = physical_parameters();
            xPreviousCompanion = [91.0;-42.0];
            uBefore = [-880.0;-testCase.N*800.0];
            uPrevious = [0.0;-testCase.N*800.0];
            initialEdge = companion_from_state(xPreviousCompanion, ...
                uBefore,uPrevious,true,p);
            measured = initialEdge.x_next;
            recovered = v003_dab_tbe_companion_reference(measured, ...
                uBefore,uPrevious,uPrevious,true,false,p,1.0e-6);
            testCase.verifyEqual(recovered.companion_current, ...
                initialEdge.companion_next,'AbsTol',2.0e-12);
            next = companion_from_state(initialEdge.companion_next, ...
                uPrevious,uPrevious,false,p);
            testCase.verifyEqual(recovered.x_next,next.x_next, ...
                'AbsTol',2.0e-12);
        end

        function prefixCoversOneTwentyThreeAndFortyNineSteps(testCase)
            offsets = zeros(1,24);
            for stepsExpected = [1 23 49]
                localSlot = mod(-stepsExpected,50);
                outputs = cell(1,9);
                [outputs{:}] = ...
                    v003_dab_eps_to_boundary_tbe_companion_codegen( ...
                    double(localSlot)*1.0e-6,1,41.0,37.0,875.0, ...
                    799.0,-3,8,offsets);
                testCase.verifyEqual(outputs{9},stepsExpected);
                testCase.verifyTrue(all(isfinite(cell2mat(outputs(1:8)))));
            end
        end

        function savedEventsChangeFalseSafeCandidate(testCase)
            summary = readtable(fullfile(testCase.RepoRoot,'results', ...
                'repaired_v003','E7_4cell_switched','offline', ...
                'E7_saved_event_summary.csv'),'TextType','string');
            residual = summary(summary.event_id == ...
                "m14_0p498900_e6_residual",:);
            testCase.verifyEqual(residual.e7_base_primary_peak_A, ...
                290.412773691088,'AbsTol',2.0e-9);
            testCase.verifyEqual(residual.e7_base_secondary_peak_A, ...
                288.444473423273,'AbsTol',2.0e-9);
            testCase.verifyEqual([residual.e7_selected_phi_level, ...
                residual.e7_selected_delta_level],[3 2]);
            testCase.verifyEqual(residual.e7_selected_primary_peak_A, ...
                237.891468869741,'AbsTol',2.0e-9);
            testCase.verifyEqual(residual.e7_selected_secondary_peak_A, ...
                226.487565589479,'AbsTol',2.0e-9);
            testCase.verifyEqual(residual.e7_feasible_count,12);
            testCase.verifyEqual(residual.e7_unresolved,0);
        end

        function gridRetainsFluxBalanceAndSpsGateIdentity(testCase)
            for phi = -7:7
                for delta = 0:2:24
                    primary = zeros(50,1);
                    secondary = zeros(50,1);
                    for slot = 0:49
                        [primary(slot+1),secondary(slot+1)] = ...
                            v003_dab_eps_bridge_state(slot,phi,delta,50);
                    end
                    testCase.verifyEqual(sum(primary),0);
                    testCase.verifyEqual(sum(secondary),0);
                end
            end
            phi = [-3 0 2 7]*(2.0*pi/50.0);
            offsets = [0 1 25 49];
            for sample = 0:149
                t = sample*1.0e-6;
                [e1,e2,e3,e4] = v003_dab_eps_gates_n_codegen( ...
                    t,4,20.0e3,phi,zeros(1,4),0.0,1.0e-6,50,offsets);
                [s1,s2,s3,s4] = sps_reference_gates(t,phi,offsets);
                testCase.verifyEqual([e1;e2;e3;e4],[s1;s2;s3;s4]);
            end
        end

        function isolatedRouteLeavesEarlierControllersUntouched(testCase)
            cfg = v003_ac2_minimal_cases( ...
                'E7_ac2_tbe_companion_0p52s_520uF_fixed_forecast');
            fullPlant = v003_e7_tbe_companion_plant();
            reducedPlant = v003_e7_4cell_switched_plant();
            testCase.verifyEqual(cfg.candidateVariant,'e7_tbe_companion');
            testCase.verifyEqual(cfg.C2_F,520.0e-6);
            testCase.verifyLessThanOrEqual(strlength(fullPlant.modelName),58);
            testCase.verifyLessThanOrEqual(strlength(reducedPlant.modelName),58);
            e7 = fileread(fullPlant.controllerFile);
            testCase.verifyTrue(contains(e7, ...
                'v003_dab_e7_joint_selector_codegen'));
            for file = ["SST_Controller_v003_ac2_energy_trajectory.m", ...
                    "SST_Controller_v003_e5_joint_eps.m", ...
                    "SST_Controller_v003_e6_tbe_eps.m"]
                source = fileread(fullfile(testCase.RepoRoot, ...
                    'controllers',file));
                testCase.verifyFalse(contains(source, ...
                    'v003_dab_e7_joint_selector_codegen'));
            end
        end

        function chartSourcesRemainSynchronized(testCase)
            fullPlant = v003_e7_tbe_companion_plant();
            fullInfo = sync_v003_ac2_minimal_readonly(fullPlant);
            testCase.verifyTrue(fullInfo.chart_matches_source);
            testCase.verifyFalse(fullInfo.dedicated_mvdc_capacitor_present);
            reducedPlant = v003_e7_4cell_switched_plant();
            load_system(reducedPlant.modelFile);
            testCase.addTeardown(@() close_system(reducedPlant.modelName,0));
            root = sfroot;
            chart = find(root,'-isa','Stateflow.EMChart','Path', ...
                [reducedPlant.modelName '/ISOP_DAB_Controller']);
            testCase.verifyEqual(chart.Script, ...
                fileread(reducedPlant.controllerFile));
            testCase.verifyEqual(reducedPlant.Clv_eq_F,4*520.0e-6, ...
                'AbsTol',1.0e-15);
        end
    end
end

function fixture = topology_fixture(repoRoot)
fixture = readtable(fullfile(repoRoot,'tests','fixtures', ...
    'v003_dab_e7_topology_edges.csv'),'TextType','string');
end

function result = companion_from_state(z,uPrevious,uCurrent,changed,p)
matrices = v003_dab_coupled_matrices(p,1.0e-6);
D = diag([1.0 -1.0]);
AT = (matrices.M_H/1.0e-6+matrices.R_Ohm/2.0)\ ...
    (matrices.M_H/1.0e-6-matrices.R_Ohm/2.0);
BT = (matrices.M_H/1.0e-6+matrices.R_Ohm/2.0)\D/2.0;
ABE = (matrices.M_H/1.0e-6+matrices.R_Ohm)\ ...
    (matrices.M_H/1.0e-6);
BBE = (matrices.M_H/1.0e-6+matrices.R_Ohm)\D;
zNext = AT*z+BT*(uPrevious+uCurrent);
xNext = zNext;
if changed
    xNext = 0.5*(zNext+ABE*z+BBE*uCurrent);
end
result = struct('x_next',xNext,'companion_next',zNext);
end

function p = physical_parameters()
p = struct('time_step_s',1.0e-6, ...
    'n_primary_secondary',833.0/800.0,'L_external_H',2.5e-6, ...
    'L_primary_leakage_H',5.3e-6,'L_secondary_leakage_H',5.0e-6, ...
    'L_magnetizing_H',0.5e-3,'R_primary_winding_Ohm',5.0e-3, ...
    'R_secondary_winding_Ohm',4.8e-3,'switch_Ron_Ohm',1.0e-3);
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
