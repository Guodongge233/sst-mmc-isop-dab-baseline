function info = build_v003_4cell_solver_convergence_fixture()
%BUILD_V003_4CELL_SOLVER_CONVERGENCE_FIXTURE Compact E6 open-loop replay.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
plant = v003_4cell_solver_convergence_plant();
traceFile = fullfile(repoRoot,'results','repaired_v003', ...
    'E6_4cell_switched','B14_E6_tbe_m4_m14_fixture', ...
    'B14_E6_tbe_m4_m14_fixture_trace.csv');
virtualFile = fullfile(repoRoot,'results','repaired_v003', ...
    'E4_dynamic_rootcause_offline', ...
    ['S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast' ...
    '_4cell_virtual_replay.csv']);
commandFile = strrep(virtualFile,'_virtual_replay.csv', ...
    '_command_replay.csv');
assert(isfile(traceFile) && isfile(virtualFile) && isfile(commandFile), ...
    'V003:SolverConv:SourceMissing', ...
    'The approved E6 trace and S6 environment replay are required.');

trace = readtable(traceFile,'VariableNamingRule','preserve');
virtual = readtable(virtualFile,'VariableNamingRule','preserve');
outer = readtable(commandFile,'VariableNamingRule','preserve');
sourceBenchOffset_s = 0.299000;
initialBenchTime_s = plant.sourceStart_s-sourceBenchOffset_s;
[initialRowError,initialRow] = min(abs(trace.time_s-initialBenchTime_s));
assert(initialRowError < 1.0e-12,'V003:SolverConv:InitialRow', ...
    'The E6 source-start row is missing from the approved trace.');

fixture = struct();
fixture.schema = 'v003_4cell_solver_convergence_fixture_v1';
fixture.source_case = 'B14_E6_tbe_m4_m14_fixture';
fixture.source_start_s = plant.sourceStart_s;
fixture.source_target_decision_s = plant.sourceTargetDecision_s;
fixture.source_target_latch_s = plant.sourceTargetLatch_s;
fixture.source_stop_s = plant.sourceStop_s;
fixture.source_module_indices = plant.source_module_indices;
fixture.carrier_offset_samples = plant.carrier_offset_samples;
fixture.gate_step_s = plant.Ts_power_s;
fixture.control_step_s = plant.Ts_control_s;
fixture.transformer_initialization = ...
    'public block initial state: zero; no powergui hidden-state injection';

fixture.initial = struct();
fixture.initial.time_s = 0.0;
fixture.initial.source_time_s = plant.sourceStart_s;
fixture.initial.Vlv_V = trace.Vlv_V(initialRow);
fixture.initial.Pload_W = trace.Pload_W(initialRow);
fixture.initial.Vpri_V = row_values(trace,initialRow,'Vpri',plant.N);
fixture.initial.IdcL_A = row_values(trace,initialRow,'IdcL',plant.N);
fixture.initial.Isec_A = row_values(trace,initialRow,'Isec',plant.N);
fixture.initial.Imag_A = fixture.initial.IdcL_A- ...
    fixture.initial.Isec_A/(833.0/800.0);
fixture.initial.phi_active_level = round(row_values( ...
    trace,initialRow,'phi_active',plant.N)/(2.0*pi/50.0));
fixture.initial.delta_active_level = round(row_values( ...
    trace,initialRow,'delta_active',plant.N));

environmentSourceTime = (plant.sourceStart_s:plant.Ts_control_s: ...
    plant.sourceStop_s+plant.Ts_control_s).';
environmentLocalTime = environmentSourceTime-plant.sourceStart_s;
virtualSourceTime = 0.300000+virtual.time_local_s;
selectedMvdc = sum(virtual{:,1+plant.source_module_indices},2);
selectedMvdc = movmean(selectedMvdc,[1 0],1,'Endpoints','shrink');
outerSourceTime = 0.300000+outer.time_local_s;
fixture.environment = struct();
fixture.environment.time_s = environmentLocalTime;
fixture.environment.mvdc_source_V = interp1(virtualSourceTime, ...
    selectedMvdc,environmentSourceTime,'linear');
fixture.environment.vlv_target_V = interp1(virtualSourceTime, ...
    virtual.Vlv_V,environmentSourceTime,'linear');
fixture.environment.load_power_W = interp1(outerSourceTime, ...
    outer.Pload_full_W*plant.N/24.0,environmentSourceTime,'linear');

commandSourceTime = environmentSourceTime;
commandLocalTime = environmentLocalTime;
commandMatrix = zeros(numel(commandSourceTime),24);
phiNext = zeros(numel(commandSourceTime),plant.N);
deltaNext = zeros(numel(commandSourceTime),plant.N);
for row = 1:numel(commandSourceTime)
    benchTime = commandSourceTime(row)-sourceBenchOffset_s;
    [rowError,traceRow] = min(abs(trace.time_s-benchTime));
    assert(rowError < 1.0e-12,'V003:SolverConv:CommandRow', ...
        'Missing E6 command row at source %.9f s.',commandSourceTime(row));
    phiNext(row,:) = row_values(trace,traceRow,'phi_next',plant.N);
    deltaNext(row,:) = round(row_values( ...
        trace,traceRow,'delta_next',plant.N));
