function audit = audit_v003_fbsm_module_structure(repoRoot,modelFile)
%AUDIT_V003_FBSM_MODULE_STRUCTURE Verify all six 22-cell FBSM arms.

if nargin < 1 || strlength(string(repoRoot)) == 0
    repoRoot = fileparts(fileparts(mfilename('fullpath')));
end
if nargin < 2 || strlength(string(modelFile)) == 0
    modelFile = fullfile(repoRoot,'models', ...
        'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap.slx');
end
assert(isfile(modelFile),'V003:FbsmAudit:MissingModel', ...
    'Missing model: %s',modelFile);

open_system(modelFile);
model = bdroot;
cleanup = onCleanup(@() close_model(model));
sst = find_system(model,'SearchDepth',1,'LookUnderMasks','all', ...
    'FollowLinks','on','BlockType','SubSystem', ...
    'Name','Solid-state Transformer');
assert(numel(sst) == 1,'V003:FbsmAudit:SstCount', ...
    'Expected one Solid-state Transformer block, found %d.',numel(sst));

armNames = {'AP','AL','BP','BL','CP','CL'};
pwmRootNames = {'PWMAP','PWMAL','PWMBP','PWMBL','PWMCP','PWMCL'};
moduleCount = 22;
gateRows = repmat(struct(),6*4*moduleCount,1);
moduleRows = repmat(struct(),6*moduleCount,1);
armRows = repmat(struct(),6,1);
gateRow = 0;
moduleRow = 0;

for armIndex = 1:6
    [armPath,rootDstPorts] = resolve_arm_from_pwm(sst{1}, ...
        pwmRootNames{armIndex});
    modules = find_modules(armPath,moduleCount);
    gateMap = zeros(4,moduleCount);
    for gate = 1:4
        armInport = find_system(armPath,'SearchDepth',1, ...
            'LookUnderMasks','all','FollowLinks','on', ...
            'BlockType','Inport','Name',sprintf('PWM%d',gate));
        assert(numel(armInport) == 1,'V003:FbsmAudit:ArmInport', ...
            '%s PWM%d inport count is %d.',armPath,gate,numel(armInport));
        demux = single_destination_block(armInport{1});
        assert(strcmp(get_param(demux,'BlockType'),'Demux'), ...
            'V003:FbsmAudit:DemuxType','%s PWM%d does not feed a Demux.', ...
            armPath,gate);
        demuxPorts = get_param(demux,'PortHandles');
        assert(numel(demuxPorts.Outport) == moduleCount, ...
            'V003:FbsmAudit:DemuxWidth', ...
            '%s PWM%d Demux width is %d.',armPath,gate, ...
            numel(demuxPorts.Outport));
        for channel = 1:moduleCount
            [dstBlock,dstPort] = single_line_destination( ...
                demuxPorts.Outport(channel));
            module = module_index_from_path(getfullname(dstBlock));
            gateMap(gate,channel) = module;
            gateRow = gateRow+1;
            gateRows(gateRow).arm = string(armNames{armIndex});
            gateRows(gateRow).pwm_group = gate;
            gateRows(gateRow).demux_channel = channel;
            gateRows(gateRow).destination_module = module;
            gateRows(gateRow).destination_port = dstPort;
            gateRows(gateRow).identity = double( ...
                module == channel && dstPort == gate);
        end
    end

    mux = find_system(armPath,'SearchDepth',1,'LookUnderMasks','all', ...
        'FollowLinks','on','BlockType','Mux');
    assert(numel(mux) == 1,'V003:FbsmAudit:MuxCount', ...
        '%s Vc Mux count is %d.',armPath,numel(mux));
    muxPorts = get_param(mux{1},'PortHandles');
    assert(numel(muxPorts.Inport) == moduleCount, ...
        'V003:FbsmAudit:MuxWidth','%s Vc Mux width is %d.', ...
        armPath,numel(muxPorts.Inport));
    vcMap = zeros(1,moduleCount);
    for channel = 1:moduleCount
        srcBlock = single_line_source(muxPorts.Inport(channel));
        vcMap(channel) = module_index_from_path(getfullname(srcBlock));
    end

    parameterSignatures = strings(moduleCount,1);
    gateSignatures = strings(moduleCount,1);
    physicalNeighbors = strings(moduleCount,1);
    physicalAdjacency = false(moduleCount,moduleCount);
    externalConnectionCount = zeros(moduleCount,1);
    for module = 1:moduleCount
        sm = modules{module};
        parameterSignatures(module) = module_parameter_signature(sm);
        gateSignatures(module) = module_gate_signature(sm);
        [physicalNeighbors(module),neighborModules,externalCount] = ...
            module_physical_signature(sm);
        physicalAdjacency(module,neighborModules) = true;
        externalConnectionCount(module) = externalCount;
        moduleRow = moduleRow+1;
        moduleRows(moduleRow).arm = string(armNames{armIndex});
        moduleRows(moduleRow).module = module;
        moduleRows(moduleRow).sid = string(get_param(sm,'SID'));
        moduleRows(moduleRow).capacitance = string( ...
            get_unique_child_parameter(sm,'Series RLC Branch','Capacitance'));
        moduleRows(moduleRow).initial_voltage = string( ...
            get_unique_child_parameter(sm,'Series RLC Branch','InitialVoltage'));
        moduleRows(moduleRow).igbt_ron = string( ...
            get_common_igbt_parameter(sm,'Ron'));
        moduleRows(moduleRow).igbt_rs = string( ...
            get_common_igbt_parameter(sm,'Rs'));
        moduleRows(moduleRow).igbt_cs = string( ...
            get_common_igbt_parameter(sm,'Cs'));
        moduleRows(moduleRow).parameter_signature = ...
            parameterSignatures(module);
        moduleRows(moduleRow).gate_signature = gateSignatures(module);
        moduleRows(moduleRow).physical_neighbors = ...
            physicalNeighbors(module);
        moduleRows(moduleRow).module_neighbor_count = ...
            numel(neighborModules);
        moduleRows(moduleRow).external_connection_count = externalCount;
    end

    [physicalPass,pathOrder] = validate_physical_path( ...
        physicalAdjacency,externalConnectionCount,moduleCount);

    armRows(armIndex).arm = string(armNames{armIndex});
    armRows(armIndex).arm_block = string(getfullname(armPath));
    armRows(armIndex).root_pwm_destination_ports = string( ...
        join(string(rootDstPorts),','));
    armRows(armIndex).gate_identity_ratio = mean( ...
        gateMap == repmat(1:moduleCount,4,1),'all');
    armRows(armIndex).vc_mux_identity_ratio = mean(vcMap == 1:moduleCount);
    armRows(armIndex).parameter_signature_count = ...
        numel(unique(parameterSignatures));
    armRows(armIndex).gate_signature_count = ...
        numel(unique(gateSignatures));
    armRows(armIndex).physical_signature_count = ...
        numel(unique(physicalNeighbors));
    armRows(armIndex).physical_path_pass = double(physicalPass);
    armRows(armIndex).physical_path_order = join(string(pathOrder),'-');
