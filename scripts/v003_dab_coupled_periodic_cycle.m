function result = v003_dab_coupled_periodic_cycle( ...
    primaryState,secondaryState,vPrimary,vLv,parameters)
%V003_DAB_COUPLED_PERIODIC_CYCLE Exact periodic two-current DAB orbit.

primaryState = primaryState(:);
secondaryState = secondaryState(:);
assert(numel(primaryState) == parameters.samples_per_period && ...
    isequal(size(primaryState),size(secondaryState)), ...
    'V003:DabEps:PeriodicStateLength', ...
    'Bridge state vectors must contain one full switching cycle.');
matrices = v003_dab_coupled_matrices(parameters);

cyclePhi = eye(2);
cycleGamma = zeros(2,1);
for index = 1:numel(primaryState)
    u = [abs(vPrimary)*primaryState(index); ...
        parameters.n_primary_secondary*abs(vLv)*secondaryState(index)];
    cycleGamma = matrices.Phi*cycleGamma+matrices.Gamma*u;
    cyclePhi = matrices.Phi*cyclePhi;
end
xInitial = (eye(2)-cyclePhi)\cycleGamma;

edge = zeros(numel(primaryState)+1,2);
edge(1,:) = xInitial.';
x = xInitial;
primaryEnergy = 0.0;
secondaryEnergy = 0.0;
primarySquared = 0.0;
secondaryReferredSquared = 0.0;
for index = 1:numel(primaryState)
    [x,segment] = v003_dab_coupled_segment(x,abs(vPrimary),abs(vLv), ...
        primaryState(index),secondaryState(index),parameters,matrices);
    primaryEnergy = primaryEnergy+abs(vPrimary)*primaryState(index)* ...
        segment.primary_integral_As;
    secondaryEnergy = secondaryEnergy+abs(vLv)*secondaryState(index)* ...
        segment.secondary_integral_As;
    primarySquared = primarySquared+ ...
        segment.primary_squared_integral_A2s;
    secondaryReferredSquared = secondaryReferredSquared+ ...
        segment.secondary_referred_squared_integral_A2s;
    edge(index+1,:) = x.';
end

period = numel(primaryState)*matrices.dt_s;
IrmsPrimary = sqrt(max(primarySquared/period,0.0));
IrmsSecondaryReferred = sqrt(max(secondaryReferredSquared/period,0.0));
IrmsSecondary = parameters.n_primary_secondary*IrmsSecondaryReferred;
Pprimary = primaryEnergy/period;
Psecondary = secondaryEnergy/period;
Pcopper = matrices.R_primary_series_Ohm*IrmsPrimary^2+ ...
    matrices.R_secondary_referred_Ohm*IrmsSecondaryReferred^2;
energyStart = 0.5*xInitial.'*matrices.M_H*xInitial;
energyEnd = 0.5*x.'*matrices.M_H*x;

result = struct();
result.primary_state = primaryState;
result.secondary_state = secondaryState;
result.current_edge_A = edge(:,1);
result.primary_current_edge_A = edge(:,1);
result.secondary_referred_current_edge_A = edge(:,2);
result.secondary_current_edge_A = ...
    parameters.n_primary_secondary*edge(:,2);
result.initial_state_A = xInitial;
result.final_state_A = x;
result.boundary_error_vector_A = x-xInitial;
result.boundary_error_A = max(abs(result.boundary_error_vector_A));
result.Ipk_primary_A = max(abs(result.primary_current_edge_A));
result.Ipk_secondary_A = max(abs(result.secondary_current_edge_A));
result.Irms_primary_A = IrmsPrimary;
result.Irms_secondary_A = IrmsSecondary;
result.Pprimary_W = Pprimary;
result.Psecondary_W = Psecondary;
result.Pcopper_W = Pcopper;
result.magnetic_energy_change_J = energyEnd-energyStart;
result.power_balance_error_W = Pprimary-Psecondary-Pcopper- ...
    result.magnetic_energy_change_J/period;
end
