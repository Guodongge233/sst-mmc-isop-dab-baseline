function result = v003_dab_eps_state_trajectory(initial,candidate,parameters)
%V003_DAB_EPS_STATE_TRAJECTORY Coupled checkpoint-state SPS/EPS trajectory.
% State x=[IdcL; Isec/n] follows the physical transformer T-equivalent.

initial = validate_initial(initial,parameters);
[phiLevel,deltaLevel] = validate_candidate(candidate);
matrices = v003_dab_coupled_matrices(parameters);
n = parameters.n_primary_secondary;
identityInitial = initial.i_primary_A-initial.i_secondary_A/n- ...
    initial.i_magnetizing_A;
state = struct('x_A',[initial.i_primary_A;initial.i_secondary_A/n], ...
    'v_primary_V',initial.v_primary_V);
[state,boundary,prefix] = propagate_to_boundary( ...
    state,initial,parameters,matrices);

cycleCount = numel(phiLevel);
cycleRows = repmat(empty_cycle_row(),cycleCount,1);
firstEdges = struct();
for cycleIndex = 1:cycleCount
    [state,cycle,edges] = propagate_cycle(state,initial.v_lv_V, ...
        initial.input_power_W,phiLevel(cycleIndex), ...
        deltaLevel(cycleIndex),initial.C1_F,parameters,matrices);
    cycle.cycle_index = cycleIndex;
    cycleRows(cycleIndex) = cycle;
    if cycleIndex == 1
        firstEdges = edges;
    end
end

result = struct();
result.initial_identity_error_A = identityInitial;
result.identity_equation = 'ImagDab = IdcL - Isec/n';
result.state_definition = 'x=[IdcL; Isec/n]';
result.coupled_equation = matrices.equation;
result.prefix = prefix;
result.boundary = boundary;
result.cycles = struct2table(cycleRows);
result.first_cycle_edges = firstEdges;
result.final_state = struct('i_primary_A',state.x_A(1), ...
    'i_secondary_referred_A',state.x_A(2), ...
    'i_secondary_A',n*state.x_A(2), ...
    'i_magnetizing_A',state.x_A(1)-state.x_A(2), ...
    'v_primary_V',state.v_primary_V);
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
if ~isfield(initial,'boundary_source')
    initial.boundary_source = 'propagated_from_decision';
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

function [state,boundary,prefix] = propagate_to_boundary( ...
    state,initial,parameters,matrices)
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
    steps = mod(-localSlot,sampleCount);
end

n = parameters.n_primary_secondary;
primaryPeak = abs(state.x_A(1));
secondaryPeak = n*abs(state.x_A(2));
for step = 0:(steps-1)
    slot = localSlot+step;
    primaryState = square_bridge_state(slot,sampleCount);
    secondaryState = square_bridge_state( ...
        slot-initial.phi_active_level,sampleCount);
    [state.x_A,~] = v003_dab_coupled_segment(state.x_A, ...
        state.v_primary_V,initial.v_lv_V,primaryState,secondaryState, ...
        parameters,matrices);
    primaryPeak = max(primaryPeak,abs(state.x_A(1)));
    secondaryPeak = max(secondaryPeak,n*abs(state.x_A(2)));
end

boundary = state_to_boundary(state,parameters);
prefix = struct('steps',steps,'delay_s',steps*parameters.time_step_s, ...
    'local_slot_at_decision',mod(localSlot,sampleCount), ...
    'boundary_source',initial.boundary_source, ...
    'Ipk_primary_A',primaryPeak,'Ipk_secondary_A',secondaryPeak);
end

function [state,cycle,edges] = propagate_cycle( ...
    state,vLv,inputPower,phiLevel,deltaLevel,C1,parameters,matrices)
