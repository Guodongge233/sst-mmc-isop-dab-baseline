function report = analyze_v003_ac2_energy_trajectory_route()
%ANALYZE_V003_AC2_ENERGY_TRAJECTORY_ROUTE Replay the manager data path.
% This is an offline counterfactual. It does not predict plant current.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(repoRoot,'controllers'));
caseId = 'E1_no_mvdc_cap_preview_full';
caseDir = fullfile(repoRoot,'results','repaired_v003',caseId);
saved = load(fullfile(caseDir,[caseId '.mat']),'data','result','manifest');
fixture = load(fullfile(repoRoot,'configs', ...
    'v003_ac2_full_horizon_forecast.mat'));

legacy = replay_manager(saved.data,fixture,false);
trajectory = replay_manager(saved.data,fixture,true);
t = saved.data.t;
loggedReserve = saved.data.dbg(:,57);
loggedFbsm = saved.data.dbg(:,65);
peakTime = saved.result.arm_current_raw_peak_time_s;
[~,peakIndex] = min(abs(t-peakTime));

legacyReserveRmse = rms(legacy.reserve_J-loggedReserve);
legacyFbsmRmse = rms(legacy.delta_fbsm_J-loggedFbsm);
legacyReserveMaxError = max(abs(legacy.reserve_J-loggedReserve));
legacyFbsmMaxError = max(abs(legacy.delta_fbsm_J-loggedFbsm));

eventMask = t >= 0.22 & t <= peakTime;
lateMask = t >= 0.45 & t <= 0.70;
[loggedEventStep,loggedEventSlope] = step_metrics( ...
    t(eventMask),loggedFbsm(eventMask));
[trajectoryEventStep,trajectoryEventSlope] = step_metrics( ...
    t(eventMask),trajectory.delta_fbsm_J(eventMask));
[trajectoryRise,trajectoryFall] = signed_slope_metrics( ...
    t,trajectory.reserve_J);

sourceAudit = source_route_audit(repoRoot);
averageLegacy = average_profile(fixture,false);
averageTrajectory = average_profile(fixture,true);
averagePass = average_profile_pass(averageTrajectory);
report = struct();
report.schema = 'v003_ac2_energy_trajectory_route_v1';
report.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
report.source_case = caseId;
report.golden_commit = 'ac2be24';
report.dynamic_plant_run = false;
report.single_hypothesis = [ ...
    'The manager computes a symmetric executable energy trajectory eHold ' ...
    'but the golden controller routes discontinuous eCommandHold to the plant.'];
report.single_mechanism = [ ...
    'Route the existing finite-candidate eHold trajectory to reserve ' ...
    'allocation and plant output.'];
report.new_control_parameter_count = 0;
report.mpc_weights_changed = false;
report.sign_specific_branch_added = false;
report.phase_specific_branch_added = false;
report.normalized_source_equal_except_route = ...
    sourceAudit.normalized_source_equal_except_route;
report.terminal_command_still_drives_allocation = ...
    sourceAudit.terminal_command_still_drives_allocation;
report.executable_trajectory_drives_allocation = ...
    sourceAudit.executable_trajectory_drives_allocation;
report.executable_trajectory_drives_output = ...
    sourceAudit.executable_trajectory_drives_output;
report.legacy_replay_reserve_rmse_J = legacyReserveRmse;
report.legacy_replay_fbsm_rmse_J = legacyFbsmRmse;
report.legacy_replay_reserve_max_error_J = legacyReserveMaxError;
report.legacy_replay_fbsm_max_error_J = legacyFbsmMaxError;
report.legacy_replay_forecast_now_rmse_W = rms( ...
    legacy.forecast_now_W-saved.data.dbg(:,53));
report.legacy_replay_forecast_end_rmse_W = rms( ...
    legacy.forecast_end_W-saved.data.dbg(:,54));
report.legacy_replay_exact_enough_for_magnitude_claim = ...
    legacyFbsmRmse <= 0.10e3 && legacyFbsmMaxError <= 0.50e3;
report.legacy_logged_event_step_J = loggedEventStep;
report.legacy_logged_event_slope_W = loggedEventSlope;
report.trajectory_event_step_J = trajectoryEventStep;
report.trajectory_event_slope_W = trajectoryEventSlope;
report.event_step_reduction_ratio = ...
    1.0-trajectoryEventStep/max(loggedEventStep,1.0);
