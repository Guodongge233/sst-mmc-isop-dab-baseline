function summary = build_v002_final_comparison()
%BUILD_V002_FINAL_COMPARISON Build the frozen no-FF versus final FF summary.
scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
outDir = fullfile(repoRoot,'results','forwardfeedback','all_mpc');
raw = load(fullfile(outDir,'ff_all_mpc_stop0p350.mat'),'results','data');
r = raw.results;
d = raw.data;

noffVlvPpAfter025 = 13.921;
noffVlvMin = 791.19;
noffVlvMax = 805.47;
noffBusMin = 19839.0;
noffBusMax = 20193.0;
noffBusPp = noffBusMax - noffBusMin;

caseName = ["frozen_noFF";"allMPC_MMC_task_preview"];
PIActivePaths = [NaN;r.PI_active_paths];
VlvPpAfter025 = [noffVlvPpAfter025;r.Vlv_pp_load_window];
VlvMin = [noffVlvMin;r.Vlv_min_load_window];
VlvMax = [noffVlvMax;r.Vlv_max_load_window];
VdcBusPp = [noffBusPp;r.VdcBus_pp];
VdcBusMin = [noffBusMin;r.VdcBus_min];
VdcBusMax = [noffBusMax;r.VdcBus_max];
FBSMMin = [NaN;r.FBSM_cap_min];
FBSMMax = [NaN;r.FBSM_cap_max];
VpriMin = [NaN;r.Vpri_min];
VpriMax = [NaN;r.Vpri_max];
PloadMW = [NaN;r.Pload/1e6];
PDabMW = [NaN;r.P_DAB_actual_model/1e6];
summary = table(caseName,PIActivePaths,VlvPpAfter025,VlvMin,VlvMax, ...
    VdcBusPp,VdcBusMin,VdcBusMax,FBSMMin,FBSMMax,VpriMin,VpriMax, ...
    PloadMW,PDabMW);
writetable(summary,fullfile(outDir,'final_noff_vs_all_mpc_summary.csv'));

improvement = 100.0*(noffVlvPpAfter025-r.Vlv_pp_load_window)/noffVlvPpAfter025;
fig = figure('Visible','off','Color','w','Position',[100 100 1450 920]);
tiledlayout(fig,2,2,'Padding','compact','TileSpacing','compact');

nexttile; hold on; grid on;
plot(d.tVlv,d.Vlv,'b','LineWidth',0.9);
yline(800.0,'k--','800 V');
yline(784.0,'r--','-2%'); yline(816.0,'r--','+2%');
xline(0.25,'Color',[0.35 0.35 0.35],'LineStyle','-.','Label','load ramp');
xlim([0.20 0.35]); ylabel('LVdc (V)'); xlabel('Time (s)');
title(sprintf('Full DAB start: %.2f V pp',r.Vlv_pp));

nexttile; hold on; grid on;
idxLoad = d.tVlv >= 0.25;
plot(d.tVlv(idxLoad),d.Vlv(idxLoad),'b','LineWidth',1.0);
yline(800.0,'k--','800 V');
yline(noffVlvMin,'Color',[0.75 0.20 0.20],'LineStyle',':','Label','frozen no-FF min');
yline(noffVlvMax,'Color',[0.75 0.20 0.20],'LineStyle',':','Label','frozen no-FF max');
xlim([0.25 0.35]); ylabel('LVdc (V)'); xlabel('Time (s)');
title(sprintf('Load window: %.2f V pp, %.1f%% below no-FF', ...
    r.Vlv_pp_load_window,improvement));

nexttile; hold on; grid on;
plot(d.t,d.VdcBus/1e3,'Color',[0.05 0.45 0.25],'LineWidth',1.0);
yline(noffBusMin/1e3,'Color',[0.75 0.20 0.20],'LineStyle',':','Label','no-FF min');
yline(noffBusMax/1e3,'Color',[0.75 0.20 0.20],'LineStyle',':','Label','no-FF max');
xlim([0.20 0.35]); ylabel('MVDC (kV)'); xlabel('Time (s)');
title(sprintf('MVDC: %.1f V pp (no-FF %.1f V pp)',r.VdcBus_pp,noffBusPp));

nexttile; hold on; grid on;
plot(d.t,d.VcapMin,'Color',[0.10 0.35 0.75],'LineWidth',0.9,'DisplayName','min');
plot(d.t,d.VcapAvg,'k','LineWidth',1.0,'DisplayName','mean');
plot(d.t,d.VcapMax,'Color',[0.75 0.20 0.20],'LineWidth',0.9,'DisplayName','max');
yline(0.9*1097.0,'k--','-10%'); yline(1.1*1097.0,'k--','+10%');
xlim([0.20 0.35]); ylabel('FBSM capacitor voltage (V)'); xlabel('Time (s)');
title(sprintf('Final 20 ms: %.1f to %.1f V',r.FBSM_cap_min,r.FBSM_cap_max));
legend('Location','best');

exportgraphics(fig,fullfile(outDir,'final_noff_vs_all_mpc_summary.png'),'Resolution',180);
close(fig);
disp(summary);
end
