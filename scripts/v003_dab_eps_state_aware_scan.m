function scan = v003_dab_eps_state_aware_scan(point,parameters,options)
%V003_DAB_EPS_STATE_AWARE_SCAN First-cycle scan from a logged DAB state.

if nargin < 3
    options = struct();
end
options = defaults(options);
phiLevels = -options.phi_level_limit:options.phi_level_limit;
deltaLevels = 0:2:options.delta_level_limit;
candidateCount = numel(phiLevels)*numel(deltaLevels);
powerTolerance = max(options.power_tolerance_floor_W, ...
    options.power_tolerance_ratio*max(abs(point.P_required_primary_W),1.0));

initial = point_initial(point,parameters);
rows = repmat(empty_row(),candidateCount,1);
rowIndex = 0;
for deltaIndex = 1:numel(deltaLevels)
    for phiIndex = 1:numel(phiLevels)
        rowIndex = rowIndex+1;
        candidate = struct('phi_level',phiLevels(phiIndex), ...
            'delta_level',deltaLevels(deltaIndex));
        trajectory = v003_dab_eps_state_trajectory( ...
            initial,candidate,parameters);
        cycle = trajectory.cycles(1,:);
        row = empty_row();
        row.point_id = string(point.id);
        row.modulation = "EPS";
        if candidate.delta_level == 0
            row.modulation = "SPS";
        end
        row.phi_level = candidate.phi_level;
        row.delta_level = candidate.delta_level;
        row.phi_rad = cycle.phi_rad;
        row.delta_rad = cycle.delta_rad;
        row.boundary_primary_A = trajectory.boundary.primary_A;
        row.boundary_secondary_referred_A = ...
            trajectory.boundary.secondary_referred_A;
        row.boundary_secondary_A = trajectory.boundary.secondary_A;
        row.P_required_W = point.P_required_primary_W;
        row.Pinput_W = point.Pinput_module_W;
        row.Pprimary_W = cycle.Pprimary_W;
        row.Psecondary_W = cycle.Psecondary_W;
        row.Pconduction_loss_W = cycle.Pconduction_loss_W;
        row.power_error_W = cycle.Pprimary_W-point.P_required_primary_W;
        row.power_tolerance_W = powerTolerance;
        row.within_power_tolerance = abs(row.power_error_W) <= powerTolerance;
        row.C1_hold_pass = cycle.Pprimary_W >= point.Pinput_module_W;
        row.Ipk_primary_A = cycle.Ipk_primary_A;
        row.Irms_primary_A = cycle.Irms_primary_A;
        row.Ipk_secondary_A = cycle.Ipk_secondary_A;
        row.Irms_secondary_A = cycle.Irms_secondary_A;
        row.primary_peak_pass = cycle.primary_peak_pass;
        row.secondary_peak_pass = cycle.secondary_peak_pass;
        row.current_feasible = cycle.primary_peak_pass && ...
            cycle.secondary_peak_pass;
        row.dVpri_dt_V_per_s = cycle.dVpri_dt_V_per_s;
        row.Vpri_end_V = cycle.Vpri_end_V;
        row.end_primary_A = cycle.end_primary_A;
        row.end_secondary_A = cycle.end_secondary_A;
        row.end_magnetizing_A = cycle.end_magnetizing_A;
        rows(rowIndex) = row;
    end
end

candidates = struct2table(rows);
spsMask = candidates.modulation == "SPS";
epsMask = candidates.modulation == "EPS";
scan = struct();
scan.point_id = char(string(point.id));
scan.options = options;
scan.power_tolerance_W = powerTolerance;
scan.candidates = candidates;
scan.sps_best = minimum_current_at_power(candidates,spsMask, ...
    'Ipk_primary_A');
scan.sps_min_irms = minimum_current_at_power(candidates,spsMask, ...
    'Irms_primary_A');
scan.eps_min_ipk = minimum_current_at_power(candidates,epsMask, ...
    'Ipk_primary_A');
scan.eps_min_irms = minimum_current_at_power(candidates,epsMask, ...
    'Irms_primary_A');
