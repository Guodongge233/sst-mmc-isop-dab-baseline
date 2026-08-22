function info = compile_v003_e6_4cell_smoke()
%COMPILE_V003_E6_4CELL_SMOKE Zero-time update of the reduced E6 model.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
plant = v003_e6_4cell_switched_plant();
values = init_v003_e45_4cell_defaults(2.0);
names = fieldnames(values);
for index = 1:numel(names)
    assignin('base',names{index},values.(names{index}));
end
load_system(plant.modelFile);
cleanup = onCleanup(@() close_system(plant.modelName,0));
set_param(plant.modelName,'SimulationCommand','update');
root = sfroot;
chart = find(root,'-isa','Stateflow.EMChart','Path', ...
    [plant.modelName '/ISOP_DAB_Controller']);
info = struct('schema','v003_e6_reduced_compile_smoke_v1', ...
    'dynamic_simulation_run',false,'sim_called',false, ...
    'update_compile_pass',true,'model',plant.modelName, ...
    'model_name_length',strlength(plant.modelName), ...
    'chart_source_matches',strcmp(chart.Script, ...
    fileread(plant.controllerFile)),'module_count',plant.N, ...
    'C1_per_module_F',plant.C1_F,'C2_per_module_F',plant.C2_F, ...
    'Clv_equivalent_F',plant.Clv_eq_F);
outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'E6_4cell_switched','offline');
if ~exist(outDir,'dir')
    mkdir(outDir);
end
write_json(fullfile(outDir,'E6_reduced_compile_smoke.json'),info);
disp(info);
clear cleanup
end

function write_json(path,value)
fid = fopen(path,'w','n','UTF-8');
assert(fid >= 0,'V003:E6Compile:JsonOpen','Cannot write %s.',path);
cleanup = onCleanup(@() fclose(fid));
fwrite(fid,jsonencode(value,'PrettyPrint',true),'char');
clear cleanup
end
