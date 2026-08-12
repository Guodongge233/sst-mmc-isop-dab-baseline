function result = screen_v003_no_mvdc_lv_capacitance()
%SCREEN_V003_NO_MVDC_LV_CAPACITANCE Offline C2 boundary screening.
% This script contains no dedicated MVDC capacitor state. It replays the
% production task with the production DAB finite-candidate law at 50 us and
% the E1-identified DAB power path before any expensive switching run.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'no_mvdc_lv_cap_screening');
if ~exist(outDir,'dir')
    mkdir(outDir);
end

identificationFile = fullfile(repoRoot,'results','repaired_v003', ...
    'no_mvdc_identification','E1_no_mvdc_path_identification.csv');
assert(exist(identificationFile,'file') == 2, ...
    'V003:LvCapScreen:IdentificationMissing', ...
    'No-MVDC path identification is missing: %s',identificationFile);
paths = readtable(identificationFile,'TextType','string');
dabPath = one_path(paths,'phi_to_P_dab_primary');
lvPath = one_path(paths,'P_dab_to_E_LV');

cfg = screening_config(dabPath,lvPath);
calibration = load_or_create_calibration(repoRoot,outDir,cfg);
capacitance_uF = (720:-100:20)';
caseCount = numel(capacitance_uF);
traces = cell(caseCount,1);
rows = repmat(empty_metric_row(),caseCount,1);
for caseIndex = 1:caseCount
    c2_uF = capacitance_uF(caseIndex);
    traces{caseIndex} = simulate_lv_case(cfg,calibration,c2_uF*1.0e-6);
    rows(caseIndex) = summarize_trace(cfg,traces{caseIndex},c2_uF);
end
metrics = struct2table(rows);

nominalTrace = traces{capacitance_uF == 720};
[calibrationMetrics,residualEnvelope] = compare_calibration( ...
    cfg,nominalTrace,calibration);
for caseIndex = 1:caseCount
    trace = traces{caseIndex};
    use = trace.time_s >= cfg.task_metric_start_s;
    metrics.residual_bounded_min_V(caseIndex) = ...
        min(trace.Vlv_V(use))+residualEnvelope.minimum_V;
    metrics.residual_bounded_max_V(caseIndex) = ...
        max(trace.Vlv_V(use))+residualEnvelope.maximum_V;
    metrics.residual_bounded_pass_1pct(caseIndex) = ...
        metrics.residual_bounded_min_V(caseIndex) >= cfg.Vlv_min_V && ...
        metrics.residual_bounded_max_V(caseIndex) <= cfg.Vlv_max_V;
    [frozenMin,frozenMax,frozenPp,frozenMaxError] = ...
        frozen_action_replay(cfg,calibration,c2_uF_to_F( ...
        metrics.C2_per_module_uF(caseIndex)));
    metrics.frozen_action_min_V(caseIndex) = frozenMin;
    metrics.frozen_action_max_V(caseIndex) = frozenMax;
    metrics.frozen_action_pp_V(caseIndex) = frozenPp;
    metrics.frozen_action_max_abs_error_V(caseIndex) = frozenMaxError;
    metrics.frozen_action_pass_1pct(caseIndex) = ...
        frozenMin >= cfg.Vlv_min_V && frozenMax <= cfg.Vlv_max_V;
end

passIndex = find(metrics.residual_bounded_pass_1pct,1,'last');
if isempty(passIndex)
    smallestPass_uF = NaN;
    adjacentFail_uF = NaN;
else
    smallestPass_uF = metrics.C2_per_module_uF(passIndex);
    lowerRows = find(metrics.C2_per_module_uF < smallestPass_uF);
    if isempty(lowerRows)
        adjacentFail_uF = NaN;
    else
        adjacentFail_uF = max(metrics.C2_per_module_uF(lowerRows));
    end
end

