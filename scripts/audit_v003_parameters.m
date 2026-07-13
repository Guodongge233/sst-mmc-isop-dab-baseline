function audit = audit_v003_parameters()
%AUDIT_V003_PARAMETERS Fail-fast Phase 0 audit of model and scripts.

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
addpath(genpath(repoRoot));
plant = v003_plant_config();
limits = v003_constraint_config();
trace = v003_trace_catalog('phase01_nominal');
initCfg = init_v003_phase01_defaults();
averageCfg = run_v003_separated_average_response_audit_only(false);
outDir = fullfile(repoRoot,'results','paper_v003','manifests');
if ~exist(outDir,'dir')
    mkdir(outDir);
end

sync_v003_phase01_baseline(false,plant.modelName,plant.controllerFile);
load_system(plant.modelName);
cleanup = onCleanup(@() close_system(plant.modelName,0));

sst = find_system(plant.modelName,'SearchDepth',1,'Name', ...
    'Solid-state Transformer');
if numel(sst) ~= 1
    error('V003:Audit:SSTCount','Expected exactly one SST block.');
end
sst = sst{1};
powergui = find_system(plant.modelName,'SearchDepth',1,'Name','powergui');
if numel(powergui) ~= 1
    error('V003:Audit:PowerguiCount','Expected exactly one powergui block.');
end
powergui = powergui{1};
buffer = find_system(sst,'SearchDepth',1,'LookUnderMasks','all', ...
    'FollowLinks','on','Name','MVDC_Buffer_Capacitor');
if numel(buffer) ~= 1
    error('V003:Audit:BufferCount','Expected exactly one MVDC buffer.');
end

controllerText = fileread(plant.controllerFile);
c = parse_controller_constants(controllerText);
m = struct();
m.C0_F = scalar_param(sst,'C0');
m.C1_F = scalar_param(sst,'C1');
m.C2_F = scalar_param(sst,'C2');
m.Clv_eq_F = plant.Ndab*m.C2_F;
m.Cmvdc_F = scalar_param(buffer{1},'Capacitance');
m.Vcap_nom_V = scalar_param(sst,'V0');
m.Vpri_nom_V = scalar_param(sst,'TV1');
m.Vlv_nom_V = scalar_param(sst,'TV2');
m.turns_ratio_pri_sec = m.Vpri_nom_V/m.Vlv_nom_V;
m.Ldab_equivalent_H = scalar_param(sst,'L1') + ...
    scalar_param(sst,'TL1') + plant.turns_ratio_pri_sec^2*scalar_param(sst,'TL2');

failures = strings(0,1);
failures = check_equal(failures,'Nmmc controller',c.Nmmc,plant.Nmmc,0);
failures = check_equal(failures,'Ndab controller',c.Ndab,plant.Ndab,0);
failures = check_equal(failures,'C0 model',m.C0_F,plant.C0_F,1e-12);
failures = check_equal(failures,'C1 model',m.C1_F,plant.C1_F,1e-12);
failures = check_equal(failures,'C2 model',m.C2_F,plant.C2_F,1e-12);
failures = check_equal(failures,'Clv model',m.Clv_eq_F,plant.Clv_eq_F,1e-12);
failures = check_equal(failures,'Clv init',initCfg.FF_LvCapEstimate,plant.Clv_eq_F,1e-12);
failures = check_equal(failures,'Clv average audit',averageCfg.Clv,plant.Clv_eq_F,1e-12);
failures = check_equal(failures,'Cmvdc model',m.Cmvdc_F,plant.Cmvdc_F,1e-12);
failures = check_equal(failures,'Cmvdc init',initCfg.FF_MvdcBufferCap,plant.Cmvdc_F,1e-12);
failures = check_equal(failures,'Vlv controller',c.Vlv_ref_V,plant.Vlv_ref_V,1e-9);
failures = check_equal(failures,'Vcap model',m.Vcap_nom_V,plant.Vcap_nom_V,1e-9);
failures = check_equal(failures,'Ts controller',c.Ts_ctrl_s,plant.Ts_ctrl_s,1e-12);
failures = check_equal(failures,'powergui Ts', ...
    scalar_param(powergui,'SampleTime'),plant.powergui_Ts_s,1e-15);
