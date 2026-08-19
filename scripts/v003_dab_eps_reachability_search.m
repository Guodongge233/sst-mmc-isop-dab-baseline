function search = v003_dab_eps_reachability_search( ...
    initial,requiredPrimary_W,parameters,options)
%V003_DAB_EPS_REACHABILITY_SEARCH Deterministic finite-horizon EPS search.
% Pruning is limited to the stated physical requirements: both current
% screens, the same-power window, and Pprimary >= the C1 input power. There
% is no beam width, module exception, or time exception.

if nargin < 4
    options = struct();
end
options = defaults(options);
powerTolerance = max(options.power_tolerance_floor_W, ...
    options.power_tolerance_ratio*max(abs(requiredPrimary_W),1.0));
phiLevels = -options.phi_level_limit:options.phi_level_limit;
deltaLevels = 0:2:options.delta_level_limit;

probe = v003_dab_eps_state_trajectory(initial, ...
    struct('phi_level',0,'delta_level',0),parameters);
boundaryInitial = initial;
boundaryInitial.at_cycle_boundary = true;
boundaryInitial.decision_time_s = initial.decision_time_s+ ...
    probe.prefix.delay_s;
boundaryInitial.i_primary_A = probe.boundary.primary_A;
boundaryInitial.i_secondary_A = probe.boundary.secondary_A;
boundaryInitial.i_magnetizing_A = ...
    probe.boundary.magnetizing_A;

nodes = initial_node(boundaryInitial);
nodeCount = zeros(options.horizon_cycles+1,1);
nodeCount(1) = 1;
rejectedCurrent = zeros(options.horizon_cycles,1);
rejectedPowerWindow = zeros(options.horizon_cycles,1);
rejectedC1Input = zeros(options.horizon_cycles,1);
for depth = 1:options.horizon_cycles
    nextNodes = repmat(empty_node(),0,1);
    for nodeIndex = 1:numel(nodes)
        node = nodes(nodeIndex);
        nodeInitial = boundaryInitial;
        nodeInitial.i_primary_A = node.i_primary_A;
        nodeInitial.i_secondary_A = node.i_secondary_A;
        nodeInitial.i_magnetizing_A = node.i_magnetizing_A;
        nodeInitial.v_primary_V = node.v_primary_V;
        for deltaIndex = 1:numel(deltaLevels)
            for phiIndex = 1:numel(phiLevels)
                phiLevel = phiLevels(phiIndex);
                deltaLevel = deltaLevels(deltaIndex);
                trajectory = v003_dab_eps_state_trajectory(nodeInitial, ...
                    struct('phi_level',phiLevel, ...
                    'delta_level',deltaLevel),parameters);
                cycle = trajectory.cycles(1,:);
                if ~(cycle.primary_peak_pass && cycle.secondary_peak_pass)
                    rejectedCurrent(depth) = rejectedCurrent(depth)+1;
                    continue;
                end
                if abs(cycle.Pprimary_W-requiredPrimary_W) > powerTolerance
                    rejectedPowerWindow(depth) = ...
                        rejectedPowerWindow(depth)+1;
                    continue;
                end
                if cycle.Pprimary_W+1.0e-9 < initial.input_power_W
                    rejectedC1Input(depth) = rejectedC1Input(depth)+1;
                    continue;
                end
                child = empty_node();
                child.i_primary_A = cycle.end_primary_A;
                child.i_secondary_A = cycle.end_secondary_A;
                child.i_magnetizing_A = ...
                    cycle.end_magnetizing_A;
                child.v_primary_V = cycle.Vpri_end_V;
                child.phi_sequence = [node.phi_sequence phiLevel];
                child.delta_sequence = [node.delta_sequence deltaLevel];
                child.Pprimary_sequence_W = ...
                    [node.Pprimary_sequence_W cycle.Pprimary_W];
                child.Psecondary_sequence_W = ...
                    [node.Psecondary_sequence_W cycle.Psecondary_W];
                child.Ipk_primary_sequence_A = ...
                    [node.Ipk_primary_sequence_A cycle.Ipk_primary_A];
                child.Ipk_secondary_sequence_A = ...
                    [node.Ipk_secondary_sequence_A cycle.Ipk_secondary_A];
                child.Irms_primary_sequence_A = ...
                    [node.Irms_primary_sequence_A cycle.Irms_primary_A];
                child.Irms_secondary_sequence_A = ...
                    [node.Irms_secondary_sequence_A cycle.Irms_secondary_A];
                child.Vpri_end_sequence_V = ...
                    [node.Vpri_end_sequence_V cycle.Vpri_end_V];
                child.dVpri_dt_sequence_V_per_s = ...
                    [node.dVpri_dt_sequence_V_per_s cycle.dVpri_dt_V_per_s];
                child.max_normalized_peak = max( ...
                    [node.max_normalized_peak, ...
                    cycle.Ipk_primary_A/parameters.primary_peak_screen_A, ...
                    cycle.Ipk_secondary_A/parameters.secondary_peak_screen_A]);
                nextNodes(end+1,1) = child; %#ok<AGROW>
            end
        end
    end
    nodes = nextNodes;
    nodeCount(depth+1) = numel(nodes);
    if isempty(nodes)
        break;
    end