report.event_slope_reduction_ratio = ...
    1.0-trajectoryEventSlope/max(loggedEventSlope,1.0);
report.logged_fbsm_target_at_peak_J = loggedFbsm(peakIndex);
report.trajectory_fbsm_target_at_peak_J = ...
    trajectory.delta_fbsm_J(peakIndex);
report.fbsm_target_reduction_at_peak_J = ...
    loggedFbsm(peakIndex)-trajectory.delta_fbsm_J(peakIndex);
report.trajectory_max_positive_reserve_slope_W = trajectoryRise;
report.trajectory_max_negative_reserve_slope_abs_W = trajectoryFall;
report.trajectory_allocation_error_max_J = ...
    max(abs(trajectory.allocation_error_J));
report.late_window_target_rms_difference_J = rms( ...
    trajectory.delta_fbsm_J(lateMask)-loggedFbsm(lateMask));
report.no_asymmetric_external_limiter = true;
report.average_model_dynamic_run = false;
report.average_model_candidate_vcap_min_V = ...
    min(averageTrajectory.vcap_V);
report.average_model_candidate_vcap_max_V = ...
    max(averageTrajectory.vcap_V);
report.average_model_candidate_vpri_min_V = ...
    min(averageTrajectory.vpri_V);
report.average_model_candidate_vpri_max_V = ...
    max(averageTrajectory.vpri_V);
report.average_model_candidate_allocation_error_max_J = ...
    max(abs(averageTrajectory.allocation_error_J));
report.average_model_candidate_infeasible_ratio = ...
    mean(averageTrajectory.infeasible >= 0.5);
report.average_model_candidate_final_reserve_J = ...
    averageTrajectory.reserve_J(end);
report.average_model_legacy_max_command_step_J = ...
    max(abs(diff(averageLegacy.reserve_J)));
report.average_model_candidate_max_trajectory_step_J = ...
    max(abs(diff(averageTrajectory.reserve_J)));
report.average_model_pass = averagePass;
report.offline_direction_pass = ...
    sourceAudit.normalized_source_equal_except_route && ...
    report.trajectory_allocation_error_max_J <= 1.0e-9 && ...
    report.fbsm_target_reduction_at_peak_J > 0.5e3 && ...
    report.event_step_reduction_ratio > 0.50 && averagePass;
report.dynamic_current_reduction_claimed = false;
report.saved_trace_magnitude_claimed = false;
report.short_switching_run_authorized = report.offline_direction_pass;
report.full_switching_run_authorized = false;

outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'ac2_energy_trajectory_route');
if ~exist(outDir,'dir')
    mkdir(outDir);
end
trace = table(t,loggedReserve,loggedFbsm,legacy.reserve_J, ...
    legacy.delta_fbsm_J,trajectory.reserve_J, ...
    trajectory.delta_fbsm_J,trajectory.delta_vpri_J, ...
    trajectory.reserve_rate_W,trajectory.allocation_error_J, ...
    'VariableNames',{'time_s','logged_reserve_J','logged_fbsm_J', ...
    'legacy_replay_reserve_J','legacy_replay_fbsm_J', ...
    'trajectory_reserve_J','trajectory_fbsm_J','trajectory_vpri_J', ...
    'trajectory_rate_W','trajectory_allocation_error_J'});
writetable(trace,fullfile(outDir, ...
    'ac2_energy_trajectory_route_trace.csv'));
writetable(averageLegacy,fullfile(outDir, ...
    'ac2_energy_trajectory_average_legacy.csv'));
writetable(averageTrajectory,fullfile(outDir, ...
    'ac2_energy_trajectory_average_candidate.csv'));
write_json(fullfile(outDir,'ac2_energy_trajectory_route_audit.json'),report);
make_figure(fullfile(outDir,'ac2_energy_trajectory_route.png'), ...
    saved.data,trace,peakTime);
make_average_figure(fullfile(outDir, ...
    'ac2_energy_trajectory_average.png'),averageLegacy,averageTrajectory);
disp(report);
end

