function info = build_v003_micro_dab_model()
%BUILD_V003_MICRO_DAB_MODEL Derive a four-cell, 1 kW switching model.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
cfg = v003_micro_dab_plant();
assert(isfile(cfg.sourceModelFile),'V003:MicroDab:MissingSource', ...
    'Build the 24-cell isolated model first.');
init_v003_micro_dab_defaults();

close_if_loaded(cfg.modelName);
copyfile(cfg.sourceModelFile,cfg.modelFile,'f');
load_system(cfg.modelFile);
cleanup = onCleanup(@() close_if_loaded(cfg.modelName));
set_param(cfg.modelName,'StopTime',num2str(cfg.stopTime_s,17));

parent = [cfg.modelName '/ISOP_DAB_24'];
vMinusPort = get_param([parent '/V-'],'PortHandles');
for module = 5:24
    delete_block(sprintf('%s/DAB%d',parent,module));
end
for index = 1:4
    set_param(sprintf('%s/Demux%d',parent,index),'Outputs','4');
end
muxNames = {'Mux','Mux1','Mux2','Mux3','MuxIsec','MuxVbridgePri', ...
    'MuxVbridgeSec','MuxIpriDc','MuxIsecDc'};
for index = 1:numel(muxNames)
    set_param([parent '/' muxNames{index}],'Inputs','4');
end
dab4 = get_param([parent '/DAB4'],'PortHandles');
add_line(parent,vMinusPort.RConn(1),dab4.LConn(2),'autorouting','on');
set_param(parent,'Name','ISOP_DAB_4');

set_param([cfg.modelName '/Measured_MVDC_Ripple'], ...
    'VariableName','MICRODAB_MVDC_SOURCE');
set_param([cfg.modelName '/Cpri_Controller'], ...
    'Value','MICRODAB_Cpri_F');
set_param([cfg.modelName '/Clv_Controller'], ...
    'Value','MICRODAB_ClvPerModule_F');
set_param([cfg.modelName '/Balance_Mode'], ...
    'Value','MICRODAB_BalanceMode');
set_param([cfg.modelName '/Original_RLC_Load'],'NominalVoltage','48', ...
    'ActivePower','1000');

rt = sfroot;
controller = find(rt,'-isa','Stateflow.EMChart','Path', ...
    [cfg.modelName '/ISOP_DAB_Controller']);
assert(isscalar(controller),'V003:MicroDab:ControllerChart', ...
    'Expected one micro DAB controller chart.');
controller.Script = fileread(cfg.controllerFile);
loadChart = find(rt,'-isa','Stateflow.EMChart','Path', ...
    [cfg.modelName '/CPL_Load_Current_Ref']);
assert(isscalar(loadChart),'V003:MicroDab:LoadChart', ...
    'Expected one micro CPL load chart.');
loadChart.Script = fileread(fullfile(repoRoot,'loads', ...
    'Actual_Load_Trace_v003_micro.m'));

dab = [cfg.modelName '/ISOP_DAB_4'];
switches = find_system(dab,'LookUnderMasks','all','FollowLinks','on', ...
    'MaskType','IGBT/Diode');
for index = 1:numel(switches)
    set_param(switches{index},'Ron','0.01');
end
save_system(cfg.modelName,cfg.modelFile);

modules = find_system(dab,'SearchDepth',1,'BlockType','SubSystem');
isModule = cellfun(@(path) ~isempty(regexp( ...
    get_param(path,'Name'),'^DAB\d+$','once')),modules);
modules = modules(isModule);
assert(numel(modules) == cfg.N,'V003:MicroDab:ModuleCount', ...
    'Expected four DAB modules.');
assert(numel(switches) == 8*cfg.N,'V003:MicroDab:SwitchCount', ...
    'Expected eight switches per DAB module.');

info = struct('pass',true,'model',cfg.modelName, ...
    'model_file',cfg.modelFile,'module_count',numel(modules), ...
    'switch_count',numel(switches),'rated_power_W',cfg.P_rated_W, ...
    'input_voltage_V',cfg.Vmvdc_nom_V, ...
    'output_voltage_V',cfg.Vlv_ref_V, ...
    'Cpri_per_module_F',cfg.Cpri_per_module_F, ...
    'Clv_per_module_F',cfg.Clv_per_module_F, ...
    'Lsigma_H',cfg.Lsigma_H);
disp(info);
clear cleanup
close_if_loaded(cfg.modelName);
end

function close_if_loaded(model)
if bdIsLoaded(model)
    close_system(model,0);
end
end
