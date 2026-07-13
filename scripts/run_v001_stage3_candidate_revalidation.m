function results = run_v001_stage3_candidate_revalidation(stageName, stopTime, saveTag, saveOut, dabControlMode, initialStateFile, capOverride, varOverride)
%RUN_V001_STAGE3_CANDIDATE_REVALIDATION Re-run pair-NLM stage3 candidate metrics.
% stageName: 'stage1' for MMC-only/DAB-off/load-off, 'stage2' for full chain.
if nargin < 1 || isempty(stageName)
    stageName = 'stage1';
end
stageName = lower(string(stageName));
if nargin < 2 || isempty(stopTime)
    if stageName == "stage2"
        stopTime = 0.45;
    else
        stopTime = 0.20;
    end
end
if nargin < 3 || isempty(saveTag)
    saveTag = char("pairnlm_" + stageName + "_" + strrep(sprintf('%.3f',stopTime),'.','p'));
end
if nargin < 4 || isempty(saveOut)
    saveOut = true;
end
if nargin < 5 || isempty(dabControlMode)
    dabControlMode = 1.0;
end
if nargin < 6
    initialStateFile = '';
end
if nargin < 7
    capOverride = [];
end
if nargin < 8
    varOverride = struct();
end
timeOffset = 0.0;
if isstruct(varOverride) && isfield(varOverride,'V001_TimeOffset')
    timeOffset = double(varOverride.V001_TimeOffset(1));
end
initialState = [];
localStopTime = max(stopTime - timeOffset, min(stopTime,0.001));
if ~isempty(initialStateFile)
    rawState = load(initialStateFile,'xFinal');
    initialState = rawState.xFinal;
end

projectDir = fileparts(mfilename('fullpath'));
mdl = 'TFFMMC_fullMMC_ISOPDAB_v001_stage3_candidate';
sync_v001_stage3_candidate_controller(~isempty(initialStateFile));

if stageName == "stage2"
    init_v001_stage3_candidate_defaults('full');
    dabLabel = 'on_after_0p20s';
else
    init_v001_stage3_candidate_defaults('off');
    dabLabel = 'off';
end
assignin('base','V001_MmcInnerMode',1.0);
assignin('base','V001_MpcLeqScale',1.0);
assignin('base','V001_MpcCandidateStepPu',0.20);
assignin('base','V001_DabControlMode',dabControlMode);
assignin('base','V001_TimeOffset',timeOffset);

try
    simTic = tic;
    in = Simulink.SimulationInput(mdl);
    in = in.setModelParameter( ...
        'StopTime', num2str(localStopTime), ...
        'SimulationMode', 'normal', ...
        'ReturnWorkspaceOutputs', 'on');
    [in,powerguiOverrideApplied] = apply_v001_powergui_override(in,mdl,varOverride);
    [in,capOverrideApplied] = apply_v001_capacitance_override(in,mdl,capOverride);
    if ~isempty(initialStateFile)
        in = in.setVariable('v001InitialState',initialState);
        in = in.setModelParameter( ...
            'LoadInitialState','on', ...
            'InitialState','v001InitialState');
    end
    [in,varOverrideApplied] = apply_v001_variable_override(in,varOverride);
    out = sim(in);
    simElapsed = toc(simTic);

    results = collect_v001_stage3_metrics(out,stageName,stopTime,dabLabel,simElapsed,dabControlMode,timeOffset,localStopTime);
    results.CapScale = capOverrideApplied.scale;
    results.C0_F = capOverrideApplied.C0;
    results.C1_F = capOverrideApplied.C1;
    results.C2_F = capOverrideApplied.C2;
    results.CapOverrideLabel = capOverrideApplied.label;
    results.CapOverrideApplied = capOverrideApplied.enabled;
    results.VarOverrideLabel = varOverrideApplied.label;
    results.VarOverrideApplied = varOverrideApplied.enabled;
    results.VarOverrideNames = varOverrideApplied.names;
    results.PowerguiOverrideApplied = powerguiOverrideApplied.enabled;
    results.PowerguiSampleTime = powerguiOverrideApplied.sampleTime;
    metricsFile = fullfile(projectDir,[saveTag '_metrics.mat']);
    save(metricsFile,'results');
    if saveOut
        outFile = fullfile(projectDir,[saveTag '_out.mat']);
        save(outFile,'out','-v7.3');
        results.out_file = outFile;
        save(metricsFile,'results');
    end
    disp_v001_stage3_results(results);