end

audit.arm = struct2table(armRows);
audit.gate = struct2table(gateRows);
audit.module = struct2table(moduleRows);
outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'no_mvdc_model_audit');
if ~exist(outDir,'dir')
    mkdir(outDir);
end
writetable(audit.arm,fullfile(outDir,'fbsm_arm_structure.csv'));
writetable(audit.gate,fullfile(outDir,'fbsm_gate_routing.csv'));
writetable(audit.module,fullfile(outDir,'fbsm_module_parameters.csv'));

assert(all(audit.arm.gate_identity_ratio == 1.0), ...
    'V003:FbsmAudit:GateRouting','At least one PWM gate route is not identity.');
assert(all(audit.arm.vc_mux_identity_ratio == 1.0), ...
    'V003:FbsmAudit:VcRouting','At least one Vc Mux route is not identity.');
assert(all(audit.arm.parameter_signature_count == 1), ...
    'V003:FbsmAudit:ModuleParameters', ...
    'At least one arm contains unequal FBSM parameters.');
assert(all(audit.arm.gate_signature_count == 1), ...
    'V003:FbsmAudit:InternalGates', ...
    'At least one arm contains unequal internal FBSM gate routing.');
assert(all(audit.arm.physical_path_pass == 1), ...
    'V003:FbsmAudit:PhysicalPath', ...
    'At least one arm is not a simple 22-module series path.');
assert(numel(unique(audit.module.parameter_signature)) == 1, ...
    'V003:FbsmAudit:CrossArmParameters', ...
    'FBSM parameters are not identical across all six arms.');

disp(audit.arm);
fprintf('FBSM structure audit: PASS\n');
fprintf('Results: %s\n',outDir);
clear cleanup;
end

