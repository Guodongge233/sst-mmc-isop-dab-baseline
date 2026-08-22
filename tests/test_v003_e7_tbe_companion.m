classdef test_v003_e7_tbe_companion < matlab.unittest.TestCase
    % Regression tests for the isolated E7 SPS source-half-step map.

    properties
        RepoRoot
        N = 833.0/800.0
    end

    methods (TestClassSetup)
        function addRepository(testCase)
            testCase.RepoRoot = fileparts(fileparts(mfilename('fullpath')));
            addpath(genpath(testCase.RepoRoot));
        end
    end

    methods (Test)
        function installedSourceContainsAuthoritativeHalfSteps(testCase)
            path = fullfile(matlabroot,'toolbox','physmod','powersys', ...
                'powersys','sfun_spssw_discc_DSS.c');
            source = fileread(path);
            testCase.verifyTrue(contains(source, ...
                '(As[j * nStates + i] + 1) * 0.5 * xLast[j]'));
            testCase.verifyTrue(contains(source, ...
                '(As[j * nStates + i] + 1) * 0.5 * xD[j]'));
            testCase.verifyTrue(contains(source, ...
                'Cs[j * nOutputs + i] * (xkp12[j] + xkm12[j]) * 0.5'));
            testCase.verifyTrue(contains(source, ...
                'memcpy(xLast, xD, nStates * sizeof(real_T))'));
        end

        function codegenMatchesLiteralSourceTranscription(testCase)
            [As,Bs] = reduced_matrices();
            xLast = [91.0;-42.0];
            xD = [87.0;-39.0];
            uOld = [-880.0;-testCase.N*800.0];
            uNew = [0.0;testCase.N*800.0];
            reference = v003_dab_tbe_companion_reference(xLast,xD, ...
                uOld,uNew,As,Bs,As,Bs,true);
            outputs = cell(1,10);
            [outputs{:}] = v003_dab_tbe_companion_edge_codegen( ...
                xLast(1),xLast(2),xD(1),xD(2),17.0,-8.0,880.0, ...
                testCase.N*800.0,-1,-1,0,1);
            testCase.verifyEqual([outputs{1};outputs{2}],xD, ...
                'AbsTol',2.0e-12);
            testCase.verifyEqual([outputs{3};outputs{4}],reference.xnext, ...
                'AbsTol',2.0e-12);
            testCase.verifyEqual([outputs{5};outputs{6}],reference.xobs, ...
                'AbsTol',2.0e-12);
        end

        function initRecoversSourcePairAcrossTwoSwitches(testCase)
            [As,Bs] = reduced_matrices();
            xLast = [46.0;-31.0];
            xD = [51.0;-26.0];
            vPrimary = 912.0;
            vSecondary = testCase.N*799.0;
            stateA = [-1;-1];
            stateB = [0;1];
            stateC = [1;-1];
            uA = [vPrimary*stateA(1);vSecondary*stateA(2)];
            uB = [vPrimary*stateB(1);vSecondary*stateB(2)];
            uC = [vPrimary*stateC(1);vSecondary*stateC(2)];
            previous = v003_dab_tbe_companion_reference(xLast,xD,uA,uB, ...
                As,Bs,As,Bs,true);
            current = v003_dab_tbe_companion_reference(xD,previous.xnext, ...
                uB,uC,As,Bs,As,Bs,true);
            [lastPrimary,lastSecondary,dPrimary,dSecondary] = ...
                v003_dab_tbe_companion_init_codegen(current.xobs(1), ...
                current.xobs(2),vPrimary,vSecondary,stateA(1),stateA(2), ...
                stateB(1),stateB(2),stateC(1),stateC(2));
            testCase.verifyEqual([lastPrimary;lastSecondary], ...
                previous.xnext,'AbsTol',3.0e-11);
            testCase.verifyEqual([dPrimary;dSecondary],current.xnext, ...
                'AbsTol',3.0e-11);
        end

        function consecutiveSwitchingDoesNotDriftHiddenState(testCase)
            [As,Bs] = reduced_matrices();
            primary = [-1 -1 0 1 1 0 -1 1 -1 -1];
            secondary = [-1 1 1 1 -1 -1 0 1 -1 1];
            vPrimary = 905.0;
            vSecondary = testCase.N*801.0;
            xLastReference = [33.0;-19.0];
            xDReference = [37.0;-16.0];
            xLastCodegen = xLastReference;
            xDCodegen = xDReference;
            yPrevious = [12.0;-7.0];
            for index = 2:numel(primary)
                uOld = [vPrimary*primary(index-1); ...
                    vSecondary*secondary(index-1)];
                uNew = [vPrimary*primary(index); ...
                    vSecondary*secondary(index)];
                changed = primary(index-1) ~= primary(index) || ...
                    secondary(index-1) ~= secondary(index);
                reference = v003_dab_tbe_companion_reference( ...
                    xLastReference,xDReference,uOld,uNew,As,Bs,As,Bs,changed);
                outputs = cell(1,10);
                [outputs{:}] = v003_dab_tbe_companion_edge_codegen( ...
                    xLastCodegen(1),xLastCodegen(2),xDCodegen(1), ...
                    xDCodegen(2),yPrevious(1),yPrevious(2),vPrimary, ...
                    vSecondary,primary(index-1),secondary(index-1), ...
                    primary(index),secondary(index));
                xLastReference = reference.xLastNext;
                xDReference = reference.xDNext;
                xLastCodegen = [outputs{1};outputs{2}];
                xDCodegen = [outputs{3};outputs{4}];
                yPrevious = [outputs{5};outputs{6}];
                testCase.verifyEqual(xLastCodegen,xLastReference, ...
                    'AbsTol',4.0e-12);
                testCase.verifyEqual(xDCodegen,xDReference, ...
                    'AbsTol',4.0e-12);
                testCase.verifyEqual(yPrevious,reference.xobs, ...
                    'AbsTol',4.0e-12);
            end
        end

        function checkpointFixtureHasRequestedEdgeCoverage(testCase)
            fixture = topology_fixture(testCase.RepoRoot);
            edges = fixture_edges(fixture);
            testCase.verifyEqual(height(edges),14);
            testCase.verifyEqual(nnz(edges.change_scope == "primary_only"),7);
            testCase.verifyEqual(nnz(edges.change_scope == "secondary_only"),5);
            testCase.verifyEqual(nnz(edges.change_scope == "simultaneous"),2);
            combinations = unique(edges.primary_transition+"|"+ ...
                edges.secondary_transition);
            testCase.verifyEqual(numel(combinations),12);
            cases = unique(edges.source_case);
            testCase.verifyTrue(any(startsWith(cases,"E4_")));
            testCase.verifyTrue(any(startsWith(cases,"S6_")));
            testCase.verifyTrue(any(startsWith(cases,"S8_")));
        end

        function correctedOfflineEvidenceTriggersStopLoss(testCase)
            directory = fullfile(testCase.RepoRoot,'results', ...
                'repaired_v003','E7_4cell_switched', ...
                'offline_source_corrected');
            audit = jsondecode(fileread(fullfile(directory, ...
                'E7_source_edge_audit.json')));
            testCase.verifyEqual(audit.edge_count,14);
            testCase.verifyEqual(audit.joint_transition_combination_count,12);
            testCase.verifyLessThan(audit.reference_codegen_max_error_A, ...
                1.0e-9);
            testCase.verifyFalse(audit.offline_cross_event_pass);
            testCase.verifyTrue(audit.stop_before_dynamic);
            testCase.verifyGreaterThan(audit.source_1us_max_primary_error_A, ...
                20.0);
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

        function savedEventsUseCorrectedSourceMap(testCase)
            summary = readtable(fullfile(testCase.RepoRoot,'results', ...
                'repaired_v003','E7_4cell_switched', ...
                'offline_source_corrected', ...
                'E7_source_saved_event_summary.csv'),'TextType','string');
            residual = summary(summary.event_id == ...
                "m14_0p498900_e6_residual",:);
            testCase.verifyEqual(height(residual),1);
            testCase.verifyNotEqual(residual.source_e7_fixed_primary_peak_A, ...
                residual.rejected_e7_fixed_primary_peak_A);
            testCase.verifyTrue(isfinite( ...
                residual.source_e7_selected_primary_peak_A));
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
        end
    end
