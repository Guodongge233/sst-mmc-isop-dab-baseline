function results = run_v001_stage1_mmc_startup(stopTime, powerguiTs, simMode)
%RUN_V001_STAGE1_MMC_STARTUP Simulate v001 with DAB disabled and summarize metrics.
if nargin < 1
    stopTime = 0.2;
end
if nargin < 2
    powerguiTs = [];
end
if nargin < 3
    simMode = 'normal';
end

mdl = 'TFFMMC_fullMMC_ISOPDAB_v001';
open_system([mdl '.slx']);

simTic = tic;
in = Simulink.SimulationInput(mdl);
in = in.setModelParameter( ...
    'StopTime', num2str(stopTime), ...
    'SimulationMode', simMode, ...
    'ReturnWorkspaceOutputs', 'on');
if ~isempty(powerguiTs)
    in = in.setBlockParameter([mdl '/powergui'], 'SampleTime', num2str(powerguiTs));
end

out = sim(in);
simElapsed = toc(simTic);

dbg = simData(out, 'log_DBG');
t = simTime(out, 'log_DBG');
idx = t >= max(0.0, stopTime - min(0.05, 0.25*stopTime));
if ~any(idx)
    idx = true(size(t));
end

vdcBus = pickChannel(dbg, 1);
vdcBusWin = vdcBus(idx);
vlv = simData(out, 'log_Vlv');
vlvVec = colvec(vlv);
idxVlv = timeWindow(out, 'log_Vlv', stopTime);
vlvWin = vlvVec(idxVlv);
iload = simData(out, 'log_ILoad');
iloadVec = colvec(iload);
idxILoad = timeWindow(out, 'log_ILoad', stopTime);
iloadWin = iloadVec(idxILoad);

iAP = colvec(simData(out, 'log_iAP')); iAL = colvec(simData(out, 'log_iAL'));
iBP = colvec(simData(out, 'log_iBP')); iBL = colvec(simData(out, 'log_iBL'));
iCP = colvec(simData(out, 'log_iCP')); iCL = colvec(simData(out, 'log_iCL'));
iA = iAP - iAL; iB = iBP - iBL; iC = iCP - iCL;
armAll = [iAP iAL iBP iBL iCP iCL];
idxI = timeWindow(out, 'log_iAP', stopTime);

vaPWin = flatWindowMatrix(out,'log_VaP',stopTime);
vaLWin = flatWindowMatrix(out,'log_VaL',stopTime);
vbPWin = flatWindowMatrix(out,'log_VbP',stopTime);
vbLWin = flatWindowMatrix(out,'log_VbL',stopTime);
vcPWin = flatWindowMatrix(out,'log_VcP',stopTime);
vcLWin = flatWindowMatrix(out,'log_VcL',stopTime);
caps = [vaPWin(:); vaLWin(:); vbPWin(:); vbLWin(:); vcPWin(:); vcLWin(:)];
vpri = flatWindowVector(out,'log_Vpri',stopTime);
vdcIsoSpread = vectorSpread(out,'log_Vdc',stopTime);

results = struct();
results.case = 'v001_stage1_mmc_dab_off';
results.DAB = 'off';
results.StopTime = stopTime;
if isempty(powerguiTs)
    results.powergui_Ts = NaN;
else
    results.powergui_Ts = powerguiTs;
