function [results,data] = run_v002_all_mpc_ff(forceRun,stopTime,useOperatingPoint,previewEnable,caseTag)
%RUN_V002_ALL_MPC_FF Run one all-MPC case with preview enabled or disabled.
if nargin < 1 || isempty(forceRun)
    forceRun = true;
end
if nargin < 2 || isempty(stopTime)
    stopTime = 0.35;
end
if nargin < 3 || isempty(useOperatingPoint)
    useOperatingPoint = true;
end
if nargin < 4 || isempty(previewEnable)
    previewEnable = 1.0;
end
previewEnable = double(previewEnable >= 0.5);
if nargin < 5 || strlength(string(caseTag)) == 0
    if previewEnable >= 0.5
        caseTag = 'ff';
    else
        caseTag = 'noff_sameplant';
    end
end
caseTag = char(string(caseTag));

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
addpath(genpath(repoRoot));
mdl = 'TFFMMC_fullMMC_ISOPDAB_v002_all_MPC';
modelFile = fullfile(repoRoot,'models',[mdl '.slx']);
outDir = fullfile(repoRoot,'results','forwardfeedback','all_mpc');
if ~exist(outDir,'dir')
    mkdir(outDir);
end
stopTag = strrep(sprintf('%.3f',stopTime),'.','p');
artifactPrefix = [caseTag '_all_mpc'];
dataFile = fullfile(outDir,[artifactPrefix '_stop' stopTag '.mat']);

if forceRun || ~exist(dataFile,'file')
    if ~exist(modelFile,'file')
        error('AllMPC:MissingModel','Missing model: %s',modelFile);
    end
    init_v002_all_mpc_defaults('full');
    % Always re-sync the chart. This also enforces the hard PI-free contract.
    sync_v002_all_mpc_controller(false,mdl);
    if strcmp(caseTag,'ff')
        opFile = fullfile(outDir,'v002_all_mpc_op_0p200.mat');
    else
        opFile = fullfile(outDir,['v002_all_mpc_' caseTag '_op_0p200.mat']);
    end
    hasOperatingPoint = useOperatingPoint && exist(opFile,'file');

    in = Simulink.SimulationInput(mdl);
    in = in.setModelParameter('StopTime',num2str(stopTime), ...
        'SimulationMode','normal','ReturnWorkspaceOutputs','on');
    in = in.setVariable('FF_EnableMmcLongPreview',previewEnable);
    in = in.setVariable('FF_LongPreviewHorizon',0.12);
    in = in.setVariable('V001_TimeOffset',0.0);
    if hasOperatingPoint
        rawState = load(opFile,'xFinal');
        in = in.setVariable('v002InitialState',rawState.xFinal);
        in = in.setModelParameter('LoadInitialState','on', ...
            'InitialState','v002InitialState');
    end

    simTic = tic;
    out = sim(in);
    elapsed = toc(simTic);
    [results,data] = extract_result(out,stopTime,elapsed,previewEnable,caseTag);
    results.FBSM_C0_F = 1.8e-3;
    results.DAB_primary_C1_F = 720e-6;
    results.DAB_secondary_C2_F = 720e-6;
    results.MVDC_buffer_C_F = 4.0e-3;
    results.LV_parallel_Ceq_F = 24.0*720e-6;
    save(dataFile,'results','data','-v7.3');
else
    raw = load(dataFile,'results','data');
    results = raw.results;
    data = raw.data;
end
results.failure_class = classify_result(results);

writetable(struct2table(results),fullfile(outDir, ...
    [artifactPrefix '_metrics_stop' stopTag '.csv']));
if strcmp(caseTag,'ff')
    plotName = ['ff_all_mpc_vs_frozen_noff_stop' stopTag '.png'];
else
    plotName = [artifactPrefix '_result_stop' stopTag '.png'];
end
plot_result(data,results,fullfile(outDir, ...
    plotName));
disp(struct2table(results));
end

function [results,data] = extract_result(out,stopTime,elapsed,previewEnable,caseTag)
[tVlv,Vlv] = logged_vector(out,'log_Vlv');
[tDbg,dbg] = logged_matrix(out,'log_DBG');
VdcBus = pick_channel(dbg,1);