end
commandMatrix(:,1:4) = phiNext;
commandMatrix(:,5:8) = deltaNext;
commandMatrix(:,15) = interp1(outerSourceTime,outer.Pload_full_W, ...
    commandSourceTime,'previous');
commandMatrix(:,16) = fixture.environment.vlv_target_V;
for module = 1:plant.N
    name = sprintf('phi_sps_plan_next_%02d_rad',module);
    commandMatrix(:,16+module) = interp1(outerSourceTime, ...
        outer.(name),commandSourceTime,'previous');
    commandMatrix(:,20+module) = mod(-(round( ...
        commandSourceTime/plant.Ts_power_s)+ ...
        plant.carrier_offset_samples(module)),50);
end
fixture.command = struct('time_s',commandLocalTime, ...
    'source_time_s',commandSourceTime,'matrix',commandMatrix, ...
    'phi_next_rad',phiNext,'delta_next_level',deltaNext);

targetRow = find(abs(commandSourceTime- ...
    plant.sourceTargetDecision_s) < 1.0e-12,1);
assert(~isempty(targetRow),'V003:SolverConv:TargetCommand', ...
    'Target E6 command is absent from the compact fixture.');
fixture.target = struct('bench_module',plant.benchTargetModule, ...
    'source_module',plant.sourceTargetModule, ...
    'decision_time_s',plant.targetDecision_s, ...
    'latch_time_s',plant.targetLatch_s, ...
    'steps_to_boundary',plant.targetStepsToBoundary, ...
    'held_phi_level',3,'held_delta_level',2, ...
    'selected_phi_level',round(phiNext(targetRow,3)/(2.0*pi/50.0)), ...
    'selected_delta_level',deltaNext(targetRow,3), ...
    'approved_tbe_1us_primary_peak_A',285.673881553207, ...
    'approved_tbe_1us_secondary_peak_A',283.541440615690);
assert(fixture.target.selected_phi_level == 3 && ...
    fixture.target.selected_delta_level == 0, ...
    'V003:SolverConv:TargetIdentity', ...
    'Expected held (3,2) to selected (3,0) E6 action.');

fixtureDir = fileparts(plant.fixtureFile);
if ~exist(fixtureDir,'dir')
    mkdir(fixtureDir);
end
save(plant.fixtureFile,'fixture','-v7');
commandTable = table(commandLocalTime,commandSourceTime, ...
    phiNext(:,1),phiNext(:,2),phiNext(:,3),phiNext(:,4), ...
    deltaNext(:,1),deltaNext(:,2),deltaNext(:,3),deltaNext(:,4), ...
    'VariableNames',{'time_s','source_time_s','phi_next_01_rad', ...
    'phi_next_02_rad','phi_next_03_rad','phi_next_04_rad', ...
    'delta_next_01_level','delta_next_02_level', ...
    'delta_next_03_level','delta_next_04_level'});
writetable(commandTable,plant.fixtureCommandFile);

metadata = rmfield(fixture,{'environment','command'});
metadata.schema = 'v003_4cell_solver_convergence_fixture_manifest_v1';
metadata.environment_sample_count = numel(environmentLocalTime);
metadata.command_sample_count = numel(commandLocalTime);
metadata.environment_step_s = plant.Ts_control_s;
metadata.command_step_s = plant.Ts_control_s;
metadata.source_files = struct( ...
    'e6_trace',relative_path(traceFile,repoRoot), ...
    's6_virtual_replay',relative_path(virtualFile,repoRoot), ...
    's6_command_replay',relative_path(commandFile,repoRoot));
metadata.fixture_mat_file = relative_path(plant.fixtureFile,repoRoot);
metadata.command_csv_file = relative_path(plant.fixtureCommandFile,repoRoot);
write_json(plant.fixtureManifestFile,metadata);

fileInfo = dir(plant.fixtureFile);
info = struct('schema','v003_4cell_solver_fixture_build_v1', ...
    'pass',true,'dynamic_simulation_run',false, ...
    'fixture_file',plant.fixtureFile,'fixture_bytes',fileInfo.bytes, ...
    'source_start_s',plant.sourceStart_s, ...
    'target_decision_s',plant.sourceTargetDecision_s, ...
    'target_latch_s',plant.sourceTargetLatch_s, ...
    'prewarm_s',plant.sourceTargetDecision_s-plant.sourceStart_s, ...
    'command_count',numel(commandLocalTime));
disp(info);
end

function values = row_values(tableValue,row,prefix,count)
values = zeros(1,count);
for index = 1:count
    values(index) = tableValue.(sprintf('%s_%02d_%s', ...
        prefix,index,suffix(prefix)))(row);
end
end

function value = suffix(prefix)
switch prefix
    case 'Vpri'
        value = 'V';
    case {'IdcL','Isec'}
        value = 'A';
    case {'phi_active','phi_next'}
        value = 'rad';
    case {'delta_active','delta_next'}
        value = 'level';
    otherwise
        error('V003:SolverConv:Prefix','Unsupported prefix %s.',prefix);
end
end

function value = relative_path(path,root)
value = strrep(path,[root filesep],'');
end

function write_json(path,value)
fid = fopen(path,'w','n','UTF-8');
assert(fid >= 0,'V003:SolverConv:JsonOpen','Cannot write %s.',path);
cleanup = onCleanup(@() fclose(fid));
fwrite(fid,jsonencode(value,'PrettyPrint',true),'char');
clear cleanup
end
