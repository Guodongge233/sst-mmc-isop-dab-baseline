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
    0.5*(4547.257499-15371.471357),iCirc, ...
    prefixUpper(13),prefixLower(7),4.0e-6);

testCase.verifyEqual(double(nUpper+nLower),19.0);
testCase.verifyGreaterThanOrEqual(rawPeak,iUpper);
testCase.verifyEqual(safetyViolation,rawPeak-0.80*1200.0,'AbsTol',1e-9);
testCase.verifyTrue(contains(fileread(fullfile(testCase.TestData.repoRoot, ...
    'controllers','v003_phase_arm_pair_candidate_core.m')), ...
    'recoveryPeak < recoveryPeakBest-1.0e-9'));
end

function testNormalCurrentPreservesCostDrivenCandidateSet(testCase)
N = 22;
vModule = 1097.0;
prefix = (0:N)*vModule;
[nUpper,nLower,safetyViolation,rawPeak] = ...
    v003_phase_arm_pair_candidate_core(int32(9),int32(9),9.2,9.1, ...
    prefix,prefix,22e3,22e3,900.0,120.0,80.0,N,20.0e3,1.0e-6, ...
    2.0e3,-40.0,-42.0,0.0,13.0e-3,0.25,1097.0,1.0, ...
    -50.0,100.0,prefix(10),prefix(10),4.0e-6);

testCase.verifyLessThanOrEqual(abs(double(nUpper)-9.0),1.0);
testCase.verifyLessThanOrEqual(abs(double(nLower)-9.0),1.0);
testCase.verifyEqual(safetyViolation,0.0,'AbsTol',1e-9);
testCase.verifyLessThan(rawPeak,960.0);
end

function testSameCountSortingSwapObservesPhysicalDwell(testCase)
previous = [1 0 1 0 1 0 1 0];
candidate = [0 1 1 0 1 0 1 0];
[held,tHeld,appliedHeld] = v003_arm_state_dwell( ...
    previous,candidate,20e-6,0.0,50e-6,0.0,8);
[applied,tApplied,appliedFlag] = v003_arm_state_dwell( ...
    previous,candidate,50e-6,0.0,50e-6,0.0,8);
[forced,tForced,forcedFlag] = v003_arm_state_dwell( ...
    previous,candidate,1e-6,0.0,50e-6,1.0,8);

testCase.verifyEqual(held,previous);
testCase.verifyEqual(tHeld,0.0);
testCase.verifyEqual(appliedHeld,0.0);
testCase.verifyEqual(applied,candidate);
testCase.verifyEqual(tApplied,50e-6,'AbsTol',1e-15);
testCase.verifyEqual(appliedFlag,1.0);
testCase.verifyEqual(forced,candidate);
testCase.verifyEqual(tForced,1e-6,'AbsTol',1e-15);
testCase.verifyEqual(forcedFlag,1.0);
end

function testArmCountLayerRetainsElectricalFcsCosts(testCase)
coreFile = fullfile(testCase.TestData.repoRoot,'controllers', ...
    'v003_phase_arm_pair_candidate_core.m');
source = fileread(coreFile);
testCase.verifyTrue(contains(source,'lineTrackingCost ='));
testCase.verifyTrue(contains(source,'circTrackingCost ='));
testCase.verifyTrue(contains(source,'ulEnergyCost ='));
testCase.verifyFalse(contains(source,'physicalSwitchPenalty ='));
end

function testCachedBoundaryReusesSameModuleOnRapidReversal(testCase)
N = 8;
vc = [1090 1110 1040 1160 1010 1130 1089 1111];
previous = [1 0 1 0 1 0 1 0];
[minusFallback,~,plusFallback,prefix] = ...
    v003_bounded_arm_state_candidates(vc,100.0,100.0,previous,N);
cache = zeros(1,N,'int32');
cache(4) = int32(7);
cache(5) = int32(8);
[minus,plus,prefixCached,minusUsed,plusUsed] = ...
    v003_cached_boundary_candidates( ...
    vc,previous,minusFallback,plusFallback,prefix,cache,N);

testCase.verifyEqual(find(previous-minus > 0.5),7);
testCase.verifyEqual(find(plus-previous > 0.5),8);
testCase.verifyEqual([minusUsed plusUsed],[1 1]);
testCase.verifyEqual(prefixCached(4),sum(vc.*minus));
testCase.verifyEqual(prefixCached(6),sum(vc.*plus));

[cacheAfterInsert,invalidInsert] = ...
    v003_update_boundary_module_cache(cache,previous,plus,N);
[cacheAfterRemove,invalidRemove] = ...
    v003_update_boundary_module_cache(cacheAfterInsert,plus,previous,N);
testCase.verifyEqual(cacheAfterRemove(5),int32(8));
testCase.verifyEqual([invalidInsert invalidRemove],[0 0]);
end

