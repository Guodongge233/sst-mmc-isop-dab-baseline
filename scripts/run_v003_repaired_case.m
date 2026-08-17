function [result,data,manifest] = run_v003_repaired_case(caseInput)
%RUN_V003_REPAIRED_CASE Run one repaired case continuously from t=0.

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
addpath(genpath(repoRoot));
if nargin < 1
    caseInput = 'W0_ac_truth_smoke';
end
if isstruct(caseInput)
    caseConfig = caseInput;
else
    caseConfig = v003_repaired_cases(caseInput);
end
plant = v003_repaired_plant();
if isfield(caseConfig,'modelName') && ...
        strlength(string(caseConfig.modelName)) > 0
    plant.modelName = char(string(caseConfig.modelName));
    plant.modelFile = fullfile(plant.repoRoot,'models', ...
        [plant.modelName '.slx']);
end
if isfield(caseConfig,'powerguiSampleTime_s')
    plant.powergui_Ts_s = caseConfig.powerguiSampleTime_s;
end
syncInfo = sync_v003_repaired(false,plant.modelName);

values = init_v003_repaired_defaults();
values.V003_PowerStep_s = plant.powergui_Ts_s;
values.V003_TaskPreviewEnable = double(caseConfig.previewEnable >= 0.5);
values.V001_TimeOffset = 0.0;
values = apply_trace(values,caseConfig.actual,caseConfig.forecast, ...
    caseConfig.stopTime_s);
values = apply_overrides(values,caseConfig.parameterOverrides);

if isfield(caseConfig,'C2_F')
    c2 = double(caseConfig.C2_F);
    assert(isscalar(c2) && isfinite(c2) && c2 > 0.0, ...
        'V003:Repaired:InvalidC2','C2_F must be a positive finite scalar.');
    plant.C2_F = c2;
    plant.Clv_eq_F = plant.Ndab*c2;
    values.FF_LvCapEstimate = plant.Clv_eq_F;
end
% Keep the controller's LV energy model synchronized with the physical mask
% even for the nominal case, not only for capacitance-sweep overrides.
values.FF_LvCapEstimate = plant.Clv_eq_F;

in = Simulink.SimulationInput(plant.modelName);
in = set_struct_variables(in,values);
if isfield(caseConfig,'C2_F')
    in = in.setBlockParameter( ...
        [plant.modelName '/Solid-state Transformer'],'C2', ...
        num2str(plant.C2_F,'%.16g'));
end
if isfield(caseConfig,'powerguiSolver') && ...
        strlength(string(caseConfig.powerguiSolver)) > 0
    in = in.setBlockParameter([plant.modelName '/powergui'], ...
        'SolverType',char(string(caseConfig.powerguiSolver)));
end
if isfield(caseConfig,'powerguiSampleTime_s')
    in = in.setBlockParameter([plant.modelName '/powergui'], ...
        'SampleTime',num2str(caseConfig.powerguiSampleTime_s,'%.16g'));
end
in = in.setModelParameter('StartTime','0', ...
    'StopTime',num2str(caseConfig.stopTime_s,'%.16g'), ...
    'SimulationMode','normal','ReturnWorkspaceOutputs','on', ...
    'LoadInitialState','off','SaveFinalState','off');

outDir = fullfile(repoRoot,'results','repaired_v003',caseConfig.id);
if ~exist(outDir,'dir')
    mkdir(outDir);
end
matFile = fullfile(outDir,[caseConfig.id '.mat']);
metricsFile = fullfile(outDir,[caseConfig.id '_metrics.csv']);
manifestFile = fullfile(outDir,[caseConfig.id '_manifest.json']);
failureFile = fullfile(outDir,[caseConfig.id '_failure.json']);
startupTraceFile = fullfile(outDir,[caseConfig.id '_startup_trace.csv']);
powerLedgerFile = fullfile(outDir,[caseConfig.id '_power_ledger.csv']);
dabTraceFile = fullfile(outDir,[caseConfig.id '_dab_trace.csv']);
dabNumericalTraceFile = fullfile(outDir, ...
    [caseConfig.id '_dab_numerical_trace.csv']);
taskEnergyTraceFile = fullfile(outDir, ...
    [caseConfig.id '_task_energy_trace.csv']);
checkpointFile = fullfile(outDir,[caseConfig.id '_raw_checkpoint.mat']);
checkpointIdentity = checkpoint_identity(plant,caseConfig);
if exist(checkpointFile,'file') == 2
    saved = load(checkpointFile,'out','caseConfig','values','elapsed', ...
        'checkpointIdentity','checkpointSavedUtc');
    assert(isequaln(saved.caseConfig,caseConfig) && ...
        isequaln(saved.values,values) && ...
        isequaln(saved.checkpointIdentity,checkpointIdentity), ...
        'V003:Repaired:CheckpointIdentity', ...
        ['The existing raw checkpoint does not match the current case, ' ...
        'runtime values, or model/controller hashes. Archive it before rerun.']);
    out = saved.out;
    elapsed = saved.elapsed;
    checkpointSavedUtc = saved.checkpointSavedUtc;
    checkpointReused = true;