sampleCount = parameters.samples_per_period;
period = sampleCount*parameters.time_step_s;
n = parameters.n_primary_secondary;
vPrimary = state.v_primary_V;
primaryEdge = zeros(sampleCount+1,1);
secondaryReferredEdge = zeros(sampleCount+1,1);
primaryEdge(1) = state.x_A(1);
secondaryReferredEdge(1) = state.x_A(2);
primarySquared = 0.0;
secondaryReferredSquared = 0.0;
primaryEnergy = 0.0;
secondaryEnergy = 0.0;
magneticStart = 0.5*state.x_A.'*matrices.M_H*state.x_A;
for slot = 0:(sampleCount-1)
    primaryState = eps_primary_state(slot,deltaLevel,sampleCount);
    secondaryState = square_bridge_state(slot-phiLevel,sampleCount);
    [state.x_A,segment] = v003_dab_coupled_segment(state.x_A, ...
        vPrimary,vLv,primaryState,secondaryState,parameters,matrices);
    primarySquared = primarySquared+ ...
        segment.primary_squared_integral_A2s;
    secondaryReferredSquared = secondaryReferredSquared+ ...
        segment.secondary_referred_squared_integral_A2s;
    primaryEnergy = primaryEnergy+vPrimary*primaryState* ...
        segment.primary_integral_As;
    secondaryEnergy = secondaryEnergy+vLv*secondaryState* ...
        segment.secondary_integral_As;
    primaryEdge(slot+2) = state.x_A(1);
    secondaryReferredEdge(slot+2) = state.x_A(2);
end

Pprimary = primaryEnergy/period;
Psecondary = secondaryEnergy/period;
IrmsPrimary = sqrt(max(primarySquared/period,0.0));
IrmsSecondaryReferred = sqrt(max(secondaryReferredSquared/period,0.0));
IrmsSecondary = n*IrmsSecondaryReferred;
conductionLoss = matrices.R_primary_series_Ohm*IrmsPrimary^2+ ...
    matrices.R_secondary_referred_Ohm*IrmsSecondaryReferred^2;
magneticEnd = 0.5*state.x_A.'*matrices.M_H*state.x_A;
dVdt = (inputPower-Pprimary)/(C1*max(abs(vPrimary),10.0));
storedEnergy = max(0.5*C1*vPrimary^2+period*(inputPower-Pprimary),0.0);
state.v_primary_V = sqrt(2.0*storedEnergy/C1);

secondaryEdge = n*secondaryReferredEdge;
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
cycle.magnetic_energy_change_J = magneticEnd-magneticStart;
cycle.power_balance_error_W = Pprimary-Psecondary-conductionLoss- ...
    cycle.magnetic_energy_change_J/period;
cycle.dVpri_dt_V_per_s = dVdt;
cycle.Ipk_primary_A = max(abs(primaryEdge));
cycle.Irms_primary_A = IrmsPrimary;
cycle.Ipk_secondary_A = max(abs(secondaryEdge));
cycle.Irms_secondary_A = IrmsSecondary;
cycle.end_primary_A = primaryEdge(end);
cycle.end_secondary_referred_A = secondaryReferredEdge(end);
cycle.end_secondary_A = secondaryEdge(end);
cycle.end_magnetizing_A = primaryEdge(end)-secondaryReferredEdge(end);
cycle.identity_error_A = 0.0;
cycle.primary_peak_pass = cycle.Ipk_primary_A <= ...
    parameters.primary_peak_screen_A;
cycle.secondary_peak_pass = cycle.Ipk_secondary_A <= ...
    parameters.secondary_peak_screen_A;
edges = struct('primary_A',primaryEdge, ...
    'secondary_referred_A',secondaryReferredEdge, ...
    'secondary_A',secondaryEdge, ...
    'magnetizing_A',primaryEdge-secondaryReferredEdge);
end

function boundary = state_to_boundary(state,parameters)
n = parameters.n_primary_secondary;
boundary = struct('primary_A',state.x_A(1), ...
    'secondary_referred_A',state.x_A(2), ...
    'secondary_A',n*state.x_A(2), ...
    'magnetizing_A',state.x_A(1)-state.x_A(2), ...
    'identity_error_A',0.0);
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
    'magnetic_energy_change_J',0.0,'power_balance_error_W',0.0, ...
    'dVpri_dt_V_per_s',0.0,'Ipk_primary_A',0.0, ...
    'Irms_primary_A',0.0,'Ipk_secondary_A',0.0, ...
    'Irms_secondary_A',0.0,'end_primary_A',0.0, ...
    'end_secondary_referred_A',0.0,'end_secondary_A',0.0, ...
    'end_magnetizing_A',0.0,'identity_error_A',0.0, ...
    'primary_peak_pass',false,'secondary_peak_pass',false);
end