catch ME
    results = struct();
    results.case = char("v001_stage3_candidate_" + stageName + "_error");
    results.stageName = char(stageName);
    results.StopTime = stopTime;
    results.error_identifier = ME.identifier;
    results.error_message = ME.message;
    results.error_report = getReport(ME,'extended','hyperlinks','off');
    errorFile = fullfile(projectDir,[saveTag '_error.mat']);
    save(errorFile,'results');
    rethrow(ME);
end
end

function [in,applied] = apply_v001_powergui_override(in,mdl,varOverride)
applied = struct('enabled',false,'sampleTime',NaN);
if ~(isstruct(varOverride) && isfield(varOverride,'FF_PowerguiSampleTime'))
    return;
end
sampleTime = double(varOverride.FF_PowerguiSampleTime(1));
if ~(isfinite(sampleTime) && sampleTime > 0.0)
    error('V001:PowerguiOverride:InvalidValue', ...
        'FF_PowerguiSampleTime must be a positive finite scalar.');
end
pg = find_system(mdl,'LookUnderMasks','all','FollowLinks','on','Name','powergui');
if isempty(pg)
    error('V001:PowerguiOverride:MissingPowergui','Could not find powergui block.');
end
in = in.setBlockParameter(pg{1},'SampleTime',sprintf('%.12g',sampleTime));
applied.enabled = true;
applied.sampleTime = sampleTime;
end

function [in,cap] = apply_v001_capacitance_override(in,mdl,capOverride)
base = struct('C0',1.8e-3,'C1',720e-5,'C2',720e-6);
cap = struct('enabled',false,'scale',1.0,'C0',base.C0,'C1',base.C1, ...
    'C2',base.C2,'label','nominal');

if isempty(capOverride)
    return;
end

if isnumeric(capOverride)
    cap.scale = double(capOverride(1));
elseif isstruct(capOverride)
    if isfield(capOverride,'scale')
        cap.scale = double(capOverride.scale(1));
    end
    if isfield(capOverride,'C0')
        cap.C0 = double(capOverride.C0(1));
    else
        cap.C0 = base.C0*cap.scale;
    end
    if isfield(capOverride,'C1')
        cap.C1 = double(capOverride.C1(1));
    else
        cap.C1 = base.C1*cap.scale;
    end
    if isfield(capOverride,'C2')
        cap.C2 = double(capOverride.C2(1));
    else
        cap.C2 = base.C2*cap.scale;
    end
    if isfield(capOverride,'label')
        cap.label = char(string(capOverride.label));
    else
        cap.label = sprintf('capScale_%.3g',cap.scale);
    end
else
    error('V001:LowCapacitance:InvalidOverride', ...
        'capOverride must be empty, numeric scale, or a struct.');
end

if cap.scale <= 0 || ~isfinite(cap.scale) || any(~isfinite([cap.C0 cap.C1 cap.C2])) ...
        || any([cap.C0 cap.C1 cap.C2] <= 0)
    error('V001:LowCapacitance:InvalidValue', ...
        'Capacitance override values must be positive finite numbers.');
end

sstBlocks = find_system(mdl,'SearchDepth',1,'Name','Solid-state Transformer');
if isempty(sstBlocks)
    error('V001:LowCapacitance:MissingSstMask', ...
        'Could not find top-level Solid-state Transformer mask in %s.',mdl);
end

cap.enabled = true;
sstBlock = sstBlocks{1};
in = in.setBlockParameter(sstBlock,'C0',format_cap_value(cap.C0));
in = in.setBlockParameter(sstBlock,'C1',format_cap_value(cap.C1));
in = in.setBlockParameter(sstBlock,'C2',format_cap_value(cap.C2));
end