function trace = average_profile(fixture,useTrajectory)
clear v003_task_energy_manager_core
clear v003_task_energy_trajectory_core
Ts = 1.0e-3;
t = (0.0:Ts:0.90)';
Csm = 1.8e-3;
Cpri = 720e-6;
VcapNom = 1097.0;
VpriNom = 20000.0/24.0;
PgridLimit = min(8.0e6,1.5*sqrt(2.0)*(10000.0/sqrt(3.0))*420.0);
loadPower = interp1(fixture.predTime_s,fixture.predPower_W,t, ...
    'linear','extrap');
pGrid = loadPower(1);
dFbsmPrevious = 0.0;
dVpriPrevious = 0.0;
x = zeros(numel(t),10);
for k = 1:numel(t)
    vcapValue = sqrt(max(VcapNom^2+ ...
        2.0*dFbsmPrevious/(132.0*Csm),1.0));
    vpriValue = sqrt(max(VpriNom^2+ ...
        2.0*dVpriPrevious/(24.0*Cpri),1.0));
    vcap = vcapValue*ones(1,132);
    vpri = vpriValue*ones(1,24);
    wFbsm = 132.0*0.5*Csm*vcapValue^2;
    wVpri = 24.0*0.5*Cpri*vpriValue^2;
    args = {t(k),1.0,fixture.predTime_s,fixture.predPower_W, ...
        fixture.predSigma_W,fixture.predN,fixture.predValid, ...
        fixture.predTimestamp_s,fixture.taskCancel, ...
        fixture.taskCancelTime_s,loadPower(k),pGrid,loadPower(k), ...
        0.0,wFbsm,wVpri,20000.0,vcap,vpri,0.0,Csm,Cpri, ...
        VcapNom,VpriNom,PgridLimit};
    if useTrajectory
        [reserve,~,~,dMvdc,dFbsm,dVpri,pRate,infeasible] = ...
            v003_task_energy_trajectory_core(args{:});
    else
        [reserve,~,~,dMvdc,dFbsm,dVpri,pRate,infeasible] = ...
            v003_task_energy_manager_core(args{:});
    end
    allocationError = reserve-dMvdc-dFbsm-dVpri;
    x(k,:) = [loadPower(k),pGrid,reserve,dFbsm,dVpri,pRate, ...
        infeasible,allocationError,vcapValue,vpriValue];
    alpha = 1.0-exp(-Ts/5.252e-3);
    pGrid = pGrid+alpha*(loadPower(k)+pRate-pGrid);
    dFbsmPrevious = dFbsm;
    dVpriPrevious = dVpri;
end
trace = array2table([t x],'VariableNames',{'time_s','load_W', ...
    'grid_W','reserve_J','delta_fbsm_J','delta_vpri_J', ...
    'reserve_rate_W','infeasible','allocation_error_J','vcap_V', ...
    'vpri_V'});
end

function pass = average_profile_pass(trace)
pass = min(trace.vcap_V) >= 0.90*1097.0 && ...
    max(trace.vcap_V) <= 1.10*1097.0 && ...
    min(trace.vpri_V) >= 0.70*(20000.0/24.0) && ...
    max(trace.vpri_V) <= 1.30*(20000.0/24.0) && ...
    max(abs(trace.allocation_error_J)) <= 1.0e-9 && ...
    max(abs(diff(trace.reserve_J))) <= 1.20e3+1.0e-9;
end

