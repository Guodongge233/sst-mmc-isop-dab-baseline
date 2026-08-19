function result = v003_dab_eps_state_trajectory(initial,candidate,parameters)
%V003_DAB_EPS_STATE_TRAJECTORY Offline state-aware SPS/EPS propagation.
% The forced reduced-order state is the measured primary transfer current.
% The transformer identity
%
%   Imag = IdcL - Isec/n
%
% supplies one residual state; Isec is reconstructed from IdcL and Imag and
% is never propagated as a second independently forced leakage state.

initial = validate_initial(initial,parameters);
[phiLevel,deltaLevel] = validate_candidate(candidate);
cycleCount = numel(phiLevel);

state = struct('i_primary_A',initial.i_primary_A, ...
    'i_magnetizing_A',initial.i_magnetizing_A, ...
    'v_primary_V',initial.v_primary_V);
identityInitial = initial.i_primary_A-initial.i_secondary_A/ ...
    parameters.n_primary_secondary-initial.i_magnetizing_A;

[state,boundary,prefix] = propagate_to_boundary(state,initial,parameters);
cycleRows = repmat(empty_cycle_row(),cycleCount,1);
firstEdges = struct();
for cycleIndex = 1:cycleCount
    [state,cycle,edges] = propagate_cycle(state,initial.v_lv_V, ...
        initial.input_power_W,phiLevel(cycleIndex), ...
        deltaLevel(cycleIndex),initial.C1_F,parameters);
    cycle.cycle_index = cycleIndex;
    cycleRows(cycleIndex) = cycle;
    if cycleIndex == 1
        firstEdges = edges;
    end
end

result = struct();
result.initial_identity_error_A = identityInitial;
result.identity_equation = 'ImagDab = IdcL - Isec/n';
result.secondary_mapping = 'Isec = n*(IdcL-ImagDab)';
result.reduced_state_equation = ...
    'di_p/dt=(Vp*sp-n*Vlv*ss-R*i_p)/L; i_m,next=a*i_m';
result.prefix = prefix;
result.boundary = boundary;
result.cycles = struct2table(cycleRows);
result.first_cycle_edges = firstEdges;
result.final_state = state;
result.max_primary_peak_A = max(result.cycles.Ipk_primary_A);
result.max_secondary_peak_A = max(result.cycles.Ipk_secondary_A);
result.primary_peak_pass = result.max_primary_peak_A <= ...
    parameters.primary_peak_screen_A;
result.secondary_peak_pass = result.max_secondary_peak_A <= ...
    parameters.secondary_peak_screen_A;
end

function initial = validate_initial(initial,parameters)
required = {'decision_time_s','module_index','module_count', ...
    'i_primary_A','i_secondary_A','i_magnetizing_A','v_primary_V', ...
    'v_lv_V','phi_active_level','input_power_W'};
for index = 1:numel(required)
    assert(isfield(initial,required{index}),'V003:DabEps:InitialField', ...
        'State-aware EPS initial state is missing %s.',required{index});
end
if ~isfield(initial,'C1_F')
    initial.C1_F = parameters.C1_per_module_F;
end
if ~isfield(initial,'at_cycle_boundary')
    initial.at_cycle_boundary = false;
end
validateattributes(initial.module_index,{'numeric'}, ...
    {'scalar','integer','positive','<=',initial.module_count});
validateattributes(initial.C1_F,{'numeric'},{'scalar','finite','positive'});
end

function [phiLevel,deltaLevel] = validate_candidate(candidate)
assert(isfield(candidate,'phi_level') && isfield(candidate,'delta_level'), ...
    'V003:DabEps:CandidateField', ...
    'Candidate requires phi_level and delta_level.');
phiLevel = double(candidate.phi_level(:));
deltaLevel = double(candidate.delta_level(:));
if isscalar(phiLevel) && ~isscalar(deltaLevel)
    phiLevel = repmat(phiLevel,size(deltaLevel));
elseif isscalar(deltaLevel) && ~isscalar(phiLevel)
    deltaLevel = repmat(deltaLevel,size(phiLevel));
end
assert(numel(phiLevel) == numel(deltaLevel) && ~isempty(phiLevel), ...
    'V003:DabEps:CandidateLength', ...
    'Candidate phi and delta sequences must have equal nonzero length.');
assert(all(phiLevel == round(phiLevel)) && all(abs(phiLevel) <= 7), ...
    'V003:DabEps:PhiGrid','phi_level must lie on -7..7.');
assert(all(deltaLevel == round(deltaLevel)) && ...
    all(deltaLevel >= 0 & deltaLevel <= 24) && ...
    all(mod(deltaLevel,2) == 0),'V003:DabEps:DeltaGrid', ...
    'Realizable symmetric delta levels are 0,2,...,24.');
end

function [state,boundary,prefix] = ...
    propagate_to_boundary(state,initial,parameters)
