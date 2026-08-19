function result = v003_dab_rl_periodic_cycle( ...
    primaryState,secondaryState,vPrimary,vSecondaryReferred,L_H,R_Ohm,dt_s)
%V003_DAB_RL_PERIODIC_CYCLE Exact periodic piecewise-RL cycle propagation.

primaryState = double(primaryState(:));
secondaryState = double(secondaryState(:));
assert(numel(primaryState) == numel(secondaryState), ...
    'V003:DabEps:StateLength','Bridge-state vectors must have equal length.');
assert(L_H > 0.0 && R_Ohm > 0.0 && dt_s > 0.0, ...
    'V003:DabEps:PositivePhysics','L, R, and dt must be strictly positive.');

segmentVoltage = vPrimary*primaryState- ...
    vSecondaryReferred*secondaryState;
segmentCount = numel(segmentVoltage);
period_s = segmentCount*dt_s;
decay = exp(-R_Ohm*dt_s/L_H);
cycleDecay = decay^segmentCount;

zeroInitialEnd = 0.0;
for segment = 1:segmentCount
    equilibrium = segmentVoltage(segment)/R_Ohm;
    zeroInitialEnd = equilibrium+(zeroInitialEnd-equilibrium)*decay;
end
initialCurrent = zeroInitialEnd/(1.0-cycleDecay);

currentEdge = zeros(segmentCount+1,1);
currentEdge(1) = initialCurrent;
currentIntegral = zeros(segmentCount,1);
currentSquaredIntegral = zeros(segmentCount,1);
rate = R_Ohm/L_H;
for segment = 1:segmentCount
    equilibrium = segmentVoltage(segment)/R_Ohm;
    offset = currentEdge(segment)-equilibrium;
    currentEdge(segment+1) = equilibrium+offset*decay;
    currentIntegral(segment) = equilibrium*dt_s+ ...
        offset*(1.0-decay)/rate;
    currentSquaredIntegral(segment) = equilibrium^2*dt_s+ ...
        2.0*equilibrium*offset*(1.0-decay)/rate+ ...
        offset^2*(1.0-decay^2)/(2.0*rate);
end

primaryPower = vPrimary*sum(primaryState.*currentIntegral)/period_s;
secondaryPower = vSecondaryReferred* ...
    sum(secondaryState.*currentIntegral)/period_s;
currentRms = sqrt(sum(currentSquaredIntegral)/period_s);
copperLoss = R_Ohm*currentRms^2;

result = struct();
result.period_s = period_s;
result.dt_s = dt_s;
result.primary_state = primaryState;
result.secondary_state = secondaryState;
result.segment_voltage_V = segmentVoltage;
result.current_edge_A = currentEdge;
result.current_integral_As = currentIntegral;
result.current_squared_integral_A2s = currentSquaredIntegral;
result.initial_current_A = currentEdge(1);
result.end_current_A = currentEdge(end);
result.boundary_error_A = currentEdge(end)-currentEdge(1);
result.Ipk_primary_A = max(abs(currentEdge));
result.Irms_primary_A = currentRms;
result.Pprimary_W = primaryPower;
result.Psecondary_W = secondaryPower;
result.Pcopper_W = copperLoss;
result.power_balance_error_W = primaryPower-secondaryPower-copperLoss;
end