metricsFile = fullfile(outDir,'no_mvdc_lv_cap_screening_metrics.csv');
calibrationFile = fullfile(outDir,'no_mvdc_lv_cap_calibration_metrics.csv');
figureFile = fullfile(outDir,'no_mvdc_lv_cap_screening.png');
manifestFile = fullfile(outDir,'no_mvdc_lv_cap_screening_manifest.json');
writetable(metrics,metricsFile);
writetable(struct2table(calibrationMetrics),calibrationFile);
write_screening_figure(cfg,metrics,traces,calibration, ...
    smallestPass_uF,adjacentFail_uF,figureFile);

manifest = struct();
manifest.schema = 'v003_no_mvdc_lv_cap_screening_v1';
manifest.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
manifest.method = ['Production DAB voltage-oriented FCS-MPC at 50 us; ' ...
    'identified SPS-to-primary FOPDT; identified primary-to-LV energy gain'];
manifest.dedicated_mvdc_capacitor_present = false;
manifest.C1_primary_per_module_F = cfg.Cpri_F;
manifest.C2_values_per_module_uF = capacitance_uF';
manifest.C2_parallel_module_count = cfg.Ndab;
manifest.lvdc_band_V = [cfg.Vlv_min_V cfg.Vlv_max_V];
manifest.dab_path_gain = cfg.dab_gain;
manifest.dab_path_tau_s = cfg.dab_tau_s;
manifest.dab_path_delay_s = cfg.dab_delay_s;
manifest.lv_energy_gain = cfg.lv_energy_gain;
manifest.identification_file = relative_path(identificationFile,repoRoot);
manifest.calibration_source = calibration.source_case;
manifest.calibration_is_historical_evidence = true;
manifest.current_controller_switching_validated = false;
manifest.calibration_voltage_rmse_V = calibrationMetrics.voltage_rmse_V;
manifest.calibration_residual_min_V = residualEnvelope.minimum_V;
manifest.calibration_residual_max_V = residualEnvelope.maximum_V;
manifest.smallest_residual_bounded_pass_C2_uF = smallestPass_uF;
manifest.adjacent_lower_C2_uF = adjacentFail_uF;
manifest.full_switching_validation_required = true;
manifest.metrics_csv = relative_path(metricsFile,repoRoot);
manifest.calibration_metrics_csv = relative_path(calibrationFile,repoRoot);
manifest.figure_png = relative_path(figureFile,repoRoot);
write_json(manifestFile,manifest);

result = struct('metrics',metrics,'calibration',calibrationMetrics, ...
    'residual_envelope',residualEnvelope, ...
    'smallest_residual_bounded_pass_C2_uF',smallestPass_uF, ...
    'adjacent_lower_C2_uF',adjacentFail_uF, ...
    'output_directory',outDir,'manifest',manifest);
disp(metrics);
disp(struct2table(calibrationMetrics));
fprintf('Residual-bounded smallest C2: %.0f uF/module\n',smallestPass_uF);
end

function cfg = screening_config(dabPath,lvPath)
cfg = struct();
cfg.Ts_s = 50.0e-6;
cfg.start_s = 0.180;
cfg.stop_s = 0.900;
cfg.task_metric_start_s = 0.220;
cfg.Vlv_ref_V = 800.0;
cfg.Vlv_min_V = 792.0;
cfg.Vlv_max_V = 808.0;
cfg.Ndab = 24;
cfg.Cpri_F = 720.0e-6;
cfg.Vpri_fallback_V = 20.0e3/24.0;
cfg.fs_dab_Hz = 20.0e3;
cfg.Ldab_H = 13.225347e-6;
cfg.n_pri_sec = 25.0/24.0;
cfg.phi_limit_rad = 0.30*pi;
cfg.phi_quantum_rad = 2.0*pi*cfg.fs_dab_Hz*1.0e-6;
cfg.Pdab_limit_W = 2.80e6;
cfg.dab_gain = dabPath.gain;
cfg.dab_tau_s = dabPath.rise10_90_s/log(9.0);
cfg.dab_delay_s = dabPath.delay10_s;
cfg.lv_energy_gain = lvPath.gain;
cfg.weight_voltage = 1.0;
cfg.weight_power = 2.0;
cfg.weight_move = 0.002;
cfg.primary_balance_gain = 50.0;
cfg.primary_balance_limit_W = 0.45*(2.4e6/cfg.Ndab);
cfg.lv_filter_tau_s = 1.0e-3;
cfg.break_time_s = [0.210 0.300 0.380 0.680];
cfg.break_ramp_s = [0.010 0.010 0.100 0.040];
cfg.break_power_W = [0.30e6 1.20e6 2.40e6 1.60e6];
end

