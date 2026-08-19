classdef test_v003_dab_symmetric_eps_offline < matlab.unittest.TestCase
    %TEST_V003_DAB_SYMMETRIC_EPS_OFFLINE Pure offline DAB EPS tests.

    properties
        Parameters
    end

    methods (TestClassSetup)
        function addRepositoryAndReadPhysicalModel(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                repoRoot,IncludingSubfolders=true));
            testCase.Parameters = v003_dab_physical_parameters_from_model();
        end
    end

    methods (Test)
        function testGetParamPhysicalValues(testCase)
            p = testCase.Parameters;

            testCase.verifyEqual(p.fs_Hz,20.0e3,AbsTol=1.0e-12);
            testCase.verifyEqual(p.samples_per_period,50);
            testCase.verifyEqual(p.n_primary_secondary,833.0/800.0, ...
                AbsTol=1.0e-15);
            testCase.verifyEqual(p.L_primary_referred_H, ...
                2.5e-6+5.3e-6+(833.0/800.0)^2*5.0e-6,AbsTol=1.0e-15);
            testCase.verifyEqual(p.R_primary_referred_Ohm, ...
                5.0e-3+2.0e-3+(833.0/800.0)^2*(4.8e-3+2.0e-3), ...
                AbsTol=1.0e-15);
            testCase.verifyEqual(p.R_primary_path_Ohm,7.0e-3, ...
                AbsTol=1.0e-15);
            testCase.verifyEqual(p.R_secondary_referred_Ohm, ...
                (833.0/800.0)^2*6.8e-3,AbsTol=1.0e-15);
            testCase.verifyEqual(p.switch_Ron_Ohm,1.0e-3,AbsTol=1.0e-15);
            testCase.verifyEqual(p.external_branch_type,'L');
            testCase.verifyEqual(p.transformer_units,'SI');
        end

        function testDeltaZeroStrictlyMatchesSps(testCase)
            p = testCase.Parameters;
            quantum = 2.0*pi*p.fs_Hz*p.time_step_s;
            sps = v003_dab_sps_cycle(851.9,800.1,3.0*quantum,p);
            eps = v003_dab_symmetric_eps_cycle( ...
                851.9,800.1,3.0*quantum,0.0,p);

            testCase.verifyEqual(eps.primary_state,sps.primary_state);
            testCase.verifyEqual(eps.secondary_state,sps.secondary_state);
            testCase.verifyEqual(eps.current_edge_A,sps.current_edge_A, ...
                AbsTol=1.0e-12);
            testCase.verifyEqual(eps.Psecondary_W,sps.Psecondary_W, ...
                AbsTol=1.0e-9);
            testCase.verifyEqual(eps.Ipk_primary_A,sps.Ipk_primary_A, ...
                AbsTol=1.0e-12);
            testCase.verifyEqual(eps.Irms_primary_A,sps.Irms_primary_A, ...
                AbsTol=1.0e-12);
        end

        function testSymmetricSegmentOrderingAndZeroVoltSeconds(testCase)
            p = testCase.Parameters;
            quantum = 2.0*pi*p.fs_Hz*p.time_step_s;
            cycle = v003_dab_symmetric_eps_cycle( ...
                833.0,800.0,2.0*quantum,2.0*quantum,p);
            selected = cycle.primary_state([1 2 24 25 26 27 49 50]);

            testCase.verifyEqual(selected,[0;1;1;0;0;-1;-1;0]);
            testCase.verifyEqual(cycle.primary_zero_volt_seconds,0, ...
                AbsTol=1.0e-12);
            testCase.verifyEqual(cycle.secondary_zero_volt_seconds,0, ...
                AbsTol=1.0e-12);
        end

        function testPositiveAndNegativePower(testCase)
            p = testCase.Parameters;
            quantum = 2.0*pi*p.fs_Hz*p.time_step_s;
            positive = v003_dab_symmetric_eps_cycle( ...
                833.0,800.0,2.0*quantum,0.0,p);
            negative = v003_dab_symmetric_eps_cycle( ...
                833.0,800.0,-2.0*quantum,0.0,p);

            testCase.verifyGreaterThan(positive.Psecondary_W,0.0);
            testCase.verifyLessThan(negative.Psecondary_W,0.0);
            testCase.verifyEqual(negative.Psecondary_W, ...
                -positive.Pprimary_W,AbsTol=1.0e-8);
            testCase.verifyEqual(negative.Pprimary_W, ...
                -positive.Psecondary_W,AbsTol=1.0e-8);
        end

        function testPeriodicBoundaryPowerBalanceAndRmsIntegral(testCase)
            p = testCase.Parameters;
            quantum = 2.0*pi*p.fs_Hz*p.time_step_s;
            cycle = v003_dab_symmetric_eps_cycle( ...
                900.0,797.0,3.0*quantum,4.0*quantum,p);

            testCase.verifyLessThan(abs(cycle.boundary_error_A),1.0e-8);
            testCase.verifyLessThan(abs(cycle.power_balance_error_W),1.0e-4);
            testCase.verifyEqual(cycle.Pcopper_W, ...
                p.R_primary_referred_Ohm*cycle.Irms_primary_A^2, ...
                AbsTol=1.0e-10);
            testCase.verifyEqual(cycle.Ipk_secondary_A, ...
                p.n_primary_secondary*cycle.Ipk_primary_A,AbsTol=1.0e-12);
            testCase.verifyEqual(cycle.Irms_secondary_A, ...
                p.n_primary_secondary*cycle.Irms_primary_A,AbsTol=1.0e-12);
        end

        function testQuantizedScanAndSamePowerSelection(testCase)
            p = testCase.Parameters;
            options = struct('phi_level_limit',7, ...
                'delta_level_limit',24,'power_tolerance_ratio',0.03, ...
                'power_tolerance_floor_W',2.0e3);
            scan = v003_dab_eps_feasibility_scan( ...
                'fixture',851.888,800.095,135.0e3,p,options);
            quantum = scan.quantum_rad;
            eligible = scan.candidates.modulation == "EPS" & ...
                scan.candidates.within_power_tolerance;
            minimumPeak = min(scan.candidates.Ipk_primary_A(eligible));

            testCase.verifyLessThan(max(abs( ...
                scan.candidates.phi_rad/quantum- ...
                scan.candidates.phi_level)),1.0e-12);
            testCase.verifyLessThan(max(abs( ...
                scan.candidates.delta_rad/quantum- ...
                scan.candidates.delta_level)),1.0e-12);
            testCase.verifyEqual(mod(scan.candidates.delta_level,2), ...
                zeros(height(scan.candidates),1));
            testCase.verifyEqual(height(scan.candidates),195);
            testCase.verifyEqual(unique(scan.candidates.phi_level).',-7:7);
            testCase.verifyEqual(unique(scan.candidates.delta_level).',0:2:24);
            testCase.verifyEqual(scan.candidates.power_error_W, ...
                scan.candidates.Pprimary_W-135.0e3,AbsTol=1.0e-10);
            testCase.verifyEqual(scan.candidates.primary_zero_volt_seconds, ...
                zeros(height(scan.candidates),1),AbsTol=1.0e-12);
            testCase.verifyEqual(scan.candidates.secondary_zero_volt_seconds, ...
                zeros(height(scan.candidates),1),AbsTol=1.0e-12);
            testCase.verifyTrue(scan.eps_min_ipk.within_power_tolerance);
            testCase.verifyEqual(scan.eps_min_ipk.Ipk_primary_A, ...
                minimumPeak,AbsTol=1.0e-12);
        end

        function testNegativePowerScanSelectsNegativePhi(testCase)
            p = testCase.Parameters;
            scan = v003_dab_eps_feasibility_scan( ...
                'reverse',833.0,800.0,-90.0e3,p,struct());

            testCase.verifyLessThan(scan.sps_best.phi_rad,0.0);
            testCase.verifyLessThan(scan.eps_min_ipk.phi_rad,0.0);
            testCase.verifyLessThan(scan.sps_best.Psecondary_W,0.0);
            testCase.verifyLessThan(scan.eps_min_ipk.Psecondary_W,0.0);
        end

        function testLoggedIdentityAndReviewerFirstCycle(testCase)
            p = testCase.Parameters;
            initial = reviewer_initial(p);
            trajectory = v003_dab_eps_state_trajectory(initial, ...
                struct('phi_level',2,'delta_level',6),p);
            edges = trajectory.first_cycle_edges;

            testCase.verifyEqual(trajectory.boundary.primary_A, ...
                -194.051,AbsTol=5.0e-3);
            testCase.verifyEqual(trajectory.boundary.secondary_referred_A, ...
                -215.232,AbsTol=5.0e-3);
            testCase.verifyEqual(trajectory.cycles.Ipk_primary_A, ...
                377.959,AbsTol=5.0e-3);
            testCase.verifyEqual(trajectory.cycles.Ipk_secondary_A, ...
                414.505,AbsTol=5.0e-3);
            testCase.verifyEqual(edges.secondary_A, ...
                p.n_primary_secondary*(edges.primary_A- ...
                edges.magnetizing_residual_A),AbsTol=1.0e-12);
            testCase.verifyLessThan(abs(trajectory.initial_identity_error_A), ...
                1.0e-6);
        end

        function testLockGridHasFourSafeButEnergyInsufficientCandidates(testCase)
            p = testCase.Parameters;
            point = reviewer_point(p);
            scan = v003_dab_eps_state_aware_scan(point,p,struct());

            testCase.verifyEqual(height(scan.candidates),195);
            testCase.verifyEqual(scan.current_feasible_count,4);
            testCase.verifyEqual(scan.current_feasible_power_max_W, ...
                60.551748285e3,AbsTol=2.0);
            testCase.verifyLessThan(scan.current_feasible_power_max_W, ...
                point.Pinput_module_W);
        end

        function testPrimaryTargetAndMultiCycleStateUpdate(testCase)
            p = testCase.Parameters;
            initial = s6_peak_initial(p);
            trajectory = v003_dab_eps_state_trajectory(initial, ...
                struct('phi_level',[3 3],'delta_level',[2 2]),p);
            cycles = trajectory.cycles;

            testCase.verifyEqual(cycles.Vpri_start_V(2), ...
                cycles.Vpri_end_V(1),AbsTol=1.0e-12);
            testCase.verifyEqual(cycles.identity_error_A,zeros(2,1), ...
                AbsTol=1.0e-12);
            testCase.verifyGreaterThan(cycles.Pprimary_W(1), ...
                initial.input_power_W);
            testCase.verifyLessThan(cycles.Vpri_end_V(2), ...
                cycles.Vpri_start_V(1));
        end

        function testReachableAndUnreachableFixtures(testCase)
            p = testCase.Parameters;
            s6Initial = s6_peak_initial(p);
            q = 2.0*pi*p.fs_Hz*p.time_step_s;
            target = v003_dab_sps_cycle(851.888470764007, ...
                800.095131248129,3.0*q,p).Pprimary_W;
            options = struct('horizon_cycles',2);
            reachable = v003_dab_eps_reachability_search( ...
                s6Initial,target,p,options);
            unreachable = v003_dab_eps_reachability_search( ...
                reviewer_initial(p),93.307165803e3,p, ...
                struct('horizon_cycles',1));

            testCase.verifyTrue(reachable.reachable);
            testCase.verifyEqual(reachable.best.delta_sequence,[2 2]);
            testCase.verifyFalse(unreachable.reachable);
            testCase.verifyEqual(unreachable.final_node_count,0);
        end
    end
end

function point = reviewer_point(parameters)
initial = reviewer_initial(parameters);
point = struct('id','reviewer_lock','time_s',initial.decision_time_s, ...
    'module',initial.module_index,'Vpri_V',initial.v_primary_V, ...
    'Vlv_V',initial.v_lv_V,'IdcL_A',initial.i_primary_A, ...
    'Isec_A',initial.i_secondary_A, ...
    'Imag_measured_A',initial.i_magnetizing_A, ...
    'Imag_state_A',initial.i_magnetizing_A, ...
    'phi_active_level',initial.phi_active_level, ...
    'Pinput_module_W',initial.input_power_W, ...
    'P_required_primary_W',initial.input_power_W);
end

function initial = reviewer_initial(parameters)
primary = 154.845436251025;
secondary = 138.620233795706;
initial = struct('decision_time_s',0.426150, ...
    'module_index',14,'module_count',24,'i_primary_A',primary, ...
    'i_secondary_A',secondary,'i_magnetizing_A', ...
    primary-secondary/parameters.n_primary_secondary, ...
    'v_primary_V',1033.91814835349,'v_lv_V',800.068204840898, ...
    'phi_active_level',1,'input_power_W',93.3071658025947e3, ...
    'C1_F',720e-6,'at_cycle_boundary',false);
end

function initial = s6_peak_initial(parameters)
primary = 132.947357823678;
secondary = 151.634569414972;
initial = struct('decision_time_s',0.456700, ...
    'module_index',4,'module_count',24,'i_primary_A',primary, ...
    'i_secondary_A',secondary,'i_magnetizing_A', ...
    primary-secondary/parameters.n_primary_secondary, ...
    'v_primary_V',851.888470764007,'v_lv_V',800.095131248129, ...
    'phi_active_level',2,'input_power_W',93.6252431658708e3, ...
    'C1_F',720e-6,'at_cycle_boundary',false);
end
