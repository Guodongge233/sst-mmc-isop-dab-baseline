classdef test_v003_e4_eps_allocator < matlab.unittest.TestCase
    % Tests for the isolated fixed-phi E4 modulation allocator.

    properties
        RepoRoot
    end

    methods (TestClassSetup)
        function addRepository(testCase)
            testCase.RepoRoot = fileparts(fileparts(mfilename('fullpath')));
            addpath(genpath(testCase.RepoRoot));
        end
    end

    methods (Test)
        function s6Module4SelectsFixedPhiDeltaTwo(testCase)
            fixture = readtable(fullfile(testCase.RepoRoot,'tests', ...
                'fixtures','v003_dab_coupled_checkpoint_fixture.csv'), ...
                'TextType','string');
            row = fixture(fixture.fixture_id == "s6_module4_level3" & ...
                fixture.event_role == "decision",:);
            testCase.verifyEqual(height(row),1);
            [delta,peakPrimary,peakSecondary,pPrimary,pSecondary, ...
                basePeakPrimary,basePeakSecondary,basePrimary, ...
                baseSecondary,baseViolation,feasibleCount,unresolved] = ...
                v003_dab_e4_fixed_phi_allocator_codegen(row.time_s,4, ...
                row.IdcL_A,row.Isec_A,row.Vpri_V,row.Vlv_V,2,0,3, ...
                1,0,0,20.0e3);
            testCase.verifyEqual(delta,2);
            testCase.verifyEqual(baseViolation,1);
            testCase.verifyEqual(feasibleCount,2);
            testCase.verifyEqual(unresolved,0);
            testCase.verifyEqual(basePeakPrimary,291.916721445512, ...
                'AbsTol',1.0e-9);
            testCase.verifyEqual(basePeakSecondary,286.133613343971, ...
                'AbsTol',1.0e-9);
            testCase.verifyEqual(peakPrimary,226.964564915591, ...
                'AbsTol',1.0e-9);
            testCase.verifyEqual(peakSecondary,220.969111684015, ...
                'AbsTol',1.0e-9);
            testCase.verifyEqual(basePrimary,141909.646301030, ...
                'AbsTol',1.0e-6);
            testCase.verifyEqual(baseSecondary,141186.316271154, ...
                'AbsTol',1.0e-6);
            testCase.verifyEqual(pPrimary,139003.524151425, ...
                'AbsTol',1.0e-6);
            testCase.verifyEqual(pSecondary,138495.301257419, ...
                'AbsTol',1.0e-6);
        end

        function healthyRandomStatesAreSpsBitEquivalent(testCase)
            rng(418,'twister');
            for trial = 1:40
                t = (80000+randi([0 300000]))*1.0e-6;
                phiLevel = zeros(1,24);
                delta = zeros(1,24);
                for module = 1:24
                    [delta(module),~,~,~,~,~,~,~,~,violation,~, ...
                        unresolved] = ...
                        v003_dab_e4_fixed_phi_allocator_codegen( ...
                        t,module,2.0*randn,2.0*randn,833.0,800.0, ...
                        phiLevel(module),0,phiLevel(module),1,0,0,20.0e3);
                    testCase.verifyEqual(violation,0);
                    testCase.verifyEqual(unresolved,0);
                end
                testCase.verifyEqual(delta,zeros(1,24));
                phiGate = randi([0 3],1,24)*(2.0*pi/50.0);
                [e1,e2,e3,e4] = dab_eps_gates(t,20.0e3,phiGate, ...
                    delta,0,1.0e-6,50);
                [s1,s2,s3,s4] = sps_reference_gates( ...
                    t,phiGate,0,1.0e-6,50);
                testCase.verifyEqual([e1;e2;e3;e4],[s1;s2;s3;s4]);
            end
        end

        function noFeasibleDeltaReturnsOriginalSps(testCase)
            [delta,peakPrimary,peakSecondary,pPrimary,pSecondary, ...
                basePeakPrimary,basePeakSecondary,basePrimary, ...
                baseSecondary,baseViolation,feasibleCount,unresolved] = ...
                v003_dab_e4_fixed_phi_allocator_codegen(0.30,7, ...
                400.0,420.0,833.0,800.0,2,8,3,1,0,0,20.0e3);
            testCase.verifyEqual(baseViolation,1);
            testCase.verifyEqual(feasibleCount,0);
            testCase.verifyEqual(unresolved,1);
            testCase.verifyEqual(delta,0);
            testCase.verifyEqual(peakPrimary,basePeakPrimary);
            testCase.verifyEqual(peakSecondary,basePeakSecondary);
            testCase.verifyEqual(pPrimary,basePrimary);
            testCase.verifyEqual(pSecondary,baseSecondary);
        end

        function epsWaveformsHaveZeroVoltSeconds(testCase)
            for delta = 0:2:24
                primary = zeros(50,1);
                secondary = zeros(50,1);
                for slot = 0:49
                    [primary(slot+1),secondary(slot+1)] = ...
                        v003_dab_eps_bridge_state(slot,3,delta,50);
                end
                testCase.verifyEqual(sum(primary),0);
                testCase.verifyEqual(sum(secondary),0);
            end
        end

        function caseAndProductionRemainIsolated(testCase)
            caseConfig = v003_ac2_minimal_cases( ...
                'E4_ac2_eps_allocator_0p52s_520uF_fixed_forecast');
            s6Config = v003_ac2_minimal_cases( ...
                'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast');
            plant = v003_e4_eps_allocator_plant();
            production = v003_ac2_energy_trajectory_plant();
            testCase.verifyEqual(caseConfig.stopTime_s,0.52);
            testCase.verifyEqual(caseConfig.C2_F,520.0e-6);
            testCase.verifyEqual(caseConfig.candidateVariant, ...
                'e4_eps_allocator');
            testCase.verifyEqual(rmfield(caseConfig, ...
                {'id','label','candidateVariant'}),rmfield(s6Config, ...
                {'id','label','candidateVariant'}));
            testCase.verifyNotEqual(plant.modelFile,production.modelFile);
            testCase.verifyNotEqual(plant.controllerFile, ...
                production.controllerFile);
            testCase.verifyLessThanOrEqual(strlength(string(plant.modelName)),58);

            e4 = normalize_newlines(fileread(plant.controllerFile));
            s6 = normalize_newlines(fileread(production.controllerFile));
            testCase.verifyFalse(contains(s6, ...
                'v003_dab_e4_fixed_phi_allocator_codegen'));
            testCase.verifyTrue(contains(e4, ...
                'v003_dab_e4_fixed_phi_allocator_codegen'));
            testCase.verifyEqual(extract_dbg_contract(e4), ...
                extract_dbg_contract(s6));
            testCase.verifyEqual(extract_outer_sps_plan(e4), ...
                extract_outer_sps_plan(s6));
            testCase.verifyFalse(contains(s6,'epsUpdateCursor'));
        end
    end