data = struct();
data.tVlv = tVlv;
data.Vlv = Vlv;
data.t = tDbg;
data.VdcBus = VdcBus;
data.Pgrid = pick_channel(dbg,3);
data.Pdab = pick_channel(dbg,40);
data.Pload = pick_channel(dbg,32);
data.TaskNow = pick_channel(dbg,53);
data.TaskLong = pick_channel(dbg,54);
data.EreserveError = pick_channel(dbg,76);
data.PgridPredicted = pick_channel(dbg,70);
data.PhiMax = pick_channel(dbg,34);
data.PhiMin = pick_channel(dbg,35);
data.VcapAvg = pick_channel(dbg,2);
data.VcapMax = pick_channel(dbg,10);
data.VcapMin = pick_channel(dbg,11);
data.VcapStd = pick_channel(dbg,12);
data.IcircPeak = pick_channel(dbg,18);
data.PgridMeasured = pick_channel(dbg,72);
data.MmcPowerPathGain = pick_channel(dbg,64);
data.MmcExecutionHorizon = pick_channel(dbg,50);
data.VdcRefTask = pick_channel(dbg,57);

idxV = tVlv >= 0.20;
idx = tDbg >= 0.20;
idxSteady = tDbg >= max(0.20,stopTime - 0.02);
idxVSteady = tVlv >= max(0.20,stopTime - 0.02);
if stopTime >= 0.25
    idxVLoad = tVlv >= 0.25;
else
    idxVLoad = idxV;
end

iA = pick_channel(dbg,7);
iB = pick_channel(dbg,8);
iC = pick_channel(dbg,9);
vaP = flat_window_matrix(out,'log_VaP',stopTime - 0.02);
vaL = flat_window_matrix(out,'log_VaL',stopTime - 0.02);
vbP = flat_window_matrix(out,'log_VbP',stopTime - 0.02);
vbL = flat_window_matrix(out,'log_VbL',stopTime - 0.02);
vcP = flat_window_matrix(out,'log_VcP',stopTime - 0.02);
vcL = flat_window_matrix(out,'log_VcL',stopTime - 0.02);
caps = [vaP; vaL; vbP; vbL; vcP; vcL];
vpri = flat_window_matrix(out,'log_Vpri',stopTime - 0.02);
[tArm,iAP] = logged_vector(out,'log_iAP');
[~,iAL] = logged_vector(out,'log_iAL');
[~,iBP] = logged_vector(out,'log_iBP');
[~,iBL] = logged_vector(out,'log_iBL');
[~,iCP] = logged_vector(out,'log_iCP');
[~,iCL] = logged_vector(out,'log_iCL');
data.tArm = tArm;
data.ArmPeak = max(abs([iAP iAL iBP iBL iCP iCL]),[],2);
armPeakRaw = max(data.ArmPeak(tArm >= 0.20));
armPeak = max(data.ArmPeak(tArm >= 0.202));
pDabRef = pick_channel(dbg,31);
phiSat = pick_channel(dbg,36);
pCmdSat = pick_channel(dbg,37);

results = struct();
results.case = ['v002_all_mpc_' caseTag];
results.DAB = 'on, LV-voltage FCS-MPC';
results.StopTime = stopTime;
results.elapsed_sec = elapsed;
results.PI_active_paths = 0.0;
results.Preview_enable = previewEnable;
results.VdcBus_mean = mean(VdcBus(idx));
results.VdcBus_pp = peak_to_peak(VdcBus(idx));
results.VdcBus_min = min(VdcBus(idx));
results.VdcBus_max = max(VdcBus(idx));
results.Vlv_mean = mean(Vlv(idxV));
results.Vlv_pp = peak_to_peak(Vlv(idxV));
results.Vlv_min = min(Vlv(idxV));
results.Vlv_max = max(Vlv(idxV));
results.Vlv_mean_last20ms = mean(Vlv(idxVSteady));
results.Vlv_pp_last20ms = peak_to_peak(Vlv(idxVSteady));
results.Vlv_mean_load_window = mean(Vlv(idxVLoad));
results.Vlv_pp_load_window = peak_to_peak(Vlv(idxVLoad));
results.Vlv_min_load_window = min(Vlv(idxVLoad));
results.Vlv_max_load_window = max(Vlv(idxVLoad));
results.iA_rms = rms(iA(idx)); results.iA_peak = max(abs(iA(idx)));
results.iB_rms = rms(iB(idx)); results.iB_peak = max(abs(iB(idx)));
results.iC_rms = rms(iC(idx)); results.iC_peak = max(abs(iC(idx)));
results.arm_current_raw_peak = armPeakRaw;
results.arm_current_peak = armPeak;
results.FBSM_cap_min = min(abs(caps),[],'all');
results.FBSM_cap_max = max(abs(caps),[],'all');
results.FBSM_cap_std = std(caps(:));
results.FBSM_full_window_min = min(data.VcapMin(idx));
results.FBSM_full_window_max = max(data.VcapMax(idx));
armMeans = [mean(abs(vaP),'all'),mean(abs(vaL),'all'), ...
    mean(abs(vbP),'all'),mean(abs(vbL),'all'), ...
    mean(abs(vcP),'all'),mean(abs(vcL),'all')];
