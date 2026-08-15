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
    0.0,0.0,25.0/24.0,13.225347e-6,dab_series_resistance(), ...
    20.0e3,0,50,1.0e-6,0);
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
    0.0,0.0,25.0/24.0,13.225347e-6,dab_series_resistance(), ...
    20.0e3,0,50,1.0e-6,0);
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
R = dab_series_resistance();
[primary,secondary,latchDelay,horizon,candidatePrimary, ...
    candidateSecondary,primaryTerminal,secondaryTerminal] = ...
    v003_dab_state_current_peak_core(37.0,42.0,vp,vlv,0.0, ...
    phiQuantum,nps,L,R,fs,17,50,dt,0);
[primaryBrute,secondaryBrute,primaryTerminalBrute, ...
    secondaryTerminalBrute] = brute_force_peak(37.0,42.0, ...
    vp,vlv,0.0,phiQuantum,nps,L,R,fs,17,50,dt,0, ...
    latchDelay,horizon);
testCase.verifyEqual(primary,primaryBrute,'AbsTol',1e-10);
testCase.verifyEqual(secondary,secondaryBrute,'AbsTol',1e-10);
testCase.verifyEqual(latchDelay,33.0);
testCase.verifyEqual(horizon,83.0);
testCase.verifyLessThanOrEqual(candidatePrimary,primary);
testCase.verifyLessThanOrEqual(candidateSecondary,secondary);
testCase.verifyEqual(primaryTerminal,primaryTerminalBrute,'AbsTol',1e-10);
testCase.verifyEqual(secondaryTerminal,secondaryTerminalBrute,'AbsTol',1e-10);
end

function testPhysicalResistanceMakesRecoveryActionSensitive(testCase)
R = dab_series_resistance();
[~,~,~,~,~,~,primaryTerminal] = ...
    v003_dab_state_current_peak_core(120.0,125.0,833.0,799.68, ...
    0.0,0.0,25.0/24.0,13.225347e-6,R,20.0e3,0,50,1.0e-6,0);
expected = 120.0*exp(-R*50.0e-6/13.225347e-6);
testCase.verifyEqual(primaryTerminal,expected,'RelTol',1e-12);
testCase.verifyLessThan(primaryTerminal,120.0);
end

function testAggregateViolationCannotBeHiddenByWorstModule(testCase)
N = 24;
primaryA = 100.0*ones(1,N);
secondaryA = 100.0*ones(1,N);
primaryA(1) = 400.0;
primaryB = primaryA;
primaryB(2) = 330.0;
terminal = 80.0*ones(1,N);
cPri = 720.0e-6;
wNominal = 0.5*cPri*(20000.0/N)^2*ones(1,N);
[hardA,aggregateA,recoveryA,vpriA,vpriAggregateA] = ...
    v003_dab_candidate_safety_core(primaryA,secondaryA,terminal, ...
    terminal,wNominal,cPri,20000.0/N,N);
[hardB,aggregateB,recoveryB,vpriB,vpriAggregateB] = ...
    v003_dab_candidate_safety_core(primaryB,secondaryA,terminal, ...
    terminal,wNominal,cPri,20000.0/N,N);

testCase.verifyEqual(hardA,hardB,'AbsTol',1e-12);
testCase.verifyGreaterThan(aggregateB,aggregateA);
testCase.verifyFalse(v003_dab_candidate_is_better( ...
    hardB,aggregateB,vpriB,vpriAggregateB,recoveryB,0.0, ...
    hardA,aggregateA,vpriA,vpriAggregateA,recoveryA,10.0));
testCase.verifyTrue(v003_dab_candidate_is_better( ...
    hardA,aggregateA,vpriA,vpriAggregateA,recoveryA,10.0, ...
    hardB,aggregateB,vpriB,vpriAggregateB,recoveryB,0.0));
end

function testPredictedVpriHardBoundPrecedesSoftCost(testCase)
N = 24;
peak = 100.0*ones(1,N);
terminal = 80.0*ones(1,N);
cPri = 720.0e-6;
vNominal = 20000.0/N;
wSafe = 0.5*cPri*vNominal^2*ones(1,N);
wUnsafe = wSafe;
wUnsafe(2) = 0.5*cPri*(0.65*vNominal)^2;
[hSafe,aSafe,rSafe,vSafe,vaSafe] = ...
    v003_dab_candidate_safety_core(peak,peak,terminal,terminal, ...
    wSafe,cPri,vNominal,N);
[hUnsafe,aUnsafe,rUnsafe,vUnsafe,vaUnsafe] = ...
    v003_dab_candidate_safety_core(peak,peak,terminal,terminal, ...
    wUnsafe,cPri,vNominal,N);

testCase.verifyEqual(vSafe,0.0,'AbsTol',1e-12);
testCase.verifyGreaterThan(vUnsafe,0.0);
testCase.verifyTrue(v003_dab_candidate_is_better( ...
    hSafe,aSafe,vSafe,vaSafe,rSafe,100.0, ...
    hUnsafe,aUnsafe,vUnsafe,vaUnsafe,rUnsafe,0.0));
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
    'v003_dab_candidate_safety_core'));
testCase.verifyTrue(contains(source, ...
    'v003_dab_candidate_is_better'));
testCase.verifyTrue(contains(source,'RdabSeriesEq ='));
end

function [primaryPeak,secondaryPeak,primaryTerminal,secondaryTerminal] = ...
    brute_force_peak( ...
    iPrimary,iSecondary,vp,vlv,phiActive,phiCandidate,nps,L,R,fs, ...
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
    appliedVoltage = primaryState*vp-secondaryState*nps*vlv;
    iBefore = iPrimary;
    if R > 0.0
        decay = exp(-R*dt/L);
        iPrimary = decay*iPrimary+(1.0-decay)*appliedVoltage/R;
    else
        iPrimary = iPrimary+dt*appliedVoltage/L;
    end
    delta = iPrimary-iBefore;
    iSecondary = iSecondary+nps*delta;
    primaryPeak = max(primaryPeak,abs(iPrimary));
    secondaryPeak = max(secondaryPeak,abs(iSecondary));
end
primaryTerminal = abs(iPrimary);
secondaryTerminal = abs(iSecondary);
end

function state = bridge_state(slot,periodSteps)
slot = mod(slot,periodSteps);
if slot < ceil(periodSteps/2)
    state = 1.0;
else
    state = -1.0;
end
end

function resistance = dab_series_resistance()
nps = 25.0/24.0;
resistance = (5.0e-3+2.0e-3)+nps*nps*(4.8e-3+2.0e-3);
end