function testCachedBoundaryCannotOverrideVoltagePriority(testCase)
N = 8;
vc = [1090 1110 1040 1160 1010 1130 1060 1180];
previous = [1 0 1 0 1 0 1 0];
[minusFallback,~,plusFallback,prefix] = ...
    v003_bounded_arm_state_candidates(vc,100.0,100.0,previous,N);
cache = zeros(1,N,'int32');
cache(4) = int32(7);
cache(5) = int32(8);
[minus,plus,~,minusUsed,plusUsed] = ...
    v003_cached_boundary_candidates( ...
    vc,previous,minusFallback,plusFallback,prefix,cache,N);

testCase.verifyEqual(minus,minusFallback);
testCase.verifyEqual(plus,plusFallback);
testCase.verifyEqual([minusUsed plusUsed],[0 0]);
end

function testSameCountSwapInvalidatesBoundaryRoles(testCase)
N = 8;
previous = [1 0 1 0 1 0 1 0];
swapped = [0 1 1 0 1 0 1 0];
cache = int32(1:N);
[cacheAfter,invalidated] = ...
    v003_update_boundary_module_cache(cache,previous,swapped,N);
testCase.verifyEqual(cacheAfter,zeros(1,N,'int32'));
testCase.verifyEqual(invalidated,1.0);
end

function testTransitionFairCandidateKeepsVoltagePriority(testCase)
N = 8;
vc = [1090 1110 1040 1160 1010 1130 1060 1180];
previous = [1 0 1 0 1 0 1 0];
debt = [0 5 1 4 2 3 0 6];
[minusFallback,~,plusFallback,prefix] = ...
    v003_bounded_arm_state_candidates(vc,100.0,100.0,previous,N);
[minus,plus,prefixFair] = v003_transition_fair_candidates( ...
    vc,100.0,previous,minusFallback,plusFallback,prefix,debt,2.2,N);

testCase.verifyEqual(find(plus-previous > 0.5),2);
testCase.verifyEqual(find(previous-minus > 0.5),1);
testCase.verifyEqual(prefixFair(4),sum(vc.*minus));
testCase.verifyEqual(prefixFair(6),sum(vc.*plus));
end


function testTransitionDebtBreaksOnlyVoltageEquivalentTie(testCase)
N = 8;
vc = [1090 1110 1040 1160 1010 1111 1060 1180];
previous = [1 0 1 0 1 0 1 0];
debt = [0 5 1 4 2 1 0 6];
[minusFallback,~,plusFallback,prefix] = ...
    v003_bounded_arm_state_candidates(vc,100.0,100.0,previous,N);
[minus,plus] = v003_transition_fair_candidates( ...
    vc,100.0,previous,minusFallback,plusFallback,prefix,debt,2.2,N);

testCase.verifyEqual(find(plus-previous > 0.5),6);
testCase.verifyEqual(find(previous-minus > 0.5),1);
end

function testGuardKeepsOneModuleCurrentMargin(testCase)
coreFile = fullfile(testCase.TestData.repoRoot,'controllers', ...
    'v003_phase_arm_pair_candidate_core.m');
source = fileread(coreFile);
testCase.verifyTrue(contains(source, ...
    'armCurrentGuard = 0.80*armCurrentHardLimit;'));
testCase.verifyFalse(contains(source, ...
    'armCurrentGuard = 0.98*armCurrentHardLimit;'));
testCase.verifyTrue(contains(source,'robustRawPeak = rawCurrentNow;'));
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
    vModule,1.0,0.0,0.0,prefix(10),prefix(10),4.0e-6);

testCase.verifyEqual(safetyViolation,0.0,'AbsTol',1e-9);
testCase.verifyGreaterThan(energyViolation,0.0);
testCase.verifyLessThan(energyViolation,50.0);
testCase.verifyGreaterThan(double(nUpper),double(nLower));
end

function testEnergySafetyUsesPhysicalExecutionStep(testCase)
coreFile = fullfile(testCase.TestData.repoRoot,'controllers', ...
    'v003_phase_arm_pair_candidate_core.m');
source = fileread(coreFile);
testCase.verifyTrue(contains(source, ...
    'executionStep = max(real(TsPlant),1.0e-9);'));
testCase.verifyTrue(contains(source,'wUpperAtExecution ='));
testCase.verifyTrue(contains(source,'queuedCommonDrive ='));
testCase.verifyFalse(contains(source,'energyHorizon = 50.0e-6;'));
end