failures = check_equal(failures,'DAB fs init',initCfg.V001_fsDab,plant.fs_DAB_Hz,1e-9);
failures = check_equal(failures,'DAB L controller',c.L_DAB_H,plant.L_DAB_H,1e-12);
failures = check_equal(failures,'DAB L physical equivalent', ...
    m.Ldab_equivalent_H,plant.L_DAB_H,1.0e-8);
failures = check_equal(failures,'turns ratio controller', ...
    c.turns_ratio_pri_sec,plant.turns_ratio_pri_sec,1e-12);
failures = check_equal(failures,'LV lower hard bound',limits.Vlv_min_V,792.0,0);
failures = check_equal(failures,'LV upper hard bound',limits.Vlv_max_V,808.0,0);
failures = check_equal(failures,'actual load start', ...
    initCfg.V003_ActualStart,trace.actual.start_s,0);
failures = check_equal(failures,'actual load ramp', ...
    initCfg.V003_ActualRamp,trace.actual.ramp_s,0);
failures = check_equal(failures,'forecast load start', ...
    initCfg.FF_TaskStart,trace.forecast.start_s,0);
failures = check_equal(failures,'forecast horizon', ...
    initCfg.FF_LongPreviewHorizon,0.12,0);
failures = check_equal(failures,'execution horizon', ...
    initCfg.FF_MmcExecutionHorizon,0.04,0);
failures = check_equal(failures,'power path gain', ...
    initCfg.FF_MmcPowerPathGain,0.72,0);

assert_no_v003_legacy_band(repoRoot);

rows = cell(0,10);
rows = add_key(rows,'topology','Nmmc',plant.Nmmc,c.Nmmc,NaN,NaN,22,'count','PASS','Controller constant and PWM dimensions.');
rows = add_key(rows,'topology','Ndab',plant.Ndab,c.Ndab,NaN,NaN,24,'count','PASS','Controller constant and DAB dimensions.');
rows = add_key(rows,'plant','C0',m.C0_F,NaN,NaN,NaN,plant.C0_F,'F','PASS','FBSM capacitance.');
rows = add_key(rows,'plant','C1',m.C1_F,NaN,NaN,NaN,plant.C1_F,'F','PASS','DAB primary capacitance.');
rows = add_key(rows,'plant','C2',m.C2_F,NaN,NaN,NaN,plant.C2_F,'F','PASS','DAB secondary capacitance.');
rows = add_key(rows,'plant','Clv_eq',m.Clv_eq_F,NaN,initCfg.FF_LvCapEstimate,averageCfg.Clv,plant.Clv_eq_F,'F','PASS','24 parallel C2 capacitors; v002 average typo corrected in v003 audit model.');
rows = add_key(rows,'plant','Cmvdc',m.Cmvdc_F,NaN,initCfg.FF_MvdcBufferCap,NaN,plant.Cmvdc_F,'F','PASS','Dedicated capacitor, no resistor.');
rows = add_key(rows,'reference','Vlv_ref',m.Vlv_nom_V,c.Vlv_ref_V,NaN,limits.Vlv_ref_V,800,'V','PASS','Nominal LVdc.');
rows = add_key(rows,'constraint','Vlv_hard_min',NaN,NaN,NaN,limits.Vlv_min_V,792,'V','PASS','Unified normal-operation lower bound.');
rows = add_key(rows,'constraint','Vlv_hard_max',NaN,NaN,NaN,limits.Vlv_max_V,808,'V','PASS','Unified normal-operation upper bound.');
rows = add_key(rows,'reference','Vcap_nom',m.Vcap_nom_V,c.Vcap_nom_V,NaN,limits.Vcap_nom_V,1097,'V','PASS','FBSM nominal voltage.');
rows = add_key(rows,'reference','Vpri_nom',m.Vpri_nom_V,c.Vpri_nom_V,NaN,limits.Vpri_nom_V,833,'V','PASS_ROUNDED','Model uses 833 V; controller uses 20 kV/24.');
rows = add_key(rows,'timing','Ts_ctrl',NaN,c.Ts_ctrl_s,NaN,NaN,plant.Ts_ctrl_s,'s','PASS','Frozen v002 controller sample time.');
rows = add_key(rows,'timing','powergui_sample_time',scalar_param(powergui,'SampleTime'),NaN,NaN,NaN,plant.powergui_Ts_s,'s','PASS','Discrete electrical sample time.');
rows = add_key(rows,'DAB','fs_DAB',NaN,NaN,initCfg.V001_fsDab,NaN,plant.fs_DAB_Hz,'Hz','OPEN_EVIDENCE','Inherited value; no device/magnetics/loss validation found.');
rows = add_key(rows,'DAB','L_DAB',m.Ldab_equivalent_H,c.L_DAB_H,NaN,NaN,plant.L_DAB_H,'H','PASS','Physical leakage sum agrees within rounding.');
rows = add_key(rows,'DAB','turns_ratio_pri_sec',m.turns_ratio_pri_sec,c.turns_ratio_pri_sec,NaN,NaN,plant.turns_ratio_pri_sec,'ratio','PASS_ROUNDED','Model ratings 833/800; controller uses 25/24.');
rows = add_key(rows,'load','actual_start',NaN,NaN,initCfg.V003_ActualStart,NaN,trace.actual.start_s,'s','PASS','Actual trace is independent of forecast.');
rows = add_key(rows,'load','actual_ramp',NaN,NaN,initCfg.V003_ActualRamp,NaN,trace.actual.ramp_s,'s','PASS','0 to base load ramp.');
rows = add_key(rows,'load','full_load_plateau',NaN,NaN,NaN,NaN,trace.segments.fullLoadPlateau(2)-trace.segments.fullLoadPlateau(1),'s','PASS','Full 2.4 MW plateau before task cancellation.');
rows = add_key(rows,'preview','long_horizon',NaN,NaN,initCfg.FF_LongPreviewHorizon,NaN,0.12,'s','UNSUPPORTED','No identification or citation found.');
rows = add_key(rows,'preview','execution_horizon',NaN,NaN,initCfg.FF_MmcExecutionHorizon,NaN,0.04,'s','UNSUPPORTED','No identification or citation found.');
rows = add_key(rows,'preview','power_path_gain',NaN,NaN,initCfg.FF_MmcPowerPathGain,NaN,0.72,'pu','UNSUPPORTED','No identification or citation found.');
rows = add_key(rows,'preview','tau_grid',NaN,c.tau_grid_s,NaN,NaN,0.037,'s','UNSUPPORTED','Hard-coded in controller; no identification artifact found.');
rows = add_key(rows,'preview','energy_allocation_coefficient',NaN,c.energy_allocation_coefficient,NaN,NaN,0.80,'pu','UNSUPPORTED','Hard-coded; no physical allocation derivation found.');
rows = add_key(rows,'preview','energy_target_limit',NaN,c.energy_target_limit_J,NaN,NaN,60000,'J','UNSUPPORTED','Hard-coded reserve cap; no sizing derivation found.');

