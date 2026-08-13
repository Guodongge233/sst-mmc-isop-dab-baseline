classdef test_v003_standalone_dab_validation < matlab.unittest.TestCase
    %TEST_V003_STANDALONE_DAB_VALIDATION Persistent isolated-model gates.

    properties
        RepoRoot
    end

    methods (TestClassSetup)
        function configureRepository(testCase)
            testCase.RepoRoot = fileparts(fileparts(mfilename('fullpath')));
            import matlab.unittest.fixtures.PathFixture
            testCase.applyFixture(PathFixture(testCase.RepoRoot, ...
                IncludingSubfolders=true));
        end
    end

    methods (TestMethodTeardown)
        function closeModels(~)
            close_if_loaded('ISOP_DAB_24cell_v003_isolated');
            close_if_loaded('ISOP_DAB_4cell_1kW_v003_micro');
        end
    end

    methods (Test)
        function testMeasuredMvdcReference(testCase)
            cfg = v003_isolated_dab_plant();
            data = load(cfg.mvdcReferenceFile,'mvdcReference');
            reference = data.mvdcReference;
            testCase.verifyGreaterThanOrEqual(reference.time_s(1),0.0);
            testCase.verifyGreaterThanOrEqual(reference.time_s(end),0.18);
            testCase.verifyEqual(reference.voltage_V(1),20e3,'AbsTol',1e-6);
            referencePp = max(reference.voltage_V)- ...
                min(reference.voltage_V);
            testCase.verifyGreaterThan(referencePp,500.0);
            testCase.verifyLessThan(referencePp,700.0);
            testCase.verifyTrue(all(isfinite(reference.voltage_V)));
        end

        function testFullScaleModelBoundary(testCase)
            cfg = v003_isolated_dab_plant();
            load_system(cfg.modelFile);
            parent = [cfg.modelName '/ISOP_DAB_24'];
            modules = module_blocks(parent);
            testCase.verifyNumElements(modules,24);

            mmc = find_system(cfg.modelName,'LookUnderMasks','all', ...
                'FollowLinks','on','Regexp','on','Name','MMC Bridge Arm');
            testCase.verifyEmpty(mmc);
            testCase.verifyEqual(get_param([cfg.modelName ...
                '/MVDC_Source_Numerical_R'],'Resistance'),'1e-3');
            testCase.verifyEqual(get_param([parent ...
                '/DAB1/Series RLC Branch2'],'Capacitance'),'C1');
            testCase.verifyEqual(get_param([parent ...
                '/DAB1/Series RLC Branch1'],'Capacitance'),'C2');

            capacitors = find_system(cfg.modelName,'LookUnderMasks','all', ...
                'FollowLinks','on','BlockType','PMComponent', ...
                'BranchType','C');
            expressions = strings(size(capacitors));
            for index = 1:numel(capacitors)
                expressions(index) = string(get_param( ...
                    capacitors{index},'Capacitance'));
            end
            testCase.verifyFalse(any(expressions == "4e-3" | ...
                expressions == "0.004"));
        end

        function testFullScaleCapacitanceCases(testCase)
            i0 = metric(testCase.RepoRoot,'isolated_dab_v003', ...
                'I0_720uF_proposed');
            i1 = metric(testCase.RepoRoot,'isolated_dab_v003', ...
                'I1_420uF_proposed');
            verify_manifest_hashes(testCase,testCase.RepoRoot, ...
                'isolated_dab_v003','I0_720uF_proposed');
            verify_manifest_hashes(testCase,testCase.RepoRoot, ...
                'isolated_dab_v003','I1_420uF_proposed');

            testCase.verifyTrue(logical(i0.pass));
            testCase.verifyTrue(logical(i1.pass));
            testCase.verifyEqual(i0.Clv_per_module_F,720e-6, ...
                'RelTol',1e-12);
            testCase.verifyEqual(i1.Clv_per_module_F,420e-6, ...
                'RelTol',1e-12);
            testCase.verifyGreaterThanOrEqual(i1.task_vlv_min_V,792.0);
            testCase.verifyLessThanOrEqual(i1.task_vlv_max_V,808.0);
            testCase.verifyEqual(i0.Pload_full_mean_W,2.4e6, ...
                'RelTol',0.01);
            testCase.verifyEqual(i1.Pload_full_mean_W,2.4e6, ...
                'RelTol',0.01);
            testCase.verifyLessThan(i0.IdcL_raw_peak_A,350.0);
            testCase.verifyLessThan(i1.IdcL_raw_peak_A,350.0);
            testCase.verifyGreaterThan( ...
                i1.numerical_initial_vpri_sample_max_V,1500.0);
            testCase.verifyEqual( ...
                i1.numerical_initial_vpri_settled_100us_max_V, ...
                20000/24,'RelTol',1e-3);
        end

        function testBalancingComparisons(testCase)
            none = metric(testCase.RepoRoot,'isolated_dab_v003', ...
                'C0_420uF_no_balance');
            equal = metric(testCase.RepoRoot,'isolated_dab_v003', ...
                'C1_420uF_equal_power');
            voltage = metric(testCase.RepoRoot,'isolated_dab_v003', ...
                'C2_420uF_voltage_zero_sum');
            proposed = metric(testCase.RepoRoot,'isolated_dab_v003', ...
                'I1_420uF_proposed');
            testCase.verifyFalse(logical(none.pass));
            testCase.verifyFalse(logical(equal.pass));
            testCase.verifyTrue(logical(voltage.pass));
            testCase.verifyTrue(logical(proposed.pass));
            testCase.verifyEqual(voltage.initial_vpri_std_V, ...
                proposed.initial_vpri_std_V,'AbsTol',1e-12);
            testCase.verifyEqual(voltage.Pload_full_mean_W, ...
                proposed.Pload_full_mean_W,'RelTol',1e-3);
            testCase.verifyLessThan(proposed.task_vpri_std_mean_V, ...
                voltage.task_vpri_std_mean_V);
            testCase.verifyLessThan(proposed.IdcL_raw_peak_A, ...
                voltage.IdcL_raw_peak_A);

            voltageImbalance = metric(testCase.RepoRoot, ...
                'isolated_dab_v003','C5_420uF_voltage_moderate');
            proposedImbalance = metric(testCase.RepoRoot, ...
                'isolated_dab_v003','C6_420uF_proposed_moderate');
            testCase.verifyTrue(logical(voltageImbalance.pass));
            testCase.verifyTrue(logical(proposedImbalance.pass));
            testCase.verifyEqual(voltageImbalance.initial_vpri_std_V, ...
                proposedImbalance.initial_vpri_std_V,'RelTol',1e-12);
            testCase.verifyGreaterThan(percent_reduction( ...
                voltageImbalance.task_vpri_std_mean_V, ...
                proposedImbalance.task_vpri_std_mean_V),15.0);
            testCase.verifyGreaterThan(percent_reduction( ...
                voltageImbalance.task_vpri_std_max_V, ...
                proposedImbalance.task_vpri_std_max_V),30.0);
            testCase.verifyGreaterThan(percent_reduction( ...
                voltageImbalance.IdcL_raw_peak_A, ...
                proposedImbalance.IdcL_raw_peak_A),2.0);
            testCase.verifyLessThan(proposedImbalance.task_vlv_pp_V,16.0);
        end

        function testMicroModelScalingAndBoundary(testCase)
            full = v003_isolated_dab_plant();
            micro = v003_micro_dab_plant();
            primaryFull = 0.5*full.Cpri_per_module_F* ...
                full.Vpri_nom_V^2/(full.P_rated_W/full.N);
            primaryMicro = 0.5*micro.Cpri_per_module_F* ...
                micro.Vpri_nom_V^2/(micro.P_rated_W/micro.N);
            lvFull = 0.5*full.N*full.Clv_nominal_per_module_F* ...
                full.Vlv_ref_V^2/full.P_rated_W;
            lvMicro = 0.5*micro.N*micro.Clv_per_module_F* ...
                micro.Vlv_ref_V^2/micro.P_rated_W;
            testCase.verifyEqual(primaryMicro,primaryFull,'RelTol',1e-12);
            testCase.verifyEqual(lvMicro,lvFull,'RelTol',1e-12);
            testCase.verifyEqual(micro.Lsigma_H,full.Lsigma_H*5.76, ...
                'RelTol',1e-7);

            load_system(micro.modelFile);
            parent = [micro.modelName '/ISOP_DAB_4'];
            testCase.verifyNumElements(module_blocks(parent),4);
            switches = find_system(parent,'LookUnderMasks','all', ...
                'FollowLinks','on','MaskType','IGBT/Diode');
            testCase.verifyNumElements(switches,32);
            testCase.verifyEmpty(find_system(micro.modelName, ...
                'LookUnderMasks','all','FollowLinks','on', ...
                'Regexp','on','Name','MMC Bridge Arm'));
        end

        function testMicroSwitchingResult(testCase)
            m = metric(testCase.RepoRoot,'micro_dab_v003', ...
                'M0_4cell_1kW_proposed');
            verify_manifest_hashes(testCase,testCase.RepoRoot, ...
                'micro_dab_v003','M0_4cell_1kW_proposed');
            testCase.verifyTrue(logical(m.pass));
            testCase.verifyGreaterThanOrEqual(m.task_vlv_min_V,47.04);
            testCase.verifyLessThanOrEqual(m.task_vlv_max_V,48.96);
            testCase.verifyEqual(m.Pload_full_mean_W,1000.0,'RelTol',0.02);
            testCase.verifyLessThan(m.task_vpri_std_max_V,2.0);
            testCase.verifyLessThan(m.IdcL_raw_peak_A,6.0);
            testCase.verifyGreaterThan(m.IdcL_raw_peak_time_s,0.0);
            testCase.verifyEqual(m.phi_saturation_ratio,0.0, ...
                'AbsTol',1e-12);
            testCase.verifyLessThan(m.Pcmd_saturation_ratio,0.10);
            testCase.verifyGreaterThan( ...
                m.numerical_initial_vpri_sample_max_V,150.0);
            testCase.verifyEqual( ...
                m.numerical_initial_vpri_settled_100us_max_V, ...
                100.0,'RelTol',1e-3);
        end
    end
