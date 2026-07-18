function summary = run_v003_w9_task_energy_audit()
%RUN_V003_W9_TASK_ENERGY_AUDIT Exercise the production W9 manager offline.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'W9_task_energy_manager');
if ~exist(outDir,'dir')
    mkdir(outDir);
end

scenarios = [ ...
    scenario('no_preview_fast',false,0.100,0.005,0.0,inf,inf,false); ...
    scenario('preview_fast',true,0.100,0.005,0.0,inf,inf,false); ...
    scenario('preview_fast_sigma10',true,0.100,0.005,0.10,inf,inf,false); ...
    scenario('preview_cancel',true,0.100,0.005,0.0,0.085,inf,true); ...
    scenario('preview_dropout',true,0.100,0.005,0.0,inf,0.085,false); ...
    scenario('preview_slow_100ms',true,0.080,0.100,0.0,inf,inf,false)];

traces = cell(numel(scenarios),1);
summary = table();
for k = 1:numel(scenarios)
    traces{k} = simulate_scenario(scenarios(k));
    row = summarize_trace(scenarios(k),traces{k});
    summary = [summary;struct2table(row,'AsArray',true)]; %#ok<AGROW>
    writetable(traces{k},fullfile(outDir, ...
        char(scenarios(k).name+"_trace.csv")));
end
writetable(summary,fullfile(outDir,'W9_task_energy_summary.csv'));
make_figure(outDir,scenarios,traces);
save(fullfile(outDir,'W9_task_energy_audit.mat'),'summary','scenarios','traces');
disp(summary);
end

function s = scenario(name,enable,startTime,rampTime,sigmaFraction, ...
    cancelTime,dropTime,cancelActual)
s = struct('name',string(name),'enable',enable,'start_s',startTime, ...
    'ramp_s',rampTime,'sigma_fraction',sigmaFraction, ...
    'cancel_s',cancelTime,'dropout_s',dropTime, ...
    'cancel_actual',cancelActual,'P0_W',1.2e6,'P1_W',2.4e6, ...
    'stop_s',0.24);
end

function trace = simulate_scenario(s)
clear v003_task_energy_manager_core
Ts = 1.0e-3;
t = (0:Ts:s.stop_s)';
predTime = linspace(0.0,s.stop_s,128);
predPower = task_power(predTime,s.P0_W,s.P1_W,s.start_s,s.ramp_s);
predSigma = s.sigma_fraction*predPower;
n = numel(t);
x = zeros(n,18);
dMvdcPrevious = 0.0;
dFbsmPrevious = 0.0;
dVpriPrevious = 0.0;
pGrid = s.P0_W;
for k = 1:n
    cancel = double(t(k) >= s.cancel_s);
    valid = double(t(k) < s.dropout_s);
    if s.cancel_actual && cancel >= 0.5
        pLoad = s.P0_W;
    else
        pLoad = task_power(t(k),s.P0_W,s.P1_W,s.start_s,s.ramp_s);
    end
    [vdc,vcap,vpri,wMvdc,wFbsm,wVpri] = buffer_state( ...
        dMvdcPrevious,dFbsmPrevious,dVpriPrevious);
    [reserve,eUp,eDown,dMvdc,dFbsm,dVpri,pRate,infeasible, ...
        slack,curtail,~,sequence,forecastNow,forecastEnd,headroomUp, ...
        headroomDown] = v003_task_energy_manager_core( ...
        t(k),double(s.enable),predTime,predPower,predSigma,128.0, ...
        valid,0.0,cancel,s.cancel_s,pLoad,pGrid,pLoad,wMvdc,wFbsm, ...
        wVpri,vdc,vcap,vpri,4.0e-3,1.8e-3,720e-6,1097.0, ...
        833.333333333333,8.0e6);
    alphaGrid = 1.0-exp(-Ts/5.252e-3);
    pGrid = pGrid+alphaGrid*((pLoad+pRate)-pGrid);
    x(k,:) = [pLoad,forecastNow,forecastEnd,eUp,eDown,reserve, ...
        dMvdc,dFbsm,dVpri,pRate,headroomUp,headroomDown,slack, ...
        infeasible,curtail,sequence,valid,cancel];
    dMvdcPrevious = dMvdc;
    dFbsmPrevious = dFbsm;
    dVpriPrevious = dVpri;
end
trace = array2table([t x],'VariableNames',{'time_s','actual_load_W', ...
    'forecast_now_W','forecast_end_W','required_up_J','required_down_J', ...
    'reserve_J','delta_mvdc_J','delta_fbsm_J','delta_vpri_J', ...
    'reserve_rate_W','headroom_up_J','headroom_down_J','slack_J', ...
    'infeasible','curtail_request_W','sequence_index','pred_valid', ...
    'task_cancel'});
end