end
results.elapsed_sec = simElapsed;
results.simMode = simMode;
results.VdcBus_mean = mean(vdcBusWin);
results.VdcBus_pp = max(vdcBusWin) - min(vdcBusWin);
vdcCtrl = pickChannel(dbg, 17);
vdcCtrlWin = vdcCtrl(idx);
vdcCapEst = pickChannel(dbg, 16);
vdcCapEstWin = vdcCapEst(idx);
pGrid = pickChannel(dbg, 3);
pGridWin = pGrid(idx);
iCircAbs = pickChannel(dbg, 18);
iCircRefAbs = pickChannel(dbg, 19);
iArefDbg = pickChannel(dbg, 4);
iBrefDbg = pickChannel(dbg, 5);
iCrefDbg = pickChannel(dbg, 6);
iADbg = pickChannel(dbg, 7);
iBDbg = pickChannel(dbg, 8);
iCDbg = pickChannel(dbg, 9);
iAabcDbg = pickChannel(dbg, 21);
iBabcDbg = pickChannel(dbg, 22);
iCabcDbg = pickChannel(dbg, 23);
vAcmdDbg = pickChannel(dbg, 24);
vBcmdDbg = pickChannel(dbg, 25);
vCcmdDbg = pickChannel(dbg, 26);
eADbg = pickChannel(dbg, 27);
eBDbg = pickChannel(dbg, 28);
eCDbg = pickChannel(dbg, 29);
pGridToMmcDbg = eADbg.*iADbg + eBDbg.*iBDbg + eCDbg.*iCDbg;
pGridToMmcIabcDbg = eADbg.*iAabcDbg + eBDbg.*iBabcDbg + eCDbg.*iCabcDbg;
results.VdcCtrl_mean = mean(vdcCtrlWin);
results.VdcCtrl_pp = max(vdcCtrlWin) - min(vdcCtrlWin);
results.VdcCapEst_mean = mean(vdcCapEstWin);
results.P_grid_to_MMC_mean = mean(pGridWin);
results.P_grid_to_MMC_min = min(pGridWin);
results.P_grid_to_MMC_max = max(pGridWin);
results.iCirc_abs_peak_dbg = max(iCircAbs(idx));
results.iCirc_ref_abs_peak_dbg = max(iCircRefAbs(idx));
results.iAref_rms_dbg = rms(iArefDbg(idx));
results.iBref_rms_dbg = rms(iBrefDbg(idx));
results.iCref_rms_dbg = rms(iCrefDbg(idx));
results.iA_tracking_rms_dbg = rms(iArefDbg(idx) - iADbg(idx));
results.iB_tracking_rms_dbg = rms(iBrefDbg(idx) - iBDbg(idx));
results.iC_tracking_rms_dbg = rms(iCrefDbg(idx) - iCDbg(idx));
results.P_grid_to_MMC_from_i_mean = mean(pGridToMmcDbg(idx));
results.Iabc_rms_dbg = [rms(iAabcDbg(idx)) rms(iBabcDbg(idx)) rms(iCabcDbg(idx))];
results.Iabc_vs_arm_tracking_rms_dbg = [rms(iAabcDbg(idx)-iADbg(idx)) rms(iBabcDbg(idx)-iBDbg(idx)) rms(iCabcDbg(idx)-iCDbg(idx))];
results.P_grid_to_MMC_from_Iabc_mean = mean(pGridToMmcIabcDbg(idx));
vCmdAbs = [abs(vAcmdDbg(idx)); abs(vBcmdDbg(idx)); abs(vCcmdDbg(idx))];
results.vCmd_abs_peak_dbg = max(vCmdAbs, [], 'all');
results.vCmd_sat_ratio_dbg = mean(vCmdAbs(:) > 0.915*10000);
results.Vlv_mean = mean(vlvWin);
results.Vlv_pp = max(vlvWin) - min(vlvWin);
results.iA_rms = rms(iA(idxI)); results.iA_peak = max(abs(iA(idxI)));
results.iB_rms = rms(iB(idxI)); results.iB_peak = max(abs(iB(idxI)));
results.iC_rms = rms(iC(idxI)); results.iC_peak = max(abs(iC(idxI)));
results.arm_current_peak = max(abs(armAll(idxI,:)), [], 'all');
results.FBSM_cap_min = min(abs(caps), [], 'all');
results.FBSM_cap_max = max(abs(caps), [], 'all');
results.FBSM_cap_mean = mean(abs(caps), 'all');
results.FBSM_cap_std = std(caps(:));
results.FBSM_cap_nominal = 1097.0;
results.FBSM_arm_stats = armStats(vaPWin,vaLWin,vbPWin,vbLWin,vcPWin,vcLWin);
results.Vpri_min = min(abs(vpri), [], 'all');
results.Vpri_max = max(abs(vpri), [], 'all');
results.Vpri_std = std(vpri(:));
results.Vdc_vector_spread = vdcIsoSpread;
np = min(numel(vlvWin), numel(iloadWin));
results.Pload = mean(vlvWin(1:np) .* iloadWin(1:np));
results.P_DAB_ref = 0.0;
results.P_LV_inferred = results.Pload;
results.phi_min = 0.0;
results.phi_max = 0.0;
results.phi_saturation_ratio = 0.0;
results.failure_class = classifyStage1(results);

