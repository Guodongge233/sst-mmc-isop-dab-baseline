classdef test_v003_dab_metrics_applicability < matlab.unittest.TestCase
    %TEST_V003_DAB_METRICS_APPLICABILITY Loaded DAB closure semantics.

    methods (TestClassSetup)
        function addRepositoryPaths(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                repoRoot,IncludingSubfolders=true));
        end
    end

    methods (Test)
        function testStartupWindowIsNotApplicableAndDoesNotFailOverall(testCase)
            cycles = syntheticCycles(0.080,8,100e3,80e3,5e3,3e3,12e3);
            metrics = v003_dab_loaded_closure_metrics(cycles,0.220,0.120);

            testCase.verifyFalse(metrics.applicable);
            testCase.verifyEqual(metrics.status,"not_applicable");
            testCase.verifyFalse(metrics.pass);
            testCase.verifyTrue(metrics.required_pass);
            testCase.verifyTrue(isnan(metrics.P_DAB_input_W));
            testCase.verifyTrue(isnan(metrics.P_DAB_actual_W));
        end

        function testSyntheticEnergyClosesExactly(testCase)
            cycles = syntheticCycles(0.220,20,100e3,80e3,5e3,3e3,12e3);
            metrics = v003_dab_loaded_closure_metrics(cycles,0.220,0.221);

            testCase.verifyTrue(metrics.applicable);
            testCase.verifyEqual(metrics.status,"pass");
            testCase.verifyTrue(metrics.pass);
            testCase.verifyLessThan(abs(metrics.E_error_corrected_J),1e-10);
            testCase.verifyLessThan(metrics.closure_ratio,1e-12);
        end

        function testDisabledTaskWindowIsNotApplicable(testCase)
            cycles = syntheticCycles(0.220,20,100e3,80e3,5e3,3e3,12e3);
            metrics = v003_dab_loaded_closure_metrics( ...
                cycles,0.220,0.221,false);

            testCase.verifyFalse(metrics.applicable);
            testCase.verifyEqual(metrics.status,"not_applicable");
            testCase.verifyTrue(metrics.required_pass);
        end

        function testKnownClosureAboveFivePercentFails(testCase)
            cycles = syntheticCycles(0.220,20,100e3,80e3,0.0,0.0,0.0);
            metrics = v003_dab_loaded_closure_metrics(cycles,0.220,0.221);

            testCase.verifyTrue(metrics.applicable);
            testCase.verifyEqual(metrics.status,"fail");
            testCase.verifyFalse(metrics.pass);
            testCase.verifyFalse(metrics.required_pass);
            testCase.verifyGreaterThan(metrics.closure_ratio,0.05);
        end

        function testZeroThroughputLoadedWindowFailsOverall(testCase)
            cycles = syntheticCycles(0.220,20,0.0,0.0,0.0,0.0,0.0);
            metrics = v003_dab_loaded_closure_metrics(cycles,0.220,0.221);

            testCase.verifyTrue(metrics.applicable);
            testCase.verifyEqual(metrics.status,"fail");
            testCase.verifyFalse(metrics.pass);
            testCase.verifyFalse(metrics.required_pass);
            testCase.verifyTrue(isnan(metrics.closure_ratio));

            runnerDabControlPass = true && metrics.required_pass;
            runnerOverallPass = true && runnerDabControlPass;
            testCase.verifyFalse(runnerOverallPass);
        end

        function testLoadedInputAndActualUseSelectedWindow(testCase)
            cycles = syntheticCycles(0.219,40,100e3,80e3,5e3,3e3,12e3);
            cycles.Ppri_W(21:end) = 120e3;
            cycles.Psec_W(21:end) = 95e3;
            cycles.Wmag_end_J = cycles.Wmag_start_J+ ...
                (cycles.Ppri_W-cycles.Psec_W-cycles.Pcu_W- ...
                cycles.Pnum_W).*(cycles.cycle_end_s-cycles.cycle_start_s);
            metrics = v003_dab_loaded_closure_metrics(cycles,0.220,0.221);

            testCase.verifyEqual(metrics.P_DAB_input_W,120e3,AbsTol=1e-9);
            testCase.verifyEqual(metrics.P_DAB_actual_W,95e3,AbsTol=1e-9);
        end

        function testRunnerUsesTriStateForPassAggregation(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            text = fileread(fullfile(repoRoot,'scripts', ...
                'run_v003_ac2_minimal_case.m'));

            testCase.verifyTrue(contains(text, ...
                'metrics.dab_bridge_power_applicable = loadedClosure.applicable;'));
            testCase.verifyTrue(contains(text, ...
                'metrics.dab_bridge_power_status = loadedClosure.status;'));
            testCase.verifyTrue(contains(text, ...
                'metrics.dab_bridge_power_required_pass = loadedClosure.required_pass;'));
            testCase.verifyTrue(contains(text, ...
                'metrics.dab_bridge_power_required_pass && metrics.dab_cycle_sync_pass'));
        end


        function testRecordedOfflineAuditHasNoLoadAndLoadedSemantics(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            evidence = readtable(fullfile(repoRoot,'results','repaired_v003', ...
                'metrics_only_dab_closure_audit', ...
                'v003_dab_loaded_closure_audit.csv'),TextType='string');
            e2 = evidence(contains(evidence.case_id,"E2_ac2"),:);
            f5 = evidence(contains(evidence.case_id,"F5_ac2"),:);

            testCase.verifyFalse(logical(e2.applicable));
            testCase.verifyEqual(e2.status,"not_applicable");
            testCase.verifyTrue(isnan(e2.P_DAB_input_W));
            testCase.verifyEqual(e2.legacy_raw_rms_W, ...
                30336.0359384169,AbsTol=1e-9);
            testCase.verifyTrue(logical(f5.applicable));
            testCase.verifyEqual(f5.status,"pass");
            testCase.verifyEqual(f5.complete_cycle_count,13600);
            testCase.verifyEqual(f5.P_DAB_input_W, ...
                1723947.65314946,AbsTol=1e-6);
            testCase.verifyEqual(f5.P_DAB_actual_W, ...
                1673535.38366792,AbsTol=1e-6);
            testCase.verifyLessThan(f5.closure_ratio,0.05);
        end
    end
end

function cycles = syntheticCycles(startTime,n,pPri,pSec,pCu,pNum,dWdt)
period = 50e-6;
cycleStart = startTime+(0:n-1).'*period;
cycleEnd = cycleStart+period;
wStart = 10.0+(cycleStart-startTime)*dWdt;
wEnd = 10.0+(cycleEnd-startTime)*dWdt;
cycles = table(cycleStart,cycleEnd,true(n,1), ...
    pPri*ones(n,1),pSec*ones(n,1),pCu*ones(n,1),pNum*ones(n,1), ...
    wStart,wEnd,'VariableNames',{'cycle_start_s','cycle_end_s','complete', ...
    'Ppri_W','Psec_W','Pcu_W','Pnum_W','Wmag_start_J','Wmag_end_J'});
end