function txt = format_cap_value(value)
txt = sprintf('%.12g',value);
end

function [in,applied] = apply_v001_variable_override(in,varOverride)
applied = struct('enabled',false,'label','none','names',strings(0,1));
if isempty(varOverride)
    return;
end
if ~isstruct(varOverride)
    error('V001:VariableOverride:InvalidOverride', ...
        'varOverride must be a scalar struct.');
end

allowed = [
    "V001_MmcLoadFf"
    "V001_KpLv"
    "V001_KiLv"
    "V001_TimeOffset"
    "V001_KarmBal"
    "V001_KphaseEnergy"
    "V001_KulEnergy2w"
    "V001_KulDc"
    "V001_ICircRefMax"
    "V001_MpcCandidateStepPu"
    "V001_LvdcFastDampingEnable"
    "V001_KlvFastDamping"
    "V001_LvdcFastDampingLimitPu"
    "V001_Circ100HzOptimizationEnable"
    "FF_EnableMmcLongPreview"
    "FF_EnableDabShortPreview"
    "FF_LongPreviewHorizon"
    "FF_ShortPreviewDelay"
    "FF_MmcPreviewGain"
    "FF_MmcPreviewPowerLimitPu"
    "FF_DabShortPreviewGain"
    "FF_DabShortPreviewLimitPu"
    "FF_TaskP0"
    "FF_TaskP1"
    "FF_TaskStart"
    "FF_TaskRamp"
    "FF_TaskStepTime"
    "FF_TaskStepWidth"
    "FF_TaskStepPower"
    "FF_VoltageMpcWeightV"
    "FF_VoltageMpcWeightP"
    "FF_VoltageMpcWeightPhi"
    "FF_VoltageMpcStep"
    "FF_LvCapEstimate"
    "FF_PowerguiSampleTime"
    ];
fields = string(fieldnames(varOverride));
if isempty(fields)
    return;
end

for idx = 1:numel(fields)
    name = fields(idx);
    if ~any(name == allowed)
        error('V001:VariableOverride:NotAllowed', ...
            'Variable override %s is not allowed for v001 revalidation.',name);
    end
    value = varOverride.(char(name));
    if name == "FF_PowerguiSampleTime"
        continue;
    end
    if ~isnumeric(value) || isempty(value) || ~isfinite(value(1))
        error('V001:VariableOverride:InvalidValue', ...
            'Variable override %s must be a finite numeric scalar.',name);
    end
    in = in.setVariable(char(name),double(value(1)));
end

applied.enabled = true;
applied.names = fields(:);
applied.label = strjoin(fields,",");
end

function results = collect_v001_stage3_metrics(out,stageName,stopTime,dabLabel,simElapsed,dabControlMode,timeOffset,localStopTime)
dbg = sim_data(out,'log_DBG');
t = sim_time(out,'log_DBG');
analysisStart = analysis_window_start(stageName,stopTime);
analysisStartLocal = max(0.0, analysisStart - timeOffset);
idx = t >= analysisStartLocal;
if ~any(idx)
    idx = true(size(t));
end

vdcBus = pick_channel(dbg,1);
vdcBusWin = vdcBus(idx);
vlv = colvec(sim_data(out,'log_Vlv'));
idxVlv = time_window(out,'log_Vlv',analysisStartLocal);
vlvWin = vlv(idxVlv);
iload = colvec(sim_data(out,'log_ILoad'));
idxILoad = time_window(out,'log_ILoad',analysisStartLocal);
iloadWin = iload(idxILoad);

iAP = colvec(sim_data(out,'log_iAP')); iAL = colvec(sim_data(out,'log_iAL'));
iBP = colvec(sim_data(out,'log_iBP')); iBL = colvec(sim_data(out,'log_iBL'));
iCP = colvec(sim_data(out,'log_iCP')); iCL = colvec(sim_data(out,'log_iCL'));
iA = iAP - iAL; iB = iBP - iBL; iC = iCP - iCL;
armAll = [iAP iAL iBP iBL iCP iCL];
idxI = time_window(out,'log_iAP',analysisStartLocal);
tI = sim_time(out,'log_iAP');
idxAfter2ms = tI >= 0.002 & tI <= stopTime;
if ~any(idxAfter2ms)
    idxAfter2ms = idxI;
