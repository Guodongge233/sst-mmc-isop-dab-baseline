function sync_v003_phase01_baseline(saveModel,mdl,controllerFile)
%SYNC_V003_PHASE01_BASELINE Sync the frozen v002 controller and v003 load.
if nargin < 1
    saveModel = false;
end

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
if nargin < 2 || strlength(string(mdl)) == 0
    mdl = 'TFFMMC_fullMMC_ISOPDAB_v003_phase01_baseline';
end
mdl = char(string(mdl));
if nargin < 3 || strlength(string(controllerFile)) == 0
    controllerFile = fullfile(repoRoot,'controllers', ...
        'MPC_PR_DAB_Controller_v003_phase01_v002_baseline.m');
end
controllerFile = char(string(controllerFile));
controllerText = fileread(controllerFile);
assert_no_pi_source(controllerText,controllerFile);
loadFile = fullfile(repoRoot,'loads','Actual_Load_Trace_v003_phase01.m');

% Batch validation must not trigger model OpenFcn UI callbacks.
load_system([mdl '.slx']);
assert_v003_capacitances(mdl);
rt = sfroot;
chart = find(rt,'-isa','Stateflow.EMChart','Path',[mdl '/MPC_PR_SPS_Controller']);
if isempty(chart)
    error('V001:ControllerSync:MissingChart', ...
        'Could not find MATLAB Function chart %s/MPC_PR_SPS_Controller.',mdl);
end

chart.Script = controllerText;
set_chart_data_size(chart,{'t','iAP','iAL','iBP','iBL','iCP','iCL','ILoad'},'Input','1');
set_chart_data_size(chart,{'VaP','VaL','VbP','VbL','VcP','VcL'},'Input','[1 22]');
set_chart_data_size(chart,{'Vpri','Vdc','VdcL','IdcL'},'Input','[1 24]');
set_chart_data_size(chart,{'Vabc','Iabc'},'Input','[1 3]');
set_chart_data_size(chart,{ ...
    'PWMAP1','PWMAP2','PWMAP3','PWMAP4','PWMAL1','PWMAL2','PWMAL3','PWMAL4', ...
    'PWMBP1','PWMBP2','PWMBP3','PWMBP4','PWMBL1','PWMBL2','PWMBL3','PWMBL4', ...
    'PWMCP1','PWMCP2','PWMCP3','PWMCP4','PWMCL1','PWMCL2','PWMCL3','PWMCL4'}, ...
    'Output','[1 22]');
set_chart_data_size(chart,{'DABPWM1','DABPWM2','DABPWM3','DABPWM4'}, ...
    'Output','[1 24]');
set_chart_data_size(chart,{'DBG'},'Output','[80 1]');
ensure_chart_parameter(chart,'V001_TimeOffset','1');
ensure_chart_parameter(chart,'V001_Circ100HzOptimizationEnable','1');
ensure_chart_parameter(chart,'FF_EnableMmcLongPreview','1');
ensure_chart_parameter(chart,'FF_LongPreviewHorizon','1');
ensure_chart_parameter(chart,'FF_TaskP0','1');
ensure_chart_parameter(chart,'FF_TaskP1','1');
ensure_chart_parameter(chart,'FF_TaskStart','1');
ensure_chart_parameter(chart,'FF_TaskRamp','1');
ensure_chart_parameter(chart,'FF_TaskStepTime','1');
ensure_chart_parameter(chart,'FF_TaskStepWidth','1');
ensure_chart_parameter(chart,'FF_TaskStepPower','1');
ensure_chart_parameter(chart,'FF_VoltageMpcWeightV','1');
ensure_chart_parameter(chart,'FF_VoltageMpcWeightP','1');
ensure_chart_parameter(chart,'FF_VoltageMpcWeightPhi','1');
ensure_chart_parameter(chart,'FF_VoltageMpcStep','1');
ensure_chart_parameter(chart,'FF_LvCapEstimate','1');
ensure_chart_parameter(chart,'FF_MvdcBufferCap','1');
ensure_chart_parameter(chart,'FF_MmcPowerPathGain','1');
ensure_chart_parameter(chart,'FF_MmcExecutionHorizon','1');
obsolete = { ...
    'V001_MmcLoadFf','V001_KpLv','V001_KiLv','V001_DabControlMode', ...
    'V001_LvdcFastDampingEnable','V001_KlvFastDamping', ...
    'V001_LvdcFastDampingLimitPu','FF_EnableDabShortPreview', ...
    'FF_ShortPreviewDelay','FF_MmcPreviewGain','FF_MmcPreviewPowerLimitPu', ...
    'FF_DabShortPreviewGain','FF_DabShortPreviewLimitPu'};
for k = 1:numel(obsolete)
    remove_chart_parameter(chart,obsolete{k});
