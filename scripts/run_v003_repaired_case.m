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

save(matFile,'result','data','manifest','-v7.3');
writetable(struct2table(result,'AsArray',true),metricsFile);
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
result.ac_truth_pass = boundPass && pfPass && pBlockPass && pClarkePass;
result.pass = result.ac_truth_pass;
if result.pass
    result.failure_class = "none";
else
    result.failure_class = "AC truth assertion";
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