function row = one_path(paths,name)
selected = paths(paths.path == string(name),:);
assert(height(selected) == 1,'V003:LvCapScreen:PathCount', ...
    'Expected exactly one identification row for %s.',name);
row = table2struct(selected);
end

function calibration = load_or_create_calibration(repoRoot,outDir,cfg)
traceFile = fullfile(outDir,'E1_no_mvdc_compact_calibration_trace.csv');
sourceCase = 'E1_no_mvdc_cap_preview_full';
sourceMat = fullfile(repoRoot,'results','repaired_v003',sourceCase, ...
    [sourceCase '.mat']);
if exist(sourceMat,'file') == 2
    saved = load(sourceMat,'data');
    sourceTime = saved.data.t;
    sourceDbg = saved.data.dbg;
    [sourceTime,uniqueIndex] = unique(sourceTime,'stable');
    sourceDbg = sourceDbg(uniqueIndex,:);
    t = (cfg.start_s:100.0e-6:cfg.stop_s)';
    compact = table(t, ...
        interp1(sourceTime,sourceDbg(:,13),t,'linear','extrap'), ...
        interp1(sourceTime,sourceDbg(:,14),t,'linear','extrap'), ...
        interp1(sourceTime,sourceDbg(:,40),t,'linear','extrap'), ...
        interp1(sourceTime,sourceDbg(:,42),t,'linear','extrap'), ...
        interp1(sourceTime,sourceDbg(:,236),t,'linear','extrap'), ...
        'VariableNames',{'time_s','Vpri_mean_V','Vlv_V', ...
        'Pdab_model_W','Pdab_secondary_W','Pload_W'});
    writetable(compact,traceFile);
else
    assert(exist(traceFile,'file') == 2, ...
        'V003:LvCapScreen:CalibrationMissing', ...
        'Neither the E1 MAT nor its compact calibration trace exists.');
    compact = readtable(traceFile);
end
calibration = struct();
calibration.source_case = sourceCase;
calibration.time_s = compact.time_s;
calibration.Vpri_mean_V = compact.Vpri_mean_V;
calibration.Vlv_V = compact.Vlv_V;
calibration.Pdab_model_W = compact.Pdab_model_W;
calibration.Pdab_secondary_W = compact.Pdab_secondary_W;
calibration.Pload_W = compact.Pload_W;
calibration.trace_file = traceFile;
end

function trace = simulate_lv_case(cfg,calibration,C2_F)
Clv = cfg.Ndab*C2_F;
t = (cfg.start_s:cfg.Ts_s:cfg.stop_s)';
sampleCount = numel(t);
levels = zeros(1,cfg.Ndab);
vLv = cfg.Vlv_ref_V;
vLvFilt = cfg.Vlv_ref_V;
energy = 0.5*Clv*vLv*vLv;
pPrimary = 0.0;
pSecondary = 0.0;
delaySamples = max(ceil(cfg.dab_delay_s/cfg.Ts_s),1);
mapDelay = zeros(1,delaySamples);
alphaDab = 1.0-exp(-cfg.Ts_s/max(cfg.dab_tau_s,1.0e-9));
alphaV = cfg.Ts_s/(cfg.lv_filter_tau_s+cfg.Ts_s);
x = zeros(sampleCount,10);
for k = 1:sampleCount
    tk = t(k);
    vPri = interp1(calibration.time_s,calibration.Vpri_mean_V,tk, ...
        'linear',cfg.Vpri_fallback_V);
    pLoad = staged_task_power(tk,cfg);
    vLvFilt = vLvFilt+alphaV*(vLv-vLvFilt);
    pLoadForControl = pLoad*vLvFilt/max(vLv,600.0);
    levels = dab_voltage_candidate(levels,vPri,vLvFilt,pPrimary, ...
        pSecondary,pLoadForControl,Clv,cfg);
    [pMap,pModules] = dab_map(levels,vPri,vLvFilt,cfg);
    delayedMap = mapDelay(1);
    if delaySamples > 1
        mapDelay(1:end-1) = mapDelay(2:end);
    end
    mapDelay(end) = pMap;
    pPrimary = pPrimary+alphaDab*(cfg.dab_gain*delayedMap-pPrimary);
    pSecondary = cfg.lv_energy_gain*pPrimary;
    energy = max(energy+cfg.Ts_s*(pSecondary-pLoad), ...
        0.5*Clv*600.0^2);
    vLv = sqrt(2.0*energy/Clv);
    phi = levels*cfg.phi_quantum_rad;
    x(k,:) = [vLv,vLvFilt,pLoad,pPrimary,pSecondary,pMap, ...
        min(phi),max(phi),mean(phi),std(pModules)];