else
    simTic = tic;
    out = sim(in);
    elapsed = toc(simTic);
    checkpointSavedUtc = char(datetime('now','TimeZone','UTC', ...
        'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
    save(checkpointFile,'out','caseConfig','plant','values','syncInfo', ...
        'elapsed','checkpointIdentity','checkpointSavedUtc','-v7.3');
    checkpointReused = false;
end
[result,data] = compute_metrics(out,caseConfig,plant,elapsed);

manifest = struct();
manifest.schema = 'v003_repaired_continuous_case_v1';
manifest.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
manifest.case_config = caseConfig;
manifest.plant_capacitance = struct('C0_F',plant.C0_F, ...
    'C1_per_module_F',plant.C1_F,'C2_per_module_F',plant.C2_F, ...
    'Clv_equivalent_F',plant.Clv_eq_F, ...
    'dedicated_mvdc_capacitor_present',false);
manifest.controller_lv_cap_estimate_F = values.FF_LvCapEstimate;
manifest.start_time_s = 0.0;
manifest.stop_time_s = caseConfig.stopTime_s;
manifest.load_initial_state = false;
manifest.operating_point_used = false;
manifest.model_sha256 = v003_sha256_file(plant.modelFile);
manifest.controller_sha256 = v003_sha256_file(plant.controllerFile);
manifest.initializer_sha256 = v003_sha256_file(plant.initializerFile);
manifest.load_trace_sha256 = v003_sha256_file(plant.loadFile);
manifest.chart_text_sha256 = syncInfo.chart_text_sha256_after;
manifest.load_chart_text_sha256 = syncInfo.load_chart_text_sha256_after;
manifest.load_chart_body_sha256 = syncInfo.load_chart_body_sha256_after;
manifest.runtime_s = elapsed;
manifest.result = result;
manifest.startup_trace_csv = strrep(startupTraceFile,'\','/');
manifest.power_ledger_csv = strrep(powerLedgerFile,'\','/');
manifest.dab_trace_csv = strrep(dabTraceFile,'\','/');
manifest.dab_numerical_trace_csv = ...
    strrep(dabNumericalTraceFile,'\','/');
manifest.task_energy_trace_csv = strrep(taskEnergyTraceFile,'\','/');
manifest.raw_checkpoint_policy = ...
    'saved after solver completion; deleted only after all artifacts commit';
manifest.raw_checkpoint_saved_utc = checkpointSavedUtc;
manifest.raw_checkpoint_reused = checkpointReused;
manifest.run_identity = checkpointIdentity;

save(matFile,'result','data','manifest','-v7.3');
writetable(struct2table(result,'AsArray',true),metricsFile);
write_startup_trace(startupTraceFile,data);
writetable(data.powerLedger,powerLedgerFile);
writetable(data.dabTrace,dabTraceFile);
writetable(data.dabNumericalTrace,dabNumericalTraceFile);
writetable(data.taskEnergyTrace,taskEnergyTraceFile);
write_json(manifestFile,manifest);
if result.pass
    if exist(failureFile,'file') == 2
        delete(failureFile);
    end
else
    failure = struct('case_id',caseConfig.id, ...
        'failure_class',result.failure_class, ...
        'metrics_file',strrep(metricsFile,'\','/'));
    write_json(failureFile,failure);
end
delete(checkpointFile);
disp(struct2table(result,'AsArray',true));
end

function identity = checkpoint_identity(plant,caseConfig)
identity = struct();
identity.case_id = string(caseConfig.id);
identity.model_sha256 = v003_sha256_file(plant.modelFile);
identity.controller_sha256 = v003_sha256_file(plant.controllerFile);
identity.initializer_sha256 = v003_sha256_file(plant.initializerFile);
identity.load_trace_sha256 = v003_sha256_file(plant.loadFile);
end

function values = apply_trace(values,actual,forecast,stopTime)
values.V003_ActualP0 = actual.P0_W;
values.V003_ActualP1 = actual.P1_W;
values.V003_ActualStart = actual.start_s;
values.V003_ActualRamp = actual.ramp_s;
values.V003_ActualStepTime = actual.stepTime_s;
values.V003_ActualStepWidth = actual.stepWidth_s;
values.V003_ActualStepPower = actual.stepPower_W;
values.V003_ActualPmax = actual.Pmax_W;
values.V003_ActualProfileEnable = double(actual.profileEnable);
values.V003_ActualBreakCount = actual.breakCount;
values.V003_ActualBreakTime = reshape(actual.breakTime_s,1,4);
values.V003_ActualBreakRamp = reshape(actual.breakRamp_s,1,4);
values.V003_ActualBreakPower = reshape(actual.breakPower_W,1,4);
[predTime,predPower,predSigma,predN] = build_forecast_interface( ...
    forecast,stopTime);
values.FF_PredTime = predTime;
values.FF_PredPower = predPower;
values.FF_PredSigma = predSigma;
values.FF_PredN = predN;
values.FF_PredValid = optional_scalar(forecast,'predValid',1.0);
values.FF_PredTimestamp = optional_scalar(forecast,'predTimestamp_s',0.0);
values.FF_TaskCancel = optional_scalar(forecast,'taskCancel',0.0);
values.FF_TaskCancelTime = optional_scalar( ...
    forecast,'taskCancelTime_s',1.0e9);
end

function [time,power,sigma,n] = build_forecast_interface(trace,stopTime)
capacity = 128;
time = zeros(1,capacity);
power = zeros(1,capacity);
sigma = zeros(1,capacity);
if isfield(trace,'predTime_s') && isfield(trace,'predPower_W')
    n = min([numel(trace.predTime_s),numel(trace.predPower_W),capacity]);
    assert(n >= 2,'V003:Forecast:TooShort', ...
        'Explicit forecast must contain at least two samples.');
    time(1:n) = reshape(trace.predTime_s(1:n),1,n);
    power(1:n) = reshape(trace.predPower_W(1:n),1,n);
    assert(all(diff(time(1:n)) > 0),'V003:Forecast:TimeOrder', ...
        'PredTime must be strictly increasing.');
    if isfield(trace,'predSigma_W')
        assert(numel(trace.predSigma_W) >= n,'V003:Forecast:SigmaSize', ...
            'PredSigma must cover every explicit forecast sample.');
        sigma(1:n) = reshape(trace.predSigma_W(1:n),1,n);
    end
    n = double(n);
    return;
end

baseTime = linspace(0.0,max(stopTime,1.0e-3),72);
featureTime = forecast_feature_times(trace,stopTime);
sampleTime = unique(sort([baseTime featureTime]));
assert(numel(sampleTime) <= capacity,'V003:Forecast:Capacity', ...
    'Automatic forecast knot count exceeds the fixed interface capacity.');
n = numel(sampleTime);
time(1:n) = sampleTime;
sigmaFraction = max(optional_scalar(trace,'sigmaFraction',0.0),0.0);
sigmaFloor = max(optional_scalar(trace,'sigmaFloor_W',0.0),0.0);
for k = 1:n
    power(k) = forecast_trace_power(sampleTime(k),trace);
    sigma(k) = max(sigmaFraction*power(k),sigmaFloor);
end
n = double(n);
end

function featureTime = forecast_feature_times(trace,stopTime)
featureTime = zeros(1,0);
if trace.profileEnable
    count = min(max(round(trace.breakCount),0),4);
    for k = 1:count
        featureTime = [featureTime event_knots( ... %#ok<AGROW>
            trace.breakTime_s(k),trace.breakRamp_s(k))];
    end
else
    featureTime = [event_knots(trace.start_s,trace.ramp_s), ...
        event_knots(trace.stepTime_s,2.0e-3), ...
        event_knots(trace.stepTime_s+max(trace.stepWidth_s,0.0),2.0e-3)];
end
featureTime = min(max(featureTime,0.0),stopTime);
end

function knots = event_knots(t0,rampTime)
r = max(rampTime,1.0e-6);
knots = [t0-0.030,t0-0.015,t0-0.006,t0-0.002,t0, ...
    t0+0.25*r,t0+0.50*r,t0+0.75*r,t0+r,t0+r+0.002];
end

function power = forecast_trace_power(t,trace)
if trace.profileEnable
    power = trace.P0_W;
    previous = trace.P0_W;
    count = min(max(round(trace.breakCount),0),4);
    for k = 1:count
        target = trace.breakPower_W(k);
        power = power+(target-previous)*smooth01_local( ...
            (t-trace.breakTime_s(k))/max(trace.breakRamp_s(k),1.0e-6));
        previous = target;
    end
else
    power = trace.P0_W+(trace.P1_W-trace.P0_W)*smooth01_local( ...
        (t-trace.start_s)/max(trace.ramp_s,1.0e-6));
    stepEdge = 2.0e-3;
    stepEnd = trace.stepTime_s+max(trace.stepWidth_s,0.0);
    if t >= trace.stepTime_s && t <= stepEnd
        power = power+trace.stepPower_W*smooth01_local( ...
            (t-trace.stepTime_s)/stepEdge);
    elseif t > stepEnd && t < stepEnd+stepEdge
        power = power+trace.stepPower_W*(1.0-smooth01_local( ...
            (t-stepEnd)/stepEdge));
    end
end
power = min(max(power,0.0),trace.Pmax_W);
end

function value = optional_scalar(s,name,fallback)
if isfield(s,name)
    value = double(s.(name));
else
    value = fallback;
end
end

function y = smooth01_local(x)
if x <= 0.0
    y = 0.0;
elseif x >= 1.0
    y = 1.0;
else
    y = x*x*(3.0-2.0*x);
end
end

function values = apply_overrides(values,overrides)
names = fieldnames(overrides);
for k = 1:numel(names)
    values.(names{k}) = overrides.(names{k});
end
end

function in = set_struct_variables(in,values)
names = fieldnames(values);
for k = 1:numel(names)
    in = in.setVariable(names{k},values.(names{k}));
end
end

function [result,data] = compute_metrics(out,cfg,plant,elapsed)
limits = v003_repaired_constraints();
if isfield(cfg,'constraintOverrides')
    limits = apply_overrides(limits,cfg.constraintOverrides);
end
[tDbg,dbg] = v003_logged_signal(out,'log_DBG');
[tPblock,pBlock] = v003_logged_signal(out,'log_Pgrid_block');
[tQblock,qBlock] = v003_logged_signal(out,'log_Qgrid_block');
[tVpri,vpri] = v003_logged_signal(out,'log_Vpri');
[tVlv,vlv] = v003_logged_signal(out,'log_Vlv');
[tIdcL,idcL] = v003_logged_signal(out,'log_IdcL');
[tIdcSec,idcSec] = v003_logged_signal(out,'log_IdcSec');
[tVdcL,vdcL] = v003_logged_signal(out,'log_VdcL');
[tVbridgePri,vbridgePri] = v003_logged_signal(out,'log_VbridgePri');
[tVbridgeSec,vbridgeSec] = v003_logged_signal(out,'log_VbridgeSec');
[tImagDab,imagDab] = v003_logged_signal(out,'log_ImagDab');
[tIpriDcDab,ipriDcDab] = v003_logged_signal(out,'log_IpriDcDab');
[tIsecDcDab,isecDcDab] = v003_logged_signal(out,'log_IsecDcDab');
[tIclvDab,iclvDab] = v003_logged_signal(out,'log_IclvDab');
assert(size(dbg,2) >= 271,'V003:Repaired:DbgWidth', ...
    'Repaired production controller must expose all 271 diagnostics.');

[mask,qualityWindowStart,qualityWindowEnd] = ...
    quality_evaluation_mask(tDbg,cfg);
maskP = tPblock >= qualityWindowStart & tPblock <= qualityWindowEnd;
maskQ = tQblock >= qualityWindowStart & tQblock <= qualityWindowEnd;
if ~any(maskP) || ~any(maskQ)
    error('V003:Repaired:QualityWindow', ...
        ['Independent P/Q logs do not cover the selected AC quality ' ...
        'window [%.9g, %.9g] s. P coverage=[%.9g, %.9g] s (%d samples); ' ...
        'Q coverage=[%.9g, %.9g] s (%d samples).'], ...
        qualityWindowStart,qualityWindowEnd,min(tPblock),max(tPblock), ...
        numel(tPblock),min(tQblock),max(tQblock),numel(tQblock));
end
pTrue = mean(dbg(mask,88));
qTrue = mean(dbg(mask,89));
pClarke = mean(dbg(mask,90));
vabcTruth = dbg(mask,84:86);
iabcTruth = dbg(mask,7:9);
vabTruth = vabcTruth(:,1)-vabcTruth(:,2);
vbcTruth = vabcTruth(:,2)-vabcTruth(:,3);
vcaTruth = vabcTruth(:,3)-vabcTruth(:,1);
vllRms = sqrt(mean((vabTruth.*vabTruth+vbcTruth.*vbcTruth+ ...
    vcaTruth.*vcaTruth)/3.0));
ilineRms = sqrt(mean(iabcTruth.*iabcTruth,'all'));
pBlockMean = mean(pBlock(maskP));
qBlockMean = mean(qBlock(maskQ));
sPhysical = sqrt(3.0)*vllRms*ilineRms;
pf = max(min(pTrue/max(sPhysical,1.0),1.0),-1.0);

boundPass = abs(pTrue) <= 1.02*sPhysical + 1.0;
pfPass = abs(pf) >= limits.PF_min && abs(pf) <= 1.0+1e-9;
pBlockPass = abs(pTrue-pBlockMean) <= max(0.02*abs(pBlockMean),20e3);
pClarkePass = abs(pTrue-pClarke) <= max(0.005*abs(pTrue),5e3);

armNames = {'log_iAP','log_iAL','log_iBP','log_iBL','log_iCP','log_iCL'};
arm = [];
tArm = [];
for k = 1:numel(armNames)
    [tk,xk] = v003_logged_signal(out,armNames{k});
    if k == 1
        tArm = tk;
        arm = zeros(numel(tk),numel(armNames));
    else
        assert(isequal(tArm,tk),'V003:Repaired:ArmTime','Arm time bases differ.');
    end
    arm(:,k) = xk;
end
armEnvelope = max(abs(arm),[],2);
[rawPeak,rawIndex] = max(armEnvelope);
capNames = {'log_VaP','log_VaL','log_VbP','log_VbL','log_VcP','log_VcL'};
tVcap = [];
keepVcap = [];
vcapWidth = 0;
for k = 1:numel(capNames)
    [tk,xk] = v003_logged_signal(out,capNames{k});
    if k == 1
        tVcap = tk;
    else
        assert(isequal(tVcap,tk), ...
            'V003:Repaired:VcapTime','FBSM capacitor time bases differ.');
    end
    keepVcap = union(keepVcap,downsample_indices_preserve_extrema( ...
        tk,xk,20000,2.0e-3));
    vcapWidth = vcapWidth+size(xk,2);
end
vcapCompact = zeros(numel(keepVcap),vcapWidth);
columnStart = 1;
for k = 1:numel(capNames)
    [~,xk] = v003_logged_signal(out,capNames{k});
    columns = columnStart:(columnStart+size(xk,2)-1);
    vcapCompact(:,columns) = xk(keepVcap,:);
    columnStart = columns(end)+1;
end
startupState = dbg(:,184);
breakerCmd = dbg(:,185);
closeIndex = find(breakerCmd >= 0.5,1,'first');
if isempty(closeIndex)
    breakerCloseTime = -1.0;
else
    breakerCloseTime = tDbg(closeIndex);
end

result = struct();
result.case_id = string(cfg.id);
result.preview_enable = cfg.previewEnable;
result.continuous_from_zero = true;
result.operating_point_used = false;
result.stop_time_s = cfg.stopTime_s;
result.elapsed_s = elapsed;
result.quality_window_start_s = qualityWindowStart;
result.quality_window_end_s = qualityWindowEnd;
result.P_log_start_s = min(tPblock);
result.P_log_end_s = max(tPblock);
result.P_log_sample_count = numel(tPblock);
result.Q_log_start_s = min(tQblock);
result.Q_log_end_s = max(tQblock);
result.Q_log_sample_count = numel(tQblock);
result.P_ac_true_W = pTrue;
result.Q_ac_true_var = qTrue;
result.P_ac_block_W = pBlockMean;
result.Q_ac_block_var = qBlockMean;
result.P_ac_clarke_W = pClarke;
result.Vll_rms_V = vllRms;
result.Iline_rms_A = ilineRms;
result.S_physical_VA = sPhysical;
result.PF = pf;
result.P_over_S = abs(pTrue)/max(sPhysical,1.0);
result.P_physical_bound_pass = boundPass;
result.P_block_agreement_pass = pBlockPass;
result.P_clarke_agreement_pass = pClarkePass;
result.PF_bound_pass = pfPass;
result.arm_current_raw_peak_A = rawPeak;
result.arm_current_raw_peak_time_s = tArm(rawIndex);
result.startup_state_final = startupState(end);
result.breaker_closed = max(breakerCmd) >= 0.5;
result.breaker_close_time_s = breakerCloseTime;
result.arm_voltage_match_error_min_V = min(dbg(:,188));
result.arm_voltage_match_error_at_close_V = value_at_index(dbg(:,188),closeIndex,-1.0);
result.modulation_ramp_final = dbg(end,186);
result.current_reference_ramp_final = dbg(end,187);
result.startup_limit_active_fraction = mean(dbg(:,191) >= 0.5);
result.startup_current_pass = rawPeak <= limits.arm_current_raw_limit_A;
result.ac_truth_pass = boundPass && pfPass && pBlockPass && pClarkePass;
[currentMetrics,currentPass] = current_control_metrics(tDbg,dbg,cfg);
currentNames = fieldnames(currentMetrics);
for k = 1:numel(currentNames)
    result.(currentNames{k}) = currentMetrics.(currentNames{k});
end
[ledgerMetrics,powerLedger] = power_energy_ledger_metrics(tDbg,dbg,cfg,plant);
ledgerNames = fieldnames(ledgerMetrics);
for k = 1:numel(ledgerNames)
    result.(ledgerNames{k}) = ledgerMetrics.(ledgerNames{k});
end
[dabMetrics,dabTrace,dabNumericalTrace] = dab_control_metrics(tDbg,dbg,tVpri,vpri, ...
    tVlv,vlv,tIdcL,idcL,tIdcSec,idcSec,tVdcL,vdcL, ...
    tVbridgePri,vbridgePri,tVbridgeSec,vbridgeSec, ...
    tImagDab,imagDab,tIpriDcDab,ipriDcDab, ...
    tIsecDcDab,isecDcDab,tIclvDab,iclvDab,cfg,plant);
dabNames = fieldnames(dabMetrics);
for k = 1:numel(dabNames)
    result.(dabNames{k}) = dabMetrics.(dabNames{k});
end
[taskMetrics,taskPass] = task_scenario_metrics( ...
    tDbg,dbg,tVlv,vlv,tVpri,vpri,cfg,limits);
taskNames = fieldnames(taskMetrics);
for k = 1:numel(taskNames)
    result.(taskNames{k}) = taskMetrics.(taskNames{k});
end
[managerMetrics,taskEnergyTrace] = task_energy_manager_metrics(tDbg,dbg,cfg);
managerNames = fieldnames(managerMetrics);
for k = 1:numel(managerNames)
    result.(managerNames{k}) = managerMetrics.(managerNames{k});
end
numericalNames = setdiff(dabNumericalTrace.Properties.VariableNames, ...
    {'time_s'},'stable');
for k = 1:numel(numericalNames)
    powerLedger.(numericalNames{k}) = interp1( ...
        dabNumericalTrace.time_s,dabNumericalTrace.(numericalNames{k}), ...
        powerLedger.time_s,'previous','extrap');
end
[result,powerLedger] = finalize_v003_whole_sst_energy_audit( ...
    result,powerLedger,cfg,limits);
isW2 = startsWith(string(cfg.id),"W2_");
isW3 = startsWith(string(cfg.id),"W3_");
isW4 = startsWith(string(cfg.id),"W4_");
isW5 = startsWith(string(cfg.id),"W5_");
isW6 = startsWith(string(cfg.id),"W6_");
isFullTask = logical(cfg.taskMetricsEnable);
result.pass = result.ac_truth_pass && ...
    (~isW2 || result.startup_current_pass) && ...
    (~isW3 || (result.startup_current_pass && currentPass)) && ...
    (~isW4 || (result.startup_current_pass && currentPass && ...
    result.power_ledger_pass)) && ...
    (~isW5 || (result.startup_current_pass && currentPass && ...
    result.power_ledger_pass && result.mmc_energy_stability_pass)) && ...
    (~isW6 || (result.startup_current_pass && currentPass && ...
    result.power_ledger_pass && result.mmc_energy_stability_pass && ...
    result.dab_control_pass)) && ...
    (~isFullTask || (result.startup_current_pass && currentPass && ...
    result.power_ledger_pass && result.mmc_energy_stability_pass && ...
    result.dab_control_pass && taskPass));
if result.pass
    result.failure_class = "none";
elseif isFullTask && ~result.startup_current_pass
    result.failure_class = "raw arm current above 1.2 kA";
elseif isFullTask && ~currentPass
    result.failure_class = "three-phase current balance assertion";
elseif isFullTask && ~result.task_hard_constraints_pass
    result.failure_class = string(result.task_failure_class);
elseif isFullTask && ~result.power_ledger_pass
    result.failure_class = "physical power ledger assertion";
elseif isFullTask && ~result.mmc_energy_stability_pass
    result.failure_class = "MMC hierarchical energy assertion";
elseif isFullTask && ~result.dab_control_pass
    result.failure_class = string(result.dab_failure_class);
elseif isFullTask && ~result.ac_truth_pass
    result.failure_class = "AC truth assertion";
elseif ~result.ac_truth_pass
    result.failure_class = "AC truth assertion";
elseif isW3 && ~currentPass
    result.failure_class = "three-phase current balance assertion";
elseif isW4 && ~result.power_ledger_pass
    result.failure_class = "physical power ledger assertion";
elseif isW5 && ~result.mmc_energy_stability_pass
    result.failure_class = "MMC hierarchical energy assertion";
elseif isW6 && ~result.dab_control_pass
    result.failure_class = string(result.dab_failure_class);
else
    result.failure_class = "startup raw arm current above 1.2 kA";
end

keepDbg = downsample_indices_preserve_extrema(tDbg,dbg,20000,2.0e-3);
keepArm = downsample_indices_preserve_extrema(tArm,arm,30000,2.0e-3);
data = struct();
data.t = tDbg(keepDbg);
data.dbg = dbg(keepDbg,:);
data.tArm = tArm(keepArm);
data.arm = arm(keepArm,:);
data.armEnvelope = armEnvelope(keepArm);
data.tVcap = tVcap(keepVcap);
data.vcap = vcapCompact;
data.Vll_nominal_V = plant.Vll_rms_V;
data.powerLedger = powerLedger;
data.dabTrace = dabTrace;
data.dabNumericalTrace = dabNumericalTrace;
data.taskEnergyTrace = taskEnergyTrace;

function [metrics,trace] = task_energy_manager_metrics(t,dbg,cfg)
enable = dbg(:,51);
marker = dbg(:,52);
forecastNow = dbg(:,53);
forecastEnd = dbg(:,54);
requiredUp = dbg(:,55);
requiredDown = dbg(:,56);
reserve = dbg(:,57);
dabPreview = dbg(:,58);
pMmcPreview = dbg(:,269);
deltaFbsm = dbg(:,65);
headroomUp = dbg(:,66);
headroomDown = dbg(:,67);
slack = dbg(:,68);
packedStatus = dbg(:,71);
integerStatus = floor(packedStatus+1.0e-9);
infeasible = mod(integerStatus,2);
curtail = floor(integerStatus/2);
sequence = round(1000.0*(packedStatus-integerStatus));
deltaVpri = reserve-deltaFbsm;
allocationError = reserve-deltaFbsm-deltaVpri;
actionMagnitude = max(abs([reserve;deltaFbsm;deltaVpri]));
noPreviewZero = cfg.previewEnable >= 0.5 || actionMagnitude == 0.0;
dabIsolated = max(abs(dabPreview)) <= 1.0e-12;
allocationClosed = max(abs(allocationError)) <= 1.0e-9;

metrics = struct();
metrics.task_manager_marker = median(marker);
metrics.task_manager_enabled_fraction = mean(enable >= 0.5);
metrics.task_manager_reserve_max_J = max(reserve);
metrics.task_manager_reserve_min_J = min(reserve);
metrics.task_manager_required_up_max_J = max(requiredUp);
metrics.task_manager_required_down_max_J = max(requiredDown);
metrics.task_manager_headroom_up_min_J = min(headroomUp);
metrics.task_manager_headroom_down_min_J = min(headroomDown);
metrics.task_manager_slack_max_J = max(slack);
metrics.task_manager_infeasible_ratio = mean(infeasible >= 0.5);
metrics.task_manager_curtail_ratio = mean(curtail >= 0.5);
metrics.task_manager_dab_preview_abs_max_W = max(abs(dabPreview));
metrics.task_manager_mmc_preview_abs_max_W = max(abs(pMmcPreview));
metrics.task_manager_allocation_error_max_J = max(abs(allocationError));
metrics.task_manager_no_preview_zero_pass = noPreviewZero;
metrics.task_manager_dab_isolation_pass = dabIsolated;
metrics.task_manager_allocation_pass = allocationClosed;
metrics.task_manager_pass = noPreviewZero && dabIsolated && allocationClosed;

traceSignals = [enable forecastNow forecastEnd requiredUp requiredDown ...
    reserve deltaFbsm deltaVpri headroomUp headroomDown slack ...
    infeasible curtail sequence dabPreview pMmcPreview];
keep = downsample_indices_preserve_extrema(t,traceSignals,20000,2.0e-3);
trace = table(t(keep),enable(keep),forecastNow(keep),forecastEnd(keep), ...
    requiredUp(keep),requiredDown(keep),reserve(keep),deltaFbsm(keep), ...
    deltaVpri(keep),headroomUp(keep),headroomDown(keep), ...
    slack(keep),infeasible(keep),curtail(keep),sequence(keep), ...
    dabPreview(keep),pMmcPreview(keep), ...
    'VariableNames',{'time_s','preview_enable', ...
    'forecast_now_W','forecast_end_W','required_up_J','required_down_J', ...
    'reserve_J','delta_fbsm_J','delta_vpri_J', ...
    'headroom_up_J','headroom_down_J','slack_J','infeasible', ...
    'curtail_request','sequence_index','dab_preview_W', ...
    'mmc_preview_W'});
end

function [metrics,pass] = task_scenario_metrics( ...
    tDbg,dbg,tVlv,vlv,tVpri,vpri,cfg,limits)
if cfg.taskMetricsEnable
    windowStart = cfg.taskEvaluationStart_s;
else
    windowStart = max(0.0,cfg.stopTime_s-min(20e-3,0.40*cfg.stopTime_s));
end
useDbg = tDbg >= windowStart;
useVlv = tVlv >= windowStart;
useVpri = tVpri >= windowStart;
assert(nnz(useDbg) >= 2 && nnz(useVlv) >= 2 && nnz(useVpri) >= 2, ...
    'V003:Repaired:TaskWindow','Task metric window is empty.');

vLvCommon = mean(vlv(useVlv,:),2);
tLv = tVlv(useVlv);
vError = vLvCommon-limits.Vlv_ref_V;
vMvdc = dbg(useDbg,243);
vCapMax = dbg(useDbg,10);
vCapMin = dbg(useDbg,11);
vPriWindow = vpri(useVpri,:);

finalStart = max(windowStart,cfg.stopTime_s-cfg.finalEnergyWindow_s);
useFinal = tDbg >= finalStart;
wFbsmSlope = linear_slope(tDbg(useFinal),dbg(useFinal,221));
wVpriSlope = linear_slope(tDbg(useFinal),dbg(useFinal,226));
wTotalSlope = linear_slope(tDbg(useFinal),dbg(useFinal,230));

metrics = struct();
metrics.task_metrics_enabled = logical(cfg.taskMetricsEnable);
metrics.task_window_start_s = windowStart;
metrics.task_window_end_s = cfg.stopTime_s;
metrics.task_load_min_W = min(dbg(useDbg,236));
metrics.task_load_max_W = max(dbg(useDbg,236));
metrics.task_load_final_mean_W = mean(dbg(useFinal,236));
metrics.task_vlv_mean_V = mean(vLvCommon);
metrics.task_vlv_min_V = min(vLvCommon);
metrics.task_vlv_max_V = max(vLvCommon);
metrics.task_vlv_pp_V = max(vLvCommon)-min(vLvCommon);
metrics.task_vlv_rms_error_V = sqrt(mean(vError.*vError));
metrics.task_vlv_iae_Vs = trapz(tLv,abs(vError));
metrics.task_vlv_max_abs_error_V = max(abs(vError));
metrics.task_mvdc_min_V = min(vMvdc);
metrics.task_mvdc_max_V = max(vMvdc);
metrics.task_mvdc_pp_V = max(vMvdc)-min(vMvdc);
metrics.task_vcap_min_V = min(vCapMin);
metrics.task_vcap_max_V = max(vCapMax);
metrics.task_vpri_min_V = min(vPriWindow,[],'all');
metrics.task_vpri_max_V = max(vPriWindow,[],'all');
metrics.task_vpri_std_mean_V = mean(std(vPriWindow,0,2));
metrics.task_vpri_std_max_V = max(std(vPriWindow,0,2));
metrics.task_phi_saturation_mean = mean(dbg(useDbg,36));
metrics.task_power_command_saturation_mean = mean(dbg(useDbg,37));
metrics.task_arm_state_hamming_max = max(dbg(useDbg,266));
metrics.task_arm_inserted_voltage_step_max_V = max(dbg(useDbg,267));
metrics.task_controller_sampled_arm_current_max_A = max(dbg(useDbg,268));
metrics.task_mmc_preview_power_abs_max_W = max(abs(dbg(useDbg,269)));
metrics.task_dab_candidate_current_peak_max_A = max(dbg(useDbg,270));
metrics.task_dab_candidate_current_violation_max_A = max(dbg(useDbg,271));
metrics.task_final_window_start_s = finalStart;
metrics.task_final_fbsm_energy_slope_W = wFbsmSlope;
metrics.task_final_vpri_energy_slope_W = wVpriSlope;
metrics.task_final_total_energy_slope_W = wTotalSlope;

metrics.task_vlv_constraint_pass = ...
    metrics.task_vlv_min_V >= limits.Vlv_min_V && ...
    metrics.task_vlv_max_V <= limits.Vlv_max_V;
metrics.task_mvdc_constraint_pass = ...
    metrics.task_mvdc_min_V >= limits.Vdc_bus_min_V && ...
    metrics.task_mvdc_max_V <= limits.Vdc_bus_max_V;
metrics.task_fbsm_constraint_pass = ...
    metrics.task_vcap_min_V >= limits.Vcap_min_V && ...
    metrics.task_vcap_max_V <= limits.Vcap_max_V;
metrics.task_vpri_constraint_pass = ...
    metrics.task_vpri_min_V >= limits.Vpri_min_V && ...
    metrics.task_vpri_max_V <= limits.Vpri_max_V;
metrics.task_energy_drift_pass = ...
    abs(wFbsmSlope) <= limits.final_buffer_energy_slope_max_W && ...
    abs(wVpriSlope) <= limits.final_buffer_energy_slope_max_W && ...
    abs(wTotalSlope) <= limits.final_total_energy_slope_max_W;
metrics.task_saturation_pass = ...
    metrics.task_phi_saturation_mean <= ...
    limits.phi_saturation_ratio_max && ...
    metrics.task_power_command_saturation_mean <= ...
    limits.power_command_saturation_ratio_max;
strictLimits = v003_repaired_constraints();
metrics.task_strict_vlv_constraint_pass = ...
    metrics.task_vlv_min_V >= strictLimits.Vlv_min_V && ...
    metrics.task_vlv_max_V <= strictLimits.Vlv_max_V;
metrics.task_strict_mvdc_constraint_pass = ...
    metrics.task_mvdc_min_V >= strictLimits.Vdc_bus_min_V && ...
    metrics.task_mvdc_max_V <= strictLimits.Vdc_bus_max_V;
metrics.task_hard_constraints_pass = ...
    metrics.task_vlv_constraint_pass && ...
    metrics.task_mvdc_constraint_pass && ...
    metrics.task_fbsm_constraint_pass && ...
    metrics.task_vpri_constraint_pass && ...
    metrics.task_energy_drift_pass && metrics.task_saturation_pass;

if metrics.task_hard_constraints_pass
    metrics.task_failure_class = "none";
elseif ~metrics.task_vlv_constraint_pass
    metrics.task_failure_class = "LVdc normal-operation constraint";
elseif ~metrics.task_fbsm_constraint_pass
    metrics.task_failure_class = "FBSM capacitor constraint";
elseif ~metrics.task_vpri_constraint_pass
    metrics.task_failure_class = "Vpri constraint";
elseif ~metrics.task_mvdc_constraint_pass
    metrics.task_failure_class = "MVDC selected-range constraint";
elseif ~metrics.task_energy_drift_pass
    metrics.task_failure_class = v003_final_energy_drift_failure( ...
        cfg.stopTime_s,metrics.task_final_window_start_s);
else
    metrics.task_failure_class = "persistent saturation";
end
pass = ~cfg.taskMetricsEnable || metrics.task_hard_constraints_pass;
end
end

function [metrics,trace] = power_energy_ledger_metrics(t,dbg,cfg,plant)
assert(size(dbg,2) >= 245,'V003:Repaired:LedgerWidth', ...
    'DBG must expose the W4 physical power and energy ledger.');

dt = median(diff(t));
samplesPerCycle = max(round(1.0/(plant.fs_DAB_Hz*dt)),1);
cycleNumber = floor((t+0.25*dt)*plant.fs_DAB_Hz);
cycleIds = unique(cycleNumber);
keep = false(size(cycleIds));
for k = 1:numel(cycleIds)
    keep(k) = nnz(cycleNumber == cycleIds(k)) >= ...
        max(floor(0.80*samplesPerCycle),2);
end
cycleIds = cycleIds(keep);
nCycle = numel(cycleIds);
assert(nCycle >= 4,'V003:Repaired:LedgerCycles', ...
    'At least four complete DAB periods are required for the ledger.');

channels = [88 232 233 234 236 221 225 226 227 228 229 230 235 237 238 239 249 255 ...
    40 43 44 45 48];
cycleData = zeros(nCycle,1+numel(channels));
for k = 1:nCycle
    use = cycleNumber == cycleIds(k);
    cycleData(k,1) = mean(t(use));
    cycleData(k,2:end) = mean(dbg(use,channels),1);
end

tc = cycleData(:,1);
pAc = cycleData(:,2);
pMmcDc = cycleData(:,3);
pDabPri = cycleData(:,4);
pDabSec = cycleData(:,5);
pLoad = cycleData(:,6);
wFbsm = cycleData(:,7);
wNoDedicatedMvdcCap = cycleData(:,8);
wVpri = cycleData(:,9);
wLv = cycleData(:,10);
wArmL = cycleData(:,11);
wDabL = cycleData(:,12);
wTotal = cycleData(:,13);
pDabInductorPort = cycleData(:,14);
pDabInductorStored = cycleData(:,15);
pDabCopper = cycleData(:,16);
pDabBridgeResidual = cycleData(:,17);
pTotalLoss = cycleData(:,18);
pMmcLoss = cycleData(:,19);
pDabModel = cycleData(:,20);
pDabBridgePri = cycleData(:,21);
pDabBridgeSec = cycleData(:,22);
pDabPriFilt = cycleData(:,23);
pDabSecFilt = cycleData(:,24);

dWMmc = gradient(wFbsm+wArmL,tc);
dWVpri = gradient(wVpri,tc);
dWDab = gradient(wDabL,tc);
dWLv = gradient(wLv,tc);
dWTotal = gradient(wTotal,tc);
rAcMmcRaw = pAc-pMmcDc-dWMmc;
rAcMmc = rAcMmcRaw-pMmcLoss;
rMvdcDab = pMmcDc-pDabPri-dWVpri;
rDab = pDabPri-pDabSec-dWDab-pDabCopper;
rLv = pDabSec-pLoad-dWLv;
rWholeRaw = pAc-pLoad-dWTotal;
rWhole = rWholeRaw-pTotalLoss;

normalStart = max(30e-3,cfg.stopTime_s-min(20e-3,0.40*cfg.stopTime_s));
normal = tc >= normalStart;
if nnz(normal) < 4
    normal = (1:nCycle).' > floor(nCycle/2);
end
normalRaw = t >= min(tc(normal));

metrics = struct();
metrics.ledger_cycle_count = nCycle;
metrics.ledger_normal_start_s = min(tc(normal));
metrics.P_mmc_dc_mean_W = mean(pMmcDc(normal));
metrics.I_mvdc_mean_A = mean(dbg(normalRaw,231));
metrics.V_mvdc_mean_V = mean(dbg(normalRaw,243));
metrics.ledger_P_dab_primary_mean_W = mean(pDabPri(normal));
metrics.ledger_P_dab_secondary_mean_W = mean(pDabSec(normal));
metrics.P_load_truth_mean_W = mean(pLoad(normal));
metrics.W_fbsm_start_J = wFbsm(find(normal,1,'first'));
metrics.W_fbsm_end_J = wFbsm(find(normal,1,'last'));
metrics.W_fbsm_slope_W = linear_slope(tc(normal),wFbsm(normal));
metrics.W_phase_spread_end_J = mean(dbg(normalRaw,244));
metrics.W_upper_lower_abs_end_J = mean(dbg(normalRaw,245));
metrics.Vcap_min_normal_V = min(dbg(normalRaw,11));
metrics.Vcap_max_normal_V = max(dbg(normalRaw,10));
metrics.iCircA_rms_A = sqrt(mean(dbg(normalRaw,73).^2));
metrics.iCircB_rms_A = sqrt(mean(dbg(normalRaw,74).^2));
metrics.iCircC_rms_A = sqrt(mean(dbg(normalRaw,75).^2));
metrics.iCirc_rms_max_A = max([metrics.iCircA_rms_A, ...
    metrics.iCircB_rms_A,metrics.iCircC_rms_A]);
iCircRaw = dbg(normalRaw,73:75);
tCircRaw = t(normalRaw);
circWindow = max(round(50e-6/median(diff(tCircRaw))),1);
iCircControl = zeros(size(iCircRaw));
for phase = 1:3
    iCircControl(:,phase) = movmean(iCircRaw(:,phase),circWindow);
end
iCircControlRms = sqrt(mean(iCircControl.^2,1));
metrics.iCirc_control_A_rms_A = iCircControlRms(1);
metrics.iCirc_control_B_rms_A = iCircControlRms(2);
metrics.iCirc_control_C_rms_A = iCircControlRms(3);
metrics.iCirc_control_rms_max_A = max(iCircControlRms);
commonCircRms = rms_value(dbg(normalRaw,250)+dbg(normalRaw,251));
twoOmegaCircRms = sqrt(0.5*mean(dbg(normalRaw,49).^2));
residualCircRms = rms_value(dbg(normalRaw,252));
metrics.iCirc_expected_common_rms_A = commonCircRms;
metrics.iCirc_expected_2w_rms_A = twoOmegaCircRms;
metrics.iCirc_expected_residual_rms_A = residualCircRms;
metrics.iCirc_reference_peak_rms_A = rms_value(dbg(normalRaw,19));
metrics.iCirc_control_limit_A = min(200.0, ...
    40.0+metrics.iCirc_reference_peak_rms_A);
if size(dbg,2) >= 265
    iCircReference = dbg(normalRaw,257:259);
    metrics.iCirc_reference_A_rms_A = rms_value(iCircReference(:,1));
    metrics.iCirc_reference_B_rms_A = rms_value(iCircReference(:,2));
    metrics.iCirc_reference_C_rms_A = rms_value(iCircReference(:,3));
    metrics.iCirc_reference_tracking_rms_max_A = max([ ...
        rms_value(dbg(normalRaw,73)-iCircReference(:,1)), ...
        rms_value(dbg(normalRaw,74)-iCircReference(:,2)), ...
        rms_value(dbg(normalRaw,75)-iCircReference(:,3))]);
    metrics.arm_candidate_current_violation_max_A = max(dbg(normalRaw,263));
    metrics.arm_candidate_predicted_peak_max_A = max(dbg(normalRaw,264));
    metrics.arm_candidate_energy_violation_max_J = max(dbg(normalRaw,265));
end
metrics.arm_state_hamming_max = max(dbg(normalRaw,266));
metrics.arm_inserted_voltage_step_max_V = max(dbg(normalRaw,267));
metrics.controller_sampled_arm_current_max_A = max(dbg(normalRaw,268));
metrics.mmc_preview_power_abs_max_W = max(abs(dbg(normalRaw,269)));
metrics.dab_candidate_current_peak_max_A = max(dbg(normalRaw,270));
metrics.dab_candidate_current_violation_max_A = max(dbg(normalRaw,271));
metrics.ac_mmc_residual_rms_W = rms_value(rAcMmc(normal));
metrics.ac_mmc_residual_mean_W = mean(rAcMmc(normal));
metrics.ac_mmc_residual_raw_rms_W = rms_value(rAcMmcRaw(normal));
metrics.ac_mmc_residual_raw_mean_W = mean(rAcMmcRaw(normal));
metrics.mvdc_dab_residual_rms_W = rms_value(rMvdcDab(normal));
metrics.mvdc_dab_residual_mean_W = mean(rMvdcDab(normal));
metrics.dab_primary_secondary_residual_rms_W = rms_value(rDab(normal));
metrics.dab_primary_secondary_residual_mean_W = mean(rDab(normal));
metrics.lvdc_load_residual_rms_W = rms_value(rLv(normal));
metrics.lvdc_load_residual_mean_W = mean(rLv(normal));
metrics.whole_sst_residual_rms_W = rms_value(rWhole(normal));
metrics.whole_sst_residual_mean_W = mean(rWhole(normal));
metrics.whole_sst_residual_raw_rms_W = rms_value(rWholeRaw(normal));
metrics.whole_sst_residual_raw_mean_W = mean(rWholeRaw(normal));
metrics.total_loss_estimate_mean_W = mean(pTotalLoss(normal));
metrics.mmc_loss_estimate_mean_W = mean(pMmcLoss(normal));
metrics.dab_inductor_port_mean_W = mean(pDabInductorPort(normal));
metrics.dab_inductor_stored_mean_W = mean(pDabInductorStored(normal));
metrics.dab_copper_loss_mean_W = mean(pDabCopper(normal));
metrics.dab_bridge_residual_mean_W = mean(pDabBridgeResidual(normal));
metrics.P_dab_model_cycle_mean_W = mean(pDabModel(normal));
metrics.P_dab_bridge_primary_mean_W = mean(pDabBridgePri(normal));
metrics.P_dab_bridge_secondary_mean_W = mean(pDabBridgeSec(normal));
metrics.P_dab_primary_filter_mean_W = mean(pDabPriFilt(normal));
metrics.P_dab_secondary_filter_mean_W = mean(pDabSecFilt(normal));
metrics.power_sign_consistent = sign_consistency( ...
    pAc(normal),pMmcDc(normal),pDabPri(normal),pDabSec(normal),pLoad(normal));
limits = v003_repaired_constraints();
metrics.power_ledger_pass = ...
    metrics.whole_sst_residual_rms_W <= limits.power_balance_rms_max_W && ...
    abs(metrics.whole_sst_residual_mean_W) <= limits.power_balance_mean_max_W && ...
    metrics.power_sign_consistent;
metrics.mmc_energy_stability_pass = ...
    abs(metrics.W_fbsm_slope_W) <= 0.01*plant.P_rated_W && ...
    metrics.Vcap_min_normal_V >= limits.Vcap_min_V && ...
    metrics.Vcap_max_normal_V <= limits.Vcap_max_V && ...
    metrics.W_phase_spread_end_J <= 0.02*mean(wFbsm(normal)) && ...
    metrics.W_upper_lower_abs_end_J <= 0.02*mean(wFbsm(normal)) && ...
    metrics.iCirc_control_rms_max_A <= metrics.iCirc_control_limit_A;

trace = table(tc,pAc,pMmcDc,pDabPri,pDabSec,pLoad, ...
    wFbsm,wNoDedicatedMvdcCap,wVpri,wLv,wArmL,wDabL,wTotal, ...
    dWMmc,dWVpri,dWDab,dWLv,dWTotal, ...
    rAcMmcRaw,rAcMmc,rMvdcDab,rDab,rLv,rWholeRaw,rWhole, ...
    pDabInductorPort,pDabInductorStored,pDabCopper,pDabBridgeResidual, ...
    pTotalLoss,pMmcLoss,pDabModel,pDabBridgePri,pDabBridgeSec, ...
    pDabPriFilt,pDabSecFilt, ...
    'VariableNames',{'time_s','P_ac_true_W','P_mmc_dc_W', ...
    'P_dab_primary_W','P_dab_secondary_W','P_load_W', ...
    'W_FBSM_J','W_no_dedicated_MVDC_cap_J','W_Vpri_J','W_LV_J','W_armL_J','W_dabL_J', ...
    'W_total_J','dW_MMC_W','dW_Vpri_W','dW_DAB_L_W','dW_LV_W', ...
    'dW_total_W','r_AC_MMC_raw_W','r_AC_MMC_W','r_MVDC_DAB_W', ...
    'r_DAB_pri_sec_W','r_LV_load_W','r_whole_SST_raw_W','r_whole_SST_W', ...
    'P_DAB_inductor_port_W', ...
    'P_DAB_inductor_stored_W','P_DAB_copper_W','P_DAB_bridge_residual_W', ...
    'P_loss_total_est_W','P_loss_mmc_est_W','P_DAB_model_W', ...
    'P_DAB_bridge_primary_W','P_DAB_bridge_secondary_W', ...
    'P_DAB_primary_filter_W','P_DAB_secondary_filter_W'});
end

function [metrics,trace,numericalTrace] = dab_control_metrics(tDbg,dbg,tVpri,vpri, ...
    tVlv,vlv,tIdcL,idcL,tIdcSec,idcSec,tVdcL,vdcL, ...
    tVbridgePri,vbridgePri,tVbridgeSec,vbridgeSec, ...
    tImagDab,imagDab,tIpriDcDab,ipriDcDab, ...
    tIsecDcDab,isecDcDab,tIclvDab,iclvDab,cfg,plant)
assert(size(vpri,2) == plant.Ndab,'V003:Repaired:VpriWidth', ...
    'Vpri must contain one column per DAB module.');
assert(size(idcL,2) == plant.Ndab,'V003:Repaired:IdcLWidth', ...
    'IdcL must contain one column per DAB module.');
assert(size(idcSec,2) == plant.Ndab,'V003:Repaired:IdcSecWidth', ...
    'IdcSec must contain one column per DAB module.');
assert(size(vdcL,2) == plant.Ndab,'V003:Repaired:VdcLWidth', ...
    'VdcL must contain one column per DAB module.');
assert(size(vbridgePri,2) == plant.Ndab,'V003:Repaired:VbridgePriWidth', ...
    'VbridgePri must contain one column per DAB module.');
assert(size(vbridgeSec,2) == plant.Ndab,'V003:Repaired:VbridgeSecWidth', ...
    'VbridgeSec must contain one column per DAB module.');
assert(size(imagDab,2) == plant.Ndab,'V003:Repaired:ImagDabWidth', ...
    'ImagDab must contain one column per DAB module.');
assert(size(ipriDcDab,2) == plant.Ndab,'V003:Repaired:IpriDcDabWidth', ...
    'IpriDcDab must contain one column per DAB module.');
assert(size(isecDcDab,2) == plant.Ndab,'V003:Repaired:IsecDcDabWidth', ...
    'IsecDcDab must contain one column per DAB module.');
assert(size(iclvDab,2) == plant.Ndab,'V003:Repaired:IclvDabWidth', ...
    'IclvDab must contain one column per DAB module.');

tCarrierStart = 0.080;
tPowerStart = tCarrierStart+4.0/plant.fs_DAB_Hz;
if cfg.stopTime_s <= tPowerStart
    normalStart = max(0.0,cfg.stopTime_s- ...
        min(20e-3,0.40*cfg.stopTime_s));
else
    normalStart = max(tPowerStart, ...
        cfg.stopTime_s-min(20e-3,0.40*cfg.stopTime_s));
end
useDbg = tDbg >= normalStart;
useVpri = tVpri >= normalStart;
useVlv = tVlv >= normalStart;
useIdc = tIdcL >= normalStart;
useIdcSec = tIdcSec >= normalStart;
useVdcL = tVdcL >= normalStart;
useImag = tImagDab >= normalStart;

vpriMeanByModule = mean(vpri(useVpri,:),1);
idcRmsByModule = sqrt(mean(idcL(useIdc,:).^2,1));
idcSecRmsByModule = sqrt(mean(idcSec(useIdcSec,:).^2,1));
vdcLRmsByModule = sqrt(mean(vdcL(useVdcL,:).^2,1));
idcAbs = abs(idcL);
[idcPeak,idcLinearIndex] = max(idcAbs(:));
[idcPeakRow,idcPeakModule] = ind2sub(size(idcAbs),idcLinearIndex);
idcSecAbs = abs(idcSec);
[idcSecPeak,idcSecLinearIndex] = max(idcSecAbs(:));
[idcSecPeakRow,idcSecPeakModule] = ...
    ind2sub(size(idcSecAbs),idcSecLinearIndex);
idcSecOnPrimaryTime = interp1(tIdcSec,idcSec,tIdcL, ...
    'previous','extrap');
iMagInferred = idcL-idcSecOnPrimaryTime/plant.turns_ratio_pri_sec;
iMagRmsByModule = sqrt(mean(imagDab(useImag,:).^2,1));
iMagMeasuredOnPrimaryTime = interp1(tImagDab,imagDab,tIdcL, ...
    'previous','extrap');
iMagInferenceError = iMagInferred-iMagMeasuredOnPrimaryTime;

vlvNormal = vlv(useVlv);
vpriNormal = vpri(useVpri,:);
metrics = struct();
metrics.dab_normal_start_s = normalStart;
metrics.Vlv_mean_V = mean(vlvNormal);
metrics.Vlv_min_V = min(vlvNormal);
metrics.Vlv_max_V = max(vlvNormal);
metrics.Vlv_pp_V = metrics.Vlv_max_V-metrics.Vlv_min_V;
metrics.Vpri_mean_V = mean(vpriNormal,'all');
metrics.Vpri_min_V = min(vpriNormal,[],'all');
metrics.Vpri_max_V = max(vpriNormal,[],'all');
metrics.Vpri_time_mean_std_V = mean(std(vpriNormal,0,2));
metrics.Vpri_module_mean_std_V = std(vpriMeanByModule);
metrics.IdcL_raw_peak_A = idcPeak;
metrics.IdcL_raw_peak_time_s = tIdcL(idcPeakRow);
metrics.IdcL_raw_peak_module = idcPeakModule;
metrics.IdcL_rms_max_A = max(idcRmsByModule);
metrics.IdcL_rms_mean_A = mean(idcRmsByModule);
metrics.Isec_raw_peak_A = idcSecPeak;
metrics.Isec_raw_peak_time_s = tIdcSec(idcSecPeakRow);
metrics.Isec_raw_peak_module = idcSecPeakModule;
metrics.Isec_rms_max_A = max(idcSecRmsByModule);
metrics.Isec_rms_mean_A = mean(idcSecRmsByModule);
metrics.Imag_rms_max_A = max(iMagRmsByModule);
metrics.Imag_rms_mean_A = mean(iMagRmsByModule);
metrics.Imag_inference_error_rms_A = ...
    sqrt(mean(iMagInferenceError(useIdc,:).^2,'all'));
metrics.VdcL_rms_max_V = max(vdcLRmsByModule);
metrics.bridge_primary_time_aligned = isequal(tVbridgePri,tIdcL);
metrics.bridge_secondary_time_aligned = isequal(tVbridgeSec,tIdcSec);

iPriOnBridgeTime = interp1(tIdcL,idcL,tVbridgePri,'linear','extrap');
iSecOnBridgeTime = interp1(tIdcSec,idcSec,tVbridgeSec,'linear','extrap');
bridgePriSensorRaw = sum(vbridgePri.*iPriOnBridgeTime,2);
bridgeSecSensorRaw = sum(vbridgeSec.*iSecOnBridgeTime,2);
[cycleTimeBridgePri,cycleBridgePri] = complete_cycle_average( ...
    tVbridgePri,bridgePriSensorRaw,plant.fs_DAB_Hz);
[cycleTimeBridgeSec,cycleBridgeSec] = complete_cycle_average( ...
    tVbridgeSec,bridgeSecSensorRaw,plant.fs_DAB_Hz);
useBridgePri = cycleTimeBridgePri >= normalStart;
useBridgeSec = cycleTimeBridgeSec >= normalStart;
metrics.P_DAB_bridge_primary_sensor_mean_W = ...
    mean(cycleBridgePri(useBridgePri));
metrics.P_DAB_bridge_secondary_sensor_mean_W = ...
    mean(cycleBridgeSec(useBridgeSec));

iPriDcOnVpriTime = interp1(tIpriDcDab,ipriDcDab,tVpri, ...
    'linear','extrap');
pPriSensorRaw = sum(vpri.*iPriDcOnVpriTime,2);
vLvOnSecDcTime = interp1(tVlv,vlv,tIsecDcDab,'linear','extrap');
pSecSensorRaw = sum(isecDcDab,2).*vLvOnSecDcTime;
[cycleTimePriSensor,cyclePriSensor] = complete_cycle_average( ...
    tVpri,pPriSensorRaw,plant.fs_DAB_Hz);
[cycleTimeSecSensor,cycleSecSensor] = complete_cycle_average( ...
    tIsecDcDab,pSecSensorRaw,plant.fs_DAB_Hz);
usePriSensor = cycleTimePriSensor >= normalStart;
useSecSensor = cycleTimeSecSensor >= normalStart;
metrics.P_DAB_primary_sensor_direct_mean_W = ...
    mean(cyclePriSensor(usePriSensor));
metrics.P_DAB_secondary_sensor_direct_mean_W = ...
    mean(cycleSecSensor(useSecSensor));
metrics.primary_dc_sensor_time_aligned = isequal(tIpriDcDab,tVpri);
metrics.secondary_dc_sensor_time_aligned = isequal(tIsecDcDab,tVlv);
metrics.IpriDc_raw_peak_A = max(abs(ipriDcDab),[],'all');
metrics.IsecDc_raw_peak_A = max(abs(isecDcDab),[],'all');

iSecOnCapTime = interp1(tIsecDcDab,sum(isecDcDab,2),tIclvDab, ...
    'linear','extrap');
iLoadOnCapTime = interp1(tDbg,dbg(:,15),tIclvDab,'previous','extrap');
iCapSum = sum(iclvDab,2);
iLvKclResidual = iSecOnCapTime-iLoadOnCapTime-iCapSum;
[cycleTimeKcl,cycleKcl] = complete_cycle_average(tIclvDab, ...
    [iSecOnCapTime iLoadOnCapTime iCapSum iLvKclResidual], ...
    plant.fs_DAB_Hz);
useKcl = cycleTimeKcl >= normalStart;
if nnz(useKcl) < 4
    useKcl = (1:numel(cycleTimeKcl)).' > floor(numel(cycleTimeKcl)/2);
end
kclScale = max(rms_value(cycleKcl(useKcl,1)),1.0);
metrics.lv_cap_current_time_aligned = isequal(tIclvDab,tIsecDcDab);
metrics.Iclv_sum_mean_A = mean(cycleKcl(useKcl,3));
metrics.lvdc_kcl_residual_mean_A = mean(cycleKcl(useKcl,4));
metrics.lvdc_kcl_residual_rms_A = rms_value(cycleKcl(useKcl,4));
metrics.lvdc_kcl_residual_ratio = ...
    metrics.lvdc_kcl_residual_rms_A/kclScale;

gateStart = tVlv >= tCarrierStart & ...
    tVlv <= min(cfg.stopTime_s,tCarrierStart+20e-3);
if nnz(gateStart) >= 2
    metrics.Vlv_gate_start_pp_V = max(vlv(gateStart))-min(vlv(gateStart));
else
    metrics.Vlv_gate_start_pp_V = 0.0;
end
powerStart = tVlv >= tPowerStart & ...
    tVlv <= min(cfg.stopTime_s,tPowerStart+50e-3);
if nnz(powerStart) >= 2
    metrics.Vlv_power_start_pp_V = max(vlv(powerStart))-min(vlv(powerStart));
else
    metrics.Vlv_power_start_pp_V = 0.0;
end

phi = dbg(:,113:136);
phiDelta = diff(phi,1,1);
metrics.phi_min_rad = min(phi(useDbg,:),[],'all');
metrics.phi_max_rad = max(phi(useDbg,:),[],'all');
metrics.phi_abs_max_rad = max(abs(phi(useDbg,:)),[],'all');
metrics.phi_slew_max_rad_per_period = max(abs(phiDelta),[],'all');
metrics.phi_saturation_ratio = mean(dbg(useDbg,36));
metrics.Pcmd_saturation_ratio = mean(dbg(useDbg,37));
metrics.dab_enabled_final = dbg(end,39);
metrics.phi_latch_event_count = nnz(dbg(:,47) > 0.0);
metrics.dab_candidate_current_peak_max_A = max(dbg(useDbg,270));
metrics.dab_candidate_current_violation_max_A = max(dbg(useDbg,271));

dtDbg = median(diff(tDbg));
boundaryToleranceCycles = 1.10*plant.fs_DAB_Hz*dtDbg+1e-9;
updateCount = 0;
boundaryViolationCount = 0;
for module = 1:plant.Ndab
    updates = find(abs(phiDelta(:,module)) > 1e-10)+1;
    updates = updates(tDbg(updates) >= tPowerStart);
    updateCount = updateCount+numel(updates);
    phaseAtUpdate = tDbg(updates)*plant.fs_DAB_Hz+ ...
        (double(module)-1.0)/double(plant.Ndab);
    phaseDistance = abs(phaseAtUpdate-round(phaseAtUpdate));
    boundaryViolationCount = boundaryViolationCount+ ...
        nnz(phaseDistance > boundaryToleranceCycles);
end
metrics.phi_update_count = updateCount;
metrics.phi_midcycle_update_count = boundaryViolationCount;

zeroTransfer = tDbg >= tCarrierStart+1.0/plant.fs_DAB_Hz & ...
    tDbg < min(cfg.stopTime_s,tPowerStart);
metrics.zero_transfer_gate_sample_count = nnz(zeroTransfer);
metrics.zero_transfer_gate_mismatch_count = nnz( ...
    dbg(zeroTransfer,166) ~= dbg(zeroTransfer,168) | ...
    dbg(zeroTransfer,167) ~= dbg(zeroTransfer,169));
if any(zeroTransfer)
    metrics.interleaved_primary_gate_state_count = ...
        numel(unique(dbg(zeroTransfer,166)));
else
    metrics.interleaved_primary_gate_state_count = 0;
end

[cycleTime,cyclePower] = complete_cycle_average(tDbg, ...
    dbg(:,[40 233 234 237 238]),plant.fs_DAB_Hz);
[tNumerical,pNumericalAllStep,pNumericalGlobalStep, ...
    pNumericalModuleStep,numericalEventStep] = ...
    tbe_numerical_damping_power( ...
    tIdcL,idcL,tIdcSec,idcSec,tImagDab,imagDab, ...
    tVbridgePri,vbridgePri,tVbridgeSec,vbridgeSec,plant);
[cycleTimeNumerical,cycleNumerical] = complete_cycle_average( ...
    tNumerical,[pNumericalAllStep pNumericalGlobalStep ...
    pNumericalModuleStep numericalEventStep],plant.fs_DAB_Hz);
cycleNumerical = interp1(cycleTimeNumerical,cycleNumerical, ...
    cycleTime,'previous','extrap');
bridgeResidualAll = cyclePower(:,2)-cyclePower(:,3)- ...
    cyclePower(:,4)-cyclePower(:,5);
numericalTrace = table(cycleTime,cyclePower(:,1),cyclePower(:,2), ...
    cyclePower(:,3),cyclePower(:,4),cyclePower(:,5), ...
    cycleNumerical(:,1),cycleNumerical(:,2),cycleNumerical(:,3), ...
    cycleNumerical(:,4),bridgeResidualAll, ...
    bridgeResidualAll-cycleNumerical(:,3), ...
    'VariableNames',{'time_s','P_DAB_model_cycle_W', ...
    'P_DAB_primary_cycle_W','P_DAB_secondary_cycle_W', ...
    'P_DAB_magnetic_stored_cycle_W','P_DAB_copper_cycle_W', ...
    'P_DAB_tbe_all_step_W','P_DAB_tbe_global_event_W', ...
    'P_DAB_tbe_module_event_W','TBE_global_event_fraction', ...
    'P_DAB_bridge_residual_raw_W', ...
    'P_DAB_bridge_residual_module_corrected_W'});
useCycle = cycleTime >= normalStart;
if nnz(useCycle) < 4
    useCycle = (1:numel(cycleTime)).' > floor(numel(cycleTime)/2);
end
pModel = cyclePower(useCycle,1);
pPrimary = cyclePower(useCycle,2);
pSecondary = cyclePower(useCycle,3);
pInductorStored = cyclePower(useCycle,4);
pCopper = cyclePower(useCycle,5);
pNumericalAll = cycleNumerical(useCycle,1);
pNumericalGlobal = cycleNumerical(useCycle,2);
pNumericalModule = cycleNumerical(useCycle,3);
numericalEvent = cycleNumerical(useCycle,4);
modelError = pModel-pPrimary;
powerScale = max(rms_value(pPrimary),0.02*plant.P_rated_W);
bridgeResidual = pPrimary-pSecondary-pInductorStored-pCopper;
isTbe = isfield(cfg,'powerguiSolver') && ...
    contains(string(cfg.powerguiSolver),'Tustin/Backward Euler');
pNumericalSelected = double(isTbe)*pNumericalModule;
bridgeResidualCorrected = bridgeResidual-pNumericalSelected;
observerCycles = 4;
pModelObserver = movmean(pModel,[observerCycles-1 0]);
pPrimaryObserver = movmean(pPrimary,[observerCycles-1 0]);
observerUse = (1:numel(pModel)).' >= observerCycles;
modelObserverError = pModelObserver(observerUse)- ...
    pPrimaryObserver(observerUse);
metrics.P_DAB_model_mean_W = mean(pModel);
metrics.P_DAB_primary_mean_W = mean(pPrimary);
metrics.P_DAB_secondary_mean_W = mean(pSecondary);
metrics.P_DAB_primary_dbg_sensor_error_W = metrics.P_DAB_primary_mean_W- ...
    metrics.P_DAB_primary_sensor_direct_mean_W;
metrics.P_DAB_secondary_dbg_sensor_error_W = ...
    metrics.P_DAB_secondary_mean_W- ...
    metrics.P_DAB_secondary_sensor_direct_mean_W;
metrics.P_DAB_model_primary_error_rms_W = rms_value(modelError);
metrics.P_DAB_model_primary_nrmse = rms_value(modelError)/powerScale;
metrics.P_DAB_power_observer_window_s = ...
    observerCycles/plant.fs_DAB_Hz;
metrics.P_DAB_model_primary_observer_error_rms_W = ...
    rms_value(modelObserverError);
metrics.P_DAB_model_primary_observer_nrmse = ...
    rms_value(modelObserverError)/powerScale;
metrics.P_DAB_primary_secondary_residual_rms_W = ...
    rms_value(bridgeResidual);
metrics.P_DAB_primary_secondary_residual_ratio = ...
    rms_value(bridgeResidual)/powerScale;
metrics.P_DAB_tbe_numerical_all_step_mean_W = mean(pNumericalAll);
metrics.P_DAB_tbe_numerical_global_event_mean_W = ...
    mean(pNumericalGlobal);
metrics.P_DAB_tbe_numerical_module_event_mean_W = ...
    mean(pNumericalModule);
metrics.P_DAB_tbe_global_event_fraction = mean(numericalEvent);
metrics.P_DAB_primary_secondary_corrected_residual_rms_W = ...
    rms_value(bridgeResidualCorrected);
metrics.P_DAB_primary_secondary_corrected_residual_ratio = ...
    rms_value(bridgeResidualCorrected)/powerScale;

vpriDbg = interp1(tVpri,vpri,tDbg,'previous','extrap');
vlvDbg = interp1(tVlv,vlv,tDbg,'previous','extrap');
idcDbg = interp1(tIdcL,idcL,tDbg,'previous','extrap');
idcSecDbg = interp1(tIdcSec,idcSec,tDbg,'previous','extrap');
vdcLDbg = interp1(tVdcL,vdcL,tDbg,'previous','extrap');
vbridgePriDbg = interp1(tVbridgePri,vbridgePri,tDbg,'previous','extrap');
vbridgeSecDbg = interp1(tVbridgeSec,vbridgeSec,tDbg,'previous','extrap');
imagDabDbg = interp1(tImagDab,imagDab,tDbg,'previous','extrap');
ipriDcDbg = interp1(tIpriDcDab,ipriDcDab,tDbg,'previous','extrap');
isecDcDbg = interp1(tIsecDcDab,isecDcDab,tDbg,'previous','extrap');
iclvDbg = interp1(tIclvDab,iclvDab,tDbg,'previous','extrap');
powerCoefficient = abs(vpriDbg).* ...
    (plant.turns_ratio_pri_sec*abs(vlvDbg))/ ...
    (2.0*plant.fs_DAB_Hz*plant.L_DAB_H);
duty = min(abs(phi)/pi,0.499);
pModuleModel = sign(phi).*powerCoefficient.*duty.*(1.0-duty);
moduleMeanPower = mean(pModuleModel(useDbg,:),1);
metrics.P_DAB_module_model_min_mean_W = min(moduleMeanPower);
metrics.P_DAB_module_model_max_mean_W = max(moduleMeanPower);
metrics.P_DAB_module_model_std_mean_W = std(moduleMeanPower);

limits = v003_repaired_constraints();
metrics.dab_lv_normal_pass = metrics.Vlv_min_V >= limits.Vlv_min_V && ...
    metrics.Vlv_max_V <= limits.Vlv_max_V;
metrics.dab_start_transient_pass = ...
    metrics.Vlv_gate_start_pp_V <= 30.0 && ...
    metrics.Vlv_power_start_pp_V <= 30.0;
metrics.dab_vpri_pass = metrics.Vpri_min_V >= limits.Vpri_min_V && ...
    metrics.Vpri_max_V <= limits.Vpri_max_V && ...
    metrics.Vpri_time_mean_std_V <= 150.0;
metrics.dab_current_pass = ...
    metrics.IdcL_raw_peak_A <= plant.DAB_module_peak_current_limit_A && ...
    metrics.IdcL_rms_max_A <= plant.DAB_module_rms_current_limit_A && ...
    metrics.Isec_raw_peak_A <= ...
    plant.DAB_secondary_peak_current_limit_A && ...
    metrics.Isec_rms_max_A <= plant.DAB_secondary_rms_current_limit_A;
normalLoad = mean(abs(dbg(useDbg,236)));
if normalLoad > 0.05*plant.P_rated_W
    metrics.dab_power_model_pass = ...
        metrics.P_DAB_model_primary_observer_nrmse < 0.05;
else
    metrics.dab_power_model_pass = ...
        metrics.P_DAB_model_primary_error_rms_W < 0.05*plant.P_rated_W;
end
metrics.dab_bridge_power_pass = ...
    metrics.P_DAB_primary_secondary_corrected_residual_ratio < 0.05;
metrics.dab_cycle_sync_pass = boundaryViolationCount == 0;
metrics.dab_zero_transfer_sync_pass = ...
    metrics.zero_transfer_gate_mismatch_count == 0;
metrics.dab_saturation_pass = ...
    metrics.phi_saturation_ratio <= limits.phi_saturation_ratio_max && ...
    metrics.Pcmd_saturation_ratio <= ...
    limits.power_command_saturation_ratio_max;
metrics.dab_control_pass = metrics.dab_lv_normal_pass && ...
    metrics.dab_start_transient_pass && metrics.dab_vpri_pass && ...
    metrics.dab_current_pass && metrics.dab_power_model_pass && ...
    metrics.dab_bridge_power_pass && metrics.dab_cycle_sync_pass && ...
    metrics.dab_zero_transfer_sync_pass && metrics.dab_saturation_pass;
if ~metrics.dab_cycle_sync_pass
    metrics.dab_failure_class = "DAB mid-cycle phase update";
elseif ~metrics.dab_zero_transfer_sync_pass
    metrics.dab_failure_class = "DAB phi-zero bridge synchronization";
elseif ~metrics.dab_lv_normal_pass
    metrics.dab_failure_class = "DAB LVdc normal band";
elseif ~metrics.dab_start_transient_pass
    metrics.dab_failure_class = "DAB startup LVdc transient";
elseif ~metrics.dab_vpri_pass
    metrics.dab_failure_class = "DAB Vpri balance or bounds";
elseif ~metrics.dab_current_pass
    metrics.dab_failure_class = "DAB module current rating";
elseif ~metrics.dab_power_model_pass
    metrics.dab_failure_class = "DAB model-to-primary power error";
elseif ~metrics.dab_bridge_power_pass
    metrics.dab_failure_class = "DAB primary-secondary power closure";
elseif ~metrics.dab_saturation_pass
    metrics.dab_failure_class = "DAB persistent saturation";
else
    metrics.dab_failure_class = "none";
end

traceSignals = [vlvDbg vpriDbg idcDbg idcSecDbg vdcLDbg ...
    vbridgePriDbg vbridgeSecDbg imagDabDbg ipriDcDbg isecDcDbg ...
    iclvDbg phi pModuleModel];
keep = downsample_indices_preserve_extrema( ...
    tDbg,traceSignals,20000,2.0e-3);
trace = table(tDbg(keep),vlvDbg(keep),'VariableNames',{'time_s','Vlv_V'});
for module = 1:plant.Ndab
    suffix = sprintf('%02d',module);
    trace.(['Vpri_' suffix '_V']) = vpriDbg(keep,module);
    trace.(['IdcL_' suffix '_A']) = idcDbg(keep,module);
    trace.(['Isec_' suffix '_A']) = idcSecDbg(keep,module);
    trace.(['VdcL_' suffix '_V']) = vdcLDbg(keep,module);
    trace.(['VbridgePri_' suffix '_V']) = vbridgePriDbg(keep,module);
    trace.(['VbridgeSec_' suffix '_V']) = vbridgeSecDbg(keep,module);
    trace.(['ImagDab_' suffix '_A']) = imagDabDbg(keep,module);
    trace.(['IpriDc_' suffix '_A']) = ipriDcDbg(keep,module);
    trace.(['IsecDc_' suffix '_A']) = isecDcDbg(keep,module);
    trace.(['Iclv_' suffix '_A']) = iclvDbg(keep,module);
    trace.(['phi_' suffix '_rad']) = phi(keep,module);
    trace.(['Pmodel_' suffix '_W']) = pModuleModel(keep,module);
end
end

function [tStep,pAll,pGlobal,pModule,eventGlobal] = ...
    tbe_numerical_damping_power(tPri,iPri,tSec,iSec,tMag,iMag, ...
    tBridgePri,vBridgePri,tBridgeSec,vBridgeSec,plant)
% Backward Euler dissipates 0.5*L*(Delta i)^2 at a discrete state update.
% Report all-step and switching-event estimates separately; neither is
% silently treated as a physical component loss.
iSecAligned = interp1(tSec,iSec,tPri,'linear','extrap');
iMagAligned = interp1(tMag,iMag,tPri,'linear','extrap');
vPriAligned = interp1(tBridgePri,vBridgePri,tPri,'previous','extrap');
vSecAligned = interp1(tBridgeSec,vBridgeSec,tPri,'previous','extrap');

tStep = tPri(2:end);
dt = diff(tPri);
dt = max(dt,eps);
diPri = diff(iPri,1,1);
diSec = diff(iSecAligned,1,1);
diMag = diff(iMagAligned,1,1);
energyByModule = 0.5*(plant.DAB_external_inductance_H+ ...
    plant.DAB_primary_leakage_H)*diPri.^2+ ...
    0.5*plant.DAB_secondary_leakage_H*diSec.^2+ ...
    0.5*plant.DAB_magnetizing_H*diMag.^2;
pAll = sum(energyByModule,2)./dt;

eventByModule = abs(diff(vPriAligned,1,1)) > 50.0 | ...
    abs(diff(vSecAligned,1,1)) > 50.0;
eventGlobal = double(any(eventByModule,2));
pGlobal = pAll.*eventGlobal;
pModule = sum(energyByModule.*double(eventByModule),2)./dt;
end

function [cycleTime,cycleData] = complete_cycle_average(t,x,fs)
dt = median(diff(t));
samplesPerCycle = max(round(1.0/(fs*dt)),1);
cycleNumber = floor((t+0.25*dt)*fs);
cycleIds = unique(cycleNumber);
keep = false(size(cycleIds));
for k = 1:numel(cycleIds)
    keep(k) = nnz(cycleNumber == cycleIds(k)) >= ...
        max(floor(0.80*samplesPerCycle),2);
end
cycleIds = cycleIds(keep);
cycleTime = zeros(numel(cycleIds),1);
cycleData = zeros(numel(cycleIds),size(x,2));
for k = 1:numel(cycleIds)
    use = cycleNumber == cycleIds(k);
    cycleTime(k) = mean(t(use));
    cycleData(k,:) = mean(x(use,:),1);
end
end

function value = rms_value(x)
value = sqrt(mean(x.*x));
end

function slope = linear_slope(t,x)
t0 = t-mean(t);
slope = sum(t0.*(x-mean(x)))/max(sum(t0.*t0),eps);
end

function pass = sign_consistency(pAc,pMmc,pPri,pSec,pLoad)
deadband = 0.01*2.4e6;
pairs = [mean(pAc) mean(pMmc); mean(pMmc) mean(pPri); ...
    mean(pPri) mean(pSec); mean(pSec) mean(pLoad)];
pass = true;
for k = 1:size(pairs,1)
    if abs(pairs(k,1)) > deadband && abs(pairs(k,2)) > deadband
        pass = pass && sign(pairs(k,1)) == sign(pairs(k,2));
    end
end
end

function [metrics,pass] = current_control_metrics(t,dbg,cfg)
[use,windowStart,windowEnd] = quality_evaluation_mask(t,cfg);
iabc = dbg(use,7:9);
iref = dbg(use,4:6);
tUse = t(use);
iRms = sqrt(mean(iabc.*iabc,1));
iRefRms = sqrt(mean(iref.*iref,1));
meanRms = max(mean(iRms),1e-9);
phaseMismatch = (max(iRms)-min(iRms))/meanRms;
[positiveRms,negativeRms] = sequence_rms_50hz(tUse,iabc);
negativeRatio = negativeRms/max(positiveRms,1e-6);
trackingError = iabc-iref;
trackingRms = sqrt(mean(trackingError(:).*trackingError(:)));
mappingResidual = max(abs(dbg(use,204:206)),[],'all');

metrics = struct();
metrics.current_quality_window_start_s = windowStart;
metrics.current_quality_window_end_s = windowEnd;
metrics.iA_rms_A = iRms(1);
metrics.iB_rms_A = iRms(2);
metrics.iC_rms_A = iRms(3);
metrics.iRefA_rms_A = iRefRms(1);
metrics.iRefB_rms_A = iRefRms(2);
metrics.iRefC_rms_A = iRefRms(3);
metrics.phase_rms_mismatch_ratio = phaseMismatch;
metrics.positive_sequence_rms_A = positiveRms;
metrics.negative_sequence_rms_A = negativeRms;
metrics.negative_sequence_ratio = negativeRatio;
metrics.current_tracking_rms_A = trackingRms;
metrics.current_sum_max_A = max(abs(sum(iabc,2)));
metrics.arm_mapping_residual_max_A = mappingResidual;
metrics.current_mpc_cost_mean = mean(dbg(use,199));
metrics.current_mpc_negative_sequence_state_A = mean(abs(dbg(use,200)));
metrics.current_mpc_voltage_margin_min = min(dbg(use,201));
metrics.current_mpc_last_update_s = max(dbg(use,202));
metrics.current_balance_pass = phaseMismatch < 0.02 && ...
    negativeRatio < 0.02 && mappingResidual < 1e-5 && ...
    metrics.current_sum_max_A < 1e-5;
pass = metrics.current_balance_pass;
end

function [use,windowStart,windowEnd] = quality_evaluation_mask(t,cfg)
hasFrozenWindow = isfield(cfg,'qualityEvaluationWindow_s') && ...
    numel(cfg.qualityEvaluationWindow_s) == 2 && ...
    cfg.qualityEvaluationWindow_s(2) > cfg.qualityEvaluationWindow_s(1);
if hasFrozenWindow
    windowStart = max(real(cfg.qualityEvaluationWindow_s(1)),t(1));
    windowEnd = min(real(cfg.qualityEvaluationWindow_s(2)),t(end));
else
    stopTime = real(cfg.stopTime_s);
    windowLength = min(20e-3,max(5e-3,0.40*stopTime));
    windowStart = max(0.0,stopTime-windowLength);
    windowEnd = t(end);
end
use = t >= windowStart & t <= windowEnd;
assert(nnz(use) >= 2,'V003:Repaired:QualityWindow', ...
    'The selected AC quality window must contain at least two samples.');
end

function [positiveRms,negativeRms] = sequence_rms_50hz(t,iabc)
kernel = exp(-1i*2.0*pi*50.0*t);
phasor = zeros(1,3);
for phase = 1:3
    phasor(phase) = sqrt(2.0)*mean(iabc(:,phase).*kernel);
end
a = exp(1i*2.0*pi/3.0);
positiveRms = abs((phasor(1)+a*phasor(2)+a*a*phasor(3))/3.0);
negativeRms = abs((phasor(1)+a*a*phasor(2)+a*phasor(3))/3.0);
end

function value = value_at_index(x,index,fallback)
if isempty(index)
    value = fallback;
else
    value = x(index);
end
end

function idx = downsample_indices(n,maxPoints)
stride = max(1,ceil(n/maxPoints));
idx = unique([1:stride:n n]);
end

function idx = downsample_indices_preserve_extrema(t,x,maxPoints,firstWindow)
% Uniform decimation alone can hide the exact safety peak. Preserve the
% complete first 2 ms and every channel's signed/absolute extrema.
uniform = downsample_indices(numel(t),maxPoints);
first = find(t <= firstWindow).';
[~,maximum] = max(x,[],1);
[~,minimum] = min(x,[],1);
[~,absoluteMaximum] = max(abs(x),[],1);
idx = unique([uniform first maximum minimum absoluteMaximum numel(t)]);
end

function write_json(fileName,value)
fid = fopen(fileName,'wt');
if fid < 0
    error('V003:Repaired:Write','Cannot write %s.',fileName);
end
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
end

function write_startup_trace(fileName,data)
t = unique([data.t;data.tArm]);
arm = interp1(data.tArm,data.arm,t,'previous','extrap');
dbg = interp1(data.t,data.dbg,t,'previous','extrap');
trace = table(t,dbg(:,84),dbg(:,85),dbg(:,86), ...
    dbg(:,81),dbg(:,82),dbg(:,83),dbg(:,21),dbg(:,22),dbg(:,23), ...
    dbg(:,4),dbg(:,5),dbg(:,6), ...
    arm(:,1),arm(:,2),arm(:,3),arm(:,4),arm(:,5),arm(:,6), ...
    dbg(:,103),dbg(:,104),dbg(:,105),dbg(:,106),dbg(:,107),dbg(:,108), ...
    dbg(:,193),dbg(:,194),dbg(:,195),dbg(:,196),dbg(:,197),dbg(:,198), ...
    dbg(:,97),dbg(:,98),dbg(:,99),dbg(:,100),dbg(:,101),dbg(:,102), ...
    dbg(:,184),dbg(:,185),dbg(:,186),dbg(:,187),dbg(:,188),dbg(:,191), ...
    dbg(:,199),dbg(:,200),dbg(:,201),dbg(:,202),dbg(:,203), ...
    dbg(:,204),dbg(:,205),dbg(:,206),dbg(:,209),dbg(:,210), ...
    dbg(:,257),dbg(:,258),dbg(:,259),dbg(:,260),dbg(:,261),dbg(:,262), ...
    dbg(:,263),dbg(:,264),dbg(:,265),dbg(:,266),dbg(:,267),dbg(:,268), ...
    dbg(:,269),dbg(:,270),dbg(:,271), ...
    'VariableNames',{'time_s','Va_V','Vb_V','Vc_V', ...
    'Vab_V','Vbc_V','Vca_V','iA_A','iB_A','iC_A', ...
    'iRefA_A','iRefB_A','iRefC_A', ...
    'iAP_A','iAL_A','iBP_A','iBL_A','iCP_A','iCL_A', ...
    'vArmRefAP_V','vArmRefAL_V','vArmRefBP_V','vArmRefBL_V', ...
    'vArmRefCP_V','vArmRefCL_V','vInsertedAP_V','vInsertedAL_V', ...
    'vInsertedBP_V','vInsertedBL_V','vInsertedCP_V','vInsertedCL_V', ...
    'nAP','nAL','nBP','nBL','nCP','nCL','startupState', ...
    'breakerCmd','modulationRamp','currentRefRamp', ...
    'armVoltageMismatch_V','limitActive','currentMpcCost', ...
    'negativeSequenceState_A','voltageMarginPu','currentMpcUpdateTime_s', ...
    'currentCandidateIndex','mappingResidualA_A','mappingResidualB_A', ...
    'mappingResidualC_A','negativeSequenceD_A','negativeSequenceQ_A', ...
    'iCircRefA_A','iCircRefB_A','iCircRefC_A', ...
    'iZDistributionA_A','iZDistributionB_A','iZDistributionC_A', ...
    'armCandidateCurrentViolation_A','armCandidatePredictedPeak_A', ...
    'armCandidateEnergyViolation_J','armStateHammingMax', ...
    'armInsertedVoltageStepMax_V','controllerSampledArmCurrentMax_A', ...
    'mmcPreviewPower_W','dabCandidateCurrentPeak_A', ...
    'dabCandidateCurrentViolation_A'});
writetable(trace,fileName);
end