end

vaPWin = flat_window_matrix(out,'log_VaP',analysisStartLocal);
vaLWin = flat_window_matrix(out,'log_VaL',analysisStartLocal);
vbPWin = flat_window_matrix(out,'log_VbP',analysisStartLocal);
vbLWin = flat_window_matrix(out,'log_VbL',analysisStartLocal);
vcPWin = flat_window_matrix(out,'log_VcP',analysisStartLocal);
vcLWin = flat_window_matrix(out,'log_VcL',analysisStartLocal);
caps = [vaPWin(:); vaLWin(:); vbPWin(:); vbLWin(:); vcPWin(:); vcLWin(:)];
vpri = flat_window_vector(out,'log_Vpri',analysisStartLocal);
vdcIsoSpread = vector_spread(out,'log_Vdc',analysisStartLocal);

dbg31 = pick_channel(dbg,31);
dbg40 = pick_channel(dbg,40);
dbg41 = pick_channel(dbg,41);
dbg42 = pick_channel(dbg,42);
dbgIdxLast = find(idx,1,'last');

results = struct();
results.case = char("v001_stage3_candidate_" + stageName + "_dabmode" + sprintf('%.0f',dabControlMode));
results.stageName = char(stageName);
results.DAB = dabLabel;
results.DabControlMode = dabControlMode;
results.StopTime = stopTime;
results.analysis_window_start = analysisStart;
results.time_offset = timeOffset;
results.local_stop_time = localStopTime;
results.elapsed_sec = simElapsed;
results.simMode = 'normal';
results.VdcBus_mean = mean(vdcBusWin);
results.VdcBus_pp = peak_to_peak(vdcBusWin);
results.VdcBus_final = vdcBus(find(idx,1,'last'));
results.VdcCtrl_mean = mean(pick_channel(dbg,17,idx));
results.VdcCtrl_pp = peak_to_peak(pick_channel(dbg,17,idx));
results.VdcCapEst_mean = mean(pick_channel(dbg,16,idx));
results.P_grid_to_MMC_mean = mean(pick_channel(dbg,3,idx));
results.P_grid_to_MMC_min = min(pick_channel(dbg,3,idx));
results.P_grid_to_MMC_max = max(pick_channel(dbg,3,idx));
results.iCirc_abs_peak_dbg = max(pick_channel(dbg,18,idx));
results.iCirc_ref_abs_peak_dbg = max(pick_channel(dbg,19,idx));
results.Vlv_mean = mean(vlvWin);
results.Vlv_pp = peak_to_peak(vlvWin);
results.Vlv_final = vlv(find(idxVlv,1,'last'));
results.iA_rms = rms(iA(idxI)); results.iA_peak = max(abs(iA(idxI)));
results.iB_rms = rms(iB(idxI)); results.iB_peak = max(abs(iB(idxI)));
results.iC_rms = rms(iC(idxI)); results.iC_peak = max(abs(iC(idxI)));
results.arm_current_peak = max(abs(armAll(idxI,:)),[],'all');
results.arm_current_full_peak = max(abs(armAll(tI <= stopTime,:)),[],'all');
results.arm_current_after2ms_peak = max(abs(armAll(idxAfter2ms,:)),[],'all');
results.FBSM_cap_min = min(abs(caps),[],'all');
results.FBSM_cap_max = max(abs(caps),[],'all');
results.FBSM_cap_mean = mean(abs(caps),'all');
results.FBSM_cap_std = std(caps(:));
results.FBSM_cap_nominal = 1097.0;
results.FBSM_arm_stats = arm_stats(vaPWin,vaLWin,vbPWin,vbLWin,vcPWin,vcLWin);
results.Vpri_min = min(abs(vpri),[],'all');
results.Vpri_max = max(abs(vpri),[],'all');
results.Vpri_std = std(vpri(:));
results.Vdc_vector_spread = vdcIsoSpread;
np = min(numel(vlvWin), numel(iloadWin));
results.Pload = mean(vlvWin(1:np).*iloadWin(1:np));
results.P_DAB_ref = mean(dbg31(idx));
results.P_DAB_actual_model = mean(dbg40(idx));
results.P_DAB_physical_raw = mean(dbg41(idx));
results.P_DAB_physical_to_LV_guess = mean(dbg42(idx));
results.P_DAB_ref_final = dbg31(dbgIdxLast);
results.P_DAB_actual_model_final = dbg40(dbgIdxLast);
results.P_DAB_physical_raw_final = dbg41(dbgIdxLast);
results.P_DAB_physical_to_LV_guess_final = dbg42(dbgIdxLast);
results.P_LV_inferred = results.Pload;
results.phi_min = min(pick_channel(dbg,35,idx));
results.phi_max = max(pick_channel(dbg,34,idx));
results.phi_saturation_ratio = mean(pick_channel(dbg,36,idx));
results.Pcmd_sat_ratio = mean(pick_channel(dbg,37,idx));
results.DAB_enabled_mean = mean(pick_channel(dbg,39,idx));
results.P_LV_fast_damping_mean = mean(pick_channel(dbg,45,idx));
results.P_LV_fast_damping_abs_mean = mean(abs(pick_channel(dbg,45,idx)));
results.lvdc_fast_damping_sat_ratio = mean(pick_channel(dbg,46,idx));
results.lvdc_fast_damping_enable_mean = mean(pick_channel(dbg,47,idx));
results.circ100HzOptimization_enable_mean = mean(pick_channel(dbg,48,idx));
results.KulEnergy2w_effective_mean = mean(pick_channel(dbg,49,idx));
results.failure_class = classify_v001_stage3(results,stageName);
end

