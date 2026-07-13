function [result,data,manifest] = run_v003_case(caseConfig,traceConfig,forecastConfig)
%RUN_V003_CASE Run one fair Phase 1 case from the shared operating point.

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
addpath(genpath(repoRoot));
plant = v003_plant_config();
audit = audit_v003_parameters();
if ~audit.pass
    error('V003:Runner:Audit','Parameter audit failed.');
end
sync_v003_phase01_baseline(false,plant.modelName,plant.controllerFile);

assert(exist(plant.commonOpFile,'file') == 2,'Common OP file is missing.');
expectedHash = strtrim(fileread(plant.commonOpHashFile));
actualHash = v003_sha256_file(plant.commonOpFile);
assert(strcmp(expectedHash,actualHash),'Common OP hash mismatch.');
op = load(plant.commonOpFile,'xFinal','metadata');
if ~isfield(op.metadata,'common_op_sha256')
    op.metadata.common_op_sha256 = actualHash;
end
assert(op.metadata.preview_enable == 0.0,'Common OP contains preview action.');
assert(op.metadata.branch_time_s < op.metadata.preview_start_s, ...
    'Common OP branch is not before preview action.');
assert(strcmp(op.metadata.model_sha256,v003_sha256_file(plant.modelFile)), ...
    'Model changed after common OP capture. Regenerate the common OP.');
assert(strcmp(op.metadata.controller_sha256,v003_sha256_file(plant.controllerFile)), ...
    'Controller changed after common OP capture. Regenerate the common OP.');

outDir = fullfile(repoRoot,'results','paper_v003','switching_selected');
manifestDir = fullfile(repoRoot,'results','paper_v003','manifests');
failureDir = fullfile(repoRoot,'results','paper_v003','failures');
if ~exist(outDir,'dir'), mkdir(outDir); end
if ~exist(manifestDir,'dir'), mkdir(manifestDir); end
if ~exist(failureDir,'dir'), mkdir(failureDir); end
matFile = fullfile(outDir,[caseConfig.id '.mat']);
metricsFile = fullfile(outDir,[caseConfig.id '_metrics.csv']);
figureFile = fullfile(outDir,[caseConfig.id '_diagnostic.png']);
manifestFile = fullfile(manifestDir,[caseConfig.id '_manifest.json']);
failureFile = fullfile(failureDir,[caseConfig.id '_failure.json']);

forceRun = isfield(caseConfig,'forceRun') && caseConfig.forceRun;
if ~forceRun && exist(matFile,'file')
    saved = load(matFile,'result','data','manifest');
    result = saved.result; data = saved.data; manifest = saved.manifest;
    return;
end

values = init_v003_phase01_defaults();
values.FF_EnableMmcLongPreview = double(caseConfig.previewEnable >= 0.5);
values.V003_ActualP0 = traceConfig.actual.P0_W;
values.V003_ActualP1 = traceConfig.actual.P1_W;
values.V003_ActualStart = traceConfig.actual.start_s;
values.V003_ActualRamp = traceConfig.actual.ramp_s;
values.V003_ActualStepTime = traceConfig.actual.stepTime_s;
values.V003_ActualStepWidth = traceConfig.actual.stepWidth_s;
values.V003_ActualStepPower = traceConfig.actual.stepPower_W;
values.V003_ActualPmax = traceConfig.actual.Pmax_W;
values.FF_TaskP0 = forecastConfig.P0_W;
values.FF_TaskP1 = forecastConfig.P1_W;
values.FF_TaskStart = forecastConfig.start_s;
values.FF_TaskRamp = forecastConfig.ramp_s;
values.FF_TaskStepTime = forecastConfig.stepTime_s;
values.FF_TaskStepWidth = forecastConfig.stepWidth_s;
values.FF_TaskStepPower = forecastConfig.stepPower_W;

in = Simulink.SimulationInput(plant.modelName);
in = set_struct_variables(in,values);
in = in.setVariable('v003CommonInitialState',op.xFinal);
in = in.setModelParameter('StopTime',num2str(traceConfig.stopTime_s,'%.16g'), ...
    'SimulationMode','normal','ReturnWorkspaceOutputs','on', ...
    'LoadInitialState','on','InitialState','v003CommonInitialState');