function [armPath,dstPorts] = resolve_arm_from_pwm(sst,pwmRootName)
dstBlocks = strings(4,1);
dstPorts = zeros(4,1);
for gate = 1:4
    inport = find_system(sst,'SearchDepth',1,'LookUnderMasks','all', ...
        'FollowLinks','on','BlockType','Inport', ...
        'Name',sprintf('%s%d',pwmRootName,gate));
    assert(numel(inport) == 1,'V003:FbsmAudit:RootPwm', ...
        '%s%d root inport count is %d.',pwmRootName,gate,numel(inport));
    [dstBlock,dstPorts(gate)] = single_output_destination(inport{1});
    dstBlocks(gate) = string(getfullname(dstBlock));
end
assert(numel(unique(dstBlocks)) == 1,'V003:FbsmAudit:RootArmRoute', ...
    '%s gate groups do not feed one arm.',pwmRootName);
armPath = char(dstBlocks(1));
end

function modules = find_modules(armPath,moduleCount)
blocks = find_system(armPath,'SearchDepth',1,'LookUnderMasks','all', ...
    'FollowLinks','on','BlockType','SubSystem');
names = cellfun(@(block) get_param(block,'Name'),blocks, ...
    'UniformOutput',false);
blocks = blocks(~cellfun(@isempty,regexp(names,'^SM[0-9]+$','once')));
modules = cell(moduleCount,1);
for k = 1:numel(blocks)
    module = module_index_from_path(blocks{k});
    assert(module >= 1 && module <= moduleCount, ...
        'V003:FbsmAudit:ModuleIndex','Unexpected module %d.',module);
    modules{module} = blocks{k};
end
assert(all(~cellfun(@isempty,modules)),'V003:FbsmAudit:MissingModule', ...
    '%s does not contain exactly SM1..SM%d.',armPath,moduleCount);
end

function block = single_destination_block(sourceBlock)
[block,~] = single_output_destination(sourceBlock);
end

function [dstBlock,dstPort] = single_output_destination(sourceBlock)
ports = get_param(sourceBlock,'PortHandles');
assert(numel(ports.Outport) == 1,'V003:FbsmAudit:SourceOutport', ...
    '%s does not have one output.',getfullname(sourceBlock));
[dstBlock,dstPort] = single_line_destination(ports.Outport);
end

function [dstBlock,dstPort] = single_line_destination(sourcePort)
line = get_param(sourcePort,'Line');
assert(isscalar(line) && line >= 0,'V003:FbsmAudit:MissingLine', ...
    'Source port has no single line.');
dstBlockHandles = get_param(line,'DstBlockHandle');
dstPortHandles = get_param(line,'DstPortHandle');
assert(numel(dstBlockHandles) == 1,'V003:FbsmAudit:BranchedLine', ...
    'Expected one line destination, found %d.',numel(dstBlockHandles));
dstBlock = dstBlockHandles(1);
dstPort = str2double(string(get_param(dstPortHandles(1),'PortNumber')));
end

function srcBlock = single_line_source(destinationPort)
line = get_param(destinationPort,'Line');
assert(isscalar(line) && line >= 0,'V003:FbsmAudit:MissingMuxLine', ...
    'Destination port has no single line.');
srcBlock = get_param(line,'SrcBlockHandle');
assert(isscalar(srcBlock) && srcBlock >= 0, ...
    'V003:FbsmAudit:MissingMuxSource','Mux input has no source block.');
end

function module = module_index_from_path(path)
name = get_param(path,'Name');
token = regexp(name,'^SM([0-9]+)$','tokens','once');
assert(~isempty(token),'V003:FbsmAudit:ModuleName', ...
    'Expected SM<number>, got %s.',name);
module = str2double(token{1});
end

function signature = module_parameter_signature(sm)
rlc = find_system(sm,'SearchDepth',1,'LookUnderMasks','all', ...
    'FollowLinks','on','MaskType','Series RLC Branch');
igbt = find_system(sm,'SearchDepth',1,'LookUnderMasks','all', ...
    'FollowLinks','on','MaskType','IGBT/Diode');
assert(numel(rlc) == 1 && numel(igbt) == 4, ...
    'V003:FbsmAudit:ModuleContents', ...
    '%s has %d capacitors and %d IGBTs.',getfullname(sm), ...
    numel(rlc),numel(igbt));
fields = {'BranchType','Resistance','Inductance','Capacitance', ...
    'Setx0','InitialVoltage'};
parts = strings(0,1);
for k = 1:numel(fields)
    parts(end+1,1) = string(fields{k}) + "=" + ...
        string(get_param(rlc{1},fields{k})); %#ok<AGROW>