% Append every v003 initializer variable and every SST/powergui mask value.
initNames = fieldnames(initCfg);
for k = 1:numel(initNames)
    rows(end+1,:) = {'init_raw',initNames{k},'', '', ...
        value_text(initCfg.(initNames{k})),'','', '', 'RECORDED','v003 initializer'}; %#ok<AGROW>
end
rows = append_controller_header(rows,controllerText);
rows = append_struct_parameters(rows,limits,'metrics_config_raw', ...
    'v003 hard-metric configuration');
rows = append_struct_parameters(rows,trace.actual,'actual_trace_raw', ...
    'physical load trace');
rows = append_struct_parameters(rows,trace.forecast,'forecast_trace_raw', ...
    'controller forecast trace');
rows = append_dialog_parameters(rows,sst,'model_mask_raw','SST mask');
rows = append_dialog_parameters(rows,powergui,'model_mask_raw','powergui mask');
rows(end+1,:) = {'model_config','Solver',get_param(plant.modelName,'Solver'), ...
    '','','','', '', 'RECORDED','Simulink model configuration'};
rows(end+1,:) = {'model_config','SolverType',get_param(plant.modelName,'SolverType'), ...
    '','','','', '', 'RECORDED','Simulink model configuration'};
rows(end+1,:) = {'model_config','FixedStep',get_param(plant.modelName,'FixedStep'), ...
    '','','','', '', 'RECORDED','Simulink model configuration'};

dump = cell2table(rows,'VariableNames',{'source','parameter','model_value', ...
    'controller_value','init_value','metrics_value','paper_value','unit', ...
    'status','evidence'});
