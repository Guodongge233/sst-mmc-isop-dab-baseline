function tests = test_v003_ac2_dab_state_prediction_candidate
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
testCase.TestData.repoRoot = repoRoot;
testCase.TestData.candidate = fullfile(repoRoot,'controllers', ...
    'SST_Controller_v003_ac2_dab_state_prediction.m');
end

function testCandidateUsesMeasuredStateWithExistingSoftCost(testCase)
source = fileread(testCase.TestData.candidate);
testCase.verifyEqual(count(source, ...
    'v003_dab_state_current_peak_core('),1);
testCase.verifyTrue(contains(source, ...
    'iLv(j),iSecLv(j),vp(j),vLv,phiActiveGate'));
testCase.verifyFalse(contains(source, ...
    'predictedPeak = dab_sps_current_peak(phiCand(j)'));
testCase.verifyFalse(contains(source,'v003_dab_candidate_safety_core'));
testCase.verifyFalse(contains(source,'v003_dab_candidate_is_better'));
testCase.verifyTrue(contains(source, ...
    '80.0*(currentPeakOver*currentPeakOver+'));
end

function testS6EventExposesSteadyEnvelopeBlindness(testCase)
event = struct('t',0.456704,'Vlv',799.414402231625, ...
    'Vpri',852.666161010574,'Ipri',141.076036854418, ...
    'Isec',153.139535235975,'module',4.0);
[statePrimary,stateSecondary] = event_candidate_peak(event);
steadyPrimary = steady_sps_peak(3.0*phi_quantum(), ...
    event.Vpri,event.Vlv);
steadySecondary = (25.0/24.0)*steadyPrimary;

testCase.verifyLessThan(steadyPrimary,285.0);
testCase.verifyLessThan(steadySecondary,297.0);
testCase.verifyEqual(statePrimary,283.160913343700,'AbsTol',1e-9);
testCase.verifyEqual(stateSecondary,301.144614912310,'AbsTol',1e-9);
testCase.verifyGreaterThan(stateSecondary,297.0);
softOvercurrentPenalty = 80.0* ...
    (max((stateSecondary-297.0)/29.7,0.0)^2);
testCase.verifyGreaterThan(softOvercurrentPenalty,1.0);
end

function testS5ValidStepRemainsInsideCurrentLimits(testCase)
event = struct('t',0.503954,'Vlv',799.218801723536, ...
    'Vpri',863.999099368282,'Ipri',156.127998549863, ...
    'Isec',147.837715049711,'module',10.0);
[statePrimary,stateSecondary] = event_candidate_peak(event);

testCase.verifyEqual(statePrimary,283.057084702065,'AbsTol',1e-9);
testCase.verifyEqual(stateSecondary,280.055513124921,'AbsTol',1e-9);
testCase.verifyLessThan(statePrimary,285.0);
testCase.verifyLessThan(stateSecondary,297.0);
softOvercurrentPenalty = 80.0*( ...
    max((statePrimary-285.0)/28.5,0.0)^2+ ...
    max((stateSecondary-297.0)/29.7,0.0)^2);
testCase.verifyEqual(softOvercurrentPenalty,0.0,'AbsTol',eps);
end

function testS7DiffersFromS6OnlyByCandidateIdentity(testCase)
s6 = v003_ac2_minimal_cases( ...
    'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast');
s7 = v003_ac2_minimal_cases( ...
    'S7_ac2_dab_state_prediction_0p52s_520uF_fixed_forecast');
comparable = s7;
comparable.id = s6.id;
comparable.label = s6.label;
comparable.candidateVariant = s6.candidateVariant;

testCase.verifyEqual(comparable,s6);
testCase.verifyEqual(s7.candidateVariant,'dab_state_prediction');
plant = v003_ac2_dab_state_prediction_plant();
[configuredPlant,values,mechanism] = ...
    configure_v003_ac2_minimal_case(plant,struct(),s7);
testCase.verifyEqual(configuredPlant.Clv_eq_F,12.48e-3, ...
    'AbsTol',eps);
testCase.verifyEqual(values.FF_LvCapEstimate,12.48e-3, ...
    'AbsTol',eps);
testCase.verifyEqual(mechanism, ...
    ['Predict each DAB candidate current from measured primary and ' ...
    'secondary inductor states through its interleaved latch delay and ' ...
    'one switching period.']);
runner = fileread(fullfile(testCase.TestData.repoRoot,'scripts', ...
    'run_v003_ac2_minimal_case.m'));
testCase.verifyEqual(count(runner, ...
    'plant = v003_ac2_dab_state_prediction_plant();'),1);
end

function testCandidateModelMatchesSourceAndNoMvdcPlant(testCase)
plant = v003_ac2_dab_state_prediction_plant();
info = sync_v003_ac2_minimal_readonly(plant);
testCase.verifyTrue(info.chart_matches_source);
testCase.verifyTrue(info.load_chart_matches_source);
testCase.verifyFalse(info.dedicated_mvdc_capacitor_present);
testCase.verifyEqual(info.C1_per_module_F,720e-6,'AbsTol',eps);
testCase.verifyEqual(info.C2_per_module_F,720e-6,'AbsTol',eps);
end

function [primary,secondary] = event_candidate_peak(event)
fs = 20.0e3;
dt = 1.0e-6;
periodSteps = 50.0;
sampleIndex = floor(event.t/dt+0.25);
carrierOffset = round((event.module-1.0)*periodSteps/24.0);
carrierSlot = sampleIndex+carrierOffset;
nps = 25.0/24.0;
resistance = (5.0e-3+2.0e-3)+ ...
    nps*nps*(4.8e-3+2.0e-3);
[primary,secondary] = v003_dab_state_current_peak_core( ...
    event.Ipri,event.Isec,event.Vpri,event.Vlv,2.0*phi_quantum(), ...
    3.0*phi_quantum(),nps,13.225347e-6,resistance,fs, ...
    carrierSlot,periodSteps,dt,0.0);
end

function peak = steady_sps_peak(phi,vpri,vlv)
nps = 25.0/24.0;
vp = max(abs(vpri),10.0);
vs = max(abs(nps*vlv),10.0);
delta = min(abs(phi),0.499*pi);
omegaL = 2.0*pi*20.0e3*13.225347e-6;
halfCycleDelta = (vp*pi+vs*(2.0*delta-pi))/omegaL;
iAtPrimaryEdge = -0.5*halfCycleDelta;
iAtShiftedEdge = iAtPrimaryEdge+(vp+vs)*delta/omegaL;
peak = max(abs(iAtPrimaryEdge),abs(iAtShiftedEdge));
end

function value = phi_quantum()
value = 2.0*pi*20.0e3*1.0e-6;
end