function c = classify_v001_stage3(r,stageName)
if ~isfinite(r.VdcBus_mean)
    c = '1 port/logging failure';
elseif abs(r.VdcBus_mean - 20000.0) > 200.0
    c = '3 MMC DC bus voltage measurement/control';
elseif r.arm_current_peak > 1200.0
    c = '4 dq current sign or current-loop gain';
elseif r.FBSM_cap_min < 0.9*r.FBSM_cap_nominal || r.FBSM_cap_max > 1.1*r.FBSM_cap_nominal
    c = 'capacitor balancing/startup transient outside V0 +/-10%';
elseif stageName == "stage2" && abs(r.Vlv_mean - 800.0) > 8.0
    c = 'stage2 LVdc regulation outside +/-1%';
elseif stageName == "stage2" && r.Vlv_pp > 30.0
    c = 'stage2 LVdc ripple above preliminary 30 V limit';
elseif stageName == "stage2" && r.StopTime >= 0.45 && r.Vlv_pp > 16.0
    c = 'stage2 LVdc ripple above strict 16 V limit';
elseif stageName == "stage2" && (r.Vpri_min < 0.7*833.0 || r.Vpri_max > 1.3*833.0)
    c = 'stage2 Vpri outside 0.7..1.3 pu';
elseif stageName == "stage2" && r.Vpri_std > 150.0
    c = 'stage2 Vpri std above 150 V';
elseif stageName == "stage2" && r.phi_saturation_ratio > 0.10
    c = 'stage2 phi saturation ratio above 10%';
elseif stageName == "stage2" && r.Pcmd_sat_ratio > 0.10
    c = 'stage2 DAB power-command saturation ratio above 10%';
elseif stageName == "stage2" && r.StopTime >= 0.45
    c = 'stage 2 strict LVdc ripple pass with full load ramp reached';
elseif stageName == "stage1" && r.StopTime >= 0.20
    c = 'stage 1 pass at requested 0.2 s duration';
else
    c = 'preliminary pass; requested duration still unverified';
end
end

