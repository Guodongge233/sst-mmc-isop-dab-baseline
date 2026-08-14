function tests = test_v003_dab_state_current_guard
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
testCase.TestData.repoRoot = repoRoot;
end

function testMatchedZeroPhaseHasZeroPredictedCurrent(testCase)
[primary,secondary,latchDelay,horizon,candidatePrimary,candidateSecondary] = ...
    v003_dab_state_current_peak_core(0.0,0.0,833.0,799.68, ...
    0.0,0.0,25.0/24.0,13.225347e-6,20.0e3,0,50,1.0e-6,0);
testCase.verifyEqual(primary,0.0,'AbsTol',1e-9);
testCase.verifyEqual(secondary,0.0,'AbsTol',1e-9);
testCase.verifyEqual(latchDelay,0.0,'AbsTol',1e-9);
testCase.verifyEqual(horizon,50.0,'AbsTol',1e-9);
testCase.verifyEqual(candidatePrimary,0.0,'AbsTol',1e-9);
testCase.verifyEqual(candidateSecondary,0.0,'AbsTol',1e-9);
end

function testMeasuredCurrentStateCannotDisappearFromCandidate(testCase)
[primary,secondary] = ...
    v003_dab_state_current_peak_core(120.0,125.0,833.0,799.68, ...
    0.0,0.0,25.0/24.0,13.225347e-6,20.0e3,0,50,1.0e-6,0);
testCase.verifyEqual(primary,120.0,'AbsTol',1e-9);
testCase.verifyEqual(secondary,125.0,'AbsTol',1e-9);
end

function testEventIntegratorMatchesBruteForcePlantGrid(testCase)
fs = 20.0e3;
dt = 1.0e-6;
phiQuantum = 2.0*pi*fs*dt;
vp = 833.0;
nps = 25.0/24.0;
vlv = 800.0;
L = 13.225347e-6;
[primary,secondary,latchDelay,horizon,candidatePrimary, ...
    candidateSecondary] = ...
    v003_dab_state_current_peak_core(37.0,42.0,vp,vlv,0.0, ...
    phiQuantum,nps,L,fs,17,50,dt,0);
[primaryBrute,secondaryBrute] = brute_force_peak(37.0,42.0, ...
    vp,vlv,0.0,phiQuantum,nps,L,fs,17,50,dt,0, ...
    latchDelay,horizon);
testCase.verifyEqual(primary,primaryBrute,'AbsTol',1e-10);
testCase.verifyEqual(secondary,secondaryBrute,'AbsTol',1e-10);
testCase.verifyEqual(latchDelay,33.0);
testCase.verifyEqual(horizon,83.0);
testCase.verifyLessThanOrEqual(candidatePrimary,primary);
testCase.verifyLessThanOrEqual(candidateSecondary,secondary);
end

function testProductionMpcUsesBothMeasuredInductorCurrents(testCase)
controllerFile = fullfile(testCase.TestData.repoRoot,'controllers', ...
    'SST_Controller_v003_repaired.m');
source = fileread(controllerFile);
testCase.verifyTrue(contains(source, ...
    'v003_dab_state_current_peak_core'));
testCase.verifyTrue(contains(source,'iLv(j),iSecLv(j),vp(j),vLv'));
testCase.verifyTrue(contains(source,'carrierSlotNow'));
testCase.verifyTrue(contains(source, ...
    'currentHard < bestCurrentHard-1.0e-9'));
testCase.verifyTrue(contains(source, ...
    'currentRecovery < bestCurrentRecovery-1.0e-9'));
end

function [primaryPeak,secondaryPeak] = brute_force_peak( ...
    iPrimary,iSecondary,vp,vlv,phiActive,phiCandidate,nps,L,fs, ...
    slotNow,periodSteps,dt,secondaryOffset,latchDelay,horizon)
phiQuantum = 2*pi*fs*dt;
activeShift = round(phiActive/phiQuantum)-secondaryOffset;
candidateShift = round(phiCandidate/phiQuantum)-secondaryOffset;
primaryPeak = abs(iPrimary);
secondaryPeak = abs(iSecondary);
for step = 0:(horizon-1)
    if step < latchDelay
        shift = activeShift;
    else
        shift = candidateShift;
    end
    primaryState = bridge_state(slotNow+step,periodSteps);
    secondaryState = bridge_state(slotNow+step-shift,periodSteps);
    delta = dt*(primaryState*vp-secondaryState*nps*vlv)/L;
    iPrimary = iPrimary+delta;
    iSecondary = iSecondary+nps*delta;
    primaryPeak = max(primaryPeak,abs(iPrimary));
    secondaryPeak = max(secondaryPeak,abs(iSecondary));
end
end

function state = bridge_state(slot,periodSteps)
slot = mod(slot,periodSteps);
if slot < ceil(periodSteps/2)
    state = 1.0;
else
    state = -1.0;
end
end