dispResults(results);
end

function data = simData(out, name)
ts = out.get(name);
data = ts.Data;
end

function t = simTime(out, name)
ts = out.get(name);
t = ts.Time;
end

function y = colvec(x)
y = squeeze(x);
if size(y,1) == 1
    y = y.';
end
end

function y = pickChannel(x, ch)
y = squeeze(x);
if isvector(y)
    y = y(:);
elseif size(y,1) < size(y,2)
    y = y(ch,:).';
else
    y = y(:,ch);
end
end

function idx = timeWindow(out, name, stopTime)
time = simTime(out, name);
idx = time >= max(0.0, stopTime - min(0.05, 0.25*stopTime));
if ~any(idx)
    idx = true(size(time));
end
end

function y = flatWindowVector(out, name, stopTime)
mat = flatWindowMatrix(out, name, stopTime);
y = mat(:);
end

function y = flatWindowMatrix(out, name, stopTime)
idx = timeWindow(out, name, stopTime);
x = simData(out, name);
x = squeeze(x);
if isvector(x)
    y = x(idx);
else
    if size(x,1) == numel(idx)
        y = x(idx,:);
    elseif size(x,2) == numel(idx)
        y = x(:,idx).';
    else
        y = reshape(x, [], size(x, ndims(x)));
        if size(y,1) == numel(idx)
            y = y(idx,:);
        else
            y = y.';
            y = y(idx,:);
        end
    end
end
end

function s = vectorSpread(out, name, stopTime)
idx = timeWindow(out, name, stopTime);
x = simData(out, name);
x = squeeze(x);
if isvector(x)
    s = 0.0;
    return;
end
if size(x,1) == numel(idx)
    xw = x(idx,:);
else
    xw = x(:,idx).';
end
if isempty(xw)
    s = 0.0;
else
    s = max(abs(xw - mean(xw,2)), [], 'all');
end
end

function c = classifyStage1(r)
if ~isfinite(r.VdcBus_mean)
    c = '1 port/logging failure';
elseif abs(r.VdcBus_mean - 20000.0) > 200.0
    c = '3 MMC DC bus voltage measurement/control';
elseif r.arm_current_peak > 1200.0
    c = '4 dq current sign or current-loop gain';
elseif r.FBSM_cap_min < 0.9*r.FBSM_cap_nominal || r.FBSM_cap_max > 1.1*r.FBSM_cap_nominal
    c = 'capacitor balancing/startup transient outside V0 +/-10%';
else
    if isfield(r, 'StopTime') && r.StopTime >= 0.2
        c = 'stage 1 pass at requested 0.2 s duration';
    else
        c = 'preliminary pass; 0.2 s duration still unverified';
    end
end
end

