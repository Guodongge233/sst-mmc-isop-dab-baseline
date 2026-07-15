function info = ensure_v003_dab_secondary_measurements(modelName)
%ENSURE_V003_DAB_SECONDARY_MEASUREMENTS Add ideal DAB secondary sensors.

sst = [modelName '/Solid-state Transformer'];
aggregate = [sst '/DAB1'];
sensorName = 'Secondary Current Measurement';
outputName = 'Isec';
primaryVoltageName = 'Primary Bridge Voltage Measurement';
secondaryVoltageName = 'Secondary Bridge Voltage Measurement';
primaryVoltageOutputName = 'VbridgePri';
secondaryVoltageOutputName = 'VbridgeSec';
primaryDcSensorName = 'Primary DC Current Measurement';
secondaryDcSensorName = 'Secondary DC Current Measurement';
primaryDcOutputName = 'IpriDc';
secondaryDcOutputName = 'IsecDc';
physicalMultimeterSplitName = 'DAB Physical Multimeter Split';

for moduleIndex = 1:24
    module = [aggregate '/DAB' num2str(moduleIndex)];
    % Keep the public parameter contract unambiguous: C1 is the DAB
    % primary capacitor and C2 is each parallel LV output capacitor.
    primaryCapacitor = [module '/Series RLC Branch2'];
    lvCapacitor = [module '/Series RLC Branch1'];
    if ~strcmp(get_param(primaryCapacitor,'Capacitance'),'C1')
        set_param(primaryCapacitor,'Capacitance','C1');
    end
    if ~strcmp(get_param(lvCapacitor,'Capacitance'),'C2')
        set_param(lvCapacitor,'Capacitance','C2');
    end
    if ~strcmp(get_param(lvCapacitor,'Measurements'),'Branch current')
        set_param(lvCapacitor,'Measurements','Branch current');
    end
    transformer = [module '/Linear Transformer'];
    if ~strcmp(get_param(transformer,'Measurements'),'Magnetization current')
        set_param(transformer,'Measurements','Magnetization current');
    end
    sourceSensor = [module '/Current Measurement'];
    sensor = [module '/' sensorName];
    if getSimulinkBlockHandle(sensor) < 0
        transformerPorts = get_param(transformer,'PortHandles');
        transformerConnectivity = get_param(transformer,'PortConnectivity');
        bridgePort = transformerConnectivity(3).DstPort(1);
        transformerLine = get_param(transformerPorts.RConn(1),'Line');
        transformerPosition = get_param(transformer,'Position');
        sensorPosition = transformerPosition+[160 80 160 80];
        add_block(sourceSensor,sensor,'Position',sensorPosition);
        sensorPorts = get_param(sensor,'PortHandles');
        delete_line(transformerLine);
        add_line(module,transformerPorts.RConn(1),sensorPorts.LConn, ...
            'autorouting','on');
        add_line(module,sensorPorts.RConn,bridgePort,'autorouting','on');
    end

    moduleOutput = [module '/' outputName];
    if getSimulinkBlockHandle(moduleOutput) < 0
        currentOutput = [module '/IL'];
        outputPosition = get_param(currentOutput,'Position')+[0 60 0 60];
        add_block(currentOutput,moduleOutput,'Port','5', ...
            'Position',outputPosition);
    end
    sensorPorts = get_param(sensor,'PortHandles');
    outputPorts = get_param(moduleOutput,'PortHandles');
    ensure_signal_connection(module,sensorPorts.Outport,outputPorts.Inport);

    sourceVoltage = [module '/Voltage Measurement'];
    sourceVoltagePosition = get_param(sourceVoltage,'Position');
    primaryVoltage = [module '/' primaryVoltageName];
    if getSimulinkBlockHandle(primaryVoltage) < 0
        add_block(sourceVoltage,primaryVoltage, ...
            'Position',sourceVoltagePosition+[170 100 170 100]);
    end
    secondaryVoltage = [module '/' secondaryVoltageName];
    if getSimulinkBlockHandle(secondaryVoltage) < 0
        add_block(sourceVoltage,secondaryVoltage, ...
            'Position',sourceVoltagePosition+[170 160 170 160]);
    end

    currentPorts = get_param([module '/Current Measurement'],'PortHandles');
    transformerPorts = get_param([module '/Linear Transformer'],'PortHandles');
    primaryVoltagePorts = get_param(primaryVoltage,'PortHandles');
    secondaryVoltagePorts = get_param(secondaryVoltage,'PortHandles');
    ensure_physical_connection(module,currentPorts.LConn, ...
        primaryVoltagePorts.LConn(1));
    ensure_physical_connection(module,transformerPorts.LConn(2), ...
        primaryVoltagePorts.LConn(2));
    ensure_physical_connection(module,sensorPorts.RConn, ...
        secondaryVoltagePorts.LConn(1));
    ensure_physical_connection(module,transformerPorts.RConn(2), ...
        secondaryVoltagePorts.LConn(2));

    primaryVoltageOutput = [module '/' primaryVoltageOutputName];
    if getSimulinkBlockHandle(primaryVoltageOutput) < 0
        outputPosition = get_param(moduleOutput,'Position')+[0 60 0 60];
        add_block(moduleOutput,primaryVoltageOutput,'Port','6', ...
            'Position',outputPosition);
    end
    secondaryVoltageOutput = [module '/' secondaryVoltageOutputName];
    if getSimulinkBlockHandle(secondaryVoltageOutput) < 0
        outputPosition = get_param(primaryVoltageOutput,'Position')+[0 60 0 60];
        add_block(moduleOutput,secondaryVoltageOutput,'Port','7', ...
            'Position',outputPosition);
    end
    primaryVoltageOutputPorts = get_param(primaryVoltageOutput,'PortHandles');
    secondaryVoltageOutputPorts = get_param(secondaryVoltageOutput,'PortHandles');
    ensure_signal_connection(module,primaryVoltagePorts.Outport, ...
        primaryVoltageOutputPorts.Inport);
    ensure_signal_connection(module,secondaryVoltagePorts.Outport, ...
        secondaryVoltageOutputPorts.Inport);

    [primaryDcSensor,secondaryDcSensor] = ensure_dc_current_sensors( ...
        module,sourceSensor,primaryDcSensorName,secondaryDcSensorName);
    primaryDcOutput = ensure_module_output(module,moduleOutput, ...
        primaryDcOutputName,'8',8);
    secondaryDcOutput = ensure_module_output(module,moduleOutput, ...
        secondaryDcOutputName,'9',9);
    primaryDcSensorPorts = get_param(primaryDcSensor,'PortHandles');
    secondaryDcSensorPorts = get_param(secondaryDcSensor,'PortHandles');
    primaryDcOutputPorts = get_param(primaryDcOutput,'PortHandles');
    secondaryDcOutputPorts = get_param(secondaryDcOutput,'PortHandles');
    ensure_signal_connection(module,primaryDcSensorPorts.Outport, ...
        primaryDcOutputPorts.Inport);
    ensure_signal_connection(module,secondaryDcSensorPorts.Outport, ...
        secondaryDcOutputPorts.Inport);

    sensorConnectivity = get_param(sensor,'PortConnectivity');
    assert(numel(sensorConnectivity(2).DstBlock) == 1 && ...
        strcmp(get_param(sensorConnectivity(2).DstBlock,'Name'), ...
        'Linear Transformer'), ...
        'V003:DABSecondary:PrimarySide', ...
        'Secondary sensor %d is not connected to the transformer.', ...
        moduleIndex);
    assert(numel(sensorConnectivity(3).DstBlock) >= 2, ...
        'V003:DABSecondary:BridgeSide', ...
        'Secondary sensor %d does not feed both bridge legs.',moduleIndex);
