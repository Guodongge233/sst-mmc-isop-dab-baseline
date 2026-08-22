function [plant,values,singleMechanism] = ...
    configure_v003_ac2_minimal_case(plant,values,caseConfig)
%CONFIGURE_V003_AC2_MINIMAL_CASE Apply physical case configuration.

if isfield(caseConfig,'C2_F')
    c2 = double(caseConfig.C2_F);
    assert(isscalar(c2) && isfinite(c2) && c2 > 0.0, ...
        'V003:Ac2Minimal:InvalidC2', ...
        'C2_F must be a positive finite scalar.');
    plant.C2_F = c2;
    plant.Clv_eq_F = plant.Ndab*c2;
end
values.FF_LvCapEstimate = plant.Clv_eq_F;

if strcmp(caseConfig.candidateVariant,'e7_tbe_companion')
    singleMechanism = ['Match the SPS powergui topology-change TBE ' ...
        'companion state and observable-current interpolation.'];
elseif strcmp(caseConfig.candidateVariant,'e6_tbe_eps')
    singleMechanism = ['Replace the isolated E5 ZOH predictor with the ' ...
        'powergui Tustin adjacent-edge state and power propagation.'];
elseif strcmp(caseConfig.candidateVariant,'e5_power_consistent_eps')
    singleMechanism = ['Realize each existing S6 SPS module-power target ' ...
        'with a power-consistent symmetric EPS waveform.'];
elseif strcmp(caseConfig.candidateVariant,'e4_eps_allocator')
    singleMechanism = ['Replace a predicted-overcurrent SPS waveform ' ...
        'with a symmetric fixed-phi EPS waveform when one is feasible.'];
elseif strcmp(caseConfig.candidateVariant,'e3_eps_full_plan')
    singleMechanism = ['Evaluate each symmetric EPS action as a ' ...
        'candidate-specific 24-module post-action current plan.'];
elseif strcmp(caseConfig.candidateVariant,'e2_eps_recovery')
    singleMechanism = ['Preserve the outer SPS module power trajectory ' ...
        'while EPS minimizes local controllable current.'];
elseif strcmp(caseConfig.candidateVariant,'e1_eps')
    singleMechanism = ['Extend the existing DAB SPS phase candidate to ' ...
        'a symmetric primary-bridge EPS candidate u=(phi,delta).'];
elseif strcmp(caseConfig.candidateVariant,'energy_trajectory')
    singleMechanism = ['Route the existing symmetric MPC executable ' ...
        'energy state eHold to reserve allocation and plant output.'];
else
    singleMechanism = 'FBSM reserve positive charge slew limit';
end
end