data.FBSM_arm_means = armMeans;
data.FBSM_arm_means_initial = [mean(abs(vaP(1,:))),mean(abs(vaL(1,:))), ...
    mean(abs(vbP(1,:))),mean(abs(vbL(1,:))), ...
    mean(abs(vcP(1,:))),mean(abs(vcL(1,:)))];
data.FBSM_arm_means_final = [mean(abs(vaP(end,:))),mean(abs(vaL(end,:))), ...
    mean(abs(vbP(end,:))),mean(abs(vbL(end,:))), ...
    mean(abs(vcP(end,:))),mean(abs(vcL(end,:)))];
results.FBSM_arm_mean_min = min(armMeans);
results.FBSM_arm_mean_max = max(armMeans);
results.FBSM_arm_mean_spread = max(armMeans) - min(armMeans);
results.Vpri_min = min(abs(vpri),[],'all');
results.Vpri_max = max(abs(vpri),[],'all');
results.Vpri_std = std(vpri(:));
results.Pload = mean(data.Pload(idxSteady));
results.P_DAB_ref = mean(pDabRef(idxSteady));
results.P_DAB_actual_model = mean(data.Pdab(idxSteady));
results.P_LV_inferred = results.Pload;
results.phi_min = min(data.PhiMin(idx));
results.phi_max = max(data.PhiMax(idx));
results.phi_saturation_ratio = mean(phiSat(idx));
results.Pcmd_sat_ratio = mean(pCmdSat(idx));
results.P_grid_to_MMC_mean = mean(data.Pgrid(idxSteady));
results.task_energy_reserve_error_peak = max(abs(data.EreserveError(idx)));
results.Mmc_power_path_gain = mean(data.MmcPowerPathGain(idx));
results.Mmc_execution_horizon_ms = 1.0e3*mean(data.MmcExecutionHorizon(idx));
results.VdcRefTask_max = max(data.VdcRefTask(idx));
results.failure_class = classify_result(results);
end

function failureClass = classify_result(results)
if results.arm_current_peak > 1200.0
    failureClass = 'MMC arm current above 1.2 kA';
elseif results.FBSM_cap_min < 0.9*1097.0 || results.FBSM_cap_max > 1.1*1097.0
    failureClass = 'FBSM capacitor outside nominal +/-10%';
elseif abs(results.Vlv_mean_load_window - 800.0) > 16.0
    failureClass = 'LVdc mean outside +/-2%';
elseif results.Vlv_pp_load_window > 32.0
    failureClass = 'LVdc load-window peak-to-peak above 32 V';
elseif results.Vpri_min < 0.7*833.0 || results.Vpri_max > 1.3*833.0
    failureClass = 'Vpri outside 0.7..1.3 pu';
elseif results.phi_saturation_ratio > 0.10 || results.Pcmd_sat_ratio > 0.10
    failureClass = 'DAB saturation ratio above 10%';
elseif results.Preview_enable >= 0.5 && results.Vlv_pp_load_window >= 13.921
    failureClass = 'all-MPC FF not better than frozen no-FF';
elseif results.Vlv_pp > 32.0 || results.FBSM_full_window_max > 1.1*1097.0
    failureClass = 'regulated load pass; DAB switching-start and FBSM precharge transients pending';
else
    if results.Preview_enable >= 0.5
        failureClass = 'all-MPC FF pass';
    else
        failureClass = 'same-plant no-FF regulated pass';
    end
end
end

function plot_result(data,results,fileName)
fig = figure('Visible','off','Color','w','Position',[100 100 1380 930]);
tiledlayout(fig,2,2,'Padding','compact','TileSpacing','compact');

nexttile; hold on; grid on;
plot(data.tVlv,data.Vlv,'b','LineWidth',1.0,'DisplayName',results.case);
yline(800,'k--','800 V');
yline(791.19,'Color',[0.75 0.20 0.20],'LineStyle',':', ...
    'Label','frozen no-FF min');
yline(805.47,'Color',[0.75 0.20 0.20],'LineStyle',':', ...
    'Label','frozen no-FF max');
yline(784,'r--','-2%'); yline(816,'r--','+2%');
xlabel('Time (s)'); ylabel('LVdc (V)');
if results.StopTime >= 0.25
    xline(0.25,'Color',[0.35 0.35 0.35],'LineStyle','-.', ...
        'Label','load ramp start');
end
title(sprintf('LVdc: load %.2f V pp; switching start %.2f V pp', ...
    results.Vlv_pp_load_window,results.Vlv_pp));