end

mux = [aggregate '/MuxIsec'];
if getSimulinkBlockHandle(mux) < 0
    sourceMux = [aggregate '/Mux3'];
    muxPosition = get_param(sourceMux,'Position')+[120 0 120 0];
    add_block(sourceMux,mux,'Inputs','24','Position',muxPosition);
end
aggregateOutput = [aggregate '/' outputName];
if getSimulinkBlockHandle(aggregateOutput) < 0
    sourceOutput = [aggregate '/Vdc'];
    outputPosition = get_param(sourceOutput,'Position')+[0 60 0 60];
    add_block(sourceOutput,aggregateOutput,'Port','5', ...
        'Position',outputPosition);
end
muxPorts = get_param(mux,'PortHandles');
for moduleIndex = 1:24
    module = [aggregate '/DAB' num2str(moduleIndex)];
    modulePorts = get_param(module,'PortHandles');
    ensure_signal_connection(aggregate,modulePorts.Outport(5), ...
        muxPorts.Inport(moduleIndex));
end
aggregateOutputPorts = get_param(aggregateOutput,'PortHandles');
ensure_signal_connection(aggregate,muxPorts.Outport, ...
    aggregateOutputPorts.Inport);

[primaryVoltageMux,primaryVoltageAggregateOutput] = ...
    ensure_aggregate_vector(aggregate,'MuxVbridgePri', ...
    primaryVoltageOutputName,'6',6,24);