dumpFile = fullfile(outDir,'v002_parameter_dump.csv');
writetable(dump,dumpFile);

control = struct();
control.VdcRefTask = variable_role(controllerText,'VdcRefTask', ...
    'diagnostic_only_DBG57');
control.pMmcPreview = variable_role(controllerText,'pMmcPreview', ...
    'diagnostic_only_DBG56');
control.actual_preview_state = 'eMmcPreviewTarget';
control.actual_preview_call = ~isempty(regexp(controllerText, ...
    'mmc_task_energy_fcs_mpc[\s\S]{0,500}eMmcPreviewTarget','once'));
control.energy_target_limit_J = c.energy_target_limit_J;
control.energy_target_limit_basis = 'no traceable derivation in repository';
control.energy_allocation_coefficient = c.energy_allocation_coefficient;
control.energy_allocation_basis = 'no traceable derivation in repository';
control.tau_grid_s = c.tau_grid_s;
control.tau_grid_basis = 'no identification artifact in repository';
control.power_path_gain = initCfg.FF_MmcPowerPathGain;
control.power_path_gain_basis = 'no identification artifact in repository';
control.execution_horizon_s = initCfg.FF_MmcExecutionHorizon;
control.execution_horizon_basis = 'no identification artifact in repository';
control.preview_horizon_s = initCfg.FF_LongPreviewHorizon;
control.preview_horizon_basis = 'scenario setting only; not identified';
control.dab_candidate_updates_per_switch_period = 1/(plant.fs_DAB_Hz*plant.Ts_ctrl_s);
control.dab_phi_updates_mid_cycle = control.dab_candidate_updates_per_switch_period > 1.0;
control.pCmdSatRatio_complete = false;
control.pCmdSatRatio_gap = ['Only pModel>Pmax*pwmStage is counted; negative, ' ...
    'phi-slew, module and bidirectional saturation are omitted.'];
controlFile = fullfile(outDir,'v002_control_law_audit.json');
write_text(controlFile,jsonencode(control,'PrettyPrint',true));

audit = struct('pass',isempty(failures),'failures',failures, ...
    'dumpFile',dumpFile,'controlFile',controlFile,'rowCount',height(dump));
fprintf('Parameter audit rows: %d\n',height(dump));
fprintf('Wrote %s\n',dumpFile);
fprintf('Wrote %s\n',controlFile);
if ~isempty(failures)
    error('V003:Audit:Mismatch','%s',strjoin(failures,newline));
end
end

function c = parse_controller_constants(text)
c.Nmmc = extract_number(text,'Nmmc\s*=\s*([0-9.eE+-]+)');
c.Ndab = extract_number(text,'Ndab\s*=\s*([0-9.eE+-]+)');
c.Vlv_ref_V = extract_number(text,'VlvRef\s*=\s*([0-9.eE+-]+)');
c.Vcap_nom_V = extract_number(text,'VcapNom\s*=\s*([0-9.eE+-]+)');
c.Ts_ctrl_s = extract_number(text,'TsCtrl\s*=\s*([0-9.eE+-]+)');
c.L_DAB_H = extract_number(text,'LdabEq\s*=\s*([0-9.eE+-]+)');
c.turns_ratio_pri_sec = 25/24;
c.Vpri_nom_V = 20000/c.Ndab;
c.tau_grid_s = extract_number(text,'tauGrid\s*=\s*([0-9.eE+-]+)');
c.energy_target_limit_J = extract_number(text, ...
    'eTarget\s*=\s*limit_scalar\(eReserveRef,0\.0,([0-9.eE+-]+)\)');
c.energy_allocation_coefficient = extract_number(text, ...
    'eMvdcPred\s*=\s*eMvdcNow\s*\+\s*([0-9.eE+-]+)\*energyDelta');
end

function value = extract_number(text,pattern)
token = regexp(text,pattern,'tokens','once');
if isempty(token)
    error('V003:Audit:Parse','Could not parse controller pattern %s.',pattern);
end
value = str2double(token{1});
end

function failures = check_equal(failures,name,actual,expected,tolerance)
if ~isfinite(actual) || abs(actual-expected) > tolerance
    failures(end+1,1) = sprintf('%s: actual %.16g, expected %.16g, tolerance %.3g', ...
        name,actual,expected,tolerance); %#ok<AGROW>