nexttile; hold on; grid on;
plot(data.t,data.VdcBus/1e3,'Color',[0.10 0.45 0.25], ...
    'LineWidth',1.0,'DisplayName','all-MPC bus');
yline(19.839,'Color',[0.75 0.20 0.20],'LineStyle',':', ...
    'Label','frozen no-FF min');
yline(20.193,'Color',[0.75 0.20 0.20],'LineStyle',':', ...
    'Label','frozen no-FF max');
xlabel('Time (s)'); ylabel('MVDC (kV)');
title(sprintf('MVDC energy buffer: %.1f V pp',results.VdcBus_pp));

nexttile; hold on; grid on;
plot(data.t,data.Pload/1e6,'k','LineWidth',1.1,'DisplayName','load');
plot(data.t,data.Pdab/1e6,'b','LineWidth',0.9,'DisplayName','DAB model');
plot(data.t,data.TaskLong/1e6,'--','Color',[0.80 0.35 0.05], ...
    'LineWidth',1.0,'DisplayName','task preview at t+H');
xlabel('Time (s)'); ylabel('Power (MW)');
title('Load and DAB power'); legend('Location','best');

nexttile; hold on; grid on;
plot(data.t,data.Pgrid/1e6,'Color',[0.05 0.45 0.20], ...
    'LineWidth',1.0,'DisplayName','MMC grid command');
plot(data.t,data.PgridPredicted/1e6,'--','Color',[0.35 0.35 0.35], ...
    'LineWidth',0.9,'DisplayName','predicted grid power');
plot(data.t,data.PgridMeasured/1e6,'Color',[0.15 0.35 0.80], ...
    'LineWidth',0.9,'DisplayName','measured grid power');
xlabel('Time (s)'); ylabel('Power (MW)');
title('MMC task-energy MPC'); legend('Location','best');

exportgraphics(fig,fileName,'Resolution',180);
close(fig);

[folder,name,ext] = fileparts(fileName);
internalFile = fullfile(folder,[name '_internal' ext]);
fig = figure('Visible','off','Color','w','Position',[100 100 1380 900]);
tiledlayout(fig,2,2,'Padding','compact','TileSpacing','compact');
nexttile; hold on; grid on;
plot(data.tArm,data.ArmPeak,'Color',[0.75 0.20 0.20],'LineWidth',0.9);
yline(1200,'k--','1.2 kA');
xlabel('Time (s)'); ylabel('Peak of six arm currents (A)');
title('MMC arm-current envelope');
nexttile; hold on; grid on;
plot(data.t,data.VcapMin,'Color',[0.10 0.35 0.75],'LineWidth',0.9,'DisplayName','min');
plot(data.t,data.VcapAvg,'k','LineWidth',1.0,'DisplayName','mean');
plot(data.t,data.VcapMax,'Color',[0.75 0.20 0.20],'LineWidth',0.9,'DisplayName','max');
yline(0.9*1097,'k--','-10%'); yline(1.1*1097,'k--','+10%');
xlabel('Time (s)'); ylabel('FBSM capacitor voltage (V)');
title('FBSM capacitor envelope'); legend('Location','best');
nexttile; hold on; grid on;
plot(data.t,data.IcircPeak,'Color',[0.45 0.20 0.70],'LineWidth',0.9);
xlabel('Time (s)'); ylabel('Max |i_{circ}| (A)');
title('Circulating-current envelope');
nexttile; hold on; grid on;
plot(data.t,data.Pgrid/1e6,'Color',[0.05 0.45 0.20], ...
    'LineWidth',1.0,'DisplayName','command');
plot(data.t,data.PgridMeasured/1e6,'Color',[0.20 0.35 0.75], ...
    'LineWidth',0.9,'DisplayName','measured');
xlabel('Time (s)'); ylabel('Grid power (MW)');
title('MMC power command and measurement'); legend('Location','best');
exportgraphics(fig,internalFile,'Resolution',180);
close(fig);
end

function [t,y] = logged_vector(out,name)
sig = out.get(name);
t = sig.Time(:);
y = squeeze(sig.Data);
y = y(:);
end

function [t,y] = logged_matrix(out,name)
sig = out.get(name);
t = sig.Time(:);
y = squeeze(sig.Data);
end

function y = pick_channel(x,ch)
if size(x,1) < size(x,2)
    y = x(ch,:).';
else
    y = x(:,ch);
end
end

function x = flat_window_matrix(out,name,tStart)
sig = out.get(name);
t = sig.Time(:);
x = squeeze(sig.Data);
if size(x,1) ~= numel(t)
    x = x.';
end
x = x(t >= max(tStart,0.0),:);
end

function y = peak_to_peak(x)
y = max(x) - min(x);
end
