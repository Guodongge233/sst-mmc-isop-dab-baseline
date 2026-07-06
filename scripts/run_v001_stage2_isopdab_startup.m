function results = run_v001_stage2_isopdab_startup(stopTime, powerguiTs, simMode)
%RUN_V001_STAGE2_ISOPDAB_STARTUP Simulate v001 with staged SPS DAB and CPL ramp.
if nargin < 1
    stopTime = 0.45;
end
if nargin < 2
    powerguiTs = [];
end
if nargin < 3
    simMode = 'normal';
end

ensureV001ControllerParams();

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
results.case = 'v001_stage2_isopdab_sps_load_ramp';
results.DAB = 'on_after_0p20s';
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
results.VdcBus_final = vdcBus(find(idx,1,'last'));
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
results.Vlv_final = vlvVec(find(idxVlv,1,'last'));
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
vpriMatFull = flatWindowMatrix(out,'log_Vpri',stopTime);
if isempty(vpriMatFull)
    results.Vpri_final_min = NaN;
    results.Vpri_final_max = NaN;
else
    results.Vpri_final_min = min(abs(vpriMatFull(end,:)), [], 'all');
    results.Vpri_final_max = max(abs(vpriMatFull(end,:)), [], 'all');
end
results.Vdc_vector_spread = vdcIsoSpread;
np = min(numel(vlvWin), numel(iloadWin));
results.Pload = mean(vlvWin(1:np) .* iloadWin(1:np));
results.P_DAB_ref = mean(pickChannel(dbg,31));
results.P_DAB_actual_model = mean(pickChannel(dbg,40));
results.P_DAB_physical_raw = mean(pickChannel(dbg,41));
results.P_DAB_physical_to_LV_guess = mean(pickChannel(dbg,42));
results.VdcL_mean = mean(pickChannel(dbg,43));
results.IdcL_mean = mean(pickChannel(dbg,44));
dbgIdxLast = find(idx,1,'last');
dbg31 = pickChannel(dbg,31);
dbg40 = pickChannel(dbg,40);
dbg41 = pickChannel(dbg,41);
dbg42 = pickChannel(dbg,42);
results.P_DAB_ref_final = dbg31(dbgIdxLast);
results.P_DAB_actual_model_final = dbg40(dbgIdxLast);
results.P_DAB_physical_raw_final = dbg41(dbgIdxLast);
results.P_DAB_physical_to_LV_guess_final = dbg42(dbgIdxLast);
results.P_LV_inferred = results.Pload;
results.phi_min = min(pickChannel(dbg,35));
results.phi_max = max(pickChannel(dbg,34));
results.phi_saturation_ratio = mean(pickChannel(dbg,36));
results.Pcmd_sat_ratio = mean(pickChannel(dbg,37));
results.DAB_enabled_mean = mean(pickChannel(dbg,39));
results.failure_class = classifyStage2(results);

dispResults(results);
end

function ensureV001ControllerParams()
defaults = {
    'V001_DabRampTime', 0.01;
    'V001_MmcPmax', 8.0e6;
    'V001_MmcLoadFf', 1.15;
    'V001_KphaseEnergy', 2.0;
    'V001_KulEnergy2w', -0.22;
    'V001_KulDc', 15.0;
    'V001_ICircRefMax', 320.0;
    'V001_KarmBal', 5.0;
    'V001_fsDab', 1.5e3;
    'V001_KpLv', 12000.0;
    'V001_KiLv', 20000.0;
    'V001_DAB_PHASE_SIGN', 1.0;
    'V001_DAB_SECONDARY_SHIFT', 0.0;
    'V001_DAB_PHI_BIAS', 0.0;
    'V001_PloadBase', 2.4e6;
    'V001_LoadStart', 0.25;
    'V001_LoadRamp', 0.10};
for k = 1:size(defaults,1)
    name = defaults{k,1};
    if evalin('base',sprintf('exist(''%s'',''var'')',name)) == 0
        assignin('base',name,defaults{k,2});
    end
end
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

function c = classifyStage2(r)
if ~isfinite(r.VdcBus_mean)
    c = '1 port/logging failure';
elseif abs(r.VdcBus_mean - 20000.0) > 200.0
    c = '3 MMC DC bus voltage measurement/control';
elseif r.arm_current_peak > 1200.0
    c = '4 dq current sign or current-loop gain';
elseif r.FBSM_cap_min < 0.9*r.FBSM_cap_nominal || r.FBSM_cap_max > 1.1*r.FBSM_cap_nominal
    c = 'capacitor balancing/startup transient outside V0 +/-10%';
elseif abs(r.Vlv_mean - 800.0) > 8.0
    c = 'stage2 LVdc regulation outside +/-1%';
elseif r.Vlv_pp > 30.0
    c = 'stage2 LVdc ripple above preliminary 30 V limit';
elseif isfield(r, 'StopTime') && r.StopTime >= 0.45 && r.Vlv_pp > 16.0
    c = 'stage2 LVdc ripple above strict 16 V limit';
elseif r.Vpri_min < 0.7*833.0 || r.Vpri_max > 1.3*833.0
    c = 'stage2 Vpri outside 0.7..1.3 pu';
elseif r.Vpri_std > 150.0
    c = 'stage2 Vpri std above 150 V';
elseif r.phi_saturation_ratio > 0.10
    c = 'stage2 phi saturation ratio above 10%';
elseif r.Pcmd_sat_ratio > 0.10
    c = 'stage2 DAB power-command saturation ratio above 10%';