end
igbtFields = {'Ron','Rs','Cs','Measurements'};
for block = 1:numel(igbt)
    for k = 1:numel(igbtFields)
        parts(end+1,1) = "IGBT" + block + "." + ...
            string(igbtFields{k}) + "=" + ...
            string(get_param(igbt{block},igbtFields{k})); %#ok<AGROW>
    end
end
signature = join(parts,'|');
end

function signature = module_gate_signature(sm)
parts = strings(4,1);
for gate = 1:4
    inport = find_system(sm,'SearchDepth',1,'LookUnderMasks','all', ...
        'FollowLinks','on','BlockType','Inport', ...
        'Name',sprintf('PWM%d',gate));
    assert(numel(inport) == 1,'V003:FbsmAudit:SmPwm', ...
        '%s PWM%d count is %d.',getfullname(sm),gate,numel(inport));
    [dstBlock,dstPort] = single_output_destination(inport{1});
    parts(gate) = sprintf('PWM%d>%s:%d',gate, ...
        strrep(get_param(dstBlock,'Name'),'/','//'),dstPort);
end
signature = join(parts,'|');
end

function [signature,moduleNeighbors,externalCount] = ...
    module_physical_signature(sm)
connectivity = get_param(sm,'PortConnectivity');
parts = strings(0,1);
moduleNeighbors = zeros(0,1);
externalCount = 0;
for k = 1:numel(connectivity)
    type = string(connectivity(k).Type);
    if ~startsWith(type,"LConn") && ~startsWith(type,"RConn")
        continue;
    end
    connected = [connectivity(k).SrcBlock connectivity(k).DstBlock];
    connected = connected(connected >= 0);
    names = strings(numel(connected),1);
    for q = 1:numel(connected)
        names(q) = string(get_param(connected(q),'Name'));
        token = regexp(char(names(q)),'^SM([0-9]+)$','tokens','once');
        if isempty(token)
            externalCount = externalCount+1;
        else
            moduleNeighbors(end+1,1) = str2double(token{1}); %#ok<AGROW>
        end
    end
    parts(end+1,1) = type + "=" + join(sort(names),'+'); %#ok<AGROW>
end
moduleNeighbors = unique(moduleNeighbors);
signature = join(parts,'|');
end

function [pass,pathOrder] = validate_physical_path(adjacency, ...
    externalConnectionCount,moduleCount)
adjacency = adjacency | adjacency.';
degree = sum(adjacency,2);
endpoints = find(degree == 1);
pass = numel(endpoints) == 2 && sum(degree == 2) == moduleCount-2 && ...
    sum(externalConnectionCount) == 2 && ...
    all(externalConnectionCount(endpoints) == 1) && ...
    all(externalConnectionCount(degree == 2) == 0);
pathOrder = zeros(1,moduleCount);
if numel(endpoints) ~= 2
    return;
end
previous = 0;
current = endpoints(1);
for k = 1:moduleCount
    pathOrder(k) = current;
    candidates = find(adjacency(current,:));
    candidates(candidates == previous) = [];
    if k == moduleCount
        pass = pass && isempty(candidates) && current == endpoints(2);
    elseif numel(candidates) == 1
        previous = current;
        current = candidates(1);
    else
        pass = false;
        return;
    end
end
pass = pass && numel(unique(pathOrder)) == moduleCount;
end

function value = get_unique_child_parameter(sm,maskType,param)
blocks = find_system(sm,'SearchDepth',1,'LookUnderMasks','all', ...
    'FollowLinks','on','MaskType',maskType);
assert(numel(blocks) == 1,'V003:FbsmAudit:UniqueChild', ...
    '%s contains %d blocks with mask %s.',getfullname(sm), ...
    numel(blocks),maskType);
value = get_param(blocks{1},param);
end

function value = get_common_igbt_parameter(sm,param)
blocks = find_system(sm,'SearchDepth',1,'LookUnderMasks','all', ...
    'FollowLinks','on','MaskType','IGBT/Diode');
values = strings(numel(blocks),1);
for k = 1:numel(blocks)
    values(k) = string(get_param(blocks{k},param));
end
assert(numel(unique(values)) == 1,'V003:FbsmAudit:IgbtParameter', ...
    '%s contains unequal IGBT %s values.',getfullname(sm),param);
value = char(values(1));
end

function close_model(model)
if bdIsLoaded(model)
    close_system(model,0);
end
end
