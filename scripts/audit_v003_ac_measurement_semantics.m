function audit = audit_v003_ac_measurement_semantics()
%AUDIT_V003_AC_MEASUREMENT_SEMANTICS Record get_param evidence for Vabc.

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
modelName = 'TFFMMC_fullMMC_ISOPDAB_v003_phase01_baseline';
modelFile = fullfile(repoRoot,'models',[modelName '.slx']);
controllerFile = fullfile(repoRoot,'controllers', ...
    'MPC_PR_DAB_Controller_v003_phase01_v002_baseline.m');
manifestDir = fullfile(repoRoot,'results','physical_baseline_v003','manifests');
manifestFile = fullfile(manifestDir,'ac_measurement_semantics.json');
if ~exist(manifestDir,'dir')
    mkdir(manifestDir);
end

load_system(modelFile);
cleanup = onCleanup(@() close_system(modelName,0)); %#ok<NASGU>
sourceBlock = find_single(modelName,'MaskType','Three-Phase Source');
viBlock = find_single(modelName,'MaskType','Three-Phase VI Measurement');
powerBlock = find_single(modelName,'MaskType','Power Measurement (Three-Phase)');
controllerBlock = find_single(modelName,'Name','MPC_PR_SPS_Controller');

sourceMaskNames = get_param(sourceBlock,'MaskNames');
sourceMaskPrompts = get_param(sourceBlock,'MaskPrompts');
voltagePrompt = sourceMaskPrompts{strcmp(sourceMaskNames,'Voltage')};

source = struct();
source.block_path = sourceBlock;
source.mask_type = get_param(sourceBlock,'MaskType');
source.source_type = source.mask_type;
source.source_type_parameter_exposed = isfield( ...
    get_param(sourceBlock,'DialogParameters'),'SourceType');
source.Voltage = get_param(sourceBlock,'Voltage');
source.Voltage_numeric_Vrms = str2double(source.Voltage);
source.Voltage_prompt = voltagePrompt;
source.Voltage_semantics = 'phase-to-phase RMS';
source.InternalConnection = get_param(sourceBlock,'InternalConnection');
source.Frequency = get_param(sourceBlock,'Frequency');

measurement = struct();
measurement.block_path = viBlock;
measurement.VoltageMeasurement = get_param(viBlock,'VoltageMeasurement');
measurement.CurrentMeasurement = get_param(viBlock,'CurrentMeasurement');
measurement.LabelV = get_param(viBlock,'LabelV');
measurement.LabelI = get_param(viBlock,'LabelI');
measurement.output_order = {'Vab','Vbc','Vca'};

powerMeasurement = struct();
powerMeasurement.block_path = powerBlock;
powerMeasurement.mask_type = get_param(powerBlock,'MaskType');
powerMeasurement.F = get_param(powerBlock,'F');
powerMeasurement.K = get_param(powerBlock,'K');
powerMeasurement.Seq = get_param(powerBlock,'Seq');
powerMeasurement.Ts = get_param(powerBlock,'Ts');

rt = sfroot;
chart = find(rt,'-isa','Stateflow.EMChart','Path',controllerBlock);
assert(numel(chart) == 1,'V003:ACAudit:ControllerChart', ...
    'Expected one controller MATLAB Function chart.');
controllerText = chart.Script;
controller = struct();
controller.block_path = controllerBlock;
controller.source_file = controllerFile;
controller.source_sha256 = v003_sha256_file(controllerFile);
controller.assigns_raw_vabc_directly = all([ ...
    contains(controllerText,'ea = vabcMeas(1);'), ...
    contains(controllerText,'eb = vabcMeas(2);'), ...
    contains(controllerText,'ec = vabcMeas(3);')]);
controller.uses_assigned_values_for_power = contains(controllerText, ...
    'pGridMeasuredRaw = ea*iA + eb*iB + ec*iC;');
controller.uses_assigned_values_for_current_reference = contains( ...
    controllerText,'current_ref_abc(ea,eb,ec,pGridToMmc,Imax)');

audit = struct();
audit.schema = 'v003_ac_measurement_semantics_v1';
audit.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
audit.model_file = modelFile;
audit.model_sha256 = v003_sha256_file(modelFile);
audit.source = source;
audit.measurement = measurement;
audit.power_measurement = powerMeasurement;
audit.controller = controller;
audit.Vabc_true_semantics = '[Vab,Vbc,Vca] instantaneous volts';
audit.controller_legacy_assumption = '[Va,Vb,Vc] phase-to-neutral volts';
audit.semantic_mismatch_confirmed = strcmp(measurement.VoltageMeasurement, ...
    'phase-to-phase') && controller.assigns_raw_vabc_directly && ...
    controller.uses_assigned_values_for_power && ...
    controller.uses_assigned_values_for_current_reference;

assert(strcmp(source.InternalConnection,'Y'), ...
    'V003:ACAudit:SourceConnection','Expected a Y-connected source.');
assert(abs(source.Voltage_numeric_Vrms-10000.0) < 1.0e-9, ...
    'V003:ACAudit:SourceVoltage','Expected a 10 kV source.');
assert(contains(lower(voltagePrompt),'phase-to-phase'), ...
    'V003:ACAudit:SourceVoltageSemantics', ...
    'Source Voltage mask prompt is not phase-to-phase RMS.');
assert(strcmp(measurement.VoltageMeasurement,'phase-to-phase'), ...
    'V003:ACAudit:VoltageMode','V-I measurement is not phase-to-phase.');
assert(strcmp(measurement.LabelV,'Vabc') && strcmp(measurement.LabelI,'Iabc'), ...
    'V003:ACAudit:Labels','Unexpected V/I measurement labels.');
assert(audit.semantic_mismatch_confirmed, ...
    'V003:ACAudit:LegacyUse','Legacy controller mismatch was not reproduced.');

write_json(manifestFile,audit);
fprintf('Vabc semantics: %s\n',audit.Vabc_true_semantics);
fprintf('VoltageMeasurement: %s\n',measurement.VoltageMeasurement);
fprintf('Source Voltage: %.3f V (%s)\n',source.Voltage_numeric_Vrms,voltagePrompt);
fprintf('Legacy controller mismatch confirmed: %d\n',audit.semantic_mismatch_confirmed);
fprintf('Manifest: %s\n',manifestFile);
end

function block = find_single(modelName,varargin)
blocks = find_system(modelName,'SearchDepth',1,varargin{:});
assert(numel(blocks) == 1,'V003:ACAudit:BlockCount', ...
    'Expected one matching block, found %d.',numel(blocks));
block = blocks{1};
end

function write_json(fileName,value)
fid = fopen(fileName,'wt');
if fid < 0
    error('V003:ACAudit:Write','Cannot write %s.',fileName);
end
cleanup = onCleanup(@() fclose(fid)); %#ok<NASGU>
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
end
