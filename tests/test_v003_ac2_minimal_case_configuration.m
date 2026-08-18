classdef test_v003_ac2_minimal_case_configuration < matlab.unittest.TestCase
    %TEST_V003_AC2_MINIMAL_CASE_CONFIGURATION Static case configuration tests.

    properties (SetAccess = private)
        RepoRoot
    end

    methods (TestClassSetup)
        function addRepositoryToPath(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(repoRoot,'configs')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(repoRoot,'scripts')));
            testCase.RepoRoot = repoRoot;
        end
    end

    methods (Test)
        function testManifestMechanismDescriptions(testCase)
            energyCfg = v003_ac2_minimal_cases( ...
                'F4_ac2_energy_trajectory_full_720uF_fixed_forecast');
            slewCfg = v003_ac2_minimal_cases( ...
                'F2_ac2_fbsm_slew_200kW_full_720uF_fixed_forecast');
            plant = v003_ac2_energy_trajectory_plant();

            [~,~,energyMechanism] = configure_v003_ac2_minimal_case( ...
                plant,struct(),energyCfg);
            [~,~,slewMechanism] = configure_v003_ac2_minimal_case( ...
                plant,struct(),slewCfg);

            testCase.verifyEqual(energyMechanism, ...
                ['Route the existing symmetric MPC executable energy ' ...
                'state eHold to reserve allocation and plant output.']);
            testCase.verifyEqual(slewMechanism, ...
                'FBSM reserve positive charge slew limit');
        end

        function testS5CaseConfiguration(testCase)
            cfg = v003_ac2_minimal_cases( ...
                'S5_ac2_energy_trajectory_0p52s_620uF_fixed_forecast');
            fullCfg = v003_ac2_minimal_cases( ...
                'F4_ac2_energy_trajectory_full_720uF_fixed_forecast');

            testCase.verifyEqual(cfg.stopTime_s,0.52,'AbsTol',eps);
            testCase.verifyEqual(cfg.C2_F,620.0e-6,'AbsTol',eps);
            testCase.verifyEqual(cfg.candidateVariant,'energy_trajectory');
            testCase.verifyEqual(cfg.previewEnable,1.0,'AbsTol',eps);
            testCase.verifyEqual(cfg.parameterOverrides.FF_MvdcBufferCap, ...
                0.0,'AbsTol',eps);
            testCase.verifyEqual(cfg.forecastFixtureSha256, ...
                fullCfg.forecastFixtureSha256);
            testCase.verifyEqual(cfg.forecast.predTime_s, ...
                fullCfg.forecast.predTime_s);
            testCase.verifyEqual(cfg.forecast.predPower_W, ...
                fullCfg.forecast.predPower_W);
        end

        function testC2OverrideSynchronizesPlantAndController(testCase)
            cfg = v003_ac2_minimal_cases( ...
                'S5_ac2_energy_trajectory_0p52s_620uF_fixed_forecast');
            plant = v003_ac2_energy_trajectory_plant();

            [configuredPlant,values] = configure_v003_ac2_minimal_case( ...
                plant,struct(),cfg);

            expectedClv = 24.0*620.0e-6;
            testCase.verifyEqual(configuredPlant.C2_F,620.0e-6, ...
                'AbsTol',eps);
            testCase.verifyEqual(configuredPlant.Clv_eq_F,expectedClv, ...
                'AbsTol',eps);
            testCase.verifyEqual(values.FF_LvCapEstimate,expectedClv, ...
                'AbsTol',eps);
        end

        function testS6DiffersOnlyByIdentityAndCapacitance(testCase)
            s5 = v003_ac2_minimal_cases( ...
                'S5_ac2_energy_trajectory_0p52s_620uF_fixed_forecast');
            s6 = v003_ac2_minimal_cases( ...
                'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast');
            plant = v003_ac2_energy_trajectory_plant();

            comparableS6 = s6;
            comparableS6.id = s5.id;
            comparableS6.label = s5.label;
            comparableS6.C2_F = s5.C2_F;
            [configuredPlant,values] = configure_v003_ac2_minimal_case( ...
                plant,struct(),s6);

            expectedClv = 24.0*520.0e-6;
            testCase.verifyEqual(comparableS6,s5);
            testCase.verifyEqual(s6.id, ...
                'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast');
            testCase.verifyEqual(s6.label, ...
                ['ac2 existing MPC energy-trajectory route, 520 uF ' ...
                'LVdc capacitance, fixed-forecast continuous validation']);
            testCase.verifyEqual(s6.stopTime_s,0.52,'AbsTol',eps);
            testCase.verifyEqual(s6.finalEnergyWindow_s,0.02, ...
                'AbsTol',eps);
            testCase.verifyEqual(s6.candidateVariant,'energy_trajectory');
            testCase.verifyEqual(s6.C2_F,520.0e-6,'AbsTol',eps);
            testCase.verifyEqual(configuredPlant.Clv_eq_F,expectedClv, ...
                'AbsTol',eps);
            testCase.verifyEqual(values.FF_LvCapEstimate,expectedClv, ...
                'AbsTol',eps);
            testCase.verifyEqual(expectedClv,12.48e-3,'AbsTol',eps);
        end

        function testF5CaseConfiguration(testCase)
            cfg = v003_ac2_minimal_cases( ...
                'F5_ac2_energy_trajectory_full_620uF_fixed_forecast');
            reference = v003_ac2_minimal_cases( ...
                'F4_ac2_energy_trajectory_full_720uF_fixed_forecast');

            testCase.verifyEqual(cfg.stopTime_s,0.90,'AbsTol',eps);
            testCase.verifyEqual(cfg.C2_F,620.0e-6,'AbsTol',eps);
            testCase.verifyEqual(cfg.finalEnergyWindow_s,0.10, ...
                'AbsTol',eps);
            testCase.verifyEqual(cfg.candidateVariant,'energy_trajectory');
            testCase.verifyEqual(cfg.previewEnable,1.0,'AbsTol',eps);
            testCase.verifyEqual(cfg.parameterOverrides.FF_MvdcBufferCap, ...
                0.0,'AbsTol',eps);
            testCase.verifyEqual(cfg.forecastFixtureSha256, ...
                reference.forecastFixtureSha256);
            testCase.verifyEqual(cfg.forecast.predTime_s, ...
                reference.forecast.predTime_s);
            testCase.verifyEqual(cfg.forecast.predPower_W, ...
                reference.forecast.predPower_W);
        end

        function testEnergyDriftFailureUsesActualWindow(testCase)
            shortFailure = v003_final_energy_drift_failure(0.52,0.50);
            fullFailure = v003_final_energy_drift_failure(0.90,0.80);

            testCase.verifyEqual(shortFailure,"final 20 ms energy drift");
            testCase.verifyEqual(fullFailure,"final 100 ms energy drift");
        end

        function testRunnerUsesSharedConfigurationPath(testCase)
            runner = fileread(fullfile(testCase.RepoRoot, ...
                'scripts','run_v003_ac2_minimal_case.m'));

            testCase.verifyEqual(count(runner, ...
                'configure_v003_ac2_minimal_case('),1);
            testCase.verifyEqual(count(runner, ...
                'manifest.single_mechanism = singleMechanism;'),1);
        end

        function testReportRunnersUseDynamicWindowText(testCase)
            minimalRunner = fileread(fullfile(testCase.RepoRoot, ...
                'scripts','run_v003_ac2_minimal_case.m'));
            repairedRunner = fileread(fullfile(testCase.RepoRoot, ...
                'scripts','run_v003_repaired_case.m'));

            testCase.verifyEqual(count(minimalRunner, ...
                'v003_final_energy_drift_failure('),1);
            testCase.verifyEqual(count(repairedRunner, ...
                'v003_final_energy_drift_failure('),1);
            testCase.verifyFalse(contains(minimalRunner, ...
                '"final 100 ms energy drift"'));
            testCase.verifyFalse(contains(repairedRunner, ...
                '"final 100 ms energy drift"'));
        end
    end
end
