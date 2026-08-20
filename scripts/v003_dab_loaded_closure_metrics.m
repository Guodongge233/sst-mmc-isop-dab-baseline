function metrics = v003_dab_loaded_closure_metrics( ...
    cycles,windowStart_s,windowEnd_s,windowEnabled)
%V003_DAB_LOADED_CLOSURE_METRICS Integral DAB closure on complete cycles.
% Pnum is positive numerical dissipation reconstructed from module-local
% Tustin/Backward Euler current jumps. It is subtracted from primary input.

required = {'cycle_start_s','cycle_end_s','complete', ...
    'Ppri_W','Psec_W','Pcu_W','Pnum_W','Wmag_start_J','Wmag_end_J'};
assert(istable(cycles),'V003:DabClosure:Table', ...
    'Cycle data must be supplied as a table.');
assert(all(ismember(required,cycles.Properties.VariableNames)), ...
    'V003:DabClosure:Schema','Cycle table is missing required variables.');

metrics = empty_metrics(windowStart_s,windowEnd_s);
if nargin < 4
    windowEnabled = true;
end
if ~logical(windowEnabled) || ...
        ~(isfinite(windowStart_s) && isfinite(windowEnd_s) && ...
        windowEnd_s > windowStart_s) || isempty(cycles)
    return;
end

duration = cycles.cycle_end_s-cycles.cycle_start_s;
positiveDuration = duration(isfinite(duration) & duration > 0.0);
if isempty(positiveDuration)
    return;
end
period = median(positiveDuration);
tol = max(1.0e-9,1.0e-6*period);
expectedStart = ceil((windowStart_s-tol)/period)*period;
expectedEnd = floor((windowEnd_s+tol)/period)*period;
use = logical(cycles.complete) & ...
    cycles.cycle_start_s >= expectedStart-tol & ...
    cycles.cycle_end_s <= expectedEnd+tol;
selected = cycles(use,:);
if isempty(selected) || expectedEnd <= expectedStart+tol
    return;
end

[~,order] = sort(selected.cycle_start_s);
selected = selected(order,:);
selectedDuration = selected.cycle_end_s-selected.cycle_start_s;
finiteData = all(isfinite([selectedDuration selected.Ppri_W ...
    selected.Psec_W selected.Pcu_W selected.Pnum_W ...
    selected.Wmag_start_J selected.Wmag_end_J]),2);
contiguous = all(abs(selected.cycle_start_s(2:end)- ...
    selected.cycle_end_s(1:end-1)) <= tol);
fullCoverage = abs(selected.cycle_start_s(1)-expectedStart) <= tol && ...
    abs(selected.cycle_end_s(end)-expectedEnd) <= tol;
if ~all(finiteData) || ~contiguous || ~fullCoverage
    return;
end

ePrimary = sum(selected.Ppri_W.*selectedDuration);
eSecondary = sum(selected.Psec_W.*selectedDuration);
eCopper = sum(selected.Pcu_W.*selectedDuration);
eNumerical = sum(selected.Pnum_W.*selectedDuration);
dWmag = selected.Wmag_end_J(end)-selected.Wmag_start_J(1);
eErrorRaw = ePrimary-eSecondary-eCopper-dWmag;
eErrorCorrected = eErrorRaw-eNumerical;
eThrough = sum(0.5*(abs(selected.Ppri_W)+ ...
    abs(selected.Psec_W)).*selectedDuration);
if ~(isfinite(eThrough) && eThrough > eps(max(abs(ePrimary),1.0)))
    return;
end

totalDuration = sum(selectedDuration);
closureRatio = abs(eErrorCorrected)/eThrough;
metrics.applicable = true;
metrics.status = metric_status(closureRatio < 0.05);
metrics.pass = closureRatio < 0.05;
metrics.required_pass = metrics.pass;
metrics.window_start_s = selected.cycle_start_s(1);
metrics.window_end_s = selected.cycle_end_s(end);
metrics.window_duration_s = totalDuration;
metrics.complete_cycle_count = height(selected);
metrics.P_DAB_input_W = ePrimary/totalDuration;
metrics.P_DAB_actual_W = eSecondary/totalDuration;
metrics.E_primary_J = ePrimary;
metrics.E_secondary_J = eSecondary;
metrics.E_copper_J = eCopper;
metrics.E_numerical_J = eNumerical;
metrics.delta_Wmag_J = dWmag;
metrics.E_error_raw_J = eErrorRaw;
metrics.E_error_corrected_J = eErrorCorrected;
metrics.E_through_J = eThrough;
metrics.raw_closure_ratio = abs(eErrorRaw)/eThrough;
metrics.closure_ratio = closureRatio;
metrics.closure_limit = 0.05;
end

function metrics = empty_metrics(windowStart_s,windowEnd_s)
metrics = struct();
metrics.applicable = false;
metrics.status = "not_applicable";
metrics.pass = false;
metrics.required_pass = true;
metrics.window_start_s = windowStart_s;
metrics.window_end_s = windowEnd_s;
metrics.window_duration_s = 0.0;
metrics.complete_cycle_count = 0;
metrics.P_DAB_input_W = NaN;
metrics.P_DAB_actual_W = NaN;
metrics.E_primary_J = NaN;
metrics.E_secondary_J = NaN;
metrics.E_copper_J = NaN;
metrics.E_numerical_J = NaN;
metrics.delta_Wmag_J = NaN;
metrics.E_error_raw_J = NaN;
metrics.E_error_corrected_J = NaN;
metrics.E_through_J = NaN;
metrics.raw_closure_ratio = NaN;
metrics.closure_ratio = NaN;
metrics.closure_limit = 0.05;
end

function status = metric_status(pass)
if pass
    status = "pass";
else
    status = "fail";
end
end