sampleCount = parameters.samples_per_period;
if initial.at_cycle_boundary
    steps = 0;
    localSlot = 0;
else
    sampleIndex = floor(initial.decision_time_s/ ...
        parameters.time_step_s+0.25);
    carrierOffset = round((initial.module_index-1)*sampleCount/ ...
        initial.module_count);
    localSlot = sampleIndex+carrierOffset;
    slotInCycle = mod(localSlot,sampleCount);
    if slotInCycle == 0
        steps = 0;
    else
        steps = sampleCount-slotInCycle;
    end
end

primaryPeak = abs(state.i_primary_A);
secondaryPeak = abs(secondary_current(state,parameters));
for step = 0:(steps-1)
    slot = localSlot+step;
    primaryState = square_bridge_state(slot,sampleCount);
    secondaryState = square_bridge_state( ...
        slot-initial.phi_active_level,sampleCount);
    [state,segment] = propagate_segment(state,primaryState, ...
        secondaryState,initial.v_lv_V,parameters);
    primaryPeak = max(primaryPeak,abs(state.i_primary_A));
    secondaryPeak = max(secondaryPeak, ...
        abs(secondary_current(state,parameters)));
end

boundary = struct();
boundary.primary_A = state.i_primary_A;
boundary.magnetizing_residual_A = state.i_magnetizing_A;
boundary.secondary_referred_A = state.i_primary_A- ...
    state.i_magnetizing_A;
boundary.secondary_A = parameters.n_primary_secondary* ...
    boundary.secondary_referred_A;
boundary.identity_error_A = boundary.primary_A- ...
    boundary.secondary_A/parameters.n_primary_secondary- ...
    boundary.magnetizing_residual_A;
prefix = struct('steps',steps,'delay_s',steps*parameters.time_step_s, ...
    'local_slot_at_decision',mod(localSlot,sampleCount), ...
    'Ipk_primary_A',primaryPeak,'Ipk_secondary_A',secondaryPeak);
if steps == 0
    prefix.last_segment = struct();
else
    prefix.last_segment = segment;
end
end

function [state,cycle,edges] = propagate_cycle( ...
    state,vLv,inputPower,phiLevel,deltaLevel,C1,parameters)
sampleCount = parameters.samples_per_period;
period = sampleCount*parameters.time_step_s;
vPrimary = state.v_primary_V;
primaryEdge = zeros(sampleCount+1,1);
secondaryEdge = zeros(sampleCount+1,1);
magnetizingEdge = zeros(sampleCount+1,1);
primaryEdge(1) = state.i_primary_A;
secondaryEdge(1) = secondary_current(state,parameters);
magnetizingEdge(1) = state.i_magnetizing_A;
primarySquaredIntegral = 0.0;
secondarySquaredIntegral = 0.0;
primaryEnergy = 0.0;
secondaryEnergy = 0.0;
for slot = 0:(sampleCount-1)
    primaryState = eps_primary_state(slot,deltaLevel,sampleCount);
    secondaryState = square_bridge_state(slot-phiLevel,sampleCount);
    [state,segment] = propagate_segment(state,primaryState, ...
        secondaryState,vLv,parameters);
    primarySquaredIntegral = primarySquaredIntegral+ ...
        segment.primary_squared_integral_A2s;
    secondarySquaredIntegral = secondarySquaredIntegral+ ...
        segment.secondary_squared_integral_A2s;
    primaryEnergy = primaryEnergy+vPrimary*primaryState* ...
        segment.primary_integral_As;
    secondaryEnergy = secondaryEnergy+vLv*secondaryState* ...
        segment.secondary_integral_As;
    primaryEdge(slot+2) = state.i_primary_A;
    secondaryEdge(slot+2) = secondary_current(state,parameters);
    magnetizingEdge(slot+2) = state.i_magnetizing_A;
end

Pprimary = primaryEnergy/period;
Psecondary = secondaryEnergy/period;
IrmsPrimary = sqrt(max(primarySquaredIntegral/period,0.0));
IrmsSecondary = sqrt(max(secondarySquaredIntegral/period,0.0));
conductionLoss = parameters.R_primary_path_Ohm*IrmsPrimary^2+ ...
    parameters.R_secondary_referred_Ohm* ...
    (IrmsSecondary/parameters.n_primary_secondary)^2;
dVdt = (inputPower-Pprimary)/(C1*max(abs(vPrimary),10.0));
storedEnergy = max(0.5*C1*vPrimary^2+period*(inputPower-Pprimary),0.0);
state.v_primary_V = sqrt(2.0*storedEnergy/C1);

cycle = empty_cycle_row();
cycle.phi_level = phiLevel;
cycle.delta_level = deltaLevel;
cycle.phi_rad = phiLevel*2.0*pi*parameters.fs_Hz* ...
    parameters.time_step_s;
