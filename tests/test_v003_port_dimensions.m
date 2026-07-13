function result = test_v003_port_dimensions()
%TEST_V003_PORT_DIMENSIONS Verify controller interfaces and connectivity.

plant = v003_plant_config();
sync_v003_phase01_baseline(false,plant.modelName,plant.controllerFile);
load_system(plant.modelName);
cleanup = onCleanup(@() close_system(plant.modelName,0));
rt = sfroot;
chartPath = [plant.modelName '/MPC_PR_SPS_Controller'];
chart = find(rt,'-isa','Stateflow.EMChart','Path',chartPath);
assert(numel(chart) == 1,'Expected exactly one controller chart.');

scalarInputs = {'t','iAP','iAL','iBP','iBL','iCP','iCL','ILoad'};
armVoltages = {'VaP','VaL','VbP','VbL','VcP','VcL'};
dabVectors = {'Vpri','Vdc','VdcL','IdcL'};
abcVectors = {'Vabc','Iabc'};
mmcOutputs = { ...
    'PWMAP1','PWMAP2','PWMAP3','PWMAP4','PWMAL1','PWMAL2','PWMAL3','PWMAL4', ...
    'PWMBP1','PWMBP2','PWMBP3','PWMBP4','PWMBL1','PWMBL2','PWMBL3','PWMBL4', ...
    'PWMCP1','PWMCP2','PWMCP3','PWMCP4','PWMCL1','PWMCL2','PWMCL3','PWMCL4'};
dabOutputs = {'DABPWM1','DABPWM2','DABPWM3','DABPWM4'};

rows = cell(0,7);
rows = verify_group(rows,chart,chartPath,scalarInputs,'Input','1');
rows = verify_group(rows,chart,chartPath,armVoltages,'Input','[1 22]');
rows = verify_group(rows,chart,chartPath,dabVectors,'Input','[1 24]');
rows = verify_group(rows,chart,chartPath,abcVectors,'Input','[1 3]');
rows = verify_group(rows,chart,chartPath,mmcOutputs,'Output','[1 22]');
rows = verify_group(rows,chart,chartPath,dabOutputs,'Output','[1 24]');
rows = verify_group(rows,chart,chartPath,{'DBG'},'Output','[80 1]');

assert_signal(chart,'iAP','Input','1');
assert_signal(chart,'iAL','Input','1');
assert_signal(chart,'VdcL','Input','[1 24]');
assert_signal(chart,'IdcL','Input','[1 24]');
assert(all(cellfun(@(x) ~strcmp(x,'<unconnected>'),rows(:,6))), ...
    'At least one controller port is unconnected.');

portTable = cell2table(rows,'VariableNames',{'name','scope','size', ...
    'unit','positive_direction_or_mapping','connected_block','status'});
repoRoot = plant.repoRoot;
outFile = fullfile(repoRoot,'results','paper_v003','manifests', ...
    'v003_port_audit.csv');
writetable(portTable,outFile);
result = struct('pass',true,'rowCount',height(portTable),'file',outFile);
end

function rows = verify_group(rows,chart,chartPath,names,scope,expectedSize)
for k = 1:numel(names)
    data = assert_signal(chart,names{k},scope,expectedSize);
    [unit,direction] = semantics(names{k},scope);
    connected = connected_block(chartPath,data,scope);
    rows(end+1,:) = {names{k},scope,expectedSize,unit,direction,connected,'PASS'}; %#ok<AGROW>
end
end

function data = assert_signal(chart,name,scope,expectedSize)
data = find(chart,'-isa','Stateflow.Data','Name',name);
assert(numel(data) == 1,'Expected one chart datum named %s.',name);
assert(strcmp(data.Scope,scope),'%s scope is %s, expected %s.', ...
    name,data.Scope,scope);
actual = regexprep(data.Props.Array.Size,'\s+','');
expected = regexprep(expectedSize,'\s+','');
assert(strcmp(actual,expected),'%s size is %s, expected %s.', ...
    name,data.Props.Array.Size,expectedSize);
end

function block = connected_block(chartPath,data,scope)
ports = get_param(chartPath,'PortHandles');
portNumber = data.Port;
if strcmp(scope,'Input')
    portHandle = ports.Inport(portNumber);
    line = get_param(portHandle,'Line');
    if line < 0
        block = '<unconnected>';
        return;
    end
    handle = get_param(line,'SrcBlockHandle');
else
    portHandle = ports.Outport(portNumber);
    line = get_param(portHandle,'Line');
    if line < 0
        block = '<unconnected>';
        return;
    end
    handle = get_param(line,'DstBlockHandle');
    handle = handle(handle > 0);
    if isempty(handle)
        block = '<unconnected>';
        return;
    end
    handle = handle(1);
end
block = getfullname(handle);
end

function [unit,direction] = semantics(name,scope)
unit = '1';
direction = 'controller interface';
if strcmp(name,'t')
    unit = 's'; direction = 'simulation time';
elseif any(strcmp(name,{'iAP','iAL','iBP','iBL','iCP','iCL'}))
    unit = 'A'; direction = 'positive top-to-bottom by model contract';
elseif strcmp(name,'ILoad')
    unit = 'A'; direction = 'positive from LVdc bus into CPL sensor';
elseif strcmp(name,'IdcL')
    unit = 'A'; direction = 'DAB transfer-inductor sensor orientation';
elseif strcmp(name,'Iabc')
    unit = 'A'; direction = 'three-phase current sensor orientation';
elseif startsWith(name,'V')
    unit = 'V'; direction = 'measured polarity follows model sensor orientation';
elseif startsWith(name,'PWM')
    direction = 'FBSM switch command; 1=gate on';
elseif startsWith(name,'DABPWM')
    direction = '24-module DAB bridge group command; 1=gate on';
elseif strcmp(name,'DBG')
    direction = 'diagnostic channels';
end
if strcmp(scope,'Output') && startsWith(name,'PWM')
    direction = mmc_switch_mapping(name);
end
end

function mapping = mmc_switch_mapping(name)
phase = name(4);
armCode = name(5);
switchIndex = str2double(name(end));
if armCode == 'P'
    arm = 'upper arm';
else
    arm = 'lower arm';
end
positions = {'left-top','right-top','left-bottom','right-bottom'};
mapping = sprintf('phase %s %s %s switch',phase,arm,positions{switchIndex});
end
