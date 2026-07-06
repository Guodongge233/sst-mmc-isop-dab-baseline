function sync_v001_stage3_candidate_controller(saveModel,mdl,controllerFile)
%SYNC_V001_STAGE3_CANDIDATE_CONTROLLER Sync external controller into model.
if nargin < 1
    saveModel = false;
end

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
if nargin < 2 || strlength(string(mdl)) == 0
    mdl = 'TFFMMC_fullMMC_ISOPDAB_v001_stage3_candidate';
end
mdl = char(string(mdl));
if nargin < 3 || strlength(string(controllerFile)) == 0
    controllerFile = fullfile(repoRoot,'controllers','MPC_PR_DAB_Controller_v001_stage3_candidate.m');
end
controllerFile = char(string(controllerFile));
loadFile = fullfile(repoRoot,'loads','CPL_Load_Current_Ref_v001_stage2.m');

open_system([mdl '.slx']);
rt = sfroot;
chart = find(rt,'-isa','Stateflow.EMChart','Path',[mdl '/MPC_PR_SPS_Controller']);
if isempty(chart)
    error('V001:ControllerSync:MissingChart', ...
        'Could not find MATLAB Function chart %s/MPC_PR_SPS_Controller.',mdl);
end

chart.Script = fileread(controllerFile);
ensure_chart_parameter(chart,'V001_DabControlMode','1');
ensure_chart_parameter(chart,'V001_TimeOffset','1');
ensure_chart_parameter(chart,'V001_LvdcFastDampingEnable','1');
ensure_chart_parameter(chart,'V001_KlvFastDamping','1');
ensure_chart_parameter(chart,'V001_LvdcFastDampingLimitPu','1');
ensure_chart_parameter(chart,'V001_Circ100HzOptimizationEnable','1');
ensure_chart_parameter(chart,'FF_EnableMmcLongPreview','1');
ensure_chart_parameter(chart,'FF_EnableDabShortPreview','1');
ensure_chart_parameter(chart,'FF_LongPreviewHorizon','1');
ensure_chart_parameter(chart,'FF_ShortPreviewDelay','1');
ensure_chart_parameter(chart,'FF_MmcPreviewGain','1');
ensure_chart_parameter(chart,'FF_MmcPreviewPowerLimitPu','1');
ensure_chart_parameter(chart,'FF_DabShortPreviewGain','1');
ensure_chart_parameter(chart,'FF_DabShortPreviewLimitPu','1');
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

loadChart = find(rt,'-isa','Stateflow.EMChart','Path',[mdl '/CPL_Load_Current_Ref']);
if isempty(loadChart)
    error('V001:ControllerSync:MissingLoadChart', ...
        'Could not find MATLAB Function chart %s/CPL_Load_Current_Ref.',mdl);
end
loadChart.Script = fileread(loadFile);
ensure_chart_parameter(loadChart,'V001_PloadBase','1');
ensure_chart_parameter(loadChart,'V001_LoadStart','1');
ensure_chart_parameter(loadChart,'V001_LoadRamp','1');
ensure_chart_parameter(loadChart,'V001_TimeOffset','1');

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
