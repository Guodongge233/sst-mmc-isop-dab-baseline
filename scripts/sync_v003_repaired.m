function info = sync_v003_repaired(saveModel,modelName)
%SYNC_V003_REPAIRED Hash-gated repaired production controller sync.

if nargin < 1
    saveModel = false;
end

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
if nargin < 2 || strlength(string(modelName)) == 0
    modelName = 'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
end
modelName = char(string(modelName));
modelFile = fullfile(repoRoot,'models',[modelName '.slx']);
controllerFile = fullfile(repoRoot,'controllers','SST_Controller_v003_repaired.m');
loadFile = fullfile(repoRoot,'loads','Actual_Load_Trace_v003_phase01.m');
dbgSize = '[271 1]';

load_system(modelFile);
normalize_sst_capacitor_prompts(modelName);
rt = sfroot;
chart = find(rt,'-isa','Stateflow.EMChart', ...
    'Path',[modelName '/MPC_PR_SPS_Controller']);
assert(numel(chart) == 1,'V003:ACSync:ControllerChart', ...
    'Expected one controller chart.');

controllerText = fileread(controllerFile);
sourceTextHash = sha256_text(controllerText);
sourceBodyHash = sha256_text(chart_body(controllerText));
chartTextHashBefore = sha256_text(chart.Script);
chartBodyHashBefore = sha256_text(chart_body(chart.Script));
rewritten = ~strcmp(sourceBodyHash,chartBodyHashBefore);
if rewritten
    chart.Script = controllerText;
end

set_chart_data_size(chart,{'t','iAP','iAL','iBP','iBL','iCP','iCL','ILoad'}, ...
    'Input','1');
set_chart_data_size(chart,{'VaP','VaL','VbP','VbL','VcP','VcL'}, ...
    'Input','[1 22]');
set_chart_data_size(chart,{'Vpri','Vdc','VdcL','IdcL','IdcSec', ...
    'VbridgePri','VbridgeSec','IpriDcDab','IsecDcDab'}, ...
    'Input','[1 24]');
set_chart_data_size(chart,{'ImagDab'},'Input','[1 24]');
set_chart_data_size(chart,{'Vabc','Iabc'},'Input','[1 3]');
set_chart_data_size(chart,{ ...
    'PWMAP1','PWMAP2','PWMAP3','PWMAP4','PWMAL1','PWMAL2','PWMAL3','PWMAL4', ...
    'PWMBP1','PWMBP2','PWMBP3','PWMBP4','PWMBL1','PWMBL2','PWMBL3','PWMBL4', ...
    'PWMCP1','PWMCP2','PWMCP3','PWMCP4','PWMCL1','PWMCL2','PWMCL3','PWMCL4'}, ...
    'Output','[1 22]');
set_chart_data_size(chart,{'DABPWM1','DABPWM2','DABPWM3','DABPWM4'}, ...
    'Output','[1 24]');
ensure_chart_data(chart,'ACBreakerCmd','Output','1');
set_chart_data_size(chart,{'DBG'},'Output',dbgSize);
set_chart_data_type(chart,'DBG','double');

ensure_chart_parameter(chart,'V003_TaskPreviewEnable','1');
set_chart_data_type(chart,'V003_TaskPreviewEnable','double');
forecastVectorParameters = {'FF_PredTime','FF_PredPower','FF_PredSigma'};
for k = 1:numel(forecastVectorParameters)
    ensure_chart_parameter(chart,forecastVectorParameters{k},'[1 128]');
    set_chart_data_type(chart,forecastVectorParameters{k},'double');
end
forecastScalarParameters = {'FF_PredN','FF_PredValid','FF_PredTimestamp', ...
    'FF_TaskCancel','FF_TaskCancelTime'};
for k = 1:numel(forecastScalarParameters)
    ensure_chart_parameter(chart,forecastScalarParameters{k},'1');
    set_chart_data_type(chart,forecastScalarParameters{k},'double');
end
remove_chart_parameter(chart,'V003_AcVoltageMode');
remove_chart_parameter(chart,'FF_EnableMmcLongPreview');
remove_chart_parameter(chart,'FF_MvdcBufferCap');
retiredControllerParameters = {'V001_KphaseEnergy','V001_KulEnergy2w', ...
    'V001_KulDc','FF_TaskP0','FF_TaskP1','FF_TaskStart','FF_TaskRamp', ...
    'FF_TaskStepTime','FF_TaskStepWidth','FF_TaskStepPower', ...
    'FF_VoltageMpcStep','V003_StartupInsertionStep'};
for k = 1:numel(retiredControllerParameters)
    remove_chart_parameter(chart,retiredControllerParameters{k});