function dispResults(r)
fprintf('\ncase=%s\n', r.case);
fprintf('DAB=%s\n', r.DAB);
fprintf('StopTime=%.6f s, powergui_Ts=%g s, simMode=%s, elapsed=%.3f s\n', r.StopTime, r.powergui_Ts, r.simMode, r.elapsed_sec);
fprintf('VdcBus_mean=%.3f V, VdcBus_pp=%.3f V\n', r.VdcBus_mean, r.VdcBus_pp);
fprintf('VdcCtrl_mean=%.3f V, VdcCtrl_pp=%.3f V, VdcCapEst_mean=%.3f V\n', r.VdcCtrl_mean, r.VdcCtrl_pp, r.VdcCapEst_mean);
fprintf('P_grid_to_MMC mean/min/max=%.3f/%.3f/%.3f W\n', r.P_grid_to_MMC_mean, r.P_grid_to_MMC_min, r.P_grid_to_MMC_max);
fprintf('iCirc_abs_peak_dbg=%.3f A, iCirc_ref_abs_peak_dbg=%.3f A\n', r.iCirc_abs_peak_dbg, r.iCirc_ref_abs_peak_dbg);
fprintf('iabc_ref_rms_dbg=%.3f/%.3f/%.3f A, tracking_rms_dbg=%.3f/%.3f/%.3f A\n', r.iAref_rms_dbg, r.iBref_rms_dbg, r.iCref_rms_dbg, r.iA_tracking_rms_dbg, r.iB_tracking_rms_dbg, r.iC_tracking_rms_dbg);
fprintf('P_grid_to_MMC_from_i_mean=%.3f W\n', r.P_grid_to_MMC_from_i_mean);
fprintf('Iabc_rms_dbg=%.3f/%.3f/%.3f A, Iabc_vs_arm_tracking_rms_dbg=%.3f/%.3f/%.3f A\n', r.Iabc_rms_dbg(1), r.Iabc_rms_dbg(2), r.Iabc_rms_dbg(3), r.Iabc_vs_arm_tracking_rms_dbg(1), r.Iabc_vs_arm_tracking_rms_dbg(2), r.Iabc_vs_arm_tracking_rms_dbg(3));
fprintf('P_grid_to_MMC_from_Iabc_mean=%.3f W\n', r.P_grid_to_MMC_from_Iabc_mean);
fprintf('vCmd_abs_peak_dbg=%.3f V, vCmd_sat_ratio_dbg=%.3f\n', r.vCmd_abs_peak_dbg, r.vCmd_sat_ratio_dbg);
fprintf('Vlv_mean=%.3f V, Vlv_pp=%.3f V\n', r.Vlv_mean, r.Vlv_pp);
fprintf('iA_rms/peak=%.3f/%.3f A\n', r.iA_rms, r.iA_peak);
fprintf('iB_rms/peak=%.3f/%.3f A\n', r.iB_rms, r.iB_peak);
fprintf('iC_rms/peak=%.3f/%.3f A\n', r.iC_rms, r.iC_peak);
fprintf('arm_current_peak=%.3f A\n', r.arm_current_peak);
fprintf('FBSM_cap_min/max/mean/std=%.3f/%.3f/%.3f/%.3f V\n', r.FBSM_cap_min, r.FBSM_cap_max, r.FBSM_cap_mean, r.FBSM_cap_std);
disp('FBSM_arm_stats [min max mean std] rows AP AL BP BL CP CL:');
disp(r.FBSM_arm_stats);
fprintf('Vpri_min/max/std=%.3f/%.3f/%.3f V\n', r.Vpri_min, r.Vpri_max, r.Vpri_std);
fprintf('Pload=%.3f W, P_DAB_ref=%.3f W, P_LV_inferred=%.3f W\n', r.Pload, r.P_DAB_ref, r.P_LV_inferred);
fprintf('phi_min/max=%.3f/%.3f rad, phi_saturation_ratio=%.3f\n', r.phi_min, r.phi_max, r.phi_saturation_ratio);
fprintf('failure_class=%s\n\n', r.failure_class);
end

function s = armStats(vaP,vaL,vbP,vbL,vcP,vcL)
arms = {vaP,vaL,vbP,vbL,vcP,vcL};
s = zeros(6,4);
for k = 1:6
    x = abs(arms{k}(:));
    s(k,1) = min(x);
    s(k,2) = max(x);
    s(k,3) = mean(x);
    s(k,4) = std(x);
end
end
