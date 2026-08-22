classdef test_v003_e6_tbe_edge < matlab.unittest.TestCase
    % Independent checks for the E6 powergui Tustin edge semantics.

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
        function codegenConstantsMatchMatrixReference(testCase)
            p = physical_parameters();
            x = [87.0;-31.0/testCase.N];
            up = [901.0;-testCase.N*797.0];
            uc = [-901.0;-testCase.N*797.0];
            ref = v003_dab_tbe_edge_reference(x,up,uc,p,1.0e-6);
            [ip,is,ep,es,qp,qs] = v003_dab_tbe_edge_codegen( ...
                x(1),x(2),901.0,testCase.N*797.0,1,-1,-1,-1);
            testCase.verifyEqual([ip;is],ref.x_next,'AbsTol',2.0e-13);
            testCase.verifyEqual(ep,ref.primary_energy_J, ...
                'AbsTol',2.0e-15);
            testCase.verifyEqual(es,ref.secondary_energy_J, ...
                'AbsTol',2.0e-15);
            testCase.verifyEqual(qp,ref.primary_square_integral_A2s, ...
                'AbsTol',2.0e-15);
            testCase.verifyEqual(qs,ref.secondary_square_integral_A2s, ...
                'AbsTol',2.0e-15);
        end

        function reviewerEventsUsePreviousAndCurrentSlots(testCase)
            fixture = event_fixture(testCase.RepoRoot);
            expectedTen = [-123.986262036694 -129.126306179455; ...
                -123.747936549821 -129.248612807490];
            expectedPeak = [303.775208985380 295.389981767029; ...
                307.555765489381 299.643117574178];
            offsets = zeros(1,24);
            offsets(3) = 27;
            for row = 1:height(fixture)
                ten = reference_prefix_samples(fixture(row,:),10);
                testCase.verifyEqual(ten,expectedTen(row,:), ...
                    'AbsTol',2.0e-9);
                [boundaryPrimary,boundarySecondary,prefixPrimary, ...
                    prefixSecondary,lastPrimary,lastSecondary,steps] = ...
                    v003_dab_eps_to_boundary_tbe_codegen( ...
                    fixture.bench_decision_time_s(row),3, ...
                    fixture.IdcL_A(row),fixture.Isec_A(row), ...
                    fixture.Vpri_V(row),fixture.Vlv_V(row), ...
                    fixture.phi_active_level(row), ...
                    fixture.delta_active_level(row),offsets);
                testCase.verifyEqual(steps,23);
                outputs = cell(1,12);
                [outputs{:}] = v003_dab_eps_cycle_tbe_codegen( ...
                    boundaryPrimary,boundarySecondary,prefixPrimary, ...
                    prefixSecondary,lastPrimary,lastSecondary, ...
                    fixture.Vpri_V(row),fixture.Vlv_V(row), ...
                    fixture.phi_selected_level(row), ...
                    fixture.delta_selected_level(row));
                testCase.verifyEqual([outputs{1} outputs{2}], ...
                    expectedPeak(row,:),'AbsTol',2.0e-9);
            end
            testCase.verifyEqual(fixture.t_plus_10us_IdcL_A(1), ...
                -124.068391165240,'AbsTol',1.0e-12);
            testCase.verifyEqual(fixture.actual_next_primary_peak_A(1), ...
                301.363481921465,'AbsTol',1.0e-12);
        end

        function prefixCoversOneTwentyThreeAndFortyNineSteps(testCase)
            offsets = zeros(1,24);
            for stepsExpected = [1 23 49]
                localSlot = mod(-stepsExpected,50);
                t = double(localSlot)*1.0e-6;
                outputs = cell(1,7);
                [outputs{:}] = v003_dab_eps_to_boundary_tbe_codegen( ...
                    t,1,41.0,37.0,875.0,799.0,-3,8,offsets);
                testCase.verifyEqual(outputs{7},stepsExpected);
                ref = reference_prefix(41.0,37.0,875.0,799.0, ...
                    localSlot,stepsExpected,-3,8);
                testCase.verifyEqual([outputs{1};outputs{2}],ref, ...
                    'AbsTol',2.0e-12);
            end
        end

        function cycleIncludesLatchAndClosureEdges(testCase)
            outputs = cell(1,12);
            [outputs{:}] = v003_dab_eps_cycle_tbe_codegen( ...
                -181.915091328,-166.478144362/testCase.N, ...
                181.915091328,166.478144362,1,-1, ...
                884.163557099636,799.356171839729,3,4);
            testCase.verifyGreaterThan(outputs{9},0.0);
            testCase.verifyGreaterThan(outputs{10},0.0);
            testCase.verifyTrue(all(isfinite(cell2mat(outputs))));
            [p0,s0] = v003_dab_eps_bridge_state(0,3,4,50);
            [p49,s49] = v003_dab_eps_bridge_state(49,3,4,50);
            testCase.verifyEqual([p49 s49],[p0 s0]);
            [sps0p,sps0s] = v003_dab_eps_bridge_state(0,2,0,50);
            [sps49p,sps49s] = v003_dab_eps_bridge_state(49,2,0,50);
            testCase.verifyNotEqual([sps49p sps49s],[sps0p sps0s]);
        end

        function bridgeGridRetainsZeroVoltSeconds(testCase)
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
        end
    end
end

function fixture = event_fixture(repoRoot)
fixture = readtable(fullfile(repoRoot,'tests','fixtures', ...
    'v003_dab_e6_edge_events.csv'),'TextType','string');
end

function xPhysical = reference_prefix_samples(row,stepCount)
n = 833.0/800.0;
x = [row.IdcL_A;row.Isec_A/n];
p = physical_parameters();
localSlot = round(row.source_decision_time_s/1.0e-6)+ ...
    row.carrier_offset_samples;
for step = 0:(stepCount-1)
    [pp,sp] = v003_dab_eps_bridge_state(localSlot+step-1, ...
        row.phi_active_level,row.delta_active_level,50);
    [pc,sc] = v003_dab_eps_bridge_state(localSlot+step, ...
        row.phi_active_level,row.delta_active_level,50);
    up = [row.Vpri_V*pp;n*row.Vlv_V*sp];
    uc = [row.Vpri_V*pc;n*row.Vlv_V*sc];
    edge = v003_dab_tbe_edge_reference(x,up,uc,p,1.0e-6);
    x = edge.x_next;
end
xPhysical = [x(1) n*x(2)];
end

function x = reference_prefix(iPrimary,iSecondary,vPrimary,vLv, ...
    localSlot,stepCount,phi,delta)
n = 833.0/800.0;
x = [iPrimary;iSecondary/n];
p = physical_parameters();
for step = 0:(stepCount-1)
    [pp,sp] = v003_dab_eps_bridge_state(localSlot+step-1,phi,delta,50);
    [pc,sc] = v003_dab_eps_bridge_state(localSlot+step,phi,delta,50);
    edge = v003_dab_tbe_edge_reference(x, ...
        [vPrimary*pp;n*vLv*sp],[vPrimary*pc;n*vLv*sc],p,1.0e-6);
    x = edge.x_next;
end
end

function p = physical_parameters()
p = struct('time_step_s',1.0e-6, ...
    'n_primary_secondary',833.0/800.0,'L_external_H',2.5e-6, ...
    'L_primary_leakage_H',5.3e-6,'L_secondary_leakage_H',5.0e-6, ...
    'L_magnetizing_H',0.5e-3,'R_primary_winding_Ohm',5.0e-3, ...
    'R_secondary_winding_Ohm',4.8e-3,'switch_Ron_Ohm',1.0e-3);
end
