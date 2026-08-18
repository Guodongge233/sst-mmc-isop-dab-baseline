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

if strcmp(caseConfig.candidateVariant,'energy_trajectory')
    singleMechanism = ['Route the existing symmetric MPC executable ' ...
        'energy state eHold to reserve allocation and plant output.'];
elseif strcmp(caseConfig.candidateVariant,'dab_state_prediction')
    singleMechanism = ['Predict each DAB candidate current from measured ' ...
        'primary and secondary inductor states through its interleaved ' ...
        'latch delay and one switching period.'];
else
    singleMechanism = 'FBSM reserve positive charge slew limit';
end
end