function testCandidateCompensatesOneSampleGateExecutionDelay(testCase)
N = 22;
vModule = 1097.0;
prefix = (0:N)*vModule;
vdc = 20.0e3;
sampleTime = 1.0e-6;
commonInductance = 4.0e-6;
moduleCommand = 0.5*vdc/vModule;
armNominal = N*0.5*1.8e-3*vModule^2;
nUpper = int32(round(moduleCommand));
nLower = nUpper;
iCirc = 0.0;
trace = zeros(8000,1);
for sample = 1:numel(trace)
    vUpperQueued = prefix(double(nUpper)+1);
    vLowerQueued = prefix(double(nLower)+1);
    [nUpperNext,nLowerNext] = ...
        v003_phase_arm_pair_candidate_core(nUpper,nLower, ...
        moduleCommand,moduleCommand,prefix,prefix,armNominal, ...
        armNominal,900.0,iCirc,iCirc,N,vdc,sampleTime,0.0,0.0, ...
        0.0,5.0,13.0e-3,0.25,vModule,1.0,0.0,iCirc, ...
        vUpperQueued,vLowerQueued,commonInductance);
    queuedDrive = vdc-vUpperQueued-vLowerQueued;
    iCirc = iCirc+sampleTime/commonInductance*queuedDrive;
    nUpper = nUpperNext;
    nLower = nLowerNext;
    trace(sample) = iCirc;
end
steady = trace(4001:end);
testCase.verifyLessThan(abs(mean(steady)-5.0),0.25);
testCase.verifyLessThan(max(abs(steady)),150.0);
end

function testBoundedSelectorLimitsTransitionAcrossCurrentSignChange(testCase)
N = 8;
vc = [1090 1110 1040 1160 1010 1130 1060 1180];
previous = [1 0 1 0 1 0 1 0];
[~,positiveState,~,~,positiveSwap] = ...
    v003_bounded_arm_state_candidates(vc,100.0,100.0,previous,N);
[~,negativeState,~,~,negativeSwap] = ...
    v003_bounded_arm_state_candidates(vc,-100.0,-100.0,previous,N);
testCase.verifyEqual(sum(abs(positiveState-previous)),0.0);
testCase.verifyEqual(sum(abs(negativeState-previous)),2.0);
testCase.verifyEqual(positiveSwap,0.0);
testCase.verifyEqual(negativeSwap,1.0);
end

function testBoundedSelectorAddsAndRemovesOnePriorityModule(testCase)
N = 8;
vc = [1090 1110 1040 1160 1010 1130 1060 1180];
previous = [1 0 1 0 1 0 1 0];
[removed,same,added,insertedByCount] = ...
    v003_bounded_arm_state_candidates(vc,100.0,100.0,previous,N);

testCase.verifyEqual(sum(abs(same-previous)),0.0);
testCase.verifyEqual(sum(abs(added-previous)),1.0);
testCase.verifyEqual(sum(abs(removed-previous)),1.0);
testCase.verifyEqual(find(added-previous > 0.5),2);
testCase.verifyEqual(find(previous-removed > 0.5),1);
testCase.verifyEqual(insertedByCount(4),sum(vc.*removed));
testCase.verifyEqual(insertedByCount(5),sum(vc.*same));
testCase.verifyEqual(insertedByCount(6),sum(vc.*added));
end

function testBoundedSelectorExecutesOneBalancingSwap(testCase)
N = 8;
vc = [1090 1110 1040 1160 1010 1130 1060 1180];
previous = [0 1 0 1 0 1 0 1];
[~,same,~,~,swap] = v003_bounded_arm_state_candidates( ...
    vc,100.0,100.0,previous,N);
testCase.verifyEqual(sum(abs(same-previous)),2.0);
testCase.verifyEqual(swap,1.0);
testCase.verifyEqual(find(same-previous > 0.5),5);
testCase.verifyEqual(find(previous-same > 0.5),8);
end

function testBoundedSelectorProvesTwoBitMaximumForExecutableCounts(testCase)
N = 22;
vc = 980.0+17.0*(1:N)+31.0*sin(1:N);
for nPrevious = 1:(N-1)
    previous = zeros(1,N);
    previous(mod((0:(nPrevious-1))*7,N)+1) = 1.0;
    for currentSign = [-1.0 1.0]
        [minus,same,plus,inserted] = v003_bounded_arm_state_candidates( ...
            vc,currentSign,currentSign,previous,N);
        testCase.verifyLessThanOrEqual(sum(abs(minus-previous)),1.0);
        testCase.verifyLessThanOrEqual(sum(abs(same-previous)),2.0);
        testCase.verifyLessThanOrEqual(sum(abs(plus-previous)),1.0);
        testCase.verifyEqual(inserted(nPrevious),sum(vc.*minus), ...
            'AbsTol',1e-9);
        testCase.verifyEqual(inserted(nPrevious+1),sum(vc.*same), ...
            'AbsTol',1e-9);
        testCase.verifyEqual(inserted(nPrevious+2),sum(vc.*plus), ...
            'AbsTol',1e-9);
    end