end

function fixture = topology_fixture(repoRoot)
fixture = readtable(fullfile(repoRoot,'tests','fixtures', ...
    'v003_dab_e7_topology_edges.csv'),'TextType','string');
end

function edges = fixture_edges(fixture)
edges = table();
ids = unique(fixture.fixture_id,'stable');
for fixtureIndex = 1:numel(ids)
    rows = sortrows(fixture(fixture.fixture_id == ids(fixtureIndex),:), ...
        'time_s');
    for row = 3:height(rows)
        p0 = rows.primary_bridge_state(row-1);
        p1 = rows.primary_bridge_state(row);
        s0 = rows.secondary_bridge_state(row-1);
        s1 = rows.secondary_bridge_state(row);
        if p0 == p1 && s0 == s1
            continue;
        end
        if p0 ~= p1 && s0 ~= s1
            scope = "simultaneous";
        elseif p0 ~= p1
            scope = "primary_only";
        else
            scope = "secondary_only";
        end
        one = table(rows.source_case(row),scope,transition_name(p0,p1), ...
            transition_name(s0,s1),'VariableNames', ...
            {'source_case','change_scope','primary_transition', ...
            'secondary_transition'});
        edges = [edges;one]; %#ok<AGROW>
    end
end
end

function value = transition_name(previous,current)
value = string(sprintf('%+d_to_%+d',round(previous),round(current)));
end

function [As,Bs] = reduced_matrices()
p = physical_parameters();
matrices = v003_dab_coupled_matrices(p,1.0e-6);
D = diag([1.0 -1.0]);
As = (matrices.M_H/1.0e-6+matrices.R_Ohm/2.0)\ ...
    (matrices.M_H/1.0e-6-matrices.R_Ohm/2.0);
Bs = (matrices.M_H/1.0e-6+matrices.R_Ohm/2.0)\D;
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
