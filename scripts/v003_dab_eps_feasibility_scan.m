function scan = v003_dab_eps_feasibility_scan( ...
    pointId,vPrimary,vLv,pRequired_W,parameters,options)
%V003_DAB_EPS_FEASIBILITY_SCAN Quantized offline SPS/EPS comparison.

if nargin < 6
    options = struct();
end
options = apply_defaults(options);
quantum = 2.0*pi*parameters.fs_Hz*parameters.time_step_s;
phiLevels = -options.phi_level_limit:options.phi_level_limit;
% Symmetric +/-delta/2 bridge edges require integer half-shifts. At the
% physical 1 us gate grid this makes the realizable set the even members of
% the requested delta_level=0..24 range.
deltaLevels = 0:2:options.delta_level_limit;
candidateCount = numel(phiLevels)*numel(deltaLevels);

point = strings(candidateCount,1);
modulation = strings(candidateCount,1);
phiLevel = zeros(candidateCount,1);
deltaLevel = zeros(candidateCount,1);
phi = zeros(candidateCount,1);
delta = zeros(candidateCount,1);
Pprimary = zeros(candidateCount,1);
Psecondary = zeros(candidateCount,1);
Pcopper = zeros(candidateCount,1);
powerError = zeros(candidateCount,1);
IpkPrimary = zeros(candidateCount,1);
IrmsPrimary = zeros(candidateCount,1);
IpkSecondary = zeros(candidateCount,1);
IrmsSecondary = zeros(candidateCount,1);
primaryPass = false(candidateCount,1);
secondaryPass = false(candidateCount,1);
boundaryError = zeros(candidateCount,1);
powerBalanceError = zeros(candidateCount,1);
primaryZeroVoltSeconds = zeros(candidateCount,1);
secondaryZeroVoltSeconds = zeros(candidateCount,1);
row = 0;
for deltaIndex = 1:numel(deltaLevels)
    for phiIndex = 1:numel(phiLevels)
        row = row+1;
        phiLevel(row) = phiLevels(phiIndex);
        deltaLevel(row) = deltaLevels(deltaIndex);
        phi(row) = phiLevel(row)*quantum;
        delta(row) = deltaLevel(row)*quantum;
        cycle = v003_dab_symmetric_eps_cycle( ...
            vPrimary,vLv,phi(row),delta(row),parameters);
        point(row) = string(pointId);
        if deltaLevel(row) == 0
            modulation(row) = "SPS";
        else
            modulation(row) = "EPS";
        end
        Pprimary(row) = cycle.Pprimary_W;
        Psecondary(row) = cycle.Psecondary_W;
        Pcopper(row) = cycle.Pcopper_W;
        powerError(row) = cycle.Pprimary_W-pRequired_W;
        IpkPrimary(row) = cycle.Ipk_primary_A;
        IrmsPrimary(row) = cycle.Irms_primary_A;
        IpkSecondary(row) = cycle.Ipk_secondary_A;
        IrmsSecondary(row) = cycle.Irms_secondary_A;
        primaryPass(row) = IpkPrimary(row) <= ...
            parameters.primary_peak_screen_A;
        secondaryPass(row) = IpkSecondary(row) <= ...
            parameters.secondary_peak_screen_A;
        boundaryError(row) = cycle.boundary_error_A;
        powerBalanceError(row) = cycle.power_balance_error_W;
        primaryZeroVoltSeconds(row) = cycle.primary_zero_volt_seconds;
        secondaryZeroVoltSeconds(row) = cycle.secondary_zero_volt_seconds;
    end
end
powerTolerance = max(options.power_tolerance_floor_W, ...
    options.power_tolerance_ratio*max(abs(pRequired_W),1.0));
withinTolerance = abs(powerError) <= powerTolerance;

candidates = table(point,modulation,phiLevel,deltaLevel,phi,delta, ...
    Pprimary,Psecondary,Pcopper,repmat(pRequired_W,candidateCount,1), ...
    powerError,repmat(powerTolerance,candidateCount,1),withinTolerance, ...
    IpkPrimary,IrmsPrimary,IpkSecondary,IrmsSecondary,primaryPass, ...
    secondaryPass,boundaryError,powerBalanceError, ...
    primaryZeroVoltSeconds,secondaryZeroVoltSeconds, ...
    'VariableNames',{'point_id','modulation','phi_level','delta_level', ...
    'phi_rad','delta_rad','Pprimary_W','Psecondary_W','Pcopper_W', ...
    'P_required_W','power_error_W','power_tolerance_W', ...
    'within_power_tolerance','Ipk_primary_A','Irms_primary_A', ...
    'Ipk_secondary_A','Irms_secondary_A','primary_peak_pass', ...
    'secondary_peak_pass','boundary_error_A','power_balance_error_W', ...
    'primary_zero_volt_seconds','secondary_zero_volt_seconds'});

spsRows = candidates.modulation == "SPS";
epsRows = candidates.modulation == "EPS";
spsBest = closest_power_then_current(candidates,spsRows);
epsPeak = minimum_current_at_power(candidates,epsRows,'Ipk_primary_A');
epsRms = minimum_current_at_power(candidates,epsRows,'Irms_primary_A');
pareto = pareto_at_power(candidates,epsRows);

scan = struct();
scan.point_id = char(string(pointId));
scan.quantum_rad = quantum;
scan.options = options;
scan.candidates = candidates;
scan.sps_best = spsBest;
scan.eps_min_ipk = epsPeak;
scan.eps_min_irms = epsRms;
scan.pareto = pareto;
end

function row = closest_power_then_current(candidates,mask)
subset = candidates(mask,:);
[~,order] = sortrows([abs(subset.power_error_W),subset.Ipk_primary_A], ...
    [1 2]);
row = subset(order(1),:);
end

function row = minimum_current_at_power(candidates,mask,currentName)
eligible = mask & candidates.within_power_tolerance;
if ~any(eligible)
    subset = candidates(mask,:);
    minimumError = min(abs(subset.power_error_W));
    errorBand = abs(subset.power_error_W) <= minimumError+1.0e-9;
    subset = subset(errorBand,:);
else
    subset = candidates(eligible,:);
end
[~,index] = min(subset.(currentName));
row = subset(index,:);
end

function rows = pareto_at_power(candidates,mask)
eligible = candidates(mask & candidates.within_power_tolerance,:);
if isempty(eligible)
    rows = candidates(false(height(candidates),1),:);
    return;
end
dominated = false(height(eligible),1);
for first = 1:height(eligible)
    for second = 1:height(eligible)
        noWorse = abs(eligible.power_error_W(second)) <= ...
            abs(eligible.power_error_W(first)) && ...
            eligible.Ipk_primary_A(second) <= eligible.Ipk_primary_A(first) && ...
            eligible.Irms_primary_A(second) <= eligible.Irms_primary_A(first);
        strictlyBetter = abs(eligible.power_error_W(second)) < ...
            abs(eligible.power_error_W(first)) || ...
            eligible.Ipk_primary_A(second) < eligible.Ipk_primary_A(first) || ...
            eligible.Irms_primary_A(second) < eligible.Irms_primary_A(first);
        dominated(first) = dominated(first) || (noWorse && strictlyBetter);
    end
end
rows = sortrows(eligible(~dominated,:), ...
    {'Ipk_primary_A','Irms_primary_A','power_error_W'});
end

function options = apply_defaults(options)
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
validateattributes(options.phi_level_limit,{'numeric'}, ...
    {'scalar','integer','nonnegative'});
validateattributes(options.delta_level_limit,{'numeric'}, ...
    {'scalar','integer','nonnegative','<=',24});
end
