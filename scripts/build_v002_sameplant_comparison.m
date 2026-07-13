function metrics = build_v002_sameplant_comparison()
%BUILD_V002_SAMEPLANT_COMPARISON Compare PI-free FF and no-FF fairly.
scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
resultDir = fullfile(repoRoot,'results','forwardfeedback','all_mpc');

ffFile = fullfile(resultDir, ...
    'ff_all_mpc_stop0p350_c1_720uF_bidirectional_no_stagger.mat');
noffFile = fullfile(resultDir,'noff_sameplant_all_mpc_stop0p350.mat');
assert(isfile(ffFile),'Missing validated FF result: %s',ffFile);
assert(isfile(noffFile),'Missing same-plant no-FF result: %s',noffFile);

ff = load(ffFile,'data','results');
noff = load(noffFile,'data','results');
t0 = 0.25;
t1 = min([0.35,max(ff.data.tVlv),max(noff.data.tVlv)]);

ffLv = window_stats(ff.data.tVlv,ff.data.Vlv,t0,t1);
noffLv = window_stats(noff.data.tVlv,noff.data.Vlv,t0,t1);
ffBus = window_stats(ff.data.t,ff.data.VdcBus,t0,t1);
noffBus = window_stats(noff.data.t,noff.data.VdcBus,t0,t1);
ffCap = envelope_stats(ff.data.t,ff.data.VcapMin,ff.data.VcapMax,t0,t1);
noffCap = envelope_stats(noff.data.t,noff.data.VcapMin,noff.data.VcapMax,t0,t1);

metrics = table( ...
    ["noFF";"MMC task-energy FF"], ...
    [0;1], ...
    [noffLv.mean;ffLv.mean], ...
    [noffLv.pp;ffLv.pp], ...
    [noffLv.min;ffLv.min], ...
    [noffLv.max;ffLv.max], ...
    [noffBus.mean;ffBus.mean], ...
    [noffBus.pp;ffBus.pp], ...
    [noffCap.min;ffCap.min], ...
    [noffCap.max;ffCap.max], ...
    [noff.results.arm_current_peak;ff.results.arm_current_peak], ...
    [noff.results.phi_saturation_ratio;ff.results.phi_saturation_ratio], ...
    [noff.results.Pcmd_sat_ratio;ff.results.Pcmd_sat_ratio], ...
    'VariableNames',{'case','Preview_enable','Vlv_mean_V','Vlv_pp_V', ...
    'Vlv_min_V','Vlv_max_V','VdcBus_mean_V','VdcBus_pp_V', ...
    'FBSM_min_V','FBSM_max_V','arm_current_peak_A', ...
    'phi_saturation_ratio','Pcmd_saturation_ratio'});

improvement = 100.0*(noffLv.pp - ffLv.pp)/max(noffLv.pp,eps);
metrics.LVdc_pp_improvement_vs_noFF_pct = [0;improvement];
writetable(metrics,fullfile(resultDir,'v002_sameplant_ff_vs_noff_metrics.csv'));

fig = figure('Visible','off','Color','w','Position',[80 80 1500 940]);
tiledlayout(fig,2,2,'Padding','compact','TileSpacing','compact');

nexttile; hold on; grid on; box on;
plot(noff.data.tVlv,noff.data.Vlv,'Color',[0.45 0.45 0.45], ...
    'LineWidth',1.1,'DisplayName','noFF');
plot(ff.data.tVlv,ff.data.Vlv,'Color',[0.00 0.36 0.72], ...
    'LineWidth',1.25,'DisplayName','MMC task-energy FF');
yline(800,'k--','800 V','HandleVisibility','off');
yline(784,'r:','-2%','HandleVisibility','off');
yline(816,'r:','+2%','HandleVisibility','off');
xlim([t0 t1]); ylabel('LVdc voltage (V)'); xlabel('Time (s)');
title(sprintf('LVdc load transient: %.2f%% lower peak-to-peak',improvement));
legend('Location','best');

nexttile; hold on; grid on; box on;
plot(noff.data.t,1.0e-3*noff.data.VdcBus,'Color',[0.45 0.45 0.45], ...
    'LineWidth',1.1,'DisplayName','noFF');
plot(ff.data.t,1.0e-3*ff.data.VdcBus,'Color',[0.00 0.36 0.72], ...
    'LineWidth',1.25,'DisplayName','MMC task-energy FF');
yline(20,'k--','20 kV','HandleVisibility','off');
xlim([t0 t1]); ylabel('MVDC bus voltage (kV)'); xlabel('Time (s)');
title('20 kV bus energy buffer'); legend('Location','best');

nexttile; hold on; grid on; box on;
plot(noff.data.t,1.0e-6*noff.data.Pload,'k','LineWidth',1.5, ...
    'DisplayName','load power (common)');
plot(noff.data.t,1.0e-6*noff.data.Pdab,'Color',[0.45 0.45 0.45], ...
    'LineWidth',1.0,'DisplayName','DAB power, noFF');
plot(ff.data.t,1.0e-6*ff.data.Pdab,'Color',[0.00 0.36 0.72], ...
    'LineWidth',1.1,'DisplayName','DAB power, FF');
xlim([t0 t1]); ylabel('Power (MW)'); xlabel('Time (s)');
title('Measured load and DAB delivered power'); legend('Location','best');

nexttile; hold on; grid on; box on;
plot(noff.data.t,noff.data.VcapMin,'Color',[0.65 0.65 0.65], ...
    'LineWidth',1.0,'DisplayName','noFF min');
plot(noff.data.t,noff.data.VcapMax,'Color',[0.35 0.35 0.35], ...
    'LineWidth',1.0,'DisplayName','noFF max');
plot(ff.data.t,ff.data.VcapMin,'Color',[0.15 0.58 0.42], ...
    'LineWidth',1.15,'DisplayName','FF min');
plot(ff.data.t,ff.data.VcapMax,'Color',[0.80 0.24 0.20], ...
    'LineWidth',1.15,'DisplayName','FF max');
yline(0.9*1097,'r:','-10%','HandleVisibility','off');
yline(1.1*1097,'r:','+10%','HandleVisibility','off');
xlim([t0 t1]); ylabel('FBSM capacitor envelope (V)'); xlabel('Time (s)');
title('All 132 FBSM capacitor-voltage envelope'); legend('Location','best');

sgtitle('PI-free all-MPC comparison: prediction enters MMC only');
exportgraphics(fig,fullfile(resultDir, ...
    'v002_sameplant_ff_vs_noff_comparison.png'),'Resolution',180);
close(fig);
disp(metrics);
end

function s = window_stats(t,x,t0,t1)
idx = t >= t0 & t <= t1;
assert(any(idx),'Requested comparison window is empty.');
xw = x(idx);
s = struct('mean',mean(xw),'pp',max(xw)-min(xw), ...
    'min',min(xw),'max',max(xw));
end

function s = envelope_stats(t,xMin,xMax,t0,t1)
idx = t >= t0 & t <= t1;
assert(any(idx),'Requested comparison window is empty.');
s = struct('min',min(xMin(idx)),'max',max(xMax(idx)));
end
