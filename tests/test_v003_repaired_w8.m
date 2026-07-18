classdef test_v003_repaired_w8 < matlab.unittest.TestCase
    % W8 full-switching calibration and composite identification contract.

    properties
        RepoRoot
        ResultDir
    end

    methods (TestClassSetup)
        function addRepositoryToPath(testCase)
            testCase.RepoRoot = fileparts(fileparts(mfilename('fullpath')));
            testCase.ResultDir = fullfile(testCase.RepoRoot,'results', ...
                'repaired_v003','W8_identification');
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                testCase.RepoRoot,IncludingSubfolders=true));
        end
    end

    methods (Test)
        function testFullSwitchingCalibrationHasEveryRequiredPath(testCase)
            paths = readtable(fullfile(testCase.ResultDir, ...
                'W8_natural_path_identification.csv'));
            required = ["uMMC_to_PgridTrue";"uMMC_to_W_FBSM"; ...
                "uMMC_to_W_MVDC";"iZ_common_to_W_FBSM"; ...
                "phi_to_P_dab_primary";"P_dab_to_E_LV"];

            testCase.verifyEqual(sort(string(paths.path)),sort(required));
            testCase.verifyEqual(height(paths),6);
            mmc = paths(string(paths.path) == "uMMC_to_PgridTrue",:);
            dab = paths(string(paths.path) == "phi_to_P_dab_primary",:);
            testCase.verifyGreaterThan(mmc.NRMSE,0.85);
            testCase.verifyLessThan(mmc.energy_equivalent_lead_s,15e-3);
            testCase.verifyGreaterThan(mmc.energy_equivalent_lead_s,10e-3);
            testCase.verifyGreaterThan(dab.NRMSE,0.95);
            testCase.verifyLessThan(dab.energy_equivalent_lead_s,1e-3);
        end

        function testLvEnergyUsesNonAliasedCapacitorCurrent(testCase)
            validation = readtable(fullfile(testCase.ResultDir, ...
                'W8_lv_cap_energy_validation.csv'));

            testCase.verifyEqual(height(validation),2);
            testCase.verifyLessThanOrEqual(max(validation.sample_time_s),10e-6);
            testCase.verifyGreaterThan(min(validation.gain),0.94);
            testCase.verifyLessThan(max(validation.gain),1.05);
            testCase.verifyGreaterThan(min(validation.correlation),0.96);
        end

        function testCompositeRecordCoversAllPointsAndExcitations(testCase)
            paths = readtable(fullfile(testCase.ResultDir, ...
                'W8_composite_average_paths.csv'));

            testCase.verifyEqual(height(paths),18);
            testCase.verifyEqual(numel(unique(string(paths.operating_point))),3);
            testCase.verifyEqual(numel(unique(string(paths.path))),6);
            testCase.verifyTrue(all(contains(string(paths.excitation),'PRBS')));
            testCase.verifyGreaterThan(min(paths.NRMSE),0.98);
        end

        function testTimingDecisionsReplaceUnsupportedConstants(testCase)
            decisions = readtable(fullfile(testCase.ResultDir, ...
                'W8_identified_timing_decisions.csv'));

            testCase.verifyEqual(decisions.supervisory_sample_s,1e-3);
            testCase.verifyEqual(decisions.candidate_block_count,4);
            testCase.verifyEqual(decisions.execution_horizon_s,24e-3, ...
                AbsTol=eps);
            testCase.verifyEqual(decisions.preview_horizon_min_s,13e-3, ...
                AbsTol=eps);
            testCase.verifyEqual(decisions.preview_horizon_max_s,30e-3, ...
                AbsTol=eps);
            testCase.verifyGreaterThan( ...
                decisions.standard_ramp_to_mmc_settling_ratio,4.0);
            testCase.verifyEqual(decisions.old_tau_37ms_supported,0);
            testCase.verifyEqual(decisions.old_gain_0p72_supported,0);
            testCase.verifyEqual(decisions.old_execution_40ms_supported,0);
            testCase.verifyEqual(decisions.old_preview_120ms_supported,0);
            testCase.verifyEqual( ...
                decisions.standard_100ms_ramp_is_advantage_case,0);
        end

        function testProductionDefaultsUseIdentifiedValues(testCase)
            cfg = init_v003_repaired_defaults();
            controller = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'SST_Controller_v003_repaired.m'));
            averageSource = fileread(fullfile(testCase.RepoRoot,'scripts', ...
                'run_v003_w8_composite_average_identification.m'));

            testCase.verifyEqual(cfg.FF_LongPreviewHorizon,30e-3,AbsTol=eps);
            testCase.verifyEqual(cfg.FF_MmcExecutionHorizon,24e-3,AbsTol=eps);
            testCase.verifyEqual(cfg.FF_MmcPowerPathGain, ...
                0.999241090919755,AbsTol=1e-15);
            testCase.verifyFalse(contains(controller,'60.0e3'));
            testCase.verifyTrue(contains(controller, ...
                'MmcIdentifiedReserveAuditLimit'));
            testCase.verifyFalse(contains(averageSource,'720e-5'));
            testCase.verifyFalse(contains(averageSource,'KpVdc'));
            testCase.verifyFalse(contains(averageSource,'KiVdc'));
        end
    end
end