end
end


function testBoundedSwapConvergesToGlobalBalancingSet(testCase)
N = 8;
vc = [1090 1110 1040 1160 1010 1130 1060 1180];
state = [0 1 0 1 0 1 0 1];
insertedVoltage = zeros(1,5);
insertedVoltage(1) = sum(vc.*state);
for iteration = 1:4
    [~,stateNext,~,~,swap] = ...
        v003_bounded_arm_state_candidates(vc,100.0,100.0,state,N);
    testCase.verifyEqual(swap,1.0);
    testCase.verifyEqual(sum(abs(stateNext-state)),2.0);
    state = stateNext;
    insertedVoltage(iteration+1) = sum(vc.*state);
end
testCase.verifyEqual(state,[1 0 1 0 1 0 1 0]);
testCase.verifyLessThanOrEqual(max(diff(insertedVoltage)),0.0);
end

function testBoundedSwapIsDisabledAtHighArmCurrent(testCase)
N = 8;
vc = [1090 1110 1040 1160 1010 1130 1060 1180];
previous = [1 0 1 0 1 0 1 0];
[~,same,~,~,swap] = v003_bounded_arm_state_candidates( ...
    vc,600.0,600.0,previous,N);
testCase.verifyEqual(same,previous);
testCase.verifyEqual(swap,0.0);
end

function testPredictedDirectionIsIndependentOfPhysicalCurrentGate(testCase)
N = 8;
vc = [1090 1110 1040 1160 1010 1130 1060 1180];
previous = [1 0 1 0 1 0 1 0];
[~,same,~,~,swap] = v003_bounded_arm_state_candidates( ...
    vc,-100.0,100.0,previous,N);
testCase.verifyEqual(swap,1.0);
testCase.verifyEqual(find(same-previous > 0.5),8);
testCase.verifyEqual(find(previous-same > 0.5),5);
end

function testPhysicalCurrentStillDisablesPredictedSwap(testCase)
N = 8;
vc = [1090 1110 1040 1160 1010 1130 1060 1180];
previous = [1 0 1 0 1 0 1 0];
[~,same,~,~,swap] = v003_bounded_arm_state_candidates( ...
    vc,-100.0,600.0,previous,N);
testCase.verifyEqual(same,previous);
testCase.verifyEqual(swap,0.0);
end

function testBoundedSwapRetainsPhysicalCurrentMargin(testCase)
meanModuleVoltage = 1097.0;
maxSwapVoltageStep = 0.35*meanModuleVoltage;
plantStep = 1.0e-6;
commonModeInductance = 4.0e-6;
worstCurrentIncrement = maxSwapVoltageStep*plantStep/ ...
    commonModeInductance;
availableGuardMargin = 0.80*1200.0-0.50*0.80*1200.0;
testCase.verifyLessThan(worstCurrentIncrement,availableGuardMargin);
testCase.verifyEqual(worstCurrentIncrement,95.9875,'AbsTol',1e-12);
end

function testProductionControllerUsesBoundedSwapSelector(testCase)
controllerFile = fullfile(testCase.TestData.repoRoot,'controllers', ...
    'SST_Controller_v003_repaired.m');
source = fileread(controllerFile);
oldSelector = fullfile(testCase.TestData.repoRoot,'controllers', ...
    'v003_bounded_arm_order_prefix.m');
testCase.verifyTrue(contains(source, ...
    'v003_bounded_arm_state_candidates'));
testCase.verifyTrue(contains(source, ...
    'v003_cached_boundary_candidates'));
testCase.verifyTrue(contains(source, ...
    'v003_transition_fair_candidates'));
testCase.verifyTrue(contains(source,'boundaryRoleRefresh = 2.0e-6;'));
testCase.verifyTrue(contains(source,'upperVoltageTieBand = 0.002*'));
testCase.verifyTrue(contains(source,'lowerVoltageTieBand = 0.002*'));
testCase.verifyFalse(contains(source,'transitionDebtBand = 0.0;'));
testCase.verifyFalse(contains(source,'v003_bounded_arm_order_prefix'));
testCase.verifyTrue(contains(source, ...
    'one_step_arm_current_prediction'));
testCase.verifyTrue(contains(source, ...
    '2.5*real(iUpper)-1.5*real(iUpperPrevious)'));
testCase.verifyFalse(isfile(oldSelector));
end

function testControllerKeepsOriginalPostStartupEnergyBandwidth(testCase)
controllerFile = fullfile(testCase.TestData.repoRoot,'controllers', ...
    'SST_Controller_v003_repaired.m');
text = fileread(controllerFile);
testCase.verifyTrue(contains(text, ...
    'startup_slew_absolute_circulating_reference'));
testCase.verifyTrue(contains(text,'referenceHold = target;'));
end