simTic = tic;
out = sim(in);
elapsed = toc(simTic);
[result,data] = compute_v003_metrics(out,caseConfig,traceConfig, ...
    op.metadata,elapsed);

[~,gitSha] = system(sprintf('git -C "%s" rev-parse HEAD',repoRoot));
manifest = struct();
manifest.schema = 'v003_case_manifest_v1';
manifest.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
manifest.git_sha = strtrim(gitSha);
manifest.case_config = caseConfig;
manifest.actual_trace = traceConfig.actual;
manifest.forecast_trace = forecastConfig;
manifest.common_op_file = strrep(plant.commonOpFile,'\','/');
manifest.common_op_sha256 = actualHash;
manifest.model_sha256 = v003_sha256_file(plant.modelFile);
manifest.controller_sha256 = v003_sha256_file(plant.controllerFile);
manifest.initializer_sha256 = v003_sha256_file(fullfile(repoRoot,'init', ...
    'init_v003_phase01_defaults.m'));
manifest.runtime_s = elapsed;
manifest.no_frozen_reference_numbers = true;
manifest.only_method_variable = 'previewEnable';
manifest.result = result;
manifest.outputs = struct('mat',strrep(matFile,'\','/'), ...
    'metrics_csv',strrep(metricsFile,'\','/'), ...
    'diagnostic_png',strrep(figureFile,'\','/'));

save(matFile,'result','data','manifest','-v7.3');
writetable(struct2table(result,'AsArray',true),metricsFile);
write_json(manifestFile,manifest);
if ~result.pass
    failure = struct('case_id',caseConfig.id,'failure_class', ...
        result.failure_class,'metrics_file',strrep(metricsFile,'\','/'), ...
        'common_op_sha256',actualHash);
    write_json(failureFile,failure);
elseif exist(failureFile,'file')
    delete(failureFile);
end
plot_case(data,result,figureFile);
disp(struct2table(result,'AsArray',true));
end

function in = set_struct_variables(in,values)
names = fieldnames(values);
for k = 1:numel(names)
    in = in.setVariable(names{k},values.(names{k}));
end
end

function write_json(fileName,value)
fid = fopen(fileName,'wt');
if fid < 0
    error('V003:Runner:Write','Cannot write %s.',fileName);
end
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
end

function plot_case(data,result,fileName)
fig = figure('Visible','off','Color','w','Position',[100 100 1400 900]);
tiledlayout(fig,2,2,'Padding','compact','TileSpacing','compact');
nexttile; hold on; grid on;
plot(data.tVlv,data.Vlv,'LineWidth',0.9);
yline(800,'k--'); yline(792,'r:'); yline(808,'r:');
xlabel('Time (s)'); ylabel('LVdc (V)');
title(sprintf('%s: %.3f V pp',result.case_id,result.Vlv_pp_V), ...
    'Interpreter','none');
nexttile; hold on; grid on;
plot(data.t,data.Pload/1e6,'k','DisplayName','load');
plot(data.t,data.PdabModel/1e6,'b','DisplayName','DAB model');
plot(data.t,data.PgridMeasured/1e6,'Color',[0.10 0.50 0.25], ...
    'DisplayName','grid measured');
xlabel('Time (s)'); ylabel('Power (MW)'); legend('Location','best');
title('Physical power paths');
nexttile; hold on; grid on;
plot(data.t,data.VcapMin,'b','DisplayName','min');
plot(data.t,data.VcapMax,'r','DisplayName','max');
yline(0.9*1097,'k--'); yline(1.1*1097,'k--');
xlabel('Time (s)'); ylabel('FBSM voltage (V)'); legend('Location','best');
title('FBSM envelope');
nexttile; hold on; grid on;
plot(data.tArm,data.armEnvelope,'Color',[0.75 0.20 0.15]);
yline(1200,'k--');
xlabel('Time (s)'); ylabel('Six-arm raw envelope (A)');
title(sprintf('full raw peak %.1f A at %.6f s', ...
    result.arm_current_raw_peak_A,result.arm_current_raw_peak_time_s));
exportgraphics(fig,fileName,'Resolution',180);
close(fig);
end