[secondaryVoltageMux,secondaryVoltageAggregateOutput] = ...
    ensure_aggregate_vector(aggregate,'MuxVbridgeSec', ...
    secondaryVoltageOutputName,'7',7,24);
[primaryDcMux,primaryDcAggregateOutput] = ...
    ensure_aggregate_vector(aggregate,'MuxIpriDc', ...
    primaryDcOutputName,'8',8,24);
[secondaryDcMux,secondaryDcAggregateOutput] = ...
    ensure_aggregate_vector(aggregate,'MuxIsecDc', ...
    secondaryDcOutputName,'9',9,24);

sstOutput = [sst '/IdcSec'];
if getSimulinkBlockHandle(sstOutput) < 0
    sourceOutput = [sst '/IdcL'];
    outputPosition = get_param(sourceOutput,'Position')+[0 50 0 50];
    add_block(sourceOutput,sstOutput,'Port','17','Position',outputPosition);
end
aggregatePorts = get_param(aggregate,'PortHandles');
sstOutputPorts = get_param(sstOutput,'PortHandles');
ensure_signal_connection(sst,aggregatePorts.Outport(5), ...
    sstOutputPorts.Inport);

primarySstOutput = ensure_sst_output(sst,'VbridgePri','18',18);
secondarySstOutput = ensure_sst_output(sst,'VbridgeSec','19',19);
primaryDcSstOutput = ensure_sst_output(sst,'IpriDc','20',20);
secondaryDcSstOutput = ensure_sst_output(sst,'IsecDc','21',21);
aggregatePorts = get_param(aggregate,'PortHandles');
primarySstOutputPorts = get_param(primarySstOutput,'PortHandles');
secondarySstOutputPorts = get_param(secondarySstOutput,'PortHandles');
primaryDcSstOutputPorts = get_param(primaryDcSstOutput,'PortHandles');
secondaryDcSstOutputPorts = get_param(secondaryDcSstOutput,'PortHandles');
ensure_signal_connection(sst,aggregatePorts.Outport(6), ...
    primarySstOutputPorts.Inport);
ensure_signal_connection(sst,aggregatePorts.Outport(7), ...
    secondarySstOutputPorts.Inport);
ensure_signal_connection(sst,aggregatePorts.Outport(8), ...
    primaryDcSstOutputPorts.Inport);
ensure_signal_connection(sst,aggregatePorts.Outport(9), ...
    secondaryDcSstOutputPorts.Inport);

[magnetizingMultimeter,magnetizingSelection,lvCapSelection] = ...
    ensure_magnetizing_multimeter(modelName,aggregate,24);
[magnetizingSignalPort,lvCapCurrentSignalPort,physicalSelection] = ...
    ensure_physical_multimeter_split(modelName,magnetizingMultimeter,24, ...
    magnetizingSelection,lvCapSelection,physicalMultimeterSplitName);

controller = [modelName '/MPC_PR_SPS_Controller'];
sstPorts = get_param(sst,'PortHandles');
controllerPorts = get_param(controller,'PortHandles');
assert(numel(controllerPorts.Inport) >= 26, ...
    'V003:DABSecondary:ControllerPort', ...
    'Controller physical DAB measurement inputs have not been created.');
ensure_signal_connection(modelName,sstPorts.Outport(17), ...
    controllerPorts.Inport(21));