end
startupParameters = { ...
    'V003_StartupParamCheck_s','V003_StartupPrime_s', ...
    'V003_StartupArmMatch_s','V003_StartupCloseEarliest_s', ...
    'V003_StartupCurrentRamp_s','V003_StartupArmSlew_Vps', ...
    'V003_StartupIrefSlew_Aps','V003_StartupCircSlew_Aps', ...
    'V003_StartupMatchThreshold_V', ...
    'V003_PowerStep_s'};
for k = 1:numel(startupParameters)
    ensure_chart_parameter(chart,startupParameters{k},'1');
    set_chart_data_type(chart,startupParameters{k},'double');
end

chartTextHashAfter = sha256_text(chart.Script);
chartBodyHashAfter = sha256_text(chart_body(chart.Script));
assert(strcmp(sourceBodyHash,chartBodyHashAfter), ...
    'V003:ACSync:HashMismatch', ...
    'Controller chart body differs after Stateflow signature normalization.');

loadChart = find(rt,'-isa','Stateflow.EMChart', ...
    'Path',[modelName '/CPL_Load_Current_Ref']);
assert(numel(loadChart) == 1,'V003:ACSync:LoadChart', ...
    'Expected one physical-load chart.');
loadText = fileread(loadFile);
loadSourceHash = sha256_text(loadText);
loadSourceBodyHash = sha256_text(chart_body(loadText));
loadChartHashBefore = sha256_text(loadChart.Script);
loadChartBodyHashBefore = sha256_text(chart_body(loadChart.Script));
loadRewritten = ~strcmp(loadSourceBodyHash,loadChartBodyHashBefore);
if loadRewritten
    loadChart.Script = loadText;
end
loadScalarParameters = {'V001_TimeOffset','V003_ActualP0', ...
    'V003_ActualP1','V003_ActualStart','V003_ActualRamp', ...
    'V003_ActualStepTime','V003_ActualStepWidth', ...
    'V003_ActualStepPower','V003_ActualPmax', ...
    'V003_ActualProfileEnable','V003_ActualBreakCount'};
for k = 1:numel(loadScalarParameters)
    ensure_chart_parameter(loadChart,loadScalarParameters{k},'1');
    set_chart_data_type(loadChart,loadScalarParameters{k},'double');
end
loadVectorParameters = {'V003_ActualBreakTime', ...
    'V003_ActualBreakRamp','V003_ActualBreakPower'};
for k = 1:numel(loadVectorParameters)
    ensure_chart_parameter(loadChart,loadVectorParameters{k},'[1 4]');
    set_chart_data_type(loadChart,loadVectorParameters{k},'double');
end
loadChartHashAfter = sha256_text(loadChart.Script);
loadChartBodyHashAfter = sha256_text(chart_body(loadChart.Script));
assert(strcmp(loadSourceBodyHash,loadChartBodyHashAfter), ...
    'V003:ACSync:LoadHashMismatch', ...
    'Physical-load chart body differs after Stateflow signature normalization.');

secondaryMeasurementInfo = ...
    ensure_v003_dab_secondary_measurements(modelName);
acAuditLoggingInfo = ensure_independent_ac_audit_logging(modelName);
powerguiBlock = [modelName '/powergui'];
if ~strcmp(get_param(powerguiBlock,'SimulationMode'),'Discrete')
    set_param(powerguiBlock,'SimulationMode','Discrete');
end
if ~strcmp(get_param(powerguiBlock,'SampleTime'),'1e-6')
    set_param(powerguiBlock,'SampleTime','1e-6');
end
if ~strcmp(get_param(powerguiBlock,'SolverType'), ...
        'Tustin/Backward Euler (TBE)')
    set_param(powerguiBlock,'SolverType','Tustin/Backward Euler (TBE)');
end
if saveModel
    save_system(modelName);
end

info = struct();
info.model = modelName;
info.model_file = modelFile;
info.controller_variant = 'repaired-no-mvdc-production';
info.controller_file = controllerFile;
info.controller_file_sha256 = v003_sha256_file(controllerFile);
info.source_text_sha256 = sourceTextHash;
info.source_body_sha256 = sourceBodyHash;
info.chart_text_sha256_before = chartTextHashBefore;
info.chart_body_sha256_before = chartBodyHashBefore;
info.chart_text_sha256_after = chartTextHashAfter;
info.chart_body_sha256_after = chartBodyHashAfter;
info.chart_rewritten = rewritten;
info.load_file = loadFile;
info.load_source_text_sha256 = loadSourceHash;
info.load_source_body_sha256 = loadSourceBodyHash;
info.load_chart_text_sha256_before = loadChartHashBefore;
info.load_chart_body_sha256_before = loadChartBodyHashBefore;
info.load_chart_text_sha256_after = loadChartHashAfter;
info.load_chart_body_sha256_after = loadChartBodyHashAfter;
info.load_chart_rewritten = loadRewritten;
info.secondary_measurement = secondaryMeasurementInfo;
info.ac_audit_logging = acAuditLoggingInfo;
info.powergui_sample_time_s = str2double(get_param(powerguiBlock,'SampleTime'));
info.powergui_solver = get_param(powerguiBlock,'SolverType');
info.model_saved = logical(saveModel);
end

