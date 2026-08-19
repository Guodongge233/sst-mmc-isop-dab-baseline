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
            options = struct('phi_limit_rad',0.30*pi, ...
                'delta_limit_rad',0.50*pi,'power_tolerance_ratio',0.03, ...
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
    end
end
