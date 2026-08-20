function info = compile_v003_e2_eps_smoke()
%COMPILE_V003_E2_EPS_SMOKE Zero-time update compile for isolated E2.
% This performs model update/code-generation checks only. It does not call
% sim and does not advance the switching plant.

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
addpath(genpath(repoRoot));
plant = v003_e2_eps_plant();
caseConfig = v003_e2_eps_case();
values = init_v003_ac2_golden_defaults();
values.V003_PowerStep_s = caseConfig.powerguiSampleTime_s;
values.V003_TaskPreviewEnable = double(caseConfig.previewEnable >= 0.5);
values.FF_MvdcBufferCap = 0.0;
[plant,values] = configure_v003_ac2_minimal_case( ...
    plant,values,caseConfig);
assign_struct(values);

load_system(plant.modelFile);
cleanup = onCleanup(@() close_system(plant.modelName,0));
set_param([plant.modelName '/Solid-state Transformer'],'C2', ...
    num2str(plant.C2_F,'%.16g'));
set_param([plant.modelName '/powergui'],'SolverType', ...
    caseConfig.powerguiSolver,'SampleTime', ...
    num2str(caseConfig.powerguiSampleTime_s,'%.16g'));
set_param(plant.modelName,'SimulationCommand','update');

root = sfroot;
machine = root.find('-isa','Stateflow.Machine','Name',plant.modelName);
charts = machine.find('-isa','Stateflow.EMChart');
controller = find_chart(charts,'PWMAP1','DABPWM1');
dbg = controller.find('-isa','Stateflow.Data','Name','DBG');
isec = controller.find('-isa','Stateflow.Data','Name','IdcSec');
info = struct();
info.schema = 'v003_e2_eps_compile_smoke_v1';
info.dynamic_simulation_run = false;
info.sim_called = false;
info.model = plant.modelName;
info.model_name_length = strlength(string(plant.modelName));
info.update_compile_pass = true;
info.controller_chart_path = controller.Path;
info.dbg_size = dbg.Props.Array.Size;
info.isec_port = isec.Port;
info.isec_size = isec.Props.Array.Size;
info.C2_per_module_F = plant.C2_F;
info.FF_LvCapEstimate_F = values.FF_LvCapEstimate;
info.no_mvdc_controller_cap_F = values.FF_MvdcBufferCap;
info.chart_source_matches = strcmp(controller.Script, ...
    fileread(plant.controllerFile));
disp(info);
clear cleanup
end

function assign_struct(values)
names = fieldnames(values);
for k = 1:numel(names)
    assignin('base',names{k},values.(names{k}));
end
end

function chart = find_chart(charts,tokenA,tokenB)
chart = [];
for k = 1:numel(charts)
    if contains(charts(k).Script,tokenA) && contains(charts(k).Script,tokenB)
        chart = charts(k);
        return;
    end
end
assert(false,'V003:E2Eps:CompileChart','Controller chart was not found.');
end