end
assert_no_pi_chart_parameters(chart);

loadChart = find(rt,'-isa','Stateflow.EMChart','Path',[mdl '/CPL_Load_Current_Ref']);
if isempty(loadChart)
    error('V001:ControllerSync:MissingLoadChart', ...
        'Could not find MATLAB Function chart %s/CPL_Load_Current_Ref.',mdl);
end

loadChart.Script = fileread(loadFile);
ensure_chart_parameter(loadChart,'V001_TimeOffset','1');
actualParameters = {'V003_ActualP0','V003_ActualP1','V003_ActualStart', ...
    'V003_ActualRamp','V003_ActualStepTime','V003_ActualStepWidth', ...
    'V003_ActualStepPower','V003_ActualPmax'};
for k = 1:numel(actualParameters)
    ensure_chart_parameter(loadChart,actualParameters{k},'1');
end
obsoleteLoad = {'V001_PloadBase','V001_LoadStart','V001_LoadRamp', ...
    'FF_TaskP0','FF_TaskP1','FF_TaskStart','FF_TaskRamp', ...
    'FF_TaskStepTime','FF_TaskStepWidth','FF_TaskStepPower'};
for k = 1:numel(obsoleteLoad)
    remove_chart_parameter(loadChart,obsoleteLoad{k});
end

if saveModel
    save_system(mdl);
end
end

function ensure_chart_parameter(chart,name,sizeText)
data = find(chart,'-isa','Stateflow.Data','Name',name);
if isempty(data)
    data = Stateflow.Data(chart);
    data.Name = name;
end
data.Scope = 'Parameter';
data.Props.Array.Size = sizeText;
end

function remove_chart_parameter(chart,name)
data = find(chart,'-isa','Stateflow.Data','Name',name);
for k = 1:numel(data)
    if strcmp(data(k).Scope,'Parameter')
        delete(data(k));
    end
end
end

function set_chart_data_size(chart,names,scope,sizeText)
for k = 1:numel(names)
    data = find(chart,'-isa','Stateflow.Data','Name',names{k});
    if isempty(data)
        error('V002:ControllerSync:MissingData', ...
            'Missing %s data object %s.',scope,names{k});
    end
    data.Scope = scope;
    data.Props.Array.Size = sizeText;
end
end

function assert_no_pi_source(controllerText,controllerFile)
% These identifiers belong to the retired PI/fast-damping implementation.
forbidden = { ...
    'V001_KpLv','V001_KiLv','dab_lv_integrator','vdc_power_command', ...
    'lvdc_fast_damping','select_dab_feedforward','pInt'};
for k = 1:numel(forbidden)
    if contains(controllerText,forbidden{k})
        error('V002:ControllerSync:ForbiddenPIPath', ...
            'Forbidden PI-path identifier "%s" found in %s.', ...
            forbidden{k},controllerFile);
    end
end
end

function assert_no_pi_chart_parameters(chart)
forbidden = {'V001_KpLv','V001_KiLv','V001_LvdcFastDampingEnable', ...
    'V001_KlvFastDamping','V001_LvdcFastDampingLimitPu'};
for k = 1:numel(forbidden)
    data = find(chart,'-isa','Stateflow.Data','Name',forbidden{k});
    if ~isempty(data)
        error('V002:ControllerSync:ForbiddenPIParameter', ...
            'Forbidden PI parameter %s remains in the controller chart.', ...
            forbidden{k});
    end
end
end

function assert_v003_capacitances(mdl)
sst = find_system(mdl,'SearchDepth',1,'Name','Solid-state Transformer');
if numel(sst) ~= 1
    error('V002:ControllerSync:MissingSST', ...
        'Expected one Solid-state Transformer block in %s.',mdl);
end
values = [str2double(get_param(sst{1},'C0')), ...
    str2double(get_param(sst{1},'C1')), ...
    str2double(get_param(sst{1},'C2'))];
expected = [1.8e-3,720e-6,720e-6];
if any(abs(values - expected) > 1.0e-12)
    error('V002:ControllerSync:CapacitanceMismatch', ...
        'Expected C0/C1/C2 = 1.8e-3/720e-6/720e-6 F, got %.9g/%.9g/%.9g F.', ...
        values(1),values(2),values(3));
end
buffer = find_system(sst{1},'SearchDepth',1,'LookUnderMasks','all', ...
    'FollowLinks','on','Name','MVDC_Buffer_Capacitor');
if numel(buffer) ~= 1 || ...
        abs(str2double(get_param(buffer{1},'Capacitance')) - 4.0e-3) > 1.0e-12
    error('V002:ControllerSync:BufferCapacitanceMismatch', ...
        'Expected one 4.0e-3 F MVDC buffer capacitor.');
end
end
