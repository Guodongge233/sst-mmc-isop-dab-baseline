function tests = test_v003_no_mvdc_cap_current_guard
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
testCase.TestData.repoRoot = repoRoot;
end

function testRecordedPeakCandidateSelectsBrakingPair(testCase)
N = 22;
vUpperModule = 13277.335839204/12.0;
vLowerModule = 6650.568747762/6.0;
prefixUpper = (0:N)*vUpperModule;
prefixLower = (0:N)*vLowerModule;
iUpper = 1182.9;
iLower = 1137.2;
iLine = -46.271137;
iCirc = 0.5*(iUpper+iLower);

[nUpper,nLower,safetyViolation,rawPeak] = ...
    v003_phase_arm_pair_candidate_core(int32(12),int32(6), ...
    15371.471357/vUpperModule,4547.257499/vLowerModule, ...
    prefixUpper,prefixLower,24246.166192,24333.547269,970.0, ...
    iUpper,iLower,N,19969.645043,1.0e-6,-5283.841688, ...
    iLine,-43.575558,19.868,13.0e-3,0.25,1097.0,1.0, ...
    0.5*(4547.257499-15371.471357),iCirc,4.0e-6);

testCase.verifyEqual(double(nUpper+nLower),19.0);
testCase.verifyEqual(safetyViolation,0.0,'AbsTol',1e-9);
testCase.verifyLessThan(rawPeak,0.98*1200.0);
end

function testNormalCurrentPreservesCostDrivenCandidateSet(testCase)
N = 22;
vModule = 1097.0;
prefix = (0:N)*vModule;
[nUpper,nLower,safetyViolation,rawPeak] = ...
    v003_phase_arm_pair_candidate_core(int32(9),int32(9),9.2,9.1, ...
    prefix,prefix,22e3,22e3,900.0,120.0,80.0,N,20.0e3,1.0e-6, ...
    2.0e3,-40.0,-42.0,0.0,13.0e-3,0.25,1097.0,1.0, ...
    -50.0,100.0,4.0e-6);

testCase.verifyLessThanOrEqual(abs(double(nUpper)-9.0),1.0);
testCase.verifyLessThanOrEqual(abs(double(nLower)-9.0),1.0);
testCase.verifyEqual(safetyViolation,0.0,'AbsTol',1e-9);
testCase.verifyLessThan(rawPeak,960.0);
end

function testGuardUsesHardLimitMarginRatherThanNormalOperatingClamp(testCase)
coreFile = fullfile(testCase.TestData.repoRoot,'controllers', ...
    'v003_phase_arm_pair_candidate_core.m');
source = fileread(coreFile);
testCase.verifyTrue(contains(source, ...
    'armCurrentGuard = 0.98*armCurrentHardLimit;'));
testCase.verifyFalse(contains(source, ...
    'armCurrentGuard = 0.80*armCurrentHardLimit;'));
end

function testArmEnergyHardConstraintActsAtFinalInsertionLayer(testCase)
N = 22;
vModule = 1097.0;
prefix = (0:N)*vModule;
armNominal = N*0.5*1.8e-3*vModule^2;
armLow = 0.90^2*armNominal;
[nUpper,nLower,safetyViolation,~,energyViolation] = ...
    v003_phase_arm_pair_candidate_core(int32(9),int32(9),9.0,9.0, ...
    prefix,prefix,armLow-50.0,armNominal,900.0,100.0,-100.0, ...
    N,20.0e3,1.0e-6,0.0,-200.0,-200.0,0.0,8.299e-3,1.0, ...
    vModule,1.0,0.0,0.0,4.0e-6);

testCase.verifyEqual(safetyViolation,0.0,'AbsTol',1e-9);
testCase.verifyEqual(energyViolation,0.0,'AbsTol',1e-9);
testCase.verifyGreaterThan(double(nUpper),double(nLower));
end

function testControllerKeepsOriginalPostStartupEnergyBandwidth(testCase)
controllerFile = fullfile(testCase.TestData.repoRoot,'controllers', ...
    'SST_Controller_v003_repaired.m');
text = fileread(controllerFile);
testCase.verifyTrue(contains(text, ...
    'startup_slew_absolute_circulating_reference'));
testCase.verifyTrue(contains(text,'referenceHold = target;'));
end