ensure_signal_connection(modelName,sstPorts.Outport(18), ...
    controllerPorts.Inport(22));
ensure_signal_connection(modelName,sstPorts.Outport(19), ...
    controllerPorts.Inport(23));
ensure_signal_connection(modelName,magnetizingSignalPort, ...
    controllerPorts.Inport(24));
ensure_signal_connection(modelName,sstPorts.Outport(20), ...
    controllerPorts.Inport(25));
ensure_signal_connection(modelName,sstPorts.Outport(21), ...
    controllerPorts.Inport(26));

logBlocks = find_system(modelName,'SearchDepth',1,'BlockType', ...
    'ToWorkspace','VariableName','log_IdcSec');
if isempty(logBlocks)
    sourceLogs = find_system(modelName,'SearchDepth',1,'BlockType', ...
        'ToWorkspace','VariableName','log_IdcL');
    assert(numel(sourceLogs) == 1,'V003:DABSecondary:IdcLog', ...
        'Expected one existing IdcL log block.');
    sourcePosition = get_param(sourceLogs{1},'Position');
    logBlock = [modelName '/log_IdcSec_v003'];
    add_block(sourceLogs{1},logBlock,'VariableName','log_IdcSec', ...
        'Position',sourcePosition+[0 55 0 55]);
else
    assert(numel(logBlocks) == 1,'V003:DABSecondary:LogCount', ...
        'Expected one IdcSec log block.');
    logBlock = logBlocks{1};
end
logPorts = get_param(logBlock,'PortHandles');
ensure_signal_connection(modelName,sstPorts.Outport(17),logPorts.Inport);

ensure_root_log(modelName,'log_VbridgePri',sstPorts.Outport(18),[0 110 0 110]);
ensure_root_log(modelName,'log_VbridgeSec',sstPorts.Outport(19),[0 165 0 165]);
ensure_root_log(modelName,'log_ImagDab',magnetizingSignalPort,[0 220 0 220]);
ensure_root_log(modelName,'log_IpriDcDab',sstPorts.Outport(20),[0 275 0 275]);
ensure_root_log(modelName,'log_IsecDcDab',sstPorts.Outport(21),[0 330 0 330]);
ensure_root_log(modelName,'log_IclvDab',lvCapCurrentSignalPort, ...
    [0 385 0 385]);

info = struct('module_sensor_count',24,'module_output_width',24, ...
    'sst_output_port',17,'controller_input_port',21, ...
    'log_variable','log_IdcSec', ...
    'primary_voltage_sensor_count',24, ...
    'secondary_voltage_sensor_count',24, ...
    'primary_voltage_mux',primaryVoltageMux, ...
    'secondary_voltage_mux',secondaryVoltageMux, ...
    'primary_voltage_output',primaryVoltageAggregateOutput, ...
    'secondary_voltage_output',secondaryVoltageAggregateOutput);
info.magnetizing_current_sensor_count = 24;
info.magnetizing_current_multimeter = magnetizingMultimeter;
info.magnetizing_current_selection = magnetizingSelection;
info.primary_dc_sensor_count = 24;
info.secondary_dc_sensor_count = 24;
info.primary_dc_mux = primaryDcMux;
info.secondary_dc_mux = secondaryDcMux;
info.primary_dc_output = primaryDcAggregateOutput;
info.secondary_dc_output = secondaryDcAggregateOutput;
info.lv_capacitor_count = 24;
info.lv_capacitor_parameter = 'C2';
info.lv_capacitor_current_selection = lvCapSelection;
info.primary_capacitor_parameter = 'C1';
info.physical_multimeter_split = [modelName '/' physicalMultimeterSplitName];
info.physical_multimeter_selection = physicalSelection;
end

function [primarySensor,secondarySensor] = ensure_dc_current_sensors( ...
    module,sourceSensor,primaryName,secondaryName)
primarySensor = [module '/' primaryName];
secondarySensor = [module '/' secondaryName];
devices = find_system(module,'SearchDepth',1,'MaskType','IGBT/Diode');
assert(numel(devices) == 8,'V003:DABMeasurement:BridgeDevices', ...
    'Expected eight bridge devices in %s.',module);