end

function [g1,g2,g3,g4] = sps_reference_gates( ...
    t,phi,secondaryShift,gateTimeStep,samplesPerPeriod)
N = 24;
fs = 20.0e3;
g1 = zeros(1,N); g2 = zeros(1,N);
g3 = zeros(1,N); g4 = zeros(1,N);
sampleIndex = floor(t/gateTimeStep+0.25);
phiQuantum = 2.0*pi*fs*gateTimeStep;
secondaryOffset = round(secondaryShift*samplesPerPeriod);
for module = 1:N
    carrierOffset = round((module-1)*samplesPerPeriod/N);
    primarySlot = sampleIndex+carrierOffset;
    shiftSamples = round(phi(module)/phiQuantum)-secondaryOffset;
    primaryState = square_state(primarySlot,samplesPerPeriod);
    secondaryState = square_state(primarySlot-shiftSamples, ...
        samplesPerPeriod);
    g1(module) = double(primaryState > 0);
    g2(module) = double(primaryState < 0);
    g3(module) = double(secondaryState > 0);
    g4(module) = double(secondaryState < 0);
end
end

function state = square_state(sampleIndex,sampleCount)
state = 1.0;
if mod(sampleIndex,sampleCount) >= sampleCount/2
    state = -1.0;
end
end

function value = normalize_newlines(value)
value = strrep(value,[char(13) newline],newline);
end

function block = extract_dbg_contract(source)
match = regexp(source,'DBG\(1\)\s*=.*?DBG\(256\)[^\n]*', ...
    'match','once');
assert(~isempty(match),'V003:E4Test:DbgBlock','DBG block was not found.');
block = match;
end

function block = extract_outer_sps_plan(source)
startToken = '        levelStep = 1.0+0.0*dphiBase;';
endToken = '        phiNext = phiBest;';
startIndex = strfind(source,startToken);
endIndex = strfind(source,endToken);
assert(isscalar(startIndex) && isscalar(endIndex), ...
    'V003:E4Test:OuterPlan','Outer SPS planning block was not unique.');
block = source(startIndex:endIndex+strlength(endToken)-1);
end
