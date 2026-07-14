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
syncInfo = sync_v003_repaired(false,plant.modelName);

values = init_v003_repaired_defaults();
values.V003_TaskPreviewEnable = double(caseConfig.previewEnable >= 0.5);
values.V001_TimeOffset = 0.0;
values = apply_trace(values,caseConfig.actual,caseConfig.forecast);
values = apply_overrides(values,caseConfig.parameterOverrides);

in = Simulink.SimulationInput(plant.modelName);
in = set_struct_variables(in,values);
in = in.setModelParameter('StartTime','0', ...
    'StopTime',num2str(caseConfig.stopTime_s,'%.16g'), ...
    'SimulationMode','normal','ReturnWorkspaceOutputs','on', ...
    'LoadInitialState','off','SaveFinalState','off');

simTic = tic;
out = sim(in);
elapsed = toc(simTic);
[result,data] = compute_metrics(out,caseConfig,plant,elapsed);

outDir = fullfile(repoRoot,'results','repaired_v003',caseConfig.id);
if ~exist(outDir,'dir')
    mkdir(outDir);
end
matFile = fullfile(outDir,[caseConfig.id '.mat']);
metricsFile = fullfile(outDir,[caseConfig.id '_metrics.csv']);
manifestFile = fullfile(outDir,[caseConfig.id '_manifest.json']);
failureFile = fullfile(outDir,[caseConfig.id '_failure.json']);
startupTraceFile = fullfile(outDir,[caseConfig.id '_startup_trace.csv']);

manifest = struct();
manifest.schema = 'v003_repaired_continuous_case_v1';
manifest.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
manifest.case_config = caseConfig;
manifest.start_time_s = 0.0;
manifest.stop_time_s = caseConfig.stopTime_s;
manifest.load_initial_state = false;
manifest.operating_point_used = false;
manifest.model_sha256 = v003_sha256_file(plant.modelFile);
manifest.controller_sha256 = v003_sha256_file(plant.controllerFile);
manifest.initializer_sha256 = v003_sha256_file(plant.initializerFile);
manifest.chart_text_sha256 = syncInfo.chart_text_sha256_after;
manifest.runtime_s = elapsed;
manifest.result = result;
manifest.startup_trace_csv = strrep(startupTraceFile,'\','/');

save(matFile,'result','data','manifest','-v7.3');
writetable(struct2table(result,'AsArray',true),metricsFile);
write_startup_trace(startupTraceFile,data);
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
disp(struct2table(result,'AsArray',true));
end

function values = apply_trace(values,actual,forecast)
values.V003_ActualP0 = actual.P0_W;
values.V003_ActualP1 = actual.P1_W;
values.V003_ActualStart = actual.start_s;
values.V003_ActualRamp = actual.ramp_s;
values.V003_ActualStepTime = actual.stepTime_s;
values.V003_ActualStepWidth = actual.stepWidth_s;
values.V003_ActualStepPower = actual.stepPower_W;
values.V003_ActualPmax = actual.Pmax_W;
values.FF_TaskP0 = forecast.P0_W;
values.FF_TaskP1 = forecast.P1_W;
values.FF_TaskStart = forecast.start_s;
values.FF_TaskRamp = forecast.ramp_s;
values.FF_TaskStepTime = forecast.stepTime_s;
values.FF_TaskStepWidth = forecast.stepWidth_s;
values.FF_TaskStepPower = forecast.stepPower_W;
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
[tDbg,dbg] = v003_logged_signal(out,'log_DBG');
[tPblock,pBlock] = v003_logged_signal(out,'log_Pgrid_block');
[tQblock,qBlock] = v003_logged_signal(out,'log_Qgrid_block');
assert(size(dbg,2) >= 96,'V003:Repaired:DbgWidth','DBG must have at least 96 columns.');

windowStart = max(0.0,cfg.stopTime_s-min(5e-3,0.25*cfg.stopTime_s));
mask = tDbg >= windowStart;
maskP = tPblock >= windowStart;
maskQ = tQblock >= windowStart;
pTrue = mean(dbg(mask,88));
qTrue = mean(dbg(mask,89));
pClarke = mean(dbg(mask,90));
vllRms = mean(abs(dbg(mask,91)));
ilineRms = mean(abs(dbg(mask,93)));
pf = mean(dbg(mask,94));
pBlockMean = mean(pBlock(maskP));
qBlockMean = mean(qBlock(maskQ));
sPhysical = sqrt(3.0)*vllRms*ilineRms;

boundPass = abs(pTrue) <= 1.02*sPhysical + 1.0;
pfPass = abs(pf) <= 1.02;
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
[currentMetrics,currentPass] = current_control_metrics(tDbg,dbg,cfg.stopTime_s);
currentNames = fieldnames(currentMetrics);
for k = 1:numel(currentNames)
    result.(currentNames{k}) = currentMetrics.(currentNames{k});
end
isW2 = startsWith(string(cfg.id),"W2_");
isW3 = startsWith(string(cfg.id),"W3_");
result.pass = result.ac_truth_pass && ...
    (~isW2 || result.startup_current_pass) && ...
    (~isW3 || (result.startup_current_pass && currentPass));
if result.pass
    result.failure_class = "none";
elseif ~result.ac_truth_pass
    result.failure_class = "AC truth assertion";
elseif isW3 && ~currentPass
    result.failure_class = "three-phase current balance assertion";
else
    result.failure_class = "startup raw arm current above 1.2 kA";
end

keepDbg = downsample_indices(numel(tDbg),20000);
keepArm = downsample_indices(numel(tArm),30000);
data = struct();
data.t = tDbg(keepDbg);
data.dbg = dbg(keepDbg,:);
data.tArm = tArm(keepArm);
data.arm = arm(keepArm,:);
data.armEnvelope = armEnvelope(keepArm);
data.Vll_nominal_V = plant.Vll_rms_V;
end

function [metrics,pass] = current_control_metrics(t,dbg,stopTime)
windowLength = min(20e-3,max(5e-3,0.60*stopTime));
use = t >= max(0.0,stopTime-windowLength);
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

function write_json(fileName,value)
fid = fopen(fileName,'wt');
if fid < 0
    error('V003:Repaired:Write','Cannot write %s.',fileName);
end
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
end

function write_startup_trace(fileName,data)
t = data.t;
arm = interp1(data.tArm,data.arm,t,'previous','extrap');
dbg = data.dbg;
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
    'mappingResidualC_A','negativeSequenceD_A','negativeSequenceQ_A'});
writetable(trace,fileName);
end
