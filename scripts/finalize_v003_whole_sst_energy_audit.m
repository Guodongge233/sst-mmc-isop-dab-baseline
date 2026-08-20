function [result,trace] = finalize_v003_whole_sst_energy_audit( ...
    result,trace,cfg,limits)
%FINALIZE_V003_WHOLE_SST_ENERGY_AUDIT Robust integer-cycle energy ledger.
% Evaluate conservation over 1 ms (20 complete DAB switching periods).
% This avoids differentiating switching ripple while retaining task-scale
% transients. Measured TBE event damping is a numerical loss, not a plant
% component loss.

isTbe = isfield(cfg,'powerguiSolver') && ...
    contains(string(cfg.powerguiSolver),'Tustin/Backward Euler');
if isTbe && ismember('P_DAB_tbe_module_event_W', ...
        trace.Properties.VariableNames)
    pNumerical = trace.P_DAB_tbe_module_event_W;
else
    pNumerical = zeros(height(trace),1);
end
t = trace.time_s;
dt = median(diff(t));
targetAuditWindow = 1.0e-3;
windowCycles = min(max(round(targetAuditWindow/dt),1), ...
    max(floor(height(trace)/2),1));
auditWindow = windowCycles*dt;
% P_loss_total_est_W is the measured MMC input-to-DAB-primary loss estimate.
% DAB copper is downstream of that boundary and is therefore deducted once.
pDabCopper = trace.P_DAB_copper_W;
pNet = trace.P_ac_true_W-trace.P_load_W- ...
    trace.P_loss_total_est_W-pDabCopper-pNumerical;
rAudit = nan(height(trace),1);
for k = windowCycles+1:height(trace)
    elapsed = t(k)-t(k-windowCycles);
    pAverage = mean(pNet(k-windowCycles+1:k));
    dWEnergy = (trace.W_total_J(k)-trace.W_total_J(k-windowCycles))/ ...
        max(elapsed,eps);
    rAudit(k) = pAverage-dWEnergy;
end
normalStart = result.ledger_normal_start_s+auditWindow;
normal = t >= normalStart & isfinite(rAudit);
if nnz(normal) < 4
    normal = isfinite(rAudit) & ...
        (1:height(trace)).' > floor(0.75*height(trace));
end
if ~any(normal)
    normal = isfinite(rAudit);
end
assert(any(normal),'V003:Ledger:AuditSamples', ...
    'Insufficient finite samples for the whole-SST energy audit.');

result.whole_sst_residual_switch_cycle_rms_W = ...
    result.whole_sst_residual_rms_W;
result.whole_sst_residual_switch_cycle_mean_W = ...
    result.whole_sst_residual_mean_W;
result.whole_sst_numerical_loss_mean_W = mean(pNumerical(normal));
result.whole_sst_dab_copper_loss_mean_W = mean(pDabCopper(normal));
result.whole_sst_energy_audit_window_s = auditWindow;
result.whole_sst_residual_rms_W = sqrt(mean(rAudit(normal).^2));
result.whole_sst_residual_mean_W = mean(rAudit(normal));
result.power_ledger_pass = ...
    result.whole_sst_residual_rms_W <= limits.power_balance_rms_max_W && ...
    abs(result.whole_sst_residual_mean_W) <= ...
    limits.power_balance_mean_max_W && result.power_sign_consistent;
trace.P_DAB_numerical_selected_W = pNumerical;
trace.r_whole_SST_energy_window_W = rAudit;
end