function info = ensure_independent_ac_audit_logging(modelName)
% Preserve the full independent AC truth record for frozen quality windows.
variables = {'log_Vabc_raw','log_Iabc_raw', ...
    'log_Pgrid_block','log_Qgrid_block'};
blocks = strings(size(variables));
for k = 1:numel(variables)
    found = find_system(modelName,'LookUnderMasks','all', ...
        'FollowLinks','on','BlockType','ToWorkspace', ...
        'VariableName',variables{k});
    assert(numel(found) == 1,'V003:Sync:AcAuditLogger', ...
        'Expected one To Workspace block for %s.',variables{k});
    blocks(k) = string(found{1});
    set_param(found{1},'MaxDataPoints','inf');
end
info = struct('variables',{variables},'blocks',blocks, ...
    'max_data_points','inf');
end

function normalize_sst_capacitor_prompts(modelName)
mask = Simulink.Mask.get([modelName '/Solid-state Transformer']);
assert(~isempty(mask),'V003:Sync:SstMask', ...
    'Solid-state Transformer mask is missing.');
c1 = mask.getParameter('C1');
c2 = mask.getParameter('C2');
assert(~isempty(c1) && ~isempty(c2),'V003:Sync:CapParameters', ...
    'Expected C1 and C2 mask parameters.');
c1.Prompt = 'DAB primary capacitor C1 per module';
c2.Prompt = 'Parallel LVdc capacitor C2 per module';
end

function set_chart_data_size(chart,names,scope,sizeText)
for k = 1:numel(names)
    data = find(chart,'-isa','Stateflow.Data','Name',names{k});
    assert(numel(data) == 1,'V003:ACSync:DataCount', ...
        'Expected one %s data object named %s.',scope,names{k});
    if ~strcmp(data.Scope,scope)
        data.Scope = scope;
    end
    if ~strcmp(data.Props.Array.Size,sizeText)
        data.Props.Array.Size = sizeText;
    end
end
end

function ensure_chart_parameter(chart,name,sizeText)
data = find(chart,'-isa','Stateflow.Data','Name',name);
if isempty(data)
    data = Stateflow.Data(chart);
    data.Name = name;
end
assert(numel(data) == 1,'V003:ACSync:ParameterCount', ...
    'Expected one parameter named %s.',name);
if ~strcmp(data.Scope,'Parameter')
    data.Scope = 'Parameter';
end
if ~strcmp(data.Props.Array.Size,sizeText)
    data.Props.Array.Size = sizeText;
end
end

function ensure_chart_data(chart,name,scope,sizeText)
data = find(chart,'-isa','Stateflow.Data','Name',name);
if isempty(data)
    data = Stateflow.Data(chart);
    data.Name = name;
end
assert(numel(data) == 1,'V003:ACSync:DataCount', ...
    'Expected one %s data object named %s.',scope,name);
data.Scope = scope;
data.Props.Array.Size = sizeText;
end

function set_chart_data_type(chart,name,typeText)
data = find(chart,'-isa','Stateflow.Data','Name',name);
assert(numel(data) == 1,'V003:ACSync:DataTypeCount', ...
    'Expected one data object named %s.',name);
if ~strcmp(data.DataType,typeText)
    data.DataType = typeText;
end
end

function remove_chart_parameter(chart,name)
data = find(chart,'-isa','Stateflow.Data','Name',name);
for k = 1:numel(data)
    if strcmp(data(k).Scope,'Parameter')
        delete(data(k));
    end
end
end

function hash = sha256_text(value)
value = strrep(value,sprintf('\r\n'),sprintf('\n'));
value = strrep(value,sprintf('\r'),sprintf('\n'));
md = java.security.MessageDigest.getInstance('SHA-256');
bytes = unicode2native(value,'UTF-8');
md.update(typecast(uint8(bytes),'int8'));
digest = typecast(md.digest(),'uint8');
hash = lower(reshape(dec2hex(digest,2).',1,[]));
end

function body = chart_body(value)
value = strrep(value,sprintf('\r\n'),sprintf('\n'));
value = strrep(value,sprintf('\r'),sprintf('\n'));
marker = strfind(value,'%#codegen');
if isempty(marker)
    firstNewline = find(value == sprintf('\n'),1,'first');
    assert(~isempty(firstNewline),'V003:ACSync:FunctionBody', ...
        'MATLAB Function source must contain a function body.');
    body = value(firstNewline+1:end);
else
    body = value(marker(1):end);
end
end