deviceNames = cellfun(@(block)get_param(block,'Name'),devices, ...
    'UniformOutput',false);
primaryDevices = bridge_device_ports(devices,deviceNames, ...
    {'IGBT/Diode','IGBT/Diode1'});
secondaryDevices = bridge_device_ports(devices,deviceNames, ...
    {'IGBT/Diode4','IGBT/Diode5'});

if getSimulinkBlockHandle(primarySensor) < 0
    add_block(sourceSensor,primarySensor,'Position',[220 40 260 80]);
    sensorPorts = get_param(primarySensor,'PortHandles');
    sourcePorts = get_param([module '/V+'],'PortHandles');
    insert_dc_sensor(module,sourcePorts.RConn,sensorPorts, ...
        primaryDevices,true);
end
if getSimulinkBlockHandle(secondarySensor) < 0
    add_block(sourceSensor,secondarySensor,'Position',[220 480 260 520]);
    sensorPorts = get_param(secondarySensor,'PortHandles');
    sourcePorts = get_param([module '/Vo+'],'PortHandles');
    insert_dc_sensor(module,sourcePorts.RConn,sensorPorts, ...
        secondaryDevices,false);
end

primaryPorts = get_param(primarySensor,'PortHandles');
secondaryPorts = get_param(secondarySensor,'PortHandles');
assert(get_param(primaryPorts.LConn,'Line') >= 0 && ...
    get_param(primaryPorts.RConn,'Line') >= 0, ...
    'V003:DABMeasurement:PrimaryDcConnection', ...
    'Primary DC sensor is not connected in %s.',module);
assert(get_param(secondaryPorts.LConn,'Line') >= 0 && ...
    get_param(secondaryPorts.RConn,'Line') >= 0, ...
    'V003:DABMeasurement:SecondaryDcConnection', ...
    'Secondary DC sensor is not connected in %s.',module);
end

function ports = bridge_device_ports(devices,deviceNames,targetNames)
ports = zeros(1,numel(targetNames));
for k = 1:numel(targetNames)
    match = find(strcmp(deviceNames,targetNames{k}));
    assert(numel(match) == 1,'V003:DABMeasurement:DeviceName', ...
        'Expected one bridge device named %s.',targetNames{k});
    handles = get_param(devices{match},'PortHandles');
    ports(k) = handles.LConn;
end
end

function insert_dc_sensor(scope,sourcePort,sensorPorts,bridgePorts, ...
    sourceToBridge)
% Remove leaf branches first. Deleting a physical-network trunk can
% invalidate sibling line handles, so re-read each handle immediately.
for k = numel(bridgePorts):-1:1
    lineHandle = get_param(bridgePorts(k),'Line');
    assert(lineHandle >= 0,'V003:DABMeasurement:BridgeLine', ...
        'A bridge positive-terminal line is missing in %s.',scope);
    delete_line(lineHandle);
end
if sourceToBridge
    sourceSensorPort = sensorPorts.LConn;
    bridgeSensorPort = sensorPorts.RConn;
else
    sourceSensorPort = sensorPorts.RConn;
    bridgeSensorPort = sensorPorts.LConn;
end
add_line(scope,sourcePort,sourceSensorPort,'autorouting','on');
for k = 1:numel(bridgePorts)
    add_line(scope,bridgeSensorPort,bridgePorts(k),'autorouting','on');
end
end

function output = ensure_module_output(module,sourceOutput,name,portNumber, ...
    verticalIndex)
output = [module '/' name];
if getSimulinkBlockHandle(output) < 0
    outputPosition = get_param(sourceOutput,'Position')+ ...
        [0 60*(verticalIndex-5) 0 60*(verticalIndex-5)];
    add_block(sourceOutput,output,'Port',portNumber,'Position',outputPosition);
end
end

function [multimeter,excitationSelection,lvCapSelection] = ...
    ensure_magnetizing_multimeter(modelName,aggregate,moduleCount)
% Linear Transformer measurements are exposed through an SPS Multimeter,
% not through a Simulink Outport on the transformer block.
transformers = find_system(aggregate,'LookUnderMasks','all', ...
    'FollowLinks','on','MaskType','Linear Transformer');