function trace = replay_manager(data,fixture,useTrajectory)
clear v003_task_energy_manager_core
clear v003_task_energy_trajectory_core
sampleTime = data.t;
t = (0.0:1.0e-3:sampleTime(end))';
dbg = interp1(sampleTime,data.dbg,t,'linear','extrap');
Csm = 1.8e-3;
Cpri = 720e-6;
VcapNom = 1097.0;
VpriNom = 20000.0/24.0;
PgridLimit = min(8.0e6,1.5*sqrt(2.0)*(10000.0/sqrt(3.0))*420.0);
x = zeros(numel(t),10);
for k = 1:numel(t)
    vcapValue = sqrt(max(2.0*dbg(k,221)/(132.0*Csm),1.0));
    vpriValue = sqrt(max(2.0*dbg(k,226)/(24.0*Cpri),1.0));
    vcap = vcapValue*ones(1,132);
    vpri = vpriValue*ones(1,24);
    args = {t(k),1.0,fixture.predTime_s,fixture.predPower_W, ...
        fixture.predSigma_W,fixture.predN,fixture.predValid, ...
        fixture.predTimestamp_s,fixture.taskCancel, ...
        fixture.taskCancelTime_s,dbg(k,236),dbg(k,88),dbg(k,233), ...
        0.0,dbg(k,221),dbg(k,226),dbg(k,243),vcap,vpri,0.0,Csm, ...
        Cpri,VcapNom,VpriNom,PgridLimit};
    if useTrajectory
        [reserve,~,~,dMvdc,dFbsm,dVpri,pRate,infeasible,~,~,~,~, ...
            forecastNow,forecastEnd] = ...
            v003_task_energy_trajectory_core(args{:});
    else
        [reserve,~,~,dMvdc,dFbsm,dVpri,pRate,infeasible,~,~,~,~, ...
            forecastNow,forecastEnd] = ...
            v003_task_energy_manager_core(args{:});
    end
    x(k,:) = [reserve,dMvdc,dFbsm,dVpri,pRate,infeasible, ...
        reserve-dMvdc-dFbsm-dVpri,dbg(k,236),forecastNow,forecastEnd];
end
sampled = interp1(t,x,sampleTime,'previous','extrap');
trace = array2table([sampleTime sampled],'VariableNames',{'time_s','reserve_J', ...
    'delta_mvdc_J','delta_fbsm_J','delta_vpri_J','reserve_rate_W', ...
    'infeasible','allocation_error_J','load_W','forecast_now_W', ...
    'forecast_end_W'});
end

function audit = source_route_audit(repoRoot)
legacy = fileread(fullfile(repoRoot,'controllers', ...
    'v003_task_energy_manager_core.m'));
candidate = fileread(fullfile(repoRoot,'controllers', ...
    'v003_task_energy_trajectory_core.m'));
legacy = strrep(legacy,sprintf('\r\n'),sprintf('\n'));
candidate = strrep(candidate,sprintf('\r\n'),sprintf('\n'));
candidate = strrep(candidate,'v003_task_energy_trajectory_core', ...
    'v003_task_energy_manager_core');
candidate = strrep(candidate, ...
    ['% Task-oriented robust energy trajectory governor for the MMC only.' ...
    newline '% The plant follows the finite-candidate executable trajectory eHold, not' ...
    newline '% the discontinuous terminal command eCommandHold.'], ...
    '% Task-oriented robust energy reference governor for the MMC only.');
candidate = strrep(candidate, ...
    'eHold,rhoReserve*mvdcUp,rhoReserve*mvdcDown,', ...
    'eCommandHold,rhoReserve*mvdcUp,rhoReserve*mvdcDown,');
candidate = strrep(candidate,'eReserve = eHold;', ...
    'eReserve = eCommandHold;');
audit = struct();
audit.normalized_source_equal_except_route = strcmp(candidate,legacy);
rawCandidate = fileread(fullfile(repoRoot,'controllers', ...
    'v003_task_energy_trajectory_core.m'));
audit.terminal_command_still_drives_allocation = contains(rawCandidate, ...
    ['allocate_reserve( ...' newline '            eCommandHold,']);
audit.executable_trajectory_drives_allocation = contains(rawCandidate, ...
    ['allocate_reserve( ...' newline '            eHold,']);
audit.executable_trajectory_drives_output = contains(rawCandidate, ...
    'eReserve = eHold;');
end

function [largestStep,largestSlope] = step_metrics(t,x)
dt = diff(t);
dx = abs(diff(x));
largestStep = max(dx);
largestSlope = max(dx./max(dt,eps));
end

function [rise,fall] = signed_slope_metrics(t,x)
slope = diff(x)./max(diff(t),eps);
rise = max([slope;0.0]);
fall = max([-slope;0.0]);
end

function write_json(fileName,value)
fid = fopen(fileName,'w');
assert(fid >= 0,'V003:Ac2Trajectory:Write','Cannot write JSON.');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
clear cleanup
end