scan.current_feasible_count = nnz(candidates.current_feasible);
feasiblePower = candidates.Pprimary_W(candidates.current_feasible);
scan.current_feasible_power_max_W = NaN;
if ~isempty(feasiblePower)
    scan.current_feasible_power_max_W = max(feasiblePower);
end
scan.current_and_power_feasible_count = nnz( ...
    candidates.current_feasible & candidates.within_power_tolerance);
scan.initial_identity_error_A = initial.i_primary_A- ...
    initial.i_secondary_A/parameters.n_primary_secondary- ...
    initial.i_magnetizing_A;
scan.boundary = struct('primary_A',candidates.boundary_primary_A(1), ...
    'secondary_referred_A',candidates.boundary_secondary_referred_A(1), ...
    'secondary_A',candidates.boundary_secondary_A(1));
end

function initial = point_initial(point,parameters)
useCheckpointBoundary = isfield(point,'boundary_time_s') && ...
    isfinite(point.boundary_time_s);
if useCheckpointBoundary
    initial = struct('decision_time_s',point.boundary_time_s, ...
        'module_index',point.module,'module_count',24, ...
        'i_primary_A',point.boundary_IdcL_A, ...
        'i_secondary_A',point.boundary_Isec_A, ...
        'i_magnetizing_A',point.boundary_Imag_state_A, ...
        'v_primary_V',point.boundary_Vpri_V, ...
        'v_lv_V',point.boundary_Vlv_V,'phi_active_level',0, ...
        'input_power_W',point.Pinput_module_W, ...
        'C1_F',parameters.C1_per_module_F,'at_cycle_boundary',true, ...
        'boundary_source','checkpoint_latch_sample');
else
    initial = struct('decision_time_s',point.time_s, ...
        'module_index',point.module,'module_count',24, ...
        'i_primary_A',point.IdcL_A,'i_secondary_A',point.Isec_A, ...
        'i_magnetizing_A',point.Imag_state_A,'v_primary_V',point.Vpri_V, ...
        'v_lv_V',point.Vlv_V,'phi_active_level',point.phi_active_level, ...
        'input_power_W',point.Pinput_module_W, ...
        'C1_F',parameters.C1_per_module_F,'at_cycle_boundary',false, ...
        'boundary_source','propagated_from_decision');
end
end

function row = minimum_current_at_power(candidates,mask,currentName)
eligible = mask & candidates.within_power_tolerance;
if ~any(eligible)
    subset = candidates(mask,:);
    minimumError = min(abs(subset.power_error_W));
    subset = subset(abs(subset.power_error_W) <= minimumError+1.0e-9,:);
else
    subset = candidates(eligible,:);
end
[~,index] = min(subset.(currentName));
row = subset(index,:);
end

function options = defaults(options)
if ~isfield(options,'phi_level_limit')
    options.phi_level_limit = 7;
end
if ~isfield(options,'delta_level_limit')
    options.delta_level_limit = 24;
end
if ~isfield(options,'power_tolerance_ratio')
    options.power_tolerance_ratio = 0.03;
end
if ~isfield(options,'power_tolerance_floor_W')
    options.power_tolerance_floor_W = 2.0e3;
end
end

function row = empty_row()
row = struct('point_id',"",'modulation',"",'phi_level',0, ...
    'delta_level',0,'phi_rad',0.0,'delta_rad',0.0, ...
    'boundary_primary_A',0.0,'boundary_secondary_referred_A',0.0, ...
    'boundary_secondary_A',0.0,'P_required_W',0.0, ...
    'Pinput_W',0.0,'Pprimary_W',0.0,'Psecondary_W',0.0, ...
    'Pconduction_loss_W',0.0,'power_error_W',0.0, ...
    'power_tolerance_W',0.0,'within_power_tolerance',false, ...
    'C1_hold_pass',false,'Ipk_primary_A',0.0,'Irms_primary_A',0.0, ...
    'Ipk_secondary_A',0.0,'Irms_secondary_A',0.0, ...
    'primary_peak_pass',false,'secondary_peak_pass',false, ...
    'current_feasible',false,'dVpri_dt_V_per_s',0.0, ...
    'Vpri_end_V',0.0,'end_primary_A',0.0,'end_secondary_A',0.0, ...
    'end_magnetizing_A',0.0);
end