assert(numel(transformers) == moduleCount, ...
    'V003:DABMeasurement:TransformerCount', ...
    'Expected %d DAB linear transformers.',moduleCount);

lexicalIndexByModule = zeros(1,moduleCount);
for listIndex = 1:numel(transformers)
    parentName = get_param(get_param(transformers{listIndex},'Parent'),'Name');
    token = regexp(parentName,'^DAB([0-9]+)$','tokens','once');
    assert(~isempty(token),'V003:DABMeasurement:ModuleName', ...
        'Cannot infer the module number from %s.',parentName);
    moduleIndex = str2double(token{1});
    assert(moduleIndex >= 1 && moduleIndex <= moduleCount, ...
        'V003:DABMeasurement:ModuleIndex', ...
        'Invalid DAB module number %d.',moduleIndex);
    lexicalIndexByModule(moduleIndex) = listIndex;
end

assert(all(lexicalIndexByModule > 0), ...
    'V003:DABMeasurement:SelectionCoverage', ...
    'The multimeter selection does not cover all DAB modules.');

% SPS indexes Multimeter selections in its global mesurexmeter table, not
% by transformer block number. With the measurement contract above, that
% table contains the 24 C2 branch currents first, followed by the three
% transformer entries Iexc/Imag/Flux for each transformer in lexical block
% order. Select Iexc explicitly and reorder both groups to DAB1..DAB24.
lvCapSelection = lexicalIndexByModule;
excitationSelection = moduleCount+1+3*(lexicalIndexByModule-1);

multimeter = [modelName '/DAB Magnetizing Current Multimeter'];
if getSimulinkBlockHandle(multimeter) < 0
    load_system('sps_lib');
    add_block('sps_lib/Sensors and Measurements/Multimeter',multimeter, ...
        'Position',[1820 1120 1880 1150]);
end
% Updating the Multimeter dialog invokes a full SPS netlist build. During
% controller synchronization the chart parameters intentionally are not in
% the base workspace yet, so configure the hidden selection contract
% directly and let normal simulation initialization validate it.
combinedSelection = [excitationSelection lvCapSelection];
availableMeasurementCount = moduleCount+3*moduleCount;
set_param(multimeter,'L',num2str(availableMeasurementCount), ...
    'sel',mat2str(combinedSelection), ...
    'yselected','{}','Gain',mat2str(ones(1,2*moduleCount)), ...
    'OutputType','Complex','PlotAtSimulationStop','off', ...
    'PhasorSimulation','off');
end

function [magnetizingPort,lvCapCurrentPort,combinedSelection] = ...
    ensure_physical_multimeter_split(modelName,multimeter,moduleCount, ...
    excitationSelection,lvCapSelection,splitName)
legacyCapMultimeter = [modelName '/DAB LV Capacitor Current Multimeter'];
if getSimulinkBlockHandle(legacyCapMultimeter) >= 0
    delete_block(legacyCapMultimeter);
end

combinedSelection = [excitationSelection lvCapSelection];
availableMeasurementCount = moduleCount+3*moduleCount;
set_param(multimeter,'L',num2str(availableMeasurementCount), ...
    'sel',mat2str(combinedSelection), ...
    'yselected','{}','Gain',mat2str(ones(1,2*moduleCount)), ...
    'OutputType','Complex','PlotAtSimulationStop','off', ...
    'PhasorSimulation','off');

splitter = [modelName '/' splitName];
if getSimulinkBlockHandle(splitter) < 0
    add_block('simulink/Signal Routing/Demux',splitter, ...
        'Outputs',mat2str([moduleCount moduleCount]), ...
        'Position',[1920 1120 1925 1210]);
else
    set_param(splitter,'Outputs',mat2str([moduleCount moduleCount]));
end
multimeterPorts = get_param(multimeter,'PortHandles');
splitterPorts = get_param(splitter,'PortHandles');
existingLine = get_param(multimeterPorts.Outport,'Line');
if existingLine >= 0
    actualDestination = get_param(existingLine,'DstPortHandle');
    if ~any(actualDestination == splitterPorts.Inport)
        delete_line(existingLine);
    end
end
ensure_signal_connection(modelName,multimeterPorts.Outport, ...
    splitterPorts.Inport);