end

function blocks = module_blocks(parent)
candidates = find_system(parent,'SearchDepth',1,'BlockType','SubSystem');
keep = cellfun(@(path) ~isempty(regexp( ...
    get_param(path,'Name'),'^DAB\d+$','once')),candidates);
blocks = candidates(keep);
end

function row = metric(root,resultClass,caseId)
path = fullfile(root,'results',resultClass,caseId, ...
    [caseId '_metrics.csv']);
value = readtable(path);
row = table2struct(value(1,:));
end

function verify_manifest_hashes(testCase,root,resultClass,caseId)
path = fullfile(root,'results',resultClass,caseId, ...
    [caseId '_manifest.json']);
manifest = jsondecode(fileread(path));
testCase.verifyEqual(manifest.model_sha256, ...
    v003_sha256_file(fullfile(root,manifest.model_file)));
testCase.verifyEqual(manifest.controller_sha256, ...
    v003_sha256_file(fullfile(root,manifest.controller_file)));
testCase.verifyEqual(manifest.comparison_controller_sha256, ...
    v003_sha256_file(fullfile(root,manifest.comparison_controller_file)));
testCase.verifyFalse(manifest.has_mmc);
testCase.verifyFalse(manifest.has_dedicated_mvdc_capacitor);
end

function value = percent_reduction(reference,proposed)
value = 100.0*(1.0-proposed/reference);
end

function close_if_loaded(model)
if bdIsLoaded(model)
    close_system(model,0);
end
end