cycle.delta_rad = deltaLevel*2.0*pi*parameters.fs_Hz* ...
    parameters.time_step_s;
cycle.Vpri_start_V = vPrimary;
cycle.Vpri_end_V = state.v_primary_V;
cycle.Pinput_W = inputPower;
cycle.Pprimary_W = Pprimary;
cycle.Psecondary_W = Psecondary;
cycle.Pconduction_loss_W = conductionLoss;
cycle.Pbridge_difference_W = Pprimary-Psecondary;
cycle.dVpri_dt_V_per_s = dVdt;
cycle.Ipk_primary_A = max(abs(primaryEdge));
cycle.Irms_primary_A = IrmsPrimary;
cycle.Ipk_secondary_A = max(abs(secondaryEdge));
cycle.Irms_secondary_A = IrmsSecondary;
cycle.end_primary_A = primaryEdge(end);
cycle.end_secondary_A = secondaryEdge(end);
cycle.end_magnetizing_residual_A = magnetizingEdge(end);
cycle.identity_error_A = primaryEdge(end)- ...
    secondaryEdge(end)/parameters.n_primary_secondary- ...
    magnetizingEdge(end);
cycle.primary_peak_pass = cycle.Ipk_primary_A <= ...
    parameters.primary_peak_screen_A;
cycle.secondary_peak_pass = cycle.Ipk_secondary_A <= ...
    parameters.secondary_peak_screen_A;
edges = struct('primary_A',primaryEdge,'secondary_A',secondaryEdge, ...
    'magnetizing_residual_A',magnetizingEdge);
end

function [state,segment] = propagate_segment( ...
    state,primaryBridgeState,secondaryBridgeState,vLv,parameters)
R = parameters.R_primary_referred_Ohm;
L = parameters.L_primary_referred_H;
dt = parameters.time_step_s;
rate = R/L;
decay = exp(-rate*dt);
voltage = state.v_primary_V*primaryBridgeState- ...
    parameters.n_primary_secondary*vLv*secondaryBridgeState;
equilibrium = voltage/R;
primaryTransient = state.i_primary_A-equilibrium;
secondaryTransient = primaryTransient-state.i_magnetizing_A;

segment.primary_integral_As = equilibrium*dt+ ...
    primaryTransient*(1.0-decay)/rate;
secondaryReferredIntegral = equilibrium*dt+ ...
    secondaryTransient*(1.0-decay)/rate;
segment.secondary_integral_As = parameters.n_primary_secondary* ...
    secondaryReferredIntegral;
segment.primary_squared_integral_A2s = equilibrium^2*dt+ ...
    2.0*equilibrium*primaryTransient*(1.0-decay)/rate+ ...
    primaryTransient^2*(1.0-decay^2)/(2.0*rate);
secondaryReferredSquared = equilibrium^2*dt+ ...
    2.0*equilibrium*secondaryTransient*(1.0-decay)/rate+ ...
    secondaryTransient^2*(1.0-decay^2)/(2.0*rate);
segment.secondary_squared_integral_A2s = ...
    parameters.n_primary_secondary^2*secondaryReferredSquared;

state.i_primary_A = equilibrium+primaryTransient*decay;
state.i_magnetizing_A = state.i_magnetizing_A*decay;
end

function current = secondary_current(state,parameters)
current = parameters.n_primary_secondary* ...
    (state.i_primary_A-state.i_magnetizing_A);
end

function state = square_bridge_state(slot,sampleCount)
state = 1.0;
if mod(slot,sampleCount) >= sampleCount/2
    state = -1.0;
end
end

function state = eps_primary_state(slot,deltaLevel,sampleCount)
phaseSlot = mod(slot,sampleCount);
halfShift = deltaLevel/2;
state = 0.0;
if phaseSlot >= halfShift && phaseSlot < sampleCount/2-halfShift
    state = 1.0;
elseif phaseSlot >= sampleCount/2+halfShift && ...
        phaseSlot < sampleCount-halfShift
    state = -1.0;
end
end

function row = empty_cycle_row()
row = struct('cycle_index',0,'phi_level',0,'delta_level',0, ...
    'phi_rad',0.0,'delta_rad',0.0,'Vpri_start_V',0.0, ...
    'Vpri_end_V',0.0,'Pinput_W',0.0,'Pprimary_W',0.0, ...
    'Psecondary_W',0.0,'Pconduction_loss_W',0.0, ...
    'Pbridge_difference_W',0.0,'dVpri_dt_V_per_s',0.0, ...
    'Ipk_primary_A',0.0,'Irms_primary_A',0.0, ...
    'Ipk_secondary_A',0.0,'Irms_secondary_A',0.0, ...
    'end_primary_A',0.0,'end_secondary_A',0.0, ...
    'end_magnetizing_residual_A',0.0,'identity_error_A',0.0, ...
    'primary_peak_pass',false,'secondary_peak_pass',false);
end
