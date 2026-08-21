function info = build_v003_e4_eps_allocator()
%BUILD_V003_E4_EPS_ALLOCATOR Embed isolated E4 source in its model copy.

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
addpath(genpath(repoRoot));
plant = v003_e4_eps_allocator_plant();
assert(isfile(plant.modelFile),'V003:E4Eps:ModelMissing', ...
    'The isolated E4 model copy is missing.');
assert(strlength(string(plant.modelName)) <= 58, ...
    'V003:E4Eps:ModelNameLength', ...
    'The isolated E4 model name exceeds the SPS generated-name limit.');

open_system(plant.modelFile);
cleanup = onCleanup(@() close_system(plant.modelName,0));
root = sfroot;
machine = root.find('-isa','Stateflow.Machine','Name',plant.modelName);
assert(isscalar(machine),'V003:E4Eps:Machine', ...
    'Expected one Stateflow machine in the isolated model.');
charts = machine.find('-isa','Stateflow.EMChart');
controllerChart = find_chart(charts,'PWMAP1','DABPWM1');
loadChart = find_chart(charts,'V003_ActualP0','V003_ActualBreakPower');
sourceText = fileread(plant.controllerFile);
loadText = fileread(plant.loadFile);
assert(strcmp(loadChart.Script,loadText), ...
    'V003:E4Eps:LoadChart','The isolated load chart differs from production.');
controllerChart.Script = sourceText;
dbg = controllerChart.find('-isa','Stateflow.Data','Name','DBG');
assert(isscalar(dbg) && strcmp(dbg.Scope,'Output'), ...
    'V003:E4Eps:DbgData','E4 DBG output was not found.');
dbg.Props.Array.Size = '[282 1]';
save_system(plant.modelName,plant.modelFile);
assert(strcmp(controllerChart.Script,sourceText), ...
    'V003:E4Eps:ControllerSource', ...
    'The E4 chart did not retain the controller source exactly.');

[measurement,port] = isec_connection_evidence(plant.modelName, ...
    controllerChart);
info = struct('schema','v003_e4_eps_build_v1', ...
    'model_file',normalize_path(plant.modelFile), ...
    'model_name_length',strlength(string(plant.modelName)), ...
    'chart_source_matches_controller',true,'dbg_size', ...
    dbg.Props.Array.Size,'isec_measurement',measurement, ...
    'isec_controller_port',port);
disp(info);
clear cleanup
end

function [evidence,port] = isec_connection_evidence(modelName,chart)
isec = [modelName ...
    '/Solid-state Transformer/DAB1/DAB1/Secondary Current Measurement'];
data = chart.find('-isa','Stateflow.Data','Name','IdcSec');
assert(isscalar(data) && strcmp(data.Scope,'Input') && data.Port == 21, ...
    'V003:E4Eps:IsecPort','IdcSec must remain controller input 21.');
handles = get_param(chart.Path,'PortHandles');
line = get_param(handles.Inport(21),'Line');
sourcePort = get_param(get_param(line,'SrcPortHandle'),'PortNumber');
assert(sourcePort == 17,'V003:E4Eps:IsecConnection', ...
    'IdcSec is not connected to SST output 17.');
connectivity = get_param(isec,'PortConnectivity');
assert(strcmp(connectivity(2).Type,'LConn1') && ...
    strcmp(connectivity(3).Type,'RConn1'), ...
    'V003:E4Eps:IsecPhysicalPorts', ...
    'Secondary current measurement physical terminals changed.');
leftTarget = getfullname(connectivity(2).DstBlock(1));
rightTargets = strings(1,numel(connectivity(3).DstBlock));
for k = 1:numel(connectivity(3).DstBlock)
    rightTargets(k) = string(getfullname(connectivity(3).DstBlock(k)));
end
assert(contains(leftTarget,'Linear Transformer') && ...
    any(contains(rightTargets,'IGBT')), ...
    'V003:E4Eps:IsecDirection', ...
    'Secondary current sensor no longer spans transformer to bridge.');
evidence = struct('block',normalize_path(isec), ...
    'reference_block',get_param(isec,'ReferenceBlock'), ...
    'left_terminal_connection',normalize_path(leftTarget), ...
    'right_terminal_connections',{normalize_path(cellstr(rightTargets))}, ...
    'unit','A','positive_direction', ...
    'transformer secondary toward secondary bridge');
port = struct('name','IdcSec','controller_input_port',data.Port, ...
    'size',data.Props.Array.Size,'source_sst_output_port',sourcePort);
end

function chart = find_chart(charts,tokenA,tokenB)
chart = [];
for k = 1:numel(charts)
    if contains(charts(k).Script,tokenA) && contains(charts(k).Script,tokenB)
        chart = charts(k);
        return;
    end
end
assert(false,'V003:E4Eps:Chart','Required chart was not found.');
end

function value = normalize_path(value)
value = strrep(value,'\','/');
end
