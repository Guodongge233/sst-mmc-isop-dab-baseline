classdef test_v003_op_resume_audit < matlab.unittest.TestCase
    %TEST_V003_OP_RESUME_AUDIT Lock the measured OP-resume diagnosis.

    methods (TestClassSetup)
        function addRepositoryPaths(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                repoRoot,IncludingSubfolders=true));
        end
    end

    methods (Test)
        function testManifestProvesNoPostOpResync(testCase)
            manifest = read_manifest();

            testCase.verifyTrue(manifest.no_sync_after_op);
            testCase.verifyEqual(manifest.chart_sha256_before, ...
                manifest.chart_sha256_after);
            testCase.verifyEqual(manifest.model_checksum_before, ...
                manifest.model_checksum_after);
            testCase.verifyEqual(manifest.case, ...
                'preview-off, DAB-off, load-off, AC mode A2');
        end

        function testResumeSpikeIsAbsentFromContinuousTrajectory(testCase)
            summary = read_summary();

            testCase.verifyEqual(summary.resume_plus_2us_time_s,0.120002, ...
                AbsTol=1e-12);
            testCase.verifyGreaterThan(summary.resume_plus_2us_arm_envelope_A, ...
                1.10*summary.continuous_plus_2us_arm_envelope_A);
            testCase.verifyGreaterThan(summary.resume_raw_arm_peak_A,1200.0);
            testCase.verifyGreaterThan(summary.continuous_raw_arm_peak_A,1200.0);
            testCase.verifyEqual(summary.op_resume_equivalence_pass,0);
        end

        function testGateAndControllerStateDiscontinuitiesAreRecorded(testCase)
            summary = read_summary();
            states = read_state_table();
            pHold = states(states.state == "pHold",:);
            phi = states(startsWith(states.state,"phiHold_"),:);
            pGridFilt = states(states.state == "pGridFilt",:);

            testCase.verifyGreaterThan( ...
                summary.pwm_resume_initial_vs_continuous_total_hamming,0);
            testCase.verifyGreaterThan( ...
                summary.pwm_resume_vs_continuous_plus_2us_total_hamming,0);
            testCase.verifyEqual(pHold.resume_initial_vs_continuous_delta,0, ...
                AbsTol=1e-12);
            testCase.verifyEqual(phi.resume_initial_vs_continuous_delta, ...
                zeros(height(phi),1),AbsTol=1e-12);
            testCase.verifyGreaterThan( ...
                abs(pGridFilt.resume_initial_vs_continuous_delta),100.0);
        end

        function testAllRequiredBoundarySignalsArePresent(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            resultDir = fullfile(repoRoot,'results', ...
                'physical_baseline_v003','op_resume');
            boundary = readtable(fullfile(resultDir, ...
                'six_arm_boundary_v001.csv'),TextType='string');
            trajectories = readtable(fullfile(resultDir, ...
                'trajectory_equivalence_v001.csv'),TextType='string');
            requiredRows = ["segmented_before";"resume_initial"; ...
                "continuous_plus_2us";"resume_plus_2us"];
            requiredSignals = ["six_arm_current";"Iabc"; ...
                "all_FBSM_voltage";"all_Vpri_voltage";"LVdc"; ...
                "Vpri_sum_MVDC_estimate";"FBSM_energy"];

            testCase.verifyTrue(all(ismember(requiredRows,boundary.location)));
            testCase.verifyTrue(all(ismember(requiredSignals,trajectories.signal)));
            testCase.verifyTrue(all(~trajectories.pass_lt_1pct));
        end
    end
end

function summary = read_summary()
repoRoot = fileparts(fileparts(mfilename('fullpath')));
fileName = fullfile(repoRoot,'results','physical_baseline_v003', ...
    'op_resume','op_resume_summary.csv');
tableValue = readtable(fileName,TextType='string');
summary = table2struct(tableValue);
end

function states = read_state_table()
repoRoot = fileparts(fileparts(mfilename('fullpath')));
fileName = fullfile(repoRoot,'results','physical_baseline_v003', ...
    'op_resume','state_boundary_v001.csv');
states = readtable(fileName,TextType='string');
end

function manifest = read_manifest()
repoRoot = fileparts(fileparts(mfilename('fullpath')));
fileName = fullfile(repoRoot,'results','physical_baseline_v003', ...
    'op_resume','op_resume_manifest.json');
manifest = jsondecode(fileread(fileName));
end
