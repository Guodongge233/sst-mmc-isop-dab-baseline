classdef test_v003_ac_power_truth < matlab.unittest.TestCase
    %TEST_V003_AC_POWER_TRUTH Unit tests for phase-voltage reconstruction.

    methods (TestClassSetup)
        function addRepositoryPaths(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                repoRoot,IncludingSubfolders=true));
        end
    end

    methods (Test)
        function testBalancedSineReconstruction(testCase)
            theta = linspace(0,2*pi,2001).';
            phasePeak = sqrt(2)*(10e3/sqrt(3));
            vaExpected = phasePeak*sin(theta);
            vbExpected = phasePeak*sin(theta-2*pi/3);
            vcExpected = phasePeak*sin(theta+2*pi/3);
            vab = vaExpected-vbExpected;
            vbc = vbExpected-vcExpected;
            vca = vcExpected-vaExpected;

            [va,vb,vc,closure] = vll_to_virtual_phase_v003(vab,vbc,vca);

            errorPu = max(abs([va-vaExpected;vb-vbExpected;vc-vcExpected]))/phasePeak;
            testCase.verifyLessThan(errorPu,1e-12);
            testCase.verifyLessThan(max(abs(closure))/phasePeak,1e-12);
        end

        function testLineVoltageClosureOffsetIsRejected(testCase)
            vaExpected = [1200;-800;350];
            vbExpected = [-500;1100;-750];
            vcExpected = -vaExpected-vbExpected;
            offset = [7;-11;23];
            vab = vaExpected-vbExpected+offset;
            vbc = vbExpected-vcExpected+offset;
            vca = vcExpected-vaExpected+offset;

            [va,vb,vc,closure] = vll_to_virtual_phase_v003(vab,vbc,vca);

            testCase.verifyEqual(va,vaExpected,AbsTol=1e-12);
            testCase.verifyEqual(vb,vbExpected,AbsTol=1e-12);
            testCase.verifyEqual(vc,vcExpected,AbsTol=1e-12);
            testCase.verifyEqual(closure,offset,AbsTol=1e-12);
        end

        function testAbcAndClarkePowerAgree(testCase)
            theta = linspace(0,2*pi,2001).';
            voltagePeak = sqrt(2)*(10e3/sqrt(3));
            currentPeak = sqrt(2)*150;
            phaseLag = 0.23;
            va = voltagePeak*sin(theta);
            vb = voltagePeak*sin(theta-2*pi/3);
            vc = voltagePeak*sin(theta+2*pi/3);
            ia = currentPeak*sin(theta-phaseLag);
            ib = currentPeak*sin(theta-2*pi/3-phaseLag);
            ic = currentPeak*sin(theta+2*pi/3-phaseLag);
            pAbc = va.*ia+vb.*ib+vc.*ic;
            vAlpha = (2/3)*(va-0.5*vb-0.5*vc);
            vBeta = (2/3)*(sqrt(3)/2)*(vb-vc);
            iAlpha = (2/3)*(ia-0.5*ib-0.5*ic);
            iBeta = (2/3)*(sqrt(3)/2)*(ib-ic);
            pClarke = 1.5*(vAlpha.*iAlpha+vBeta.*iBeta);

            relativeError = max(abs(pAbc-pClarke))/max(abs(pAbc));

            testCase.verifyLessThan(relativeError,1e-12);
        end

        function testRatedPowerRespectsApparentPowerBound(testCase)
            lineVoltageRms = 10e3;
            lineCurrentRms = 2.4e6/(sqrt(3)*lineVoltageRms);
            apparentPower = sqrt(3)*lineVoltageRms*lineCurrentRms;

            testCase.verifyEqual(lineCurrentRms,138.564064605510,AbsTol=1e-9);
            testCase.verifyLessThanOrEqual(2.4e6,1.02*apparentPower);
        end

        function testControllerUsesPhaseVoltageForControlAndPower(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            controllerFile = fullfile(repoRoot,'controllers', ...
                'MPC_PR_DAB_Controller_v003_acdiag_v001.m');
            controllerText = fileread(controllerFile);

            testCase.verifyTrue(contains(controllerText, ...
                '[eaVll,ebVll,ecVll,vllClosure]'));
            testCase.verifyTrue(contains(controllerText, ...
                'pGridMeasuredRaw = pGridTrue;'));
            testCase.verifyTrue(contains(controllerText, ...
                'current_ref_abc(ea,eb,ec,pGridToMmc,Imax)'));
            testCase.verifyTrue(contains(controllerText, ...
                'pGridPseudoRaw = eaLegacy*iA + ebLegacy*iB + ecLegacy*iC;'));
        end

        function testRecordedCasesMeetPhysicalPowerChecks(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            summaryFile = fullfile(repoRoot,'results', ...
                'physical_baseline_v003','ac_semantics', ...
                'ac_semantics_summary.csv');
            summary = readtable(summaryFile,TextType='string');
            fixed = summary(summary.ac_voltage_mode >= 1,:);

            blockTolerance = max(0.02*abs(fixed.Pgrid_block_W),20e3);
            clarkeTolerance = max(0.005*abs(fixed.Pgrid_true_W),5e3);

            testCase.verifyTrue(all(fixed.power_bound_pass));
            testCase.verifyLessThanOrEqual( ...
                abs(fixed.Pgrid_true_W-fixed.Pgrid_block_W),blockTolerance);
            testCase.verifyLessThanOrEqual( ...
                abs(fixed.Pgrid_true_W-fixed.Pgrid_clarke_W),clarkeTolerance);
            testCase.verifyLessThan(max(abs(fixed.Vll_rms_V-10e3)),10.0);
            testCase.verifyLessThan( ...
                max(abs(fixed.Vphase_rms_V-10e3/sqrt(3))),10.0);
            testCase.verifyLessThan(max(abs(fixed.vll_closure_rms_V)),1e-6);
            testCase.verifyLessThan(max(abs(fixed.phase_zero_sum_rms_V)),1e-6);
        end

        function testVllConversionMatchesPhaseToGroundCrossCheck(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            summaryFile = fullfile(repoRoot,'results', ...
                'physical_baseline_v003','ac_semantics', ...
                'ac_semantics_summary.csv');
            summary = readtable(summaryFile,TextType='string');
            a2 = summary(summary.case_id == "A2_vll_conversion_v001",:);
            a3 = summary(summary.case_id == "A3_phase_to_ground_v001",:);

            compared = {'Pgrid_true_W','Qgrid_true_var','Pgrid_clarke_W', ...
                'iRefA_rms_A','iRefB_rms_A','iRefC_rms_A', ...
                'iA_rms_A','iB_rms_A','iC_rms_A', ...
                'FBSM_energy_drift_J','arm_raw_peak_A'};
            a2Values = a2{1,compared};
            a3Values = a3{1,compared};
            scale = max(abs(a3Values),1.0);

            testCase.verifyLessThan(max(abs(a2Values-a3Values)./scale),1e-9);
        end
    end
end
