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

        function testRunnerUsesSharedConfigurationPath(testCase)
            runner = fileread(fullfile(testCase.RepoRoot, ...
                'scripts','run_v003_ac2_minimal_case.m'));

            testCase.verifyEqual(count(runner, ...
                'configure_v003_ac2_minimal_case('),1);
            testCase.verifyEqual(count(runner, ...
                'manifest.single_mechanism = singleMechanism;'),1);
        end
    end
end
