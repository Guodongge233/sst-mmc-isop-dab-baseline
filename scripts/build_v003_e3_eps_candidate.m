function info = build_v003_e3_eps_candidate()
%BUILD_V003_E3_EPS_CANDIDATE Embed isolated E3 source in its model copy.

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
addpath(genpath(repoRoot));
plant = v003_e3_eps_plant();
assert(isfile(plant.modelFile),'V003:E3Eps:ModelMissing', ...
    'The isolated E3 model copy is missing.');
assert(strlength(string(plant.modelName)) <= 58, ...
    'V003:E3Eps:ModelNameLength', ...
    'The isolated E3 model name exceeds the SPS generated-name limit.');

open_system(plant.modelFile);
cleanup = onCleanup(@() close_system(plant.modelName,0));
root = sfroot;
machine = root.find('-isa','Stateflow.Machine','Name',plant.modelName);
assert(isscalar(machine),'V003:E3Eps:Machine', ...
    'Expected one Stateflow machine in the isolated model.');
charts = machine.find('-isa','Stateflow.EMChart');
controllerChart = find_chart(charts,'PWMAP1','DABPWM1');
loadChart = find_chart(charts,'V003_ActualP0','V003_ActualBreakPower');
sourceText = fileread(plant.controllerFile);
loadText = fileread(plant.loadFile);
assert(strcmp(loadChart.Script,loadText), ...
    'V003:E3Eps:LoadChart','The isolated load chart differs from production.');
controllerChart.Script = sourceText;
dbg = controllerChart.find('-isa','Stateflow.Data','Name','DBG');
assert(isscalar(dbg) && strcmp(dbg.Scope,'Output'), ...
    'V003:E3Eps:DbgData','E3 DBG output was not found.');
dbg.Props.Array.Size = '[290 1]';
save_system(plant.modelName,plant.modelFile);
assert(strcmp(controllerChart.Script,sourceText), ...
    'V003:E3Eps:ControllerSource', ...
    'The E3 chart did not retain the controller source exactly.');
info = struct('schema','v003_e3_eps_build_v1', ...
    'model_file',normalize_path(plant.modelFile), ...
    'model_name_length',strlength(string(plant.modelName)), ...
    'chart_source_matches_controller',true,'dbg_size', ...
    dbg.Props.Array.Size);
disp(info);
clear cleanup
end

function chart = find_chart(charts,tokenA,tokenB)
chart = [];
for k = 1:numel(charts)
    if contains(charts(k).Script,tokenA) && contains(charts(k).Script,tokenB)
        chart = charts(k);
        return;
    end
end
assert(false,'V003:E3Eps:Chart','Required chart was not found.');
end

function value = normalize_path(value)
value = strrep(value,'\','/');
end
