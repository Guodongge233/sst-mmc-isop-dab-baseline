classdef test_v003_dab_symmetric_eps_offline < matlab.unittest.TestCase
    %TEST_V003_DAB_SYMMETRIC_EPS_OFFLINE Coupled DAB/EPS offline tests.

    properties
        Parameters
        Fixture
        FixtureMetadata
    end

    methods (TestClassSetup)
        function addRepositoryAndLoadFixture(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                repoRoot,IncludingSubfolders=true));
            testCase.Parameters = v003_dab_physical_parameters_from_model();
            fixtureDir = fullfile(repoRoot,'tests','fixtures');
            testCase.Fixture = readtable(fullfile(fixtureDir, ...
                'v003_dab_coupled_checkpoint_fixture.csv'),'TextType','string');
            testCase.FixtureMetadata = jsondecode(fileread(fullfile( ...
                fixtureDir,'v003_dab_coupled_checkpoint_fixture.json')));
        end
    end

    methods (Test)
        function testGetParamPhysicalValues(testCase)
            p = testCase.Parameters;

            testCase.verifyEqual(p.fs_Hz,20.0e3,AbsTol=1.0e-12);
            testCase.verifyEqual(p.time_step_s,1.0e-6,AbsTol=1.0e-18);
            testCase.verifyEqual(p.samples_per_period,50);
            testCase.verifyEqual(p.n_primary_secondary,833.0/800.0, ...
                AbsTol=1.0e-15);
            testCase.verifyEqual(p.L_external_H,2.5e-6,AbsTol=1.0e-15);
            testCase.verifyEqual(p.L_primary_leakage_H,5.3e-6,AbsTol=1.0e-15);
            testCase.verifyEqual(p.L_secondary_leakage_H,5.0e-6,AbsTol=1.0e-15);
            testCase.verifyEqual(p.L_magnetizing_H,0.5e-3,AbsTol=1.0e-15);
            testCase.verifyEqual(p.R_primary_winding_Ohm,5.0e-3,AbsTol=1.0e-15);
            testCase.verifyEqual(p.R_secondary_winding_Ohm,4.8e-3,AbsTol=1.0e-15);
            testCase.verifyEqual(p.switch_Ron_Ohm,1.0e-3,AbsTol=1.0e-15);
            testCase.verifyEqual(p.R_magnetizing_Ohm,1.0e9,AbsTol=1.0e-3);
            testCase.verifyTrue(any(string({p.get_param_evidence.parameter}) == ...
                "TMR"));
        end

        function testCoupledMatrixDerivation(testCase)
            p = testCase.Parameters;
            matrices = v003_dab_coupled_matrices(p);
            n = p.n_primary_secondary;
            expectedM = [p.L_external_H+p.L_primary_leakage_H+ ...
                p.L_magnetizing_H, -p.L_magnetizing_H; ...
                -p.L_magnetizing_H, n^2*p.L_secondary_leakage_H+ ...
                p.L_magnetizing_H];
            expectedR = diag([p.R_primary_winding_Ohm+2*p.switch_Ron_Ohm, ...
                n^2*(p.R_secondary_winding_Ohm+2*p.switch_Ron_Ohm)]);
            expectedA = -(expectedM\expectedR);
            expectedB = expectedM\diag([1 -1]);

            testCase.verifyEqual(matrices.M_H,expectedM,AbsTol=1.0e-15);
            testCase.verifyEqual(matrices.R_Ohm,expectedR,AbsTol=1.0e-15);
            testCase.verifyEqual(matrices.A_per_s,expectedA,AbsTol=1.0e-9);
            testCase.verifyEqual(matrices.B_A_per_Vs,expectedB,AbsTol=1.0e-9);
            testCase.verifyGreaterThan(min(eig(expectedM)),0.0);
        end

        function testExactSegmentEnergyBalanceAndUnits(testCase)
            p = testCase.Parameters;
            matrices = v003_dab_coupled_matrices(p);
            x = [87.0;-63.0];
            [~,segment] = v003_dab_coupled_segment( ...
                x,851.0,799.0,1,-1,p,matrices);
            electricalInput = 851.0*segment.primary_integral_As- ...
                799.0*(-1)*segment.secondary_integral_As;
            copper = matrices.R_primary_series_Ohm* ...
                segment.primary_squared_integral_A2s+ ...
                matrices.R_secondary_referred_Ohm* ...
                segment.secondary_referred_squared_integral_A2s;
            magneticChange = segment.magnetic_energy_end_J- ...
                segment.magnetic_energy_start_J;

            testCase.verifyEqual(magneticChange,electricalInput-copper, ...
                AbsTol=1.0e-10);
            testCase.verifyEqual(matrices.dt_s,p.time_step_s,AbsTol=1.0e-18);
            testCase.verifySize(matrices.Phi,[2 2]);
            testCase.verifySize(matrices.Gamma,[2 2]);
        end

        function testRmOmissionBound(testCase)
            p = testCase.Parameters;

            testCase.verifyTrue(p.Rm_parallel_omitted);
            testCase.verifyEqual(p.Rm_identity_error_upper_A, ...
                1.3*833.0/1.0e9,AbsTol=1.0e-15);
            testCase.verifyEqual(p.Rm_loss_upper_W, ...
                (1.3*833.0)^2/1.0e9,AbsTol=1.0e-15);
            testCase.verifyLessThan(p.Rm_identity_error_upper_A,1.1e-6);
            testCase.verifyLessThan(p.Rm_loss_upper_W,1.2e-3);
        end

        function testDeltaZeroStrictlyMatchesSps(testCase)
            p = testCase.Parameters;
            quantum = 2.0*pi*p.fs_Hz*p.time_step_s;
            sps = v003_dab_sps_cycle(851.9,800.1,3.0*quantum,p);
            eps = v003_dab_symmetric_eps_cycle( ...
                851.9,800.1,3.0*quantum,0.0,p);

            testCase.verifyEqual(eps.primary_state,sps.primary_state);
            testCase.verifyEqual(eps.secondary_state,sps.secondary_state);
            testCase.verifyEqual(eps.primary_current_edge_A, ...
                sps.primary_current_edge_A,AbsTol=1.0e-12);
            testCase.verifyEqual(eps.secondary_current_edge_A, ...
                sps.secondary_current_edge_A,AbsTol=1.0e-12);
            testCase.verifyEqual(eps.Pprimary_W,sps.Pprimary_W,AbsTol=1.0e-9);
            testCase.verifyEqual(eps.Psecondary_W,sps.Psecondary_W,AbsTol=1.0e-9);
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

        function testPeriodicBoundaryPowerBalanceAndCurrentMapping(testCase)
            p = testCase.Parameters;
            quantum = 2.0*pi*p.fs_Hz*p.time_step_s;
            cycle = v003_dab_symmetric_eps_cycle( ...
                900.0,797.0,3.0*quantum,4.0*quantum,p);
            expectedCopper = p.R_primary_path_Ohm*cycle.Irms_primary_A^2+ ...
                p.R_secondary_referred_Ohm* ...
                (cycle.Irms_secondary_A/p.n_primary_secondary)^2;

            testCase.verifyLessThan(abs(cycle.boundary_error_A),1.0e-8);
            testCase.verifyLessThan(abs(cycle.power_balance_error_W),1.0e-3);
            testCase.verifyEqual(cycle.Pcopper_W,expectedCopper,AbsTol=1.0e-9);
            testCase.verifyEqual(cycle.secondary_current_edge_A, ...
                p.n_primary_secondary*cycle.secondary_referred_current_edge_A, ...
                AbsTol=1.0e-12);
            testCase.verifyNotEqual(cycle.Ipk_secondary_A, ...
                p.n_primary_secondary*cycle.Ipk_primary_A);
        end

        function testPositiveAndNegativePower(testCase)
            p = testCase.Parameters;
            quantum = 2.0*pi*p.fs_Hz*p.time_step_s;
            positive = v003_dab_sps_cycle(833.0,800.0,2.0*quantum,p);
            negative = v003_dab_sps_cycle(833.0,800.0,-2.0*quantum,p);

            testCase.verifyGreaterThan(positive.Pprimary_W,0.0);
            testCase.verifyGreaterThan(positive.Psecondary_W,0.0);
            testCase.verifyLessThan(negative.Pprimary_W,0.0);
            testCase.verifyLessThan(negative.Psecondary_W,0.0);
            testCase.verifyGreaterThan(positive.Pprimary_W-positive.Psecondary_W,0.0);
            testCase.verifyGreaterThan(negative.Pprimary_W-negative.Psecondary_W,0.0);
        end

        function testCompleteQuantizedGridAndPrimaryTarget(testCase)
            p = testCase.Parameters;
            scan = v003_dab_eps_feasibility_scan( ...
                'fixture',851.888,800.095,141.0e3,p,struct());

            testCase.verifyEqual(height(scan.candidates),195);
            testCase.verifyEqual(unique(scan.candidates.phi_level).',-7:7);
            testCase.verifyEqual(unique(scan.candidates.delta_level).',0:2:24);
            testCase.verifyEqual(scan.candidates.power_error_W, ...
                scan.candidates.Pprimary_W-141.0e3,AbsTol=1.0e-9);
            testCase.verifyEqual(scan.candidates.primary_zero_volt_seconds, ...
                zeros(195,1),AbsTol=1.0e-12);
            testCase.verifyEqual(scan.candidates.secondary_zero_volt_seconds, ...
                zeros(195,1),AbsTol=1.0e-12);
        end

        function testGateToElectricalOneBeatConvention(testCase)
            s8 = fixture_rows(testCase.Fixture,"s8_module14_level0");
            s6 = fixture_rows(testCase.Fixture,"s6_module4_level3");
            s8Pre = s8(s8.event_role == "pre_latch_sample",:);
            s8Latch = s8(s8.event_role == "latch",:);
            s8Post = s8(s8.event_role == "post_latch_electrical_sample",:);
            s6Latch = s6(s6.event_role == "latch",:);
            s6Post = s6(s6.event_role == "post_latch_electrical_sample",:);

            testCase.verifyEqual([s8Pre.phi_logged_level, ...
                s8Pre.primary_bridge_state,s8Pre.secondary_bridge_state], ...
                [1 -1 -1]);
            testCase.verifyEqual([s8Latch.phi_logged_level, ...
                s8Latch.primary_bridge_state,s8Latch.secondary_bridge_state], ...
                [0 -1 -1]);
            testCase.verifyEqual([s8Post.phi_logged_level, ...
                s8Post.primary_bridge_state,s8Post.secondary_bridge_state], ...
                [0 1 1]);
            testCase.verifyEqual([s6Latch.phi_logged_level, ...
                s6Latch.primary_bridge_state,s6Latch.secondary_bridge_state], ...
                [3 -1 -1]);
            testCase.verifyEqual([s6Post.phi_logged_level, ...
                s6Post.primary_bridge_state,s6Post.secondary_bridge_state], ...
                [3 1 -1]);
        end

        function testCheckpointBoundaryAndIdentityFixtures(testCase)
            s8 = fixture_rows(testCase.Fixture,"s8_module14_level0");
            s6 = fixture_rows(testCase.Fixture,"s6_module4_level3");
            s8Latch = s8(s8.event_role == "latch",:);
            s6Latch = s6(s6.event_role == "latch",:);

            testCase.verifyEqual(s8Latch.IdcL_A,-247.935362826417, ...
                AbsTol=1.0e-9);
            testCase.verifyEqual(s8Latch.Isec_referred_A,-228.351165134650, ...
                AbsTol=1.0e-9);
            testCase.verifyEqual(s6Latch.IdcL_A,-130.317184736575, ...
                AbsTol=1.0e-9);
            testCase.verifyEqual(s6Latch.Isec_referred_A,-113.167102096782, ...
                AbsTol=1.0e-9);
            testCase.verifyLessThan(max(abs(s8.identity_error_A)),1.0e-6);
            testCase.verifyLessThan(max(abs(s6.identity_error_A)),1.0e-6);
        end

        function testCheckpointBackedSpsCycleReplay(testCase)
            p = testCase.Parameters;
            s8 = fixture_cycle(testCase.Fixture,"s8_module14_level0");
            s6 = fixture_cycle(testCase.Fixture,"s6_module4_level3");
            s8Replay = v003_dab_replay_checkpoint_fixture(s8,p);
            s6Replay = v003_dab_replay_checkpoint_fixture(s6,p);
            metadata = testCase.FixtureMetadata;

            testCase.verifyEqual(s8Replay.Ipk_primary_actual_A, ...
                250.667253875678,AbsTol=1.0e-9);
            testCase.verifyEqual(s8Replay.Ipk_secondary_actual_A, ...
                240.556573980130,AbsTol=1.0e-9);
            testCase.verifyEqual(s6Replay.Ipk_primary_actual_A, ...
                287.791793186064,AbsTol=1.0e-9);
            testCase.verifyEqual(s6Replay.Ipk_secondary_actual_A, ...
                285.176459360149,AbsTol=1.0e-9);
            testCase.verifyLessThanOrEqual(abs(s8Replay.Ipk_primary_error_A), ...
                metadata.replay_peak_tolerance_primary_A);
            testCase.verifyLessThanOrEqual(abs(s8Replay.Ipk_secondary_error_A), ...
                metadata.replay_peak_tolerance_secondary_A);
            testCase.verifyLessThanOrEqual(abs(s6Replay.Ipk_primary_error_A), ...
                metadata.replay_peak_tolerance_primary_A);
            testCase.verifyLessThanOrEqual(abs(s6Replay.Ipk_secondary_error_A), ...
                metadata.replay_peak_tolerance_secondary_A);
        end

        function testS6StateAwareEpsCandidate(testCase)
            p = testCase.Parameters;
            point = s6_point(testCase.Fixture);
            scan = v003_dab_eps_state_aware_scan(point,p,struct());
            reduction = scan.sps_best.Ipk_primary_A- ...
                scan.eps_min_ipk.Ipk_primary_A;

            testCase.verifyEqual(height(scan.candidates),195);
            testCase.verifyEqual(scan.sps_best.phi_level,3);
            testCase.verifyEqual(scan.sps_best.delta_level,0);
            testCase.verifyEqual(scan.eps_min_ipk.phi_level,3);
            testCase.verifyEqual(scan.eps_min_ipk.delta_level,2);
            testCase.verifyTrue(scan.eps_min_ipk.within_power_tolerance);
            testCase.verifyTrue(scan.eps_min_ipk.current_feasible);
            testCase.verifyTrue(scan.eps_min_ipk.C1_hold_pass);
            testCase.verifyGreaterThan(reduction,5.0);
        end

        function testS8LockHasNoSamePowerCurrentFeasibleCandidate(testCase)
            p = testCase.Parameters;
            point = s8_point(testCase.Fixture);
            scan = v003_dab_eps_state_aware_scan(point,p,struct());

            testCase.verifyEqual(height(scan.candidates),195);
            testCase.verifyGreaterThan(scan.current_feasible_count,0);
            testCase.verifyLessThan(scan.current_feasible_power_max_W, ...
                point.P_required_primary_W);
            testCase.verifyEqual(scan.current_and_power_feasible_count,0);
        end

        function testMultiCycleStateUpdateAndRestrictedReachability(testCase)
            p = testCase.Parameters;
            s6 = s6_initial(testCase.Fixture);
            s8 = s8_initial(testCase.Fixture);
            reachable = v003_dab_eps_reachability_search( ...
                s6,141107.668436543,p,struct('horizon_cycles',4));
            unreachable = v003_dab_eps_reachability_search( ...
                s8,92894.502167377,p,struct('horizon_cycles',1));

            testCase.verifyTrue(reachable.reachable);
            testCase.verifyEqual(reachable.best.phi_sequence,[3 3 3 3]);
            testCase.verifyEqual(reachable.best.delta_sequence,[2 2 2 2]);
            testCase.verifyLessThan(max(reachable.best.Ipk_primary_sequence_A), ...
                p.primary_peak_screen_A);
            testCase.verifyLessThan(max(reachable.best.Ipk_secondary_sequence_A), ...
                p.secondary_peak_screen_A);
            testCase.verifyLessThan(reachable.best.Vpri_end_sequence_V(end), ...
                reachable.best.Vpri_end_sequence_V(1));
            testCase.verifyFalse(unreachable.reachable);
            testCase.verifyEqual(unreachable.final_node_count,0);
        end
    end
end

function rows = fixture_rows(fixture,id)
rows = fixture(fixture.fixture_id == id,:);
end

function rows = fixture_cycle(fixture,id)
rows = fixture_rows(fixture,id);
latchTime = rows.time_s(rows.event_role == "latch");
rows = rows(rows.time_s >= latchTime,:);
end

function point = s6_point(fixture)
rows = fixture_rows(fixture,"s6_module4_level3");
latch = rows(rows.event_role == "latch",:);
point = state_point(latch,"s6_fixture",4,0.456700, ...
    93625.2431658708,141107.668436543);
end

function point = s8_point(fixture)
rows = fixture_rows(fixture,"s8_module14_level0");
latch = rows(rows.event_role == "latch",:);
point = state_point(latch,"s8_fixture",14,0.426150, ...
    92894.5021673773,92894.5021673773);
end

function point = state_point(latch,id,module,decisionTime,pInput,pTarget)
point = struct('id',id,'time_s',decisionTime,'module',module, ...
    'Pinput_module_W',pInput,'P_required_primary_W',pTarget, ...
    'boundary_time_s',latch.time_s,'boundary_IdcL_A',latch.IdcL_A, ...
    'boundary_Isec_A',latch.Isec_A, ...
    'boundary_Imag_state_A',latch.IdcL_A-latch.Isec_referred_A, ...
    'boundary_Vpri_V',latch.Vpri_V,'boundary_Vlv_V',latch.Vlv_V);
end

function initial = s6_initial(fixture)
initial = point_to_initial(s6_point(fixture),2);
end

function initial = s8_initial(fixture)
initial = point_to_initial(s8_point(fixture),1);
end

function initial = point_to_initial(point,activeLevel)
initial = struct('decision_time_s',point.boundary_time_s, ...
    'module_index',point.module,'module_count',24, ...
    'i_primary_A',point.boundary_IdcL_A, ...
    'i_secondary_A',point.boundary_Isec_A, ...
    'i_magnetizing_A',point.boundary_Imag_state_A, ...
    'v_primary_V',point.boundary_Vpri_V,'v_lv_V',point.boundary_Vlv_V, ...
    'phi_active_level',activeLevel,'input_power_W',point.Pinput_module_W, ...
    'C1_F',720e-6,'at_cycle_boundary',true, ...
    'boundary_source','checkpoint_fixture_latch');
end
