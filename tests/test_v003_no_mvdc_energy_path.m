function tests = test_v003_no_mvdc_energy_path
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
testCase.TestData.repoRoot = repoRoot;
end

function testLossBalanceCandidateEliminatesZeroPowerDeadband(testCase)
pDab = 8.0e3;
pLoss = 3.0e3;
wTarget = 150.0e3;
[pBest,wPred] = v003_mmc_energy_candidate_core( ...
    0.0,pDab,pLoss,0.0,wTarget,wTarget,2.8e6,5.0e-3,25.0e3,1.0);

testCase.verifyEqual(pBest,pDab+pLoss,'AbsTol',1.0e-9);
testCase.verifyEqual(wPred,wTarget,'AbsTol',1.0e-9);
end

function testEnergyDeficitUsesPhysicalPredictionHorizon(testCase)
pDab = 8.0e3;
pLoss = 3.0e3;
wTarget = 150.0e3;
wNow = wTarget-600.0;
[pBest,wPred] = v003_mmc_energy_candidate_core( ...
    0.0,pDab,pLoss,0.0,wNow,wTarget,2.8e6,5.0e-3,25.0e3,1.0);

testCase.verifyGreaterThan(pBest,pDab+pLoss);
testCase.verifyLessThan(abs(wPred-wTarget),0.30*abs(wNow-wTarget));
end

function testZeroDisturbanceAndZeroErrorKeepZeroPower(testCase)
[pBest,wPred] = v003_mmc_energy_candidate_core( ...
    0.0,0.0,0.0,0.0,150.0e3,150.0e3,2.8e6,5.0e-3,25.0e3,1.0);
testCase.verifyEqual(pBest,0.0,'AbsTol',1.0e-12);
testCase.verifyEqual(wPred,150.0e3,'AbsTol',1.0e-12);
end

function testC1VoltageOffsetIsCancelledByCirculatingMpc(testCase)
currents = zeros(1,3);
references = zeros(1,3);
vdc = 19.7e3;
vhalf = 10.0e3;
lCirc = 2.0e-6;
sampleTime = 50.0e-6;
[vBest,~,margin] = v003_joint_circulating_voltage_candidate_core( ...
    currents,references,zeros(1,3),lCirc,0.0,sampleTime,vhalf,vdc);
commonOffset = 0.5*(vdc-2.0*vhalf);
iPredicted = currents+sampleTime/lCirc*(commonOffset-vBest);

testCase.verifyEqual(vBest,commonOffset*ones(1,3),'AbsTol',1.0e-9);
testCase.verifyEqual(iPredicted,zeros(1,3),'AbsTol',1.0e-9);
testCase.verifyGreaterThan(margin,0.80);
end

function testC1VoltageOffsetAndCurrentReferenceAreBothPredicted(testCase)
currents = zeros(1,3);
references = 4.0*ones(1,3);
vdc = 19.7e3;
vhalf = 10.0e3;
lCirc = 2.0e-6;
sampleTime = 50.0e-6;
[vBest,~,~] = v003_joint_circulating_voltage_candidate_core( ...
    currents,references,zeros(1,3),lCirc,0.0,sampleTime,vhalf,vdc);
commonOffset = 0.5*(vdc-2.0*vhalf);
iPredicted = currents+sampleTime/lCirc*(commonOffset-vBest);

testCase.verifyEqual(iPredicted,references,'AbsTol',1.0e-9);
end

function testProductionControllerUsesPhysicalC1Offset(testCase)
controller = fileread(fullfile(testCase.TestData.repoRoot, ...
    'controllers','SST_Controller_v003_repaired.m'));
testCase.verifyTrue(contains(controller, ...
    'VhalfCommand,vdcEst)'));
testCase.verifyTrue(contains(controller, ...
    'v003_joint_circulating_voltage_candidate_core'));
testCase.verifyTrue(contains(controller, ...
    'v003_mmc_energy_candidate_core'));
testCase.verifyFalse(contains(controller, ...
    'movement = (pCand-pPrevious)/max(8.0*dP,1.0);'));
end