end
trace = array2table([t x],'VariableNames',{'time_s','Vlv_V', ...
    'Vlv_filtered_V','Pload_W','Pdab_primary_W','Pdab_secondary_W', ...
    'Pdab_map_W','phi_min_rad','phi_max_rad','phi_mean_rad', ...
    'Pmodule_std_W'});
end

function levelsBest = dab_voltage_candidate(levels,vPri,vLv, ...
    pPrimary,pSecondary,pLoad,Clv,cfg)
maxLevel = floor(cfg.phi_limit_rad/cfg.phi_quantum_rad+1.0e-9);
[pActive,~] = dab_map(levels,vPri,vLv,cfg);
modelBiasPrimary = limit_scalar(pPrimary-pActive, ...
    -0.25*cfg.Pdab_limit_W,0.25*cfg.Pdab_limit_W);
modelBiasSecondary = limit_scalar(pSecondary-pActive, ...
    -0.25*cfg.Pdab_limit_W,0.25*cfg.Pdab_limit_W);
measuredLoss = limit_scalar(pPrimary-pSecondary, ...
    0.0,0.10*cfg.Pdab_limit_W);
levelsBest = levels;
costBest = candidate_cost(levels,vPri,vLv,pSecondary,pLoad, ...
    modelBiasPrimary,modelBiasSecondary,measuredLoss,Clv,0.0,cfg);
for action = 1:(2*cfg.Ndab)
    candidate = levels;
    module = ceil(action/2.0);
    if mod(action,2) == 1
        candidate(module) = candidate(module)+1.0;
    else
        candidate(module) = candidate(module)-1.0;
    end
    if candidate(module) < 0.0 || candidate(module) > maxLevel
        continue;
    end
    cost = candidate_cost(candidate,vPri,vLv,pSecondary,pLoad, ...
        modelBiasPrimary,modelBiasSecondary,measuredLoss,Clv,1.0,cfg);
    if cost < costBest
        costBest = cost;
        levelsBest = candidate;
    end
end
end

function cost = candidate_cost(levels,vPri,vLv,pDelayed,pLoad, ...
    biasPrimary,biasSecondary,measuredLoss,Clv,move,cfg)
[pCandidate,pModules] = dab_map(levels,vPri,vLv,cfg);
pPredPrimary = pCandidate+biasPrimary;
pPredSecondary = pCandidate+biasSecondary;
eNow = 0.5*Clv*max(abs(vLv),10.0)^2;
ePred = max(eNow+cfg.Ts_s*(pDelayed-pLoad)+ ...
    3.0*cfg.Ts_s*(pPredSecondary-pLoad),0.0);
vPred = sqrt(2.0*ePred/Clv);
vError = (vPred-cfg.Vlv_ref_V)/(0.005*cfg.Vlv_ref_V);
pMismatchOut = (pPredSecondary-pLoad)/cfg.Pdab_limit_W;
pMismatchIn = (pPredPrimary-pLoad-measuredLoss)/cfg.Pdab_limit_W;
pOver = max((max(abs(pPredPrimary),abs(pPredSecondary))- ...
    cfg.Pdab_limit_W)/cfg.Pdab_limit_W,0.0);