function make_figure(fileName,data,trace,peakTime)
fig = figure('Visible','off','Color','w','Position',[80 60 1450 1000]);
layout = tiledlayout(fig,3,1,'TileSpacing','compact','Padding','compact');

ax = nexttile(layout); hold(ax,'on');
plot(ax,trace.time_s,trace.logged_fbsm_J/1.0e3,'k-', ...
    'LineWidth',1.2);
plot(ax,trace.time_s,trace.trajectory_fbsm_J/1.0e3, ...
    'Color',[0.05 0.43 0.67],'LineWidth',1.3);
xline(ax,peakTime,'--','golden arm peak');
xlim(ax,[0.25 0.33]); ylabel(ax,'FBSM target (kJ)');
legend(ax,{'golden terminal command','existing MPC trajectory'}, ...
    'Location','northwest'); grid(ax,'on');

ax = nexttile(layout); hold(ax,'on');
plot(ax,data.tArm,data.armEnvelope,'Color',[0.15 0.15 0.15], ...
    'LineWidth',0.9);
yline(ax,1200,'--','1200 A');
xline(ax,peakTime,'--','golden arm peak');
xlim(ax,[0.25 0.33]); ylabel(ax,'Golden raw arm envelope (A)');
grid(ax,'on');

ax = nexttile(layout); hold(ax,'on');
plot(ax,trace.time_s,trace.logged_fbsm_J/1.0e3,'k-', ...
    'LineWidth',1.0);
plot(ax,trace.time_s,trace.trajectory_fbsm_J/1.0e3, ...
    'Color',[0.05 0.43 0.67],'LineWidth',1.2);
yline(ax,0,'--'); xlim(ax,[0.42 0.72]);
ylabel(ax,'FBSM target (kJ)'); xlabel(ax,'Continuous time (s)');
title(ax,'Same executable trajectory route for charge and discharge');
grid(ax,'on');

title(layout,['ac2be24 offline data-route replay; ' ...
    'no plant-current prediction']);
exportgraphics(fig,fileName,'Resolution',180);
close(fig);
end

function make_average_figure(fileName,legacy,trajectory)
fig = figure('Visible','off','Color','w','Position',[80 60 1450 1000]);
layout = tiledlayout(fig,3,1,'TileSpacing','compact','Padding','compact');

ax = nexttile(layout); hold(ax,'on');
plot(ax,trajectory.time_s,trajectory.load_W/1.0e6,'k-', ...
    'LineWidth',1.2);
plot(ax,trajectory.time_s,trajectory.grid_W/1.0e6, ...
    'Color',[0.05 0.43 0.67],'LineWidth',1.2);
ylabel(ax,'Power (MW)');
legend(ax,{'task load','average grid path'},'Location','northwest');
grid(ax,'on');

ax = nexttile(layout); hold(ax,'on');
plot(ax,legacy.time_s,legacy.reserve_J/1.0e3, ...
    'Color',[0.72 0.20 0.16],'LineWidth',1.0);
plot(ax,trajectory.time_s,trajectory.reserve_J/1.0e3, ...
    'Color',[0.05 0.43 0.67],'LineWidth',1.2);
ylabel(ax,'Reserve (kJ)');
legend(ax,{'terminal command route','MPC trajectory route'}, ...
    'Location','northwest');
grid(ax,'on');

ax = nexttile(layout); hold(ax,'on');
plot(ax,trajectory.time_s,trajectory.vcap_V, ...
    'Color',[0.14 0.50 0.30],'LineWidth',1.2);
plot(ax,trajectory.time_s,trajectory.vpri_V, ...
    'Color',[0.58 0.31 0.68],'LineWidth',1.2);
yline(ax,0.90*1097.0,'--','FBSM low');
yline(ax,1.10*1097.0,'--','FBSM high');
yline(ax,0.70*(20000.0/24.0),':','Vpri low');
yline(ax,1.30*(20000.0/24.0),':','Vpri high');
ylabel(ax,'Average capacitor voltage (V)');
xlabel(ax,'Time (s)');
legend(ax,{'FBSM','Vpri'},'Location','northwest');
grid(ax,'on');

title(layout,['Full-task average-energy replay: identical bidirectional ' ...
    'trajectory routing']);
exportgraphics(fig,fileName,'Resolution',180);
close(fig);
end
