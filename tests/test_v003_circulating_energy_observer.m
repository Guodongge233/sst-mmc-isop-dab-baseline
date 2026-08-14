function tests = test_v003_circulating_energy_observer
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
testCase.TestData.repoRoot = repoRoot;
end

function setup(~)
clear v003_causal_moving_average3
end

function testConstantSignalIsExact(testCase)
ts = 1.0e-6;
for k = 0:1499
    [a,b,c,~,count] = v003_causal_moving_average3( ...
        k*ts,12.0,-7.0,3.5,ts,1.0e-3);
end
testCase.verifyEqual([a b c],[12.0 -7.0 3.5],'AbsTol',1.0e-12);
testCase.verifyEqual(count,1000.0);
end

function testSwitchingRippleIsRejectedWithoutRemovingDc(testCase)
ts = 1.0e-6;
frequency = 71.4e3;
record = zeros(1001,1);
row = 0;
for k = 0:2999
    raw = 9.0+100.0*sin(2.0*pi*frequency*k*ts);
    [filtered,~,~,~,~] = v003_causal_moving_average3( ...
        k*ts,raw,0.0,0.0,ts,1.0e-3);
    if k >= 1999
        row = row+1;
        record(row) = filtered;
    end
end
testCase.verifyLessThan(sqrt(mean((record-9.0).^2)),0.6);
testCase.verifyEqual(mean(record),9.0,'AbsTol',0.05);
end

function testDuplicateTimestampIsNotCountedTwice(testCase)
ts = 1.0e-6;
v003_causal_moving_average3(0.0,1.0,0.0,0.0,ts,1.0e-3);
[before,~,~,~,countBefore] = v003_causal_moving_average3( ...
    ts,3.0,0.0,0.0,ts,1.0e-3);
[after,~,~,~,countAfter] = v003_causal_moving_average3( ...
    ts,100.0,0.0,0.0,ts,1.0e-3);
testCase.verifyEqual(before,2.0,'AbsTol',1.0e-12);
testCase.verifyEqual(after,before,'AbsTol',1.0e-12);
testCase.verifyEqual(countAfter,countBefore);
end

function testTimeResetClearsHistory(testCase)
ts = 1.0e-6;
for k = 0:99
    v003_causal_moving_average3(k*ts,20.0,0.0,0.0,ts,1.0e-3);
end
[value,~,~,time,count] = v003_causal_moving_average3( ...
    0.0,-5.0,0.0,0.0,ts,1.0e-3);
testCase.verifyEqual(value,-5.0,'AbsTol',1.0e-12);
testCase.verifyEqual(time,0.0,'AbsTol',1.0e-15);
testCase.verifyEqual(count,1.0);
end

function testControllerUsesObserverOnlyForEnergyPlanning(testCase)
controller = fileread(fullfile(testCase.TestData.repoRoot, ...
    'controllers','SST_Controller_v003_repaired.m'));
testCase.verifyTrue(contains(controller,'v003_causal_moving_average3'));
testCase.verifyTrue(contains(controller, ...
    'iCircEnergyA,iCircEnergyB,iCircEnergyC'));
testCase.verifyTrue(contains(controller, ...
    'joint_predictive_circulating_voltage(tAbs,iCircA,iCircB,iCircC'));
end
