function plot_forwardfeedback_results()
%PLOT_FORWARDFEEDBACK_RESULTS Generate ForwardFeedback validation figures.
scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
resultsDir = fullfile(repoRoot,'results','forwardfeedback');
if ~exist(resultsDir,'dir')
    error('ForwardFeedback:MissingResults','Missing results directory: %s',resultsDir);
end

metrics = load_metric_summary(resultsDir);
if isempty(metrics)
    metrics = load_metrics(resultsDir);
end
if isempty(metrics)
    error('ForwardFeedback:MissingMetrics','No *_metrics.mat files found in %s',resultsDir);
end

plot_metric_bars(metrics,resultsDir);
plot_task_trace(resultsDir);
plot_waveforms_if_available(metrics,resultsDir);
end

function metrics = load_metric_summary(resultsDir)
summaryPath = fullfile(resultsDir,'forwardfeedback_summary.csv');
metrics = struct([]);
if ~exist(summaryPath,'file')
    return;
end
tableData = readtable(summaryPath,'TextType','string','VariableNamingRule','preserve');
if isempty(tableData)
    return;
end
metrics = table2struct(tableData);
caseColumn = find(strcmpi(string(tableData.Properties.VariableNames),'case'),1);
if isempty(caseColumn)
    caseColumn = 1;
end
for k = 1:numel(metrics)
    metrics(k).case = char(string(tableData{k,caseColumn}));
end
end

function metrics = load_metrics(resultsDir)
files = dir(fullfile(resultsDir,'*_metrics.mat'));
metrics = struct([]);
for k = 1:numel(files)
    raw = load(fullfile(files(k).folder,files(k).name),'results');
    if isfield(raw,'results')
        r = raw.results;
        r.case = char(erase(string(files(k).name),"_metrics.mat"));
        if isempty(metrics)
            metrics = r;
        else
            metrics(end+1,1) = r; %#ok<AGROW>
        end
    end
end
end

function plot_metric_bars(metrics,resultsDir)
names = string({metrics.case});
vlvMean = arrayfun(@(r) r.Vlv_mean,metrics);
vlvPp = arrayfun(@(r) r.Vlv_pp,metrics);
vdcMean = arrayfun(@(r) r.VdcBus_mean,metrics);
vdcPp = arrayfun(@(r) r.VdcBus_pp,metrics);
pload = arrayfun(@(r) r.Pload,metrics)/1e6;
pdab = arrayfun(@(r) r.P_DAB_actual_model,metrics)/1e6;
phiMax = arrayfun(@(r) r.phi_max,metrics);
phiMin = arrayfun(@(r) r.phi_min,metrics);
x = 1:numel(names);

fig = figure('Visible','off','Color','w','Position',[100 100 1350 1050]);
tiledlayout(fig,3,2,'Padding','compact','TileSpacing','compact');

nexttile;
bar(x,[vlvMean(:) 800*ones(numel(names),1)]);
format_case_axis(x,names);
ylabel('Voltage (V)');
title('LVdc mean vs reference');
grid on;

nexttile;
bar(x,vlvPp(:));
format_case_axis(x,names);
yline(32,'r--','+/-2% band width');
ylabel('Peak-to-peak (V)');
title('LVdc ripple, +/-2% band width = 32 V');
grid on;

nexttile;
bar(x,[vdcMean(:) 20000*ones(numel(names),1)]);
format_case_axis(x,names);
ylabel('Voltage (V)');
title('20 kV bus mean vs reference');
grid on;

nexttile;
bar(x,vdcPp(:));
format_case_axis(x,names);
ylabel('Peak-to-peak (V)');
title('20 kV bus ripple');
grid on;

nexttile;
bar(x,[pload(:) pdab(:)]);
format_case_axis(x,names);
ylabel('Power (MW)');
legend('Load','DAB model','Location','best');
title('Output power balance');
grid on;

nexttile;
bar(x,[phiMin(:) phiMax(:)]);
format_case_axis(x,names);
ylabel('Phase shift (rad)');
legend('min','max','Location','best');
title('DAB phase shift envelope');
grid on;

exportgraphics(fig,fullfile(resultsDir,'forwardfeedback_metric_summary.png'),'Resolution',180);
close(fig);
end

function format_case_axis(x,names)
xticks(x);
xticklabels(strrep(cellstr(names),'_','\_'));
xtickangle(20);
xlim([0.5 numel(names) + 0.5]);
end

function plot_task_trace(resultsDir)
t = linspace(0,0.45,1200);
p = zeros(size(t));
for k = 1:numel(t)
    p(k) = task_power(t(k),0.30e6,2.40e6,0.25,0.10,0.32,0.04,0.60e6);
end
fig = figure('Visible','off','Color','w','Position',[100 100 1000 360]);
plot(t,p/1e6,'LineWidth',1.5);
xlabel('Time (s)');
ylabel('Predicted/load power (MW)');
title('Task load trace used by ForwardFeedback cases');
grid on;
exportgraphics(fig,fullfile(resultsDir,'task_load_trace.png'),'Resolution',180);
close(fig);
end

function plot_waveforms_if_available(metrics,resultsDir)
fig = figure('Visible','off','Color','w','Position',[100 100 1200 780]);
tiledlayout(fig,2,1,'Padding','compact','TileSpacing','compact');
hasAny = false;
nexttile; hold on; grid on;
ylabel('LVdc (V)');
title('LVdc waveform');
nexttile; hold on; grid on;
xlabel('Time (s)');
ylabel('Power (MW)');
title('Load and DAB model power');
for k = 1:numel(metrics)
    r = metrics(k);
    if ~isfield(r,'out_file') || ~exist(r.out_file,'file')
        continue;
    end
    raw = load(r.out_file,'out');
    out = raw.out;
    vlv = out.get('log_Vlv');
    iload = out.get('log_ILoad');
    dbg = out.get('log_DBG');
    tV = vlv.Time;
    v = squeeze(vlv.Data);
    if ~isvector(v)
        v = squeeze(v(:,1));
    end
    i = interp1(iload.Time,squeeze(iload.Data),tV,'linear','extrap');
    d = squeeze(dbg.Data);
    if size(d,1) < size(d,2)
        pdab = interp1(dbg.Time,d(40,:),tV,'linear','extrap');
    else
        pdab = interp1(dbg.Time,d(:,40),tV,'linear','extrap');
    end
    nexttile(1);
    plot(tV,v,'DisplayName',r.case,'LineWidth',1.1);
    nexttile(2);
    label = string(r.case);
    plot(tV,(v(:).*i(:))/1e6,'DisplayName',label + " load",'LineWidth',1.1);
    plot(tV,pdab(:)/1e6,'--','DisplayName',label + " DAB",'LineWidth',1.0);
    hasAny = true;
end
if hasAny
    nexttile(1); legend('Location','best');
    nexttile(2); legend('Location','best');
    exportgraphics(fig,fullfile(resultsDir,'forwardfeedback_waveforms.png'),'Resolution',180);
end
close(fig);
end

function p = task_power(t,p0,p1,tStart,tRamp,tStep,tWidth,pStep)
x = (t - tStart)/max(tRamp,1.0e-6);
if x <= 0
    ramp = 0;
elseif x >= 1
    ramp = 1;
else
    ramp = x*x*(3 - 2*x);
end
p = p0 + (p1 - p0)*ramp;
if t >= tStep && t <= tStep + max(tWidth,0)
    p = p + pStep;
end
p = max(p,0);
end