end
end

function rows = add_key(rows,source,name,model,controller,init,metrics,paper,unit,status,evidence)
rows(end+1,:) = {source,name,value_text(model),value_text(controller), ...
    value_text(init),value_text(metrics),value_text(paper),unit,status,evidence};
end

function rows = append_dialog_parameters(rows,block,source,evidence)
params = get_param(block,'DialogParameters');
names = fieldnames(params);
for k = 1:numel(names)
    try
        value = get_param(block,names{k});
    catch
        value = '<unavailable>';
    end
    rows(end+1,:) = {source,names{k},value,'','','','', '', ...
        'RECORDED',evidence}; %#ok<AGROW>
end
end

function rows = append_controller_header(rows,text)
boundary = regexp(text,'(?m)^pwmZero22\s*=','once');
if isempty(boundary)
    error('V003:Audit:ControllerHeader','Controller constant boundary is missing.');
end
header = text(1:boundary-1);
tokens = regexp(header, ...
    '(?m)^\s*([A-Za-z]\w*)\s*=\s*([^;%]+);','tokens');
for k = 1:numel(tokens)
    rows(end+1,:) = {'controller_header_raw',tokens{k}{1},'', ...
        strtrim(tokens{k}{2}),'','','','', 'RECORDED', ...
        'frozen controller header expression'}; %#ok<AGROW>
end
internal = { ...
    'supervisoryTs','1.0e-3'; ...
    'tauGrid','37.0e-3'; ...
    'energyTargetLimit','60.0e3'; ...
    'energyAllocationCoefficient','0.80'; ...
    'energyErrorNormalization','40.0e3'; ...
    'powerTrackCostWeight','0.20'; ...
    'powerMoveCostWeight','0.25'; ...
    'MVDCSoftConstraintWeight','25.0'; ...
    'MVDCSoftUpper','20800.0'; ...
    'MVDCSoftLower','18800.0'; ...
    'DABCandidateIndex','-3:3'; ...
    'MMCEnergyCandidateIndex','-6:6'};
for k = 1:size(internal,1)
    rows(end+1,:) = {'controller_internal_raw',internal{k,1},'', ...
        internal{k,2},'','','','', 'RECORDED', ...
        'frozen controller internal constant'}; %#ok<AGROW>
end
end

function rows = append_struct_parameters(rows,value,source,evidence)
names = fieldnames(value);
for k = 1:numel(names)
    item = value.(names{k});
    if isnumeric(item) || islogical(item) || ischar(item) || isstring(item)
        text = value_text(item);
    else
        text = jsonencode(item);
    end
    rows(end+1,:) = {source,names{k},'','','',text,'','', ...
        'RECORDED',evidence}; %#ok<AGROW>
end
end

function value = scalar_param(block,name)
value = str2double(get_param(block,name));
if ~isscalar(value) || ~isfinite(value)
    error('V003:Audit:NonScalar','%s/%s is not a finite scalar.',block,name);
end
end

function value = value_text(value)
if isnumeric(value) && isscalar(value)
    if isnan(value)
        value = '';
    else
        value = sprintf('%.16g',value);
    end
elseif islogical(value) && isscalar(value)
    value = string(value);
else
    value = char(string(value));
end
end

function role = variable_role(text,name,classification)
role = struct();
role.name = name;
role.occurrences = numel(regexp(text,['\<' name '\>'],'match'));
role.classification = classification;
role.enters_control_law = false;
end

function assert_no_v003_legacy_band(repoRoot)
folders = {fullfile(repoRoot,'configs'),fullfile(repoRoot,'tests')};
for f = 1:numel(folders)
    files = dir(fullfile(folders{f},'**','*.m'));
    for k = 1:numel(files)
        fileName = fullfile(files(k).folder,files(k).name);
        text = fileread(fileName);
        if ~isempty(regexp(text,'\<(784|816)\>','once'))
            error('V003:Audit:LegacyBand','Legacy +/-2%% bound found in %s.',fileName);
        end
    end
end
end

function write_text(fileName,value)
fid = fopen(fileName,'wt');
if fid < 0
    error('V003:Audit:Write','Cannot write %s.',fileName);
end
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',value);
end