end

search = struct();
search.reachable = ~isempty(nodes) && ...
    numel(nodes(1).phi_sequence) == options.horizon_cycles;
search.horizon_cycles = options.horizon_cycles;
search.horizon_s = options.horizon_cycles/parameters.fs_Hz;
search.state_definition = ...
    'IdcL, Isec/n, Vpri; ImagDab=IdcL-Isec/n';
search.pruning = [ ...
    'restricted subset: each cycle satisfies both current screens, ' ...
    'abs(Pprimary-Ptarget)<=power tolerance, and Pprimary>=C1 input; ' ...
    'no claim of global reachability'];
search.power_target_W = requiredPrimary_W;
search.power_tolerance_W = powerTolerance;
search.input_power_W = initial.input_power_W;
search.boundary = probe.boundary;
search.prefix = probe.prefix;
search.node_count_by_depth = nodeCount;
search.rejected_current_by_depth = rejectedCurrent;
search.rejected_power_window_by_depth = rejectedPowerWindow;
search.rejected_C1_input_by_depth = rejectedC1Input;
search.final_node_count = numel(nodes);
search.best = empty_node();
if search.reachable
    scores = zeros(numel(nodes),3);
    for index = 1:numel(nodes)
        scores(index,:) = [nodes(index).max_normalized_peak, ...
            nodes(index).v_primary_V, ...
            sum(abs(nodes(index).Pprimary_sequence_W-requiredPrimary_W))];
    end
    [~,order] = sortrows(scores,[1 2 3]);
    search.best = nodes(order(1));
end
end

function node = initial_node(initial)
node = empty_node();
node.i_primary_A = initial.i_primary_A;
node.i_secondary_A = initial.i_secondary_A;
node.i_magnetizing_A = initial.i_magnetizing_A;
node.v_primary_V = initial.v_primary_V;
node.max_normalized_peak = 0.0;
end

function node = empty_node()
node = struct('i_primary_A',0.0,'i_secondary_A',0.0, ...
    'i_magnetizing_A',0.0,'v_primary_V',0.0, ...
    'phi_sequence',zeros(1,0),'delta_sequence',zeros(1,0), ...
    'Pprimary_sequence_W',zeros(1,0), ...
    'Psecondary_sequence_W',zeros(1,0), ...
    'Ipk_primary_sequence_A',zeros(1,0), ...
    'Ipk_secondary_sequence_A',zeros(1,0), ...
    'Irms_primary_sequence_A',zeros(1,0), ...
    'Irms_secondary_sequence_A',zeros(1,0), ...
    'Vpri_end_sequence_V',zeros(1,0), ...
    'dVpri_dt_sequence_V_per_s',zeros(1,0), ...
    'max_normalized_peak',0.0);
end

function options = defaults(options)
if ~isfield(options,'horizon_cycles')
    options.horizon_cycles = 4;
end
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