function disp_v001_stage3_results(r)
fprintf('\ncase=%s\n',r.case);
fprintf('DAB=%s, StopTime=%.6f s, elapsed=%.3f s\n',r.DAB,r.StopTime,r.elapsed_sec);
fprintf('VdcBus_mean/pp/final=%.3f/%.3f/%.3f V\n',r.VdcBus_mean,r.VdcBus_pp,r.VdcBus_final);
fprintf('Vlv_mean/pp/final=%.3f/%.3f/%.3f V\n',r.Vlv_mean,r.Vlv_pp,r.Vlv_final);
fprintf('iA/iB/iC RMS=%.3f/%.3f/%.3f A\n',r.iA_rms,r.iB_rms,r.iC_rms);
fprintf('iA/iB/iC peak=%.3f/%.3f/%.3f A\n',r.iA_peak,r.iB_peak,r.iC_peak);
fprintf('arm peak window/full/after2ms=%.3f/%.3f/%.3f A\n',r.arm_current_peak,r.arm_current_full_peak,r.arm_current_after2ms_peak);
fprintf('FBSM min/max/std=%.3f/%.3f/%.3f V\n',r.FBSM_cap_min,r.FBSM_cap_max,r.FBSM_cap_std);
fprintf('Vpri min/max/std=%.3f/%.3f/%.3f V\n',r.Vpri_min,r.Vpri_max,r.Vpri_std);
fprintf('Pload=%.3f W, P_DAB_ref=%.3f W, P_DAB_model=%.3f W, P_LV_inferred=%.3f W\n',r.Pload,r.P_DAB_ref,r.P_DAB_actual_model,r.P_LV_inferred);
fprintf('phi min/max=%.6f/%.6f rad, phi_sat=%.6f, Pcmd_sat=%.6f\n',r.phi_min,r.phi_max,r.phi_saturation_ratio,r.Pcmd_sat_ratio);
fprintf('failure_class=%s\n\n',r.failure_class);
end

function data = sim_data(out,name)
ts = out.get(name);
data = ts.Data;
end

function t = sim_time(out,name)
ts = out.get(name);
t = ts.Time;
end

function y = colvec(x)
y = squeeze(x);
if size(y,1) == 1
    y = y.';
end
end

function y = pick_channel(x,ch,idx)
y = squeeze(x);
if isvector(y)
    y = y(:);
elseif size(y,1) < size(y,2)
    y = y(ch,:).';
else
    y = y(:,ch);
end
if nargin >= 3
    y = y(idx);
end
end

function startTime = analysis_window_start(stageName,stopTime)
startTime = max(0.0, stopTime - min(0.05, 0.25*stopTime));
if stageName == "stage2" && stopTime >= 0.45
    startTime = max(0.0, stopTime - 0.02);
end
end

function idx = time_window(out,name,startTime)
time = sim_time(out,name);
idx = time >= startTime;
if ~any(idx)
    idx = true(size(time));
end
end

function y = flat_window_vector(out,name,startTime)
mat = flat_window_matrix(out,name,startTime);
y = mat(:);
end

function y = flat_window_matrix(out,name,startTime)
idx = time_window(out,name,startTime);
x = squeeze(sim_data(out,name));
if isvector(x)
    y = x(idx);
elseif size(x,1) == numel(idx)
    y = x(idx,:);
elseif size(x,2) == numel(idx)
    y = x(:,idx).';
else
    y = reshape(x,[],size(x,ndims(x)));
    if size(y,1) == numel(idx)
        y = y(idx,:);
    else
        y = y.';
        y = y(idx,:);
    end
end
end

function s = vector_spread(out,name,startTime)
idx = time_window(out,name,startTime);
x = squeeze(sim_data(out,name));
if isvector(x)
    s = 0.0;
elseif size(x,1) == numel(idx)
    xw = x(idx,:);
else
    xw = x(:,idx).';
end
if isvector(x)
    return;
end
s = max(abs(xw - mean(xw,2)),[],'all');
end

function y = peak_to_peak(x)
y = max(x) - min(x);
end

function s = arm_stats(vaP,vaL,vbP,vbL,vcP,vcL)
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