magnetizingPort = splitterPorts.Outport(1);
lvCapCurrentPort = splitterPorts.Outport(2);
end

function [mux,aggregateOutput] = ensure_aggregate_vector(aggregate,muxName, ...
    outputName,portNumber,sourcePortNumber,moduleCount)
mux = [aggregate '/' muxName];
if getSimulinkBlockHandle(mux) < 0
    sourceMux = [aggregate '/Mux3'];
    muxPosition = get_param(sourceMux,'Position')+ ...
        [120 60*sourcePortNumber 120 60*sourcePortNumber];
    add_block(sourceMux,mux,'Inputs',num2str(moduleCount), ...
        'Position',muxPosition);
end
aggregateOutput = [aggregate '/' outputName];
if getSimulinkBlockHandle(aggregateOutput) < 0
    sourceOutput = [aggregate '/Vdc'];
    outputPosition = get_param(sourceOutput,'Position')+ ...
        [0 60*sourcePortNumber 0 60*sourcePortNumber];
    add_block(sourceOutput,aggregateOutput,'Port',portNumber, ...
        'Position',outputPosition);
end
muxPorts = get_param(mux,'PortHandles');
for moduleIndex = 1:moduleCount
    module = [aggregate '/DAB' num2str(moduleIndex)];
    modulePorts = get_param(module,'PortHandles');
    ensure_signal_connection(aggregate,modulePorts.Outport(sourcePortNumber), ...
        muxPorts.Inport(moduleIndex));
end
aggregateOutputPorts = get_param(aggregateOutput,'PortHandles');
ensure_signal_connection(aggregate,muxPorts.Outport, ...
    aggregateOutputPorts.Inport);
end

function output = ensure_sst_output(sst,name,portNumber,verticalIndex)
output = [sst '/' name];
if getSimulinkBlockHandle(output) < 0
    sourceOutput = [sst '/IdcL'];
    outputPosition = get_param(sourceOutput,'Position')+ ...
        [0 50*(verticalIndex-16) 0 50*(verticalIndex-16)];
    add_block(sourceOutput,output,'Port',portNumber,'Position',outputPosition);
end
end

function ensure_root_log(modelName,variableName,sourcePort,positionOffset)
logBlocks = find_system(modelName,'SearchDepth',1,'BlockType', ...
    'ToWorkspace','VariableName',variableName);
if isempty(logBlocks)
    sourceLogs = find_system(modelName,'SearchDepth',1,'BlockType', ...
        'ToWorkspace','VariableName','log_IdcL');
    assert(numel(sourceLogs) == 1,'V003:DABMeasurement:IdcLog', ...
        'Expected one existing IdcL log block.');
    sourcePosition = get_param(sourceLogs{1},'Position');
    logBlock = [modelName '/' variableName '_v003'];
    add_block(sourceLogs{1},logBlock,'VariableName',variableName, ...
        'Position',sourcePosition+positionOffset);
else
    assert(numel(logBlocks) == 1,'V003:DABMeasurement:LogCount', ...
        'Expected one %s log block.',variableName);
    logBlock = logBlocks{1};
end
logPorts = get_param(logBlock,'PortHandles');
replace_signal_connection(modelName,sourcePort,logPorts.Inport);
end

function replace_signal_connection(scope,sourcePort,destinationPort)
line = get_param(destinationPort,'Line');
if line >= 0
    actualSource = get_param(line,'SrcPortHandle');
    if actualSource ~= sourcePort
        delete_line(line);
        line = -1;
    end
end
if line < 0
    add_line(scope,sourcePort,destinationPort,'autorouting','on');
end
end

function ensure_physical_connection(scope,networkPort,sensorPort)
line = get_param(sensorPort,'Line');
if line < 0
    add_line(scope,networkPort,sensorPort,'autorouting','on');
end
end

function ensure_signal_connection(scope,sourcePort,destinationPort)
line = get_param(destinationPort,'Line');
if line < 0
    add_line(scope,sourcePort,destinationPort,'autorouting','on');
else
    actualSource = get_param(line,'SrcPortHandle');
    assert(actualSource == sourcePort,'V003:DABSecondary:SignalSource', ...
        'Existing destination is connected to the wrong source.');
end
end