else
    if isfield(r, 'StopTime') && r.StopTime >= 0.45
        c = 'stage 2 strict LVdc ripple pass with full load ramp reached';
    else
        c = 'stage 2 preliminary pass; full load ramp not yet verified';
    end
end
end

function dispResults(r)
fprintf('\ncase=%s\n', r.case);
fprintf('DAB=%s\n', r.DAB);
fprintf('StopTime=%.6f s, powergui_Ts=%g s, simMode=%s, elapsed=%.3f s\n', r.StopTime, r.powergui_Ts, r.simMode, r.elapsed_sec);
fprintf('VdcBus_mean=%.3f V, VdcBus_pp=%.3f V\n', r.VdcBus_mean, r.VdcBus_pp);
fprintf('VdcBus_final=%.3f V\n', r.VdcBus_final);
fprintf('VdcCtrl_mean=%.3f V, VdcCtrl_pp=%.3f V, VdcCapEst_mean=%.3f V\n', r.VdcCtrl_mean, r.VdcCtrl_pp, r.VdcCapEst_mean);
fprintf('P_grid_to_MMC mean/min/max=%.3f/%.3f/%.3f W\n', r.P_grid_to_MMC_mean, r.P_grid_to_MMC_min, r.P_grid_to_MMC_max);
fprintf('iCirc_abs_peak_dbg=%.3f A, iCirc_ref_abs_peak_dbg=%.3f A\n', r.iCirc_abs_peak_dbg, r.iCirc_ref_abs_peak_dbg);
fprintf('iabc_ref_rms_dbg=%.3f/%.3f/%.3f A, tracking_rms_dbg=%.3f/%.3f/%.3f A\n', r.iAref_rms_dbg, r.iBref_rms_dbg, r.iCref_rms_dbg, r.iA_tracking_rms_dbg, r.iB_tracking_rms_dbg, r.iC_tracking_rms_dbg);
fprintf('P_grid_to_MMC_from_i_mean=%.3f W\n', r.P_grid_to_MMC_from_i_mean);
fprintf('Iabc_rms_dbg=%.3f/%.3f/%.3f A, Iabc_vs_arm_tracking_rms_dbg=%.3f/%.3f/%.3f A\n', r.Iabc_rms_dbg(1), r.Iabc_rms_dbg(2), r.Iabc_rms_dbg(3), r.Iabc_vs_arm_tracking_rms_dbg(1), r.Iabc_vs_arm_tracking_rms_dbg(2), r.Iabc_vs_arm_tracking_rms_dbg(3));
fprintf('P_grid_to_MMC_from_Iabc_mean=%.3f W\n', r.P_grid_to_MMC_from_Iabc_mean);
fprintf('vCmd_abs_peak_dbg=%.3f V, vCmd_sat_ratio_dbg=%.3f\n', r.vCmd_abs_peak_dbg, r.vCmd_sat_ratio_dbg);
fprintf('Vlv_mean=%.3f V, Vlv_pp=%.3f V\n', r.Vlv_mean, r.Vlv_pp);
fprintf('Vlv_final=%.3f V\n', r.Vlv_final);
fprintf('iA_rms/peak=%.3f/%.3f A\n', r.iA_rms, r.iA_peak);
fprintf('iB_rms/peak=%.3f/%.3f A\n', r.iB_rms, r.iB_peak);
fprintf('iC_rms/peak=%.3f/%.3f A\n', r.iC_rms, r.iC_peak);
fprintf('arm_current_peak=%.3f A\n', r.arm_current_peak);
fprintf('FBSM_cap_min/max/mean/std=%.3f/%.3f/%.3f/%.3f V\n', r.FBSM_cap_min, r.FBSM_cap_max, r.FBSM_cap_mean, r.FBSM_cap_std);
disp('FBSM_arm_stats [min max mean std] rows AP AL BP BL CP CL:');
disp(r.FBSM_arm_stats);
fprintf('Vpri_min/max/std=%.3f/%.3f/%.3f V\n', r.Vpri_min, r.Vpri_max, r.Vpri_std);
fprintf('Vpri_final_min/max=%.3f/%.3f V\n', r.Vpri_final_min, r.Vpri_final_max);
fprintf('Pload=%.3f W, P_DAB_ref=%.3f W, P_DAB_actual_model=%.3f W, P_LV_inferred=%.3f W\n', r.Pload, r.P_DAB_ref, r.P_DAB_actual_model, r.P_LV_inferred);
fprintf('P_DAB_ref_final=%.3f W, P_DAB_actual_model_final=%.3f W\n', r.P_DAB_ref_final, r.P_DAB_actual_model_final);
fprintf('P_DAB_physical_raw=%.3f W, to_LV_guess=%.3f W, final_raw=%.3f W, final_to_LV_guess=%.3f W\n', r.P_DAB_physical_raw, r.P_DAB_physical_to_LV_guess, r.P_DAB_physical_raw_final, r.P_DAB_physical_to_LV_guess_final);
fprintf('VdcL_mean=%.3f V, IdcL_mean=%.3f A\n', r.VdcL_mean, r.IdcL_mean);
fprintf('phi_min/max=%.3f/%.3f rad, phi_saturation_ratio=%.3f, Pcmd_sat_ratio=%.3f, DAB_enabled_mean=%.3f\n', r.phi_min, r.phi_max, r.phi_saturation_ratio, r.Pcmd_sat_ratio, r.DAB_enabled_mean);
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