function row = summarize_trace(s,trace)
pre = trace.time_s < s.start_s;
post = trace.time_s >= min(s.start_s+s.ramp_s+0.050,s.stop_s);
row = struct();
row.scenario = s.name;
row.preview_enable = double(s.enable);
row.ramp_ms = 1.0e3*s.ramp_s;
row.reserve_pre_event_max_J = max(trace.reserve_J(pre));
row.reserve_max_J = max(trace.reserve_J);
row.reserve_min_J = min(trace.reserve_J);
row.reserve_final_abs_J = abs(trace.reserve_J(end));
row.reserve_post_event_rms_J = rms(trace.reserve_J(post));
row.reserve_rate_abs_max_W = max(abs(trace.reserve_rate_W));
row.required_up_max_J = max(trace.required_up_J);
row.required_down_max_J = max(trace.required_down_J);
row.headroom_up_min_J = min(trace.headroom_up_J);
row.headroom_down_min_J = min(trace.headroom_down_J);
row.slack_max_J = max(trace.slack_J);
row.infeasible_ratio = mean(trace.infeasible >= 0.5);
row.allocation_error_max_J = max(abs(trace.reserve_J- ...
    trace.delta_mvdc_J-trace.delta_fbsm_J-trace.delta_vpri_J));
end

function [vdc,vcap,vpri,wMvdc,wFbsm,wVpri] = buffer_state(dMvdc,dFbsm,dVpri)
Cmvdc = 4.0e-3;
Csm = 1.8e-3;
Cpri = 720e-6;
vdc = sqrt(max(20.0e3^2+2.0*dMvdc/Cmvdc,19.0e3^2));
vcapValue = sqrt(max(1097.0^2+2.0*dFbsm/(132.0*Csm), ...
    (0.90*1097.0)^2));
vpriValue = sqrt(max(833.333333333333^2+2.0*dVpri/(24.0*Cpri), ...
    (0.70*833.333333333333)^2));
vcap = vcapValue*ones(1,132);
vpri = vpriValue*ones(1,24);
wMvdc = 0.5*Cmvdc*vdc^2;
wFbsm = 0.5*Csm*sum(vcap.^2);
wVpri = 0.5*Cpri*sum(vpri.^2);
end

function p = task_power(t,p0,p1,startTime,rampTime)
x = min(max((t-startTime)/max(rampTime,1.0e-6),0.0),1.0);
p = p0+(p1-p0).*(x.*x.*(3.0-2.0*x));
end

function make_figure(outDir,scenarios,traces)
fig = figure('Visible','off','Color','w','Position',[100 100 1280 900]);
layout = tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');

ax = nexttile(layout,1);
plot(ax,traces{2}.time_s,traces{2}.actual_load_W/1e6,'k-', ...
    'LineWidth',1.5); hold(ax,'on');
plot(ax,traces{2}.time_s,traces{2}.forecast_end_W/1e6,'b--', ...
    'LineWidth',1.3);
ylabel(ax,'Power (MW)'); xlabel(ax,'Time (s)');
title(ax,'Actual and 24 ms forecast endpoint'); grid(ax,'on');
legend(ax,{'actual load','forecast endpoint'},'Location','best');

ax = nexttile(layout,2); hold(ax,'on');
colors = lines(numel(scenarios));
for k = 1:numel(scenarios)
    plot(ax,traces{k}.time_s,traces{k}.reserve_J/1e3, ...
        'LineWidth',1.2,'Color',colors(k,:));
end
ylabel(ax,'Reserve energy (kJ)'); xlabel(ax,'Time (s)');
title(ax,'Forecast-derived reserve trajectories'); grid(ax,'on');
legend(ax,cellstr(string({scenarios.name})),'Location','best', ...
    'Interpreter','none');

ax = nexttile(layout,3); hold(ax,'on');
plot(ax,traces{2}.time_s,traces{2}.delta_mvdc_J/1e3,'LineWidth',1.3);
plot(ax,traces{2}.time_s,traces{2}.delta_fbsm_J/1e3,'LineWidth',1.3);
plot(ax,traces{2}.time_s,traces{2}.delta_vpri_J/1e3,'LineWidth',1.3);
ylabel(ax,'Allocated energy (kJ)'); xlabel(ax,'Time (s)');
title(ax,'Fast-ramp multi-buffer allocation'); grid(ax,'on');
legend(ax,{'MVDC','FBSM','Vpri'},'Location','best');

ax = nexttile(layout,4); hold(ax,'on');
plot(ax,traces{2}.time_s,traces{2}.reserve_rate_W/1e3,'LineWidth',1.3);
plot(ax,traces{4}.time_s,traces{4}.reserve_rate_W/1e3,'LineWidth',1.3);
plot(ax,traces{5}.time_s,traces{5}.reserve_rate_W/1e3,'LineWidth',1.3);
ylabel(ax,'MMC reserve-rate ref. (kW)'); xlabel(ax,'Time (s)');
title(ax,'Execution, cancellation, and dropout'); grid(ax,'on');
legend(ax,{'perfect preview','task cancellation','forecast dropout'}, ...
    'Location','best');

exportgraphics(fig,fullfile(outDir,'W9_task_energy_manager.png'), ...
    'Resolution',180);
close(fig);
end
