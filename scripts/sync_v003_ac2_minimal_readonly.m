function info = sync_v003_ac2_minimal_readonly(plant)
%SYNC_V003_AC2_MINIMAL_READONLY Verify an isolated ac2 candidate.

if nargin < 1
    plant = v003_ac2_minimal_plant();
end
load_system(plant.modelFile);
cleanup = onCleanup(@() close_system(plant.modelName,0));
root = sfroot;
machine = root.find('-isa','Stateflow.Machine','Name',plant.modelName);
assert(numel(machine) == 1,'V003:Ac2Sync:Machine', ...
    'Expected one Stateflow machine.');
charts = machine.find('-isa','Stateflow.EMChart');
controllerChart = find_chart(charts,'PWMAP1','DABPWM1');
loadChart = find_chart(charts,'V003_ActualP0','V003_ActualBreakPower');

controllerText = fileread(plant.controllerFile);
loadText = fileread(plant.loadFile);
sourceHash = sha256_text(controllerText);
chartHash = sha256_text(controllerChart.Script);
loadSourceHash = sha256_text(loadText);
loadChartHash = sha256_text(loadChart.Script);
loadChartBodyHash = sha256_text(chart_body(loadChart.Script));
assert(strcmp(sourceHash,chartHash),'V003:Ac2Sync:ControllerHash', ...
    'Candidate chart differs from its frozen source.');
assert(strcmp(loadSourceHash,loadChartHash),'V003:Ac2Sync:LoadHash', ...
    'Physical load chart differs from its source.');

dbg = controllerChart.find('-isa','Stateflow.Data','Name','DBG');
expectedDbgSize = 256;
if isfield(plant,'dbgSize')
    expectedDbgSize = plant.dbgSize;
end
expectedDbgText = sprintf('[%d 1]',expectedDbgSize);
assert(numel(dbg) == 1 && strcmp(dbg.Scope,'Output') && ...
    strcmp(dbg.Props.Array.Size,expectedDbgText), ...
    'V003:Ac2Sync:Dbg', ...
    'Candidate DBG must match its isolated declared size.');
requiredParameters = {'V001_KphaseEnergy','V001_KulEnergy2w', ...
    'V001_KulDc','FF_MvdcBufferCap','FF_VoltageMpcStep', ...
    'V003_StartupInsertionStep'};
for k = 1:numel(requiredParameters)
    parameter = controllerChart.find('-isa','Stateflow.Data', ...
        'Name',requiredParameters{k});
    assert(numel(parameter) == 1 && strcmp(parameter.Scope,'Parameter'), ...
        'V003:Ac2Sync:Parameter', ...
        'Golden parameter %s is missing.',requiredParameters{k});
end

bufferBlocks = find_system(plant.modelName,'LookUnderMasks','all', ...
    'FollowLinks','on','Name','MVDC_Buffer_Capacitor');
assert(isempty(bufferBlocks),'V003:Ac2Sync:Buffer', ...
    'Dedicated MVDC capacitor must remain physically absent.');
mask = Simulink.Mask.get([plant.modelName '/Solid-state Transformer']);
assert(str2double(mask.getParameter('C1').Value) == plant.C1_F, ...
    'V003:Ac2Sync:C1','C1 must remain 720 uF per module.');
assert(str2double(mask.getParameter('C2').Value) == plant.C2_F, ...
    'V003:Ac2Sync:C2','C2 must remain 720 uF per module.');

info = struct();
info.model_sha256 = v003_sha256_file(plant.modelFile);
info.controller_file_sha256 = v003_sha256_file(plant.controllerFile);
info.controller_text_sha256 = sourceHash;
info.chart_text_sha256 = chartHash;
info.chart_text_sha256_after = chartHash;
info.load_text_sha256 = loadSourceHash;
info.load_chart_text_sha256 = loadChartHash;
info.load_chart_text_sha256_after = loadChartHash;
info.load_chart_body_sha256_after = loadChartBodyHash;
info.chart_matches_source = true;
info.load_chart_matches_source = true;
info.dbg_size = dbg.Props.Array.Size;
info.dedicated_mvdc_capacitor_present = false;
info.C1_per_module_F = plant.C1_F;
info.C2_per_module_F = plant.C2_F;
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
assert(false,'V003:Ac2Sync:Chart','Required chart was not found.');
end

function hash = sha256_text(value)
digest = java.security.MessageDigest.getInstance('SHA-256');
bytes = unicode2native(value,'UTF-8');
digest.update(typecast(bytes,'int8'));
hash = lower(reshape(dec2hex(typecast(digest.digest(),'uint8'),2).',1,[]));
end

function body = chart_body(value)
value = strrep(value,sprintf('\r\n'),sprintf('\n'));
value = strrep(value,sprintf('\r'),sprintf('\n'));
marker = strfind(value,'%#codegen');
if isempty(marker)
    firstNewline = find(value == sprintf('\n'),1,'first');
    assert(~isempty(firstNewline),'V003:Ac2Sync:FunctionBody', ...
        'MATLAB Function source must contain a function body.');
    body = value(firstNewline+1:end);
else
    body = value(marker(1):end);
end
end
