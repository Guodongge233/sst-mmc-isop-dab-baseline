function result = v003_dab_symmetric_eps_cycle( ...
    vPrimary,vLv,phi_rad,delta_rad,parameters)
%V003_DAB_SYMMETRIC_EPS_CYCLE Offline symmetric primary-side EPS cycle.
% delta symmetrically narrows the primary active pulse. The secondary bridge
% remains a two-level square wave lagging the primary pulse center by phi.

validateattributes(phi_rad,{'numeric'},{'scalar','finite'});
validateattributes(delta_rad,{'numeric'}, ...
    {'scalar','finite','nonnegative','<=',pi});
quantum = 2.0*pi*parameters.fs_Hz*parameters.time_step_s;
deltaLevel = round(delta_rad/quantum);
assert(abs(delta_rad-deltaLevel*quantum) <= 1.0e-10 && ...
    mod(deltaLevel,2) == 0,'V003:DabEps:SymmetricDeltaGrid', ...
    ['Symmetric +/-delta/2 leg shifts require delta to be an even ' ...
    'number of 1 us edge slots.']);
sampleCount = parameters.samples_per_period;
theta = 2.0*pi*((0:sampleCount-1).'+0.5)/double(sampleCount);
primaryState = symmetric_primary_state(theta,delta_rad);
secondaryState = square_state(theta-phi_rad);
cycle = v003_dab_rl_periodic_cycle(primaryState,secondaryState, ...
    abs(vPrimary),parameters.n_primary_secondary*abs(vLv), ...
    parameters.L_primary_referred_H,parameters.R_primary_referred_Ohm, ...
    parameters.time_step_s);

result = cycle;
result.modulation = 'symmetric_primary_eps';
result.phi_rad = phi_rad;
result.delta_rad = delta_rad;
result.delta_level = deltaLevel;
result.primary_zero_volt_seconds = sum(primaryState);
result.secondary_zero_volt_seconds = sum(secondaryState);
result.Ipk_secondary_A = parameters.n_primary_secondary* ...
    result.Ipk_primary_A;
result.Irms_secondary_A = parameters.n_primary_secondary* ...
    result.Irms_primary_A;
end

function state = symmetric_primary_state(theta,delta)
phase = mod(theta,2.0*pi);
state = zeros(size(phase));
state(phase >= 0.5*delta & phase < pi-0.5*delta) = 1.0;
state(phase >= pi+0.5*delta & phase < 2.0*pi-0.5*delta) = -1.0;
end

function state = square_state(theta)
phase = mod(theta,2.0*pi);
state = ones(size(phase));
state(phase >= pi) = -1.0;
end