pInputModules = (pCandidate/cfg.Ndab)*ones(1,cfg.Ndab);
wPriNow = 0.5*cfg.Cpri_F*vPri*vPri;
wPriPred = wPriNow+cfg.Ts_s*(pInputModules-pModules);
vpriCost = std(wPriPred)/max(0.02*wPriNow,1.0);
balanceScale = max(abs(dab_module_power(1.0,vPri,vLv,cfg)),1.0e3);
balanceCost = mean(((pModules-pInputModules)/balanceScale).^2);

currentCenter = 0.0;
secondaryCurrentCenter = 0.0;
currentPeakOver = 0.0;
secondaryCurrentPeakOver = 0.0;
for module = 1:cfg.Ndab
    phi = levels(module)*cfg.phi_quantum_rad;
    predictedPeak = dab_current_peak(phi,vPri,vLv,cfg);
    if levels(module) > 0.5
        edgeStepPeak = (abs(vPri)+abs(cfg.n_pri_sec*vLv))*1.0e-6/ ...
            cfg.Ldab_H;
        predictedPeak = max(predictedPeak,edgeStepPeak);
    end
    predictedSecondary = cfg.n_pri_sec*predictedPeak;
    currentCenter = currentCenter+(predictedPeak/285.0)^2/cfg.Ndab;
    secondaryCurrentCenter = secondaryCurrentCenter+ ...
        (predictedSecondary/297.0)^2/cfg.Ndab;
    currentPeakOver = max(currentPeakOver,max( ...
        (predictedPeak-285.0)/28.5,0.0));
    secondaryCurrentPeakOver = max(secondaryCurrentPeakOver,max( ...
        (predictedSecondary-297.0)/29.7,0.0));
end

cost = cfg.weight_voltage*vError*vError+ ...
    cfg.weight_power*0.5*(pMismatchOut*pMismatchOut+ ...
    pMismatchIn*pMismatchIn)+cfg.weight_move*move*move+ ...
    100.0*pOver*pOver+0.10*vpriCost*vpriCost+0.50*balanceCost+ ...
    0.02*(currentCenter+secondaryCurrentCenter)+ ...
    80.0*(currentPeakOver^2+secondaryCurrentPeakOver^2);
end

function [power,pModule] = dab_map(levels,vPri,vLv,cfg)
phi = levels*cfg.phi_quantum_rad;
d = min(abs(phi)/pi,0.499);
a = max(abs(vPri),10.0)*max(abs(cfg.n_pri_sec*vLv),10.0)/ ...
    (2.0*cfg.fs_dab_Hz*cfg.Ldab_H);
pModule = sign(phi).*a.*d.*(1.0-d);
power = sum(pModule);
end

function power = dab_module_power(level,vPri,vLv,cfg)
[~,modules] = dab_map(level, vPri,vLv,cfg);
power = modules(1);
end

function peak = dab_current_peak(phi,vPri,vLv,cfg)
vp = max(abs(vPri),10.0);
vs = max(abs(cfg.n_pri_sec*vLv),10.0);
delta = min(abs(phi),0.499*pi);
omegaL = max(2.0*pi*cfg.fs_dab_Hz*cfg.Ldab_H,1.0e-9);
halfCycleDelta = (vp*pi+vs*(2.0*delta-pi))/omegaL;
iAtPrimaryEdge = -0.5*halfCycleDelta;
iAtShiftedEdge = iAtPrimaryEdge+(vp+vs)*delta/omegaL;
peak = max(abs(iAtPrimaryEdge),abs(iAtShiftedEdge));
end

function power = staged_task_power(t,cfg)
power = 0.0;
previous = 0.0;
for k = 1:numel(cfg.break_time_s)
    target = cfg.break_power_W(k);
    power = power+(target-previous)*smooth01( ...
        (t-cfg.break_time_s(k))/cfg.break_ramp_s(k));
    previous = target;
end
end

function value = smooth01(value)
value = min(max(value,0.0),1.0);
value = value*value*(3.0-2.0*value);
end

