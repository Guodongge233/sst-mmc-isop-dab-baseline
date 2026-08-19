function result = v003_dab_sps_cycle(vPrimary,vLv,phi_rad,parameters)
%V003_DAB_SPS_CYCLE Offline production-sequence SPS reference cycle.

sampleCount = parameters.samples_per_period;
theta = 2.0*pi*((0:sampleCount-1).'+0.5)/double(sampleCount);
primaryState = square_state(theta);
secondaryState = square_state(theta-phi_rad);
cycle = v003_dab_rl_periodic_cycle(primaryState,secondaryState, ...
    abs(vPrimary),parameters.n_primary_secondary*abs(vLv), ...
    parameters.L_primary_referred_H,parameters.R_primary_referred_Ohm, ...
    parameters.time_step_s);
result = cycle;
result.modulation = 'production_sequence_sps';
result.phi_rad = phi_rad;
result.delta_rad = 0.0;
result.primary_zero_volt_seconds = sum(primaryState);
result.secondary_zero_volt_seconds = sum(secondaryState);
result.Ipk_secondary_A = parameters.n_primary_secondary* ...
    result.Ipk_primary_A;
result.Irms_secondary_A = parameters.n_primary_secondary* ...
    result.Irms_primary_A;
end

function state = square_state(theta)
phase = mod(theta,2.0*pi);
state = ones(size(phase));
state(phase >= pi) = -1.0;
end
