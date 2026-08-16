function tests = test_v003_ac2_energy_trajectory_route
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(repoRoot,'controllers'));
testCase.TestData.repoRoot = repoRoot;
end

function testOnlyExecutableTrajectoryRoutingChanges(testCase)
legacyFile = fullfile(testCase.TestData.repoRoot,'controllers', ...
    'v003_task_energy_manager_core.m');
candidateFile = fullfile(testCase.TestData.repoRoot,'controllers', ...
    'v003_task_energy_trajectory_core.m');
legacy = fileread(legacyFile);
candidate = fileread(candidateFile);
legacy = strrep(legacy,sprintf('\r\n'),sprintf('\n'));
candidate = strrep(candidate,sprintf('\r\n'),sprintf('\n'));

candidate = strrep(candidate,'v003_task_energy_trajectory_core', ...
    'v003_task_energy_manager_core');
candidate = strrep(candidate, ...
    ['% Task-oriented robust energy trajectory governor for the MMC only.' ...
    newline '% The plant follows the finite-candidate executable trajectory eHold, not' ...
    newline '% the discontinuous terminal command eCommandHold.'], ...
    '% Task-oriented robust energy reference governor for the MMC only.');
candidate = strrep(candidate, ...
    'eHold,rhoReserve*mvdcUp,rhoReserve*mvdcDown,', ...
    'eCommandHold,rhoReserve*mvdcUp,rhoReserve*mvdcDown,');
candidate = strrep(candidate,'eReserve = eHold;', ...
    'eReserve = eCommandHold;');

testCase.verifyEqual(candidate,legacy);
end

function testTrajectoryHasNoTerminalCommandStep(testCase)
legacy = run_profile(false,true);
candidate = run_profile(true,true);

legacyJump = max(abs(diff(legacy.reserve_J)));
candidateJump = max(abs(diff(candidate.reserve_J)));
testCase.verifyGreaterThan(legacyJump,100.0);
testCase.verifyLessThan(candidateJump,legacyJump);
testCase.verifyLessThanOrEqual(candidateJump,1.20e3+1.0e-9);
testCase.verifyLessThan(max(abs(candidate.allocation_error_J)),1.0e-9);
end

function testPositiveAndNegativeTransitionsUseSameRoute(testCase)
up = run_profile(true,true);
down = run_profile(true,false);

testCase.verifyGreaterThan(max(up.reserve_J),0.0);
testCase.verifyLessThan(min(down.reserve_J),0.0);
testCase.verifyLessThanOrEqual(max(abs(diff(up.reserve_J))),1.20e3+1.0e-9);
testCase.verifyLessThanOrEqual(max(abs(diff(down.reserve_J))),1.20e3+1.0e-9);
testCase.verifyLessThan(max(abs(up.allocation_error_J)),1.0e-9);
testCase.verifyLessThan(max(abs(down.allocation_error_J)),1.0e-9);
end

function testNoPreviewRemainsExactlyZero(testCase)
trace = run_profile(true,true,0.0);
testCase.verifyEqual(trace.reserve_J,zeros(height(trace),1),'AbsTol',0.0);
testCase.verifyEqual(trace.delta_fbsm_J,zeros(height(trace),1),'AbsTol',0.0);
testCase.verifyEqual(trace.delta_vpri_J,zeros(height(trace),1),'AbsTol',0.0);
testCase.verifyEqual(trace.reserve_rate_W,zeros(height(trace),1),'AbsTol',0.0);
end

function trace = run_profile(useTrajectory,isUp,previewEnable)
if nargin < 3
    previewEnable = 1.0;
end
clear v003_task_energy_manager_core
clear v003_task_energy_trajectory_core

Ts = 1.0e-3;
t = (0:Ts:0.16)';
basePower = 1.5e6;
deltaPower = 0.6e6;
if ~isUp
    deltaPower = -deltaPower;
end
predTime = linspace(0.0,t(end),128);
predPower = basePower+deltaPower*smooth01( ...
    (predTime-0.080)/0.010);
predSigma = zeros(size(predTime));

Csm = 1.8e-3;
Cpri = 720e-6;
VcapNom = 1097.0;
VpriNom = 20000.0/24.0;
vcap = midpoint_voltage(0.90*VcapNom,1.10*VcapNom)*ones(1,132);
vpri = midpoint_voltage(0.70*VpriNom,1.30*VpriNom)*ones(1,24);
wFbsm = 0.5*Csm*sum(vcap.^2);
wVpri = 0.5*Cpri*sum(vpri.^2);

x = zeros(numel(t),6);
for k = 1:numel(t)
    measuredPower = basePower+deltaPower*smooth01( ...
        (t(k)-0.080)/0.010);
    if useTrajectory
        [reserve,~,~,dMvdc,dFbsm,dVpri,pRate] = ...
            v003_task_energy_trajectory_core( ...
            t(k),previewEnable,predTime,predPower,predSigma,128.0, ...
            1.0,0.0,0.0,1.0e9,measuredPower,basePower,measuredPower, ...
            0.0,wFbsm,wVpri,20000.0,vcap,vpri,0.0,Csm,Cpri, ...
            VcapNom,VpriNom,5.0e6);
    else
        [reserve,~,~,dMvdc,dFbsm,dVpri,pRate] = ...
            v003_task_energy_manager_core( ...
            t(k),previewEnable,predTime,predPower,predSigma,128.0, ...
            1.0,0.0,0.0,1.0e9,measuredPower,basePower,measuredPower, ...
            0.0,wFbsm,wVpri,20000.0,vcap,vpri,0.0,Csm,Cpri, ...
            VcapNom,VpriNom,5.0e6);
    end
    x(k,:) = [reserve,dFbsm,dVpri,pRate, ...
        reserve-dMvdc-dFbsm-dVpri,measuredPower];
end
trace = array2table([t x],'VariableNames',{'time_s','reserve_J', ...
    'delta_fbsm_J','delta_vpri_J','reserve_rate_W', ...
    'allocation_error_J','measured_power_W'});
end

function value = midpoint_voltage(low,high)
value = sqrt(0.5*(low*low+high*high));
end

function y = smooth01(x)
x = min(max(x,0.0),1.0);
y = x.*x.*(3.0-2.0*x);
end