function row = summarize_trace(cfg,trace,c2_uF)
use = trace.time_s >= cfg.task_metric_start_s;
error = trace.Vlv_V(use)-cfg.Vlv_ref_V;
row = empty_metric_row();
row.C2_per_module_uF = c2_uF;
row.Clv_equivalent_mF = cfg.Ndab*c2_uF/1000.0;
row.Vlv_mean_V = mean(trace.Vlv_V(use));
row.Vlv_min_V = min(trace.Vlv_V(use));
row.Vlv_max_V = max(trace.Vlv_V(use));
row.Vlv_pp_V = row.Vlv_max_V-row.Vlv_min_V;
row.Vlv_rms_error_V = rms(error);
row.Vlv_max_abs_error_V = max(abs(error));
row.Vlv_min_time_s = trace.time_s(find(use & ...
    trace.Vlv_V == row.Vlv_min_V,1,'first'));
row.Vlv_max_time_s = trace.time_s(find(use & ...
    trace.Vlv_V == row.Vlv_max_V,1,'first'));
row.phi_abs_max_rad = max(abs([trace.phi_min_rad(use); ...
    trace.phi_max_rad(use)]));
row.Pdab_load_mismatch_peak_W = max(abs( ...
    trace.Pdab_secondary_W(use)-trace.Pload_W(use)));
row.raw_average_model_pass_1pct = row.Vlv_min_V >= cfg.Vlv_min_V && ...
    row.Vlv_max_V <= cfg.Vlv_max_V;
end

function row = empty_metric_row()
row = struct('C2_per_module_uF',0.0,'Clv_equivalent_mF',0.0, ...
    'Vlv_mean_V',0.0,'Vlv_min_V',0.0,'Vlv_max_V',0.0, ...
    'Vlv_pp_V',0.0,'Vlv_rms_error_V',0.0, ...
    'Vlv_max_abs_error_V',0.0,'Vlv_min_time_s',0.0, ...
    'Vlv_max_time_s',0.0,'phi_abs_max_rad',0.0, ...
    'Pdab_load_mismatch_peak_W',0.0,'raw_average_model_pass_1pct',false);
end

function [metrics,envelope] = compare_calibration(cfg,trace,calibration)
use = calibration.time_s >= cfg.task_metric_start_s;
modelVoltage = interp1(trace.time_s,trace.Vlv_V, ...
    calibration.time_s(use),'linear','extrap');
historicalVoltage = calibration.Vlv_V(use);
residual = historicalVoltage-modelVoltage;
metrics = struct();
metrics.source_case = string(calibration.source_case);
metrics.sample_count = nnz(use);
metrics.voltage_rmse_V = rms(residual);
metrics.voltage_residual_min_V = min(residual);
metrics.voltage_residual_max_V = max(residual);
metrics.historical_min_V = min(historicalVoltage);
metrics.historical_max_V = max(historicalVoltage);
metrics.historical_pp_V = max(historicalVoltage)-min(historicalVoltage);
metrics.average_min_V = min(modelVoltage);
metrics.average_max_V = max(modelVoltage);
metrics.average_pp_V = max(modelVoltage)-min(modelVoltage);
metrics.nominal_calibration_gate = metrics.voltage_rmse_V <= 2.0 && ...
    max(abs([metrics.voltage_residual_min_V, ...
    metrics.voltage_residual_max_V])) <= 4.0;
envelope = struct('minimum_V',min(residual), ...
    'maximum_V',max(residual));
end

function [vMin,vMax,vPp,vMaxError] = ...
    frozen_action_replay(cfg,calibration,C2_F)
use = calibration.time_s >= cfg.task_metric_start_s;
Cnom = cfg.Ndab*720.0e-6;
Cnew = cfg.Ndab*C2_F;
vHistorical = calibration.Vlv_V(use);
energyDeviation = 0.5*Cnom*(vHistorical.^2-cfg.Vlv_ref_V^2);
vFrozen = sqrt(max(cfg.Vlv_ref_V^2+2.0*energyDeviation/Cnew,1.0));
vMin = min(vFrozen);
vMax = max(vFrozen);
vPp = vMax-vMin;
vMaxError = max(abs(vFrozen-cfg.Vlv_ref_V));
end

function value = c2_uF_to_F(value)
value = value*1.0e-6;
end

function write_screening_figure(cfg,metrics,traces,calibration, ...
    smallestPass_uF,adjacentFail_uF,fileName)
fig = figure('Visible','off','Color','w','Position',[80 80 1280 900]);
layout = tiledlayout(fig,3,1,'TileSpacing','compact','Padding','compact');

nominalIndex = find(metrics.C2_per_module_uF == 720,1);
nominal = traces{nominalIndex};
ax = nexttile(layout); hold(ax,'on');
plot(ax,calibration.time_s,calibration.Vlv_V,'Color',[0.12 0.12 0.12], ...
    'LineWidth',1.0);
plot(ax,nominal.time_s,nominal.Vlv_V,'Color',[0.10 0.48 0.72], ...
    'LineWidth',1.2);
yline(ax,cfg.Vlv_min_V,'r--'); yline(ax,cfg.Vlv_max_V,'r--');
grid(ax,'on'); ylabel(ax,'LVdc (V)'); xlim(ax,[cfg.start_s cfg.stop_s]);
title(ax,'Nominal C2 calibration against existing no-4-mF switching trace');
legend(ax,{'E1 switching data','identified average model','792 V','808 V'}, ...
    'Location','best','NumColumns',4);

selected = unique([720,smallestPass_uF,adjacentFail_uF]);
selected = selected(isfinite(selected));
colors = lines(max(numel(selected),1));
ax = nexttile(layout); hold(ax,'on');
for k = 1:numel(selected)
    index = find(metrics.C2_per_module_uF == selected(k),1);
    plot(ax,traces{index}.time_s,traces{index}.Vlv_V, ...
        'LineWidth',1.2,'Color',colors(k,:), ...
        'DisplayName',sprintf('C2 = %.0f uF/module',selected(k)));
end
yline(ax,cfg.Vlv_min_V,'r--','DisplayName','1% limits');
yline(ax,cfg.Vlv_max_V,'r--','HandleVisibility','off');
grid(ax,'on'); ylabel(ax,'LVdc (V)'); xlim(ax,[cfg.start_s cfg.stop_s]);
title(ax,'Residual-bounded C2 boundary candidates'); legend(ax,'show', ...
    'Location','best','NumColumns',3);

if isfinite(smallestPass_uF)
    selectedIndex = find(metrics.C2_per_module_uF == smallestPass_uF,1);
else
    selectedIndex = nominalIndex;
end
trace = traces{selectedIndex};
ax = nexttile(layout); hold(ax,'on');
plot(ax,trace.time_s,trace.Pload_W/1.0e6,'k--','LineWidth',1.1);
plot(ax,trace.time_s,trace.Pdab_secondary_W/1.0e6, ...
    'Color',[0.10 0.48 0.72],'LineWidth',1.1);
grid(ax,'on'); xlabel(ax,'Time (s)'); ylabel(ax,'Power (MW)');
xlim(ax,[cfg.start_s cfg.stop_s]);
title(ax,sprintf('DAB response at screened C2 = %.0f uF/module', ...
    metrics.C2_per_module_uF(selectedIndex)));
legend(ax,{'Physical task load','DAB secondary power'}, ...
    'Location','best','NumColumns',2);
title(layout,'No dedicated MVDC capacitor: LVdc capacitance screening');
exportgraphics(fig,fileName,'Resolution',180);
close(fig);
end

function value = limit_scalar(value,lo,hi)
value = min(max(value,lo),hi);
end

function path = relative_path(path,root)
path = strrep(path,[root filesep],'');
path = strrep(path,'\','/');
end

function write_json(path,value)
fid = fopen(path,'w');
assert(fid >= 0,'V003:LvCapScreen:JsonOpen','Cannot open %s.',path);
cleanup = onCleanup(@() fclose(fid));
fwrite(fid,jsonencode(value,'PrettyPrint',true),'char');
clear cleanup
end
