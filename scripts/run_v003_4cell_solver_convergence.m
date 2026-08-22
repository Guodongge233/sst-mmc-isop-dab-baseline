function result = run_v003_4cell_solver_convergence(caseId)
%RUN_V003_4CELL_SOLVER_CONVERGENCE Run one fixed four-solver diagnostic.

if nargin < 1
    caseId = "D9_E6_0p498900_solver_convergence";
end
caseId = string(caseId);
repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
plant = v003_4cell_solver_convergence_plant();
assert(isfile(plant.modelFile),'V003:SolverConv:ModelMissing', ...
    'Build the isolated open-loop model before running the diagnostic.');
loaded = load(plant.fixtureFile,'fixture');
fixture = loaded.fixture;
values = init_v003_4cell_solver_convergence_defaults(false);
cases = v003_4cell_solver_convergence_cases();

outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'solver_convergence_4cell',char(caseId));
if ~exist(outDir,'dir')
    mkdir(outDir);
end
planFile = fullfile(outDir,[char(caseId) '_execution_plan.json']);
write_json(planFile,execution_plan(caseId,plant,cases));

summaries = cell(1,numel(cases));
commonTables = cell(1,numel(cases));
preStates = cell(1,numel(cases));
initialStates = cell(1,numel(cases));
for index = 1:numel(cases)
    statusFile = fullfile(outDir,sprintf('%s_%s_status.json', ...
        char(caseId),char(cases(index).id)));
    status = struct('schema','v003_solver_convergence_case_status_v1', ...
        'case_id',char(caseId),'configuration',char(cases(index).id), ...
        'status','running','dynamic_simulation_run',true);
    write_json(statusFile,status);
    try
        one = run_one_case(cases(index),plant,fixture,values);
        summaries{index} = one.summary;
        commonTables{index} = one.commonTable;
        preStates{index} = one.preState;
        initialStates{index} = one.initialState;
        nativeFile = fullfile(outDir,sprintf('%s_%s_native_window.csv', ...
            char(caseId),char(cases(index).id)));
        writetable(one.nativeTable,nativeFile);
        status.status = 'completed';
        status.runtime_s = one.summary.runtime_s;
        status.native_window_file = relative_path(nativeFile,repoRoot);
        write_json(statusFile,status);
    catch exception
        status.status = 'failed';
        status.identifier = exception.identifier;
        status.message = exception.message;
        write_json(statusFile,status);
        rethrow(exception);
    end
end

summary = vertcat(summaries{:});
common = vertcat(commonTables{:});
[fairness,summary] = evaluate_fairness( ...
    summary,preStates,initialStates,cases,plant);
[convergence,summary] = evaluate_convergence(summary,cases,plant,fairness);
summaryFile = fullfile(outDir,[char(caseId) '_summary.csv']);
commonFile = fullfile(outDir,[char(caseId) '_common_1us_window.csv']);
manifestFile = fullfile(outDir,[char(caseId) '_manifest.json']);
plotFile = fullfile(outDir,[char(caseId) '_target_edge.png']);
writetable(summary,summaryFile);
writetable(common,commonFile);
plot_common(common,plant,plotFile);

manifest = execution_plan(caseId,plant,cases);
manifest.schema = 'v003_4cell_solver_convergence_result_v1';
manifest.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
manifest.dynamic_simulation_run = true;
manifest.summary_file = relative_path(summaryFile,repoRoot);
manifest.common_grid_file = relative_path(commonFile,repoRoot);
manifest.plot_file = relative_path(plotFile,repoRoot);
manifest.fairness = fairness;
manifest.convergence = convergence;
manifest.diagnostic_valid = fairness.pass;
if fairness.pass
    manifest.status = 'valid';
else
    manifest.status = 'invalid_pre_target_state_mismatch';
end
write_json(manifestFile,manifest);

result = struct('case_id',char(caseId),'status',manifest.status, ...
    'diagnostic_valid',fairness.pass,'summary_file',summaryFile, ...
    'manifest_file',manifestFile,'plot_file',plotFile, ...
    'reference_peak_in_convergence_interval', ...
    convergence.reference_peak_in_interval);
disp(result);
end

function one = run_one_case(caseConfig,plant,fixture,values)
if bdIsLoaded(plant.modelName)
    close_system(plant.modelName,0);
end
load_system(plant.modelFile);
cleanup = onCleanup(@() close_loaded(plant.modelName));
clear ISOP_DAB_Controller_v003_solver_openloop_4cell
v003_apply_4cell_solver_configuration( ...
    plant.modelName,caseConfig,plant,fixture);
in = Simulink.SimulationInput(plant.modelName);
names = fieldnames(values);
for index = 1:numel(names)
    in = in.setVariable(names{index},values.(names{index}));
end

timer = tic;
out = sim(in);
elapsed = toc(timer);
[t,Vlv] = ts_matrix(out.iso_vlv);
Vlv = Vlv(:,1);
Vpri = align_signal(out.iso_vpri,t);
IdcL = align_signal(out.iso_idcl,t);
Isec = align_signal(out.iso_idcsec,t);
IpriDc = align_signal(out.iso_ipridc,t);
IsecDc = align_signal(out.iso_isecdc,t);
assert(size(Vpri,2) == plant.N && size(IdcL,2) == plant.N && ...
    size(Isec,2) == plant.N && size(IpriDc,2) == plant.N && ...
    size(IsecDc,2) == plant.N,'V003:SolverConv:SignalWidth', ...
    'Expected four channels for every DAB module signal.');
assert(all(isfinite([t;Vlv;Vpri(:);IdcL(:);Isec(:)])), ...
    'V003:SolverConv:Finite','Non-finite physical trajectory.');

[energy,pPrimary,pSecondary,pCopper] = energy_trajectory( ...
    t,Vlv,Vpri,IdcL,Isec,IpriDc,IsecDc,plant);
targetMask = t >= plant.targetDecision_s-1.0e-12 & ...
    t <= plant.targetLatch_s+plant.Ts_control_s+1.0e-12;
[primaryTargetPeak,primaryTargetTime] = absolute_peak(t,IdcL,targetMask);
[secondaryTargetPeak,secondaryTargetTime] = ...
    absolute_peak(t,Isec,targetMask);
[primaryRunPeak,primaryRunTime] = absolute_peak(t,IdcL,true(size(t)));
[secondaryRunPeak,secondaryRunTime] = absolute_peak(t,Isec,true(size(t)));

commonTime = (0.0:plant.Ts_power_s:plant.stopTime_s).';
commonVlv = interp1(t,Vlv,commonTime,'linear');
commonVpri = interp1(t,Vpri,commonTime,'linear');
commonIdcL = interp1(t,IdcL,commonTime,'linear');
commonIsec = interp1(t,Isec,commonTime,'linear');
commonEnergy = interp1(t,energy,commonTime,'linear');
commonPprimary = interp1(t,pPrimary,commonTime,'linear');
commonPsecondary = interp1(t,pSecondary,commonTime,'linear');
commonPcopper = interp1(t,pCopper,commonTime,'linear');
commonTarget = commonTime >= plant.targetDecision_s-1.0e-12 & ...
    commonTime <= plant.targetLatch_s+plant.Ts_control_s+1.0e-12;
[commonPrimaryPeak,commonPrimaryTime] = absolute_peak( ...
    commonTime,commonIdcL,commonTarget);
[commonSecondaryPeak,commonSecondaryTime] = absolute_peak( ...
    commonTime,commonIsec,commonTarget);

preState = state_at(commonTime,commonVlv,commonVpri,commonIdcL, ...
    commonIsec,plant.preTargetTime_s);
initialState = state_at(commonTime,commonVlv,commonVpri,commonIdcL, ...
    commonIsec,0.0);
initialVpriError = max(abs(initialState.Vpri_V-fixture.initial.Vpri_V));
initialIdcLError = max(abs(initialState.IdcL_A-fixture.initial.IdcL_A));
initialVlvError = abs(initialState.Vlv_V-fixture.initial.Vlv_V);
initialIsecRecordedError = max(abs( ...
    initialState.Isec_A-fixture.initial.Isec_A));
initialImagError = max(abs(initialState.IdcL_A- ...
    initialState.Isec_A/(833.0/800.0)-fixture.initial.Imag_A));

gateAudit = gate_grid_audit(out,plant);
edgeJump = edge_state_jump(t,IdcL,Isec,plant.targetLatch_s, ...
    plant.benchTargetModule);
closure = energy_closure(t,pPrimary,pSecondary,pCopper,energy, ...
    plant.targetDecision_s,plant.targetLatch_s+plant.Ts_control_s);

summary = table(caseConfig.id,elapsed,numel(t), ...
    caseConfig.powergui_mode,caseConfig.powergui_sample_time_s, ...
    caseConfig.model_solver,caseConfig.max_step_s, ...
    primaryRunPeak,primaryRunTime,secondaryRunPeak,secondaryRunTime, ...
    primaryTargetPeak,primaryTargetTime,secondaryTargetPeak, ...
    secondaryTargetTime,commonPrimaryPeak,commonPrimaryTime, ...
    commonSecondaryPeak,commonSecondaryTime,min(Vlv),max(Vlv), ...
    min(Vpri,[],'all'),max(Vpri,[],'all'), ...
    closure.primary_input_J,closure.secondary_output_J, ...
    closure.copper_loss_J,closure.magnetic_delta_J, ...
    closure.error_J,closure.ratio, ...
    energy(1,1),energy(end,1),energy(1,2),energy(end,2), ...
    edgeJump.primary_A,edgeJump.secondary_A, ...
    gateAudit.edge_count,gateAudit.max_grid_error_s,gateAudit.pass, ...
    initialVpriError,initialVlvError,initialIdcLError, ...
    initialIsecRecordedError,initialImagError, ...
    'VariableNames',{'configuration','runtime_s','native_sample_count', ...
    'powergui_mode','powergui_sample_time_s','simulink_solver', ...
    'max_step_s','run_native_IdcL_peak_A','run_native_IdcL_peak_time_s', ...
    'run_native_Isec_peak_A','run_native_Isec_peak_time_s', ...
    'target_native_IdcL_peak_A','target_native_IdcL_peak_time_s', ...
    'target_native_Isec_peak_A','target_native_Isec_peak_time_s', ...
    'target_common_IdcL_peak_A','target_common_IdcL_peak_time_s', ...
    'target_common_Isec_peak_A','target_common_Isec_peak_time_s', ...
    'Vlv_min_V','Vlv_max_V','Vpri_min_V','Vpri_max_V', ...
    'target_Eprimary_J','target_Esecondary_J','target_Ecopper_J', ...
    'target_delta_Wmag_J','target_energy_error_J', ...
    'target_energy_closure_ratio','C1_energy_initial_J', ...
    'C1_energy_final_J','LV_energy_initial_J','LV_energy_final_J', ...
    'target_edge_IdcL_jump_A','target_edge_Isec_jump_A', ...
    'gate_edge_count','gate_grid_max_error_s','gate_grid_pass', ...
    'initial_Vpri_max_error_V','initial_Vlv_error_V', ...
    'initial_IdcL_max_error_A','initial_Isec_recorded_max_error_A', ...
    'initial_Imag_recorded_max_error_A'});

nativeMask = t >= plant.targetWindowStart_s-1.0e-12 & ...
    t <= plant.targetWindowEnd_s+1.0e-12;
nativeTable = signal_table(string(caseConfig.id),t(nativeMask), ...
    Vlv(nativeMask),Vpri(nativeMask,:),IdcL(nativeMask,:), ...
    Isec(nativeMask,:),energy(nativeMask,:),pPrimary(nativeMask), ...
    pSecondary(nativeMask),pCopper(nativeMask));
commonWindow = commonTime >= plant.targetWindowStart_s-1.0e-12 & ...
    commonTime <= plant.targetWindowEnd_s+1.0e-12;
commonTable = signal_table(string(caseConfig.id), ...
    commonTime(commonWindow),commonVlv(commonWindow), ...
    commonVpri(commonWindow,:),commonIdcL(commonWindow,:), ...
    commonIsec(commonWindow,:),commonEnergy(commonWindow,:), ...
    commonPprimary(commonWindow),commonPsecondary(commonWindow), ...
    commonPcopper(commonWindow));
one = struct('summary',summary,'nativeTable',nativeTable, ...
    'commonTable',commonTable,'preState',preState, ...
    'initialState',initialState);
clear cleanup
end

function [fairness,summary] = evaluate_fairness( ...
    summary,preStates,initialStates,cases,plant)
referenceIndex = find([cases.id] == "continuous_ode23tb",1);
referencePre = preStates{referenceIndex};
referenceInitial = initialStates{referenceIndex};
n = numel(cases);
prePrimary = zeros(n,1); preSecondary = zeros(n,1);
preVpri = zeros(n,1); preVlv = zeros(n,1);
initialPrimary = zeros(n,1); initialSecondary = zeros(n,1);
initialVpri = zeros(n,1); initialVlv = zeros(n,1);
for index = 1:n
    prePrimary(index) = max(abs( ...
        preStates{index}.IdcL_A-referencePre.IdcL_A));
    preSecondary(index) = max(abs( ...
        preStates{index}.Isec_A-referencePre.Isec_A));
    preVpri(index) = max(abs( ...
        preStates{index}.Vpri_V-referencePre.Vpri_V));
    preVlv(index) = abs(preStates{index}.Vlv_V-referencePre.Vlv_V);
    initialPrimary(index) = max(abs( ...
        initialStates{index}.IdcL_A-referenceInitial.IdcL_A));
    initialSecondary(index) = max(abs( ...
        initialStates{index}.Isec_A-referenceInitial.Isec_A));
    initialVpri(index) = max(abs( ...
        initialStates{index}.Vpri_V-referenceInitial.Vpri_V));
    initialVlv(index) = abs( ...
        initialStates{index}.Vlv_V-referenceInitial.Vlv_V);
end
summary.pre_target_IdcL_error_vs_cont_A = prePrimary;
summary.pre_target_Isec_error_vs_cont_A = preSecondary;
summary.pre_target_Vpri_error_vs_cont_V = preVpri;
summary.pre_target_Vlv_error_vs_cont_V = preVlv;
summary.initial_IdcL_cross_solver_error_A = initialPrimary;
summary.initial_Isec_cross_solver_error_A = initialSecondary;
summary.initial_Vpri_cross_solver_error_V = initialVpri;
summary.initial_Vlv_cross_solver_error_V = initialVlv;
initialPass = max(initialVpri) <= plant.initialVoltageTolerance_V && ...
    max(initialPrimary) <= plant.initialCurrentCrossSolverTolerance_A && ...
    max(initialVlv) <= plant.initialVoltageTolerance_V;
preTargetPass = max(prePrimary) <= plant.preTargetPrimaryTolerance_A && ...
    max(preSecondary) <= plant.preTargetSecondaryTolerance_A && ...
    max(preVpri) <= plant.preTargetVpriTolerance_V && ...
    max(preVlv) <= plant.preTargetVlvTolerance_V;
gatePass = all(summary.gate_grid_pass);
fairness = struct('pass',initialPass && preTargetPass && gatePass, ...
    'explicit_initial_state_identity_pass',initialPass, ...
    'initial_Isec_is_observed_not_injected',true, ...
    'pre_target_state_convergence_pass',preTargetPass, ...
    'gate_grid_pass',gatePass,'pre_target_time_s',plant.preTargetTime_s, ...
    'max_pre_target_IdcL_error_A',max(prePrimary), ...
    'max_pre_target_Isec_error_A',max(preSecondary), ...
    'max_pre_target_Vpri_error_V',max(preVpri), ...
    'max_pre_target_Vlv_error_V',max(preVlv), ...
    'primary_tolerance_A',plant.preTargetPrimaryTolerance_A, ...
    'secondary_tolerance_A',plant.preTargetSecondaryTolerance_A, ...
    'Vpri_tolerance_V',plant.preTargetVpriTolerance_V, ...
    'Vlv_tolerance_V',plant.preTargetVlvTolerance_V);
end

function [convergence,summary] = evaluate_convergence( ...
    summary,cases,plant,fairness)
peak = summary.target_native_IdcL_peak_A;
discrete = peak(1:3);
d10 = discrete(1)-discrete(2);
d05 = discrete(2)-discrete(3);
monotonic = d10*d05 > 0.0 && abs(d05) < abs(d10);
if monotonic && abs(d05) > eps
    order = log2(abs(d10/d05));
    richardson = discrete(3)+(discrete(3)-discrete(2))/ ...
        max(2.0^order-1.0,eps);
else
    order = NaN;
    richardson = NaN;
end
continuousIndex = find([cases.id] == "continuous_ode23tb",1);
continuousPeak = peak(continuousIndex);
bandValues = [continuousPeak;discrete(3);richardson];
bandValues = bandValues(isfinite(bandValues));
band = [min(bandValues) max(bandValues)];
inBand = fairness.pass && plant.referencePeak_A >= band(1) && ...
    plant.referencePeak_A <= band(2);
summary.target_native_IdcL_error_vs_cont_A = peak-continuousPeak;
summary.target_common_IdcL_error_vs_cont_A = ...
    summary.target_common_IdcL_peak_A- ...
    summary.target_common_IdcL_peak_A(continuousIndex);
convergence = struct('discrete_peak_1us_A',discrete(1), ...
    'discrete_peak_0p5us_A',discrete(2), ...
    'discrete_peak_0p25us_A',discrete(3), ...
    'continuous_peak_A',continuousPeak, ...
    'difference_1us_to_0p5us_A',d10, ...
    'difference_0p5us_to_0p25us_A',d05, ...
    'monotonic_discrete_convergence',monotonic, ...
    'richardson_order',order,'richardson_peak_A',richardson, ...
    'physical_interval_low_A',band(1), ...
    'physical_interval_high_A',band(2), ...
    'approved_E6_peak_A',plant.referencePeak_A, ...
    'reference_peak_in_interval',inBand, ...
    'conclusion_applicable',fairness.pass);
end

function plan = execution_plan(caseId,plant,cases)
plan = struct('schema','v003_4cell_solver_convergence_plan_v1', ...
    'case_id',char(caseId),'switching_model',true,'full_sst',false, ...
    'fixed_open_loop_action','held(phi=3,delta=2) to (phi=3,delta=0)', ...
    'source_start_s',plant.sourceStart_s, ...
    'source_target_decision_s',plant.sourceTargetDecision_s, ...
    'source_target_latch_s',plant.sourceTargetLatch_s, ...
    'source_stop_s',plant.sourceStop_s, ...
    'prewarm_duration_s',plant.sourceTargetDecision_s-plant.sourceStart_s, ...
    'gate_grid_s',plant.Ts_power_s, ...
    'model_file',relative_path(plant.modelFile,plant.repoRoot), ...
    'controller_file',relative_path(plant.controllerFile,plant.repoRoot), ...
    'fixture_file',relative_path(plant.fixtureFile,plant.repoRoot), ...
    'independent_initialization',true,'simstate_reuse',false, ...
    'hidden_powergui_state_injection',false, ...
    'transformer_state_policy', ...
    'public block defaults plus fixed 18.9 ms physical warmup', ...
    'configurations',cases, ...
    'estimated_total_steps',sum([cases.estimated_steps]), ...
    'estimated_native_log_MiB',sum([cases.estimated_native_log_MiB]), ...
    'fail_fast',true);
end

function [energy,pPrimary,pSecondary,pCopper] = energy_trajectory( ...
    t,Vlv,Vpri,IdcL,Isec,IpriDc,IsecDc,plant)
parameters = physical_parameters();
matrices = v003_dab_coupled_matrices(parameters);
n = parameters.n_primary_secondary;
Wmag = zeros(numel(t),1);
pCopper = zeros(numel(t),1);
for module = 1:plant.N
    x = [IdcL(:,module) Isec(:,module)/n];
    Wmag = Wmag+0.5*sum((x*matrices.M_H).*x,2);
    pCopper = pCopper+sum((x*matrices.R_Ohm).*x,2);
end
Wc1 = 0.5*plant.C1_F*sum(Vpri.^2,2);
Wlv = 0.5*plant.Clv_eq_F*Vlv.^2;
energy = [Wc1 Wlv Wmag];
pPrimary = sum(Vpri.*IpriDc,2);
pSecondary = Vlv.*sum(IsecDc,2);
end

function parameters = physical_parameters()
parameters = struct('n_primary_secondary',833.0/800.0, ...
    'L_external_H',2.5e-6,'L_primary_leakage_H',5.3e-6, ...
    'L_secondary_leakage_H',5.0e-6,'L_magnetizing_H',0.5e-3, ...
    'R_primary_winding_Ohm',5.0e-3, ...
    'R_secondary_winding_Ohm',4.8e-3, ...
    'switch_Ron_Ohm',1.0e-3,'time_step_s',1.0e-6);
end

function closure = energy_closure(t,pPrimary,pSecondary,pCopper,energy,lo,hi)
mask = t >= lo-1.0e-12 & t <= hi+1.0e-12;
tt = t(mask);
Eprimary = trapz(tt,pPrimary(mask));
Esecondary = trapz(tt,pSecondary(mask));
Ecopper = trapz(tt,pCopper(mask));
Wmag = energy(mask,3);
dWmag = Wmag(end)-Wmag(1);
error = Eprimary-Esecondary-Ecopper-dWmag;
through = trapz(tt,0.5*(abs(pPrimary(mask))+abs(pSecondary(mask))));
closure = struct('primary_input_J',Eprimary, ...
    'secondary_output_J',Esecondary,'copper_loss_J',Ecopper, ...
    'magnetic_delta_J',dWmag,'error_J',error, ...
    'ratio',abs(error)/max(through,eps));
end

function audit = gate_grid_audit(out,plant)
allEdges = zeros(0,1);
for gate = 1:4
    signal = out.(sprintf('solver_gate%d',gate));
    [t,data] = ts_matrix(signal);
    changed = [false;any(abs(diff(data,1,1)) > 0.5,2)];
    allEdges = [allEdges;t(changed)]; %#ok<AGROW>
end
if isempty(allEdges)
    maxError = 0.0;
else
    maxError = max(abs(allEdges/plant.Ts_power_s- ...
        round(allEdges/plant.Ts_power_s)))*plant.Ts_power_s;
end
audit = struct('edge_count',numel(allEdges), ...
    'max_grid_error_s',maxError,'pass',maxError <= 1.0e-12);
end

function jump = edge_state_jump(t,IdcL,Isec,edge,module)
before = find(t < edge-1.0e-15,1,'last');
after = find(t >= edge-1.0e-15,1,'first');
assert(~isempty(before) && ~isempty(after),'V003:SolverConv:EdgeWindow', ...
    'Target latch edge is outside the saved trajectory.');
jump = struct('primary_A',IdcL(after,module)-IdcL(before,module), ...
    'secondary_A',Isec(after,module)-Isec(before,module));
end

function state = state_at(t,Vlv,Vpri,IdcL,Isec,time)
state = struct('time_s',time,'Vlv_V',interp1(t,Vlv,time,'linear'), ...
    'Vpri_V',interp1(t,Vpri,time,'linear'), ...
    'IdcL_A',interp1(t,IdcL,time,'linear'), ...
    'Isec_A',interp1(t,Isec,time,'linear'));
end

function tableValue = signal_table(configuration,t,Vlv,Vpri,IdcL,Isec, ...
    energy,pPrimary,pSecondary,pCopper)
n = numel(t);
tableValue = table(repmat(configuration,n,1),t,Vlv, ...
    'VariableNames',{'configuration','time_s','Vlv_V'});
for module = 1:4
    tableValue.(sprintf('Vpri_%02d_V',module)) = Vpri(:,module);
    tableValue.(sprintf('IdcL_%02d_A',module)) = IdcL(:,module);
    tableValue.(sprintf('Isec_%02d_A',module)) = Isec(:,module);
end
tableValue.C1_energy_J = energy(:,1);
tableValue.LV_energy_J = energy(:,2);
tableValue.magnetic_energy_J = energy(:,3);
tableValue.Pprimary_W = pPrimary;
tableValue.Psecondary_W = pSecondary;
tableValue.Pcopper_W = pCopper;
end

function [peak,time] = absolute_peak(t,data,mask)
rows = find(mask);
[peak,linearIndex] = max(abs(data(rows,:)),[],'all');
[row,~] = ind2sub([numel(rows) size(data,2)],linearIndex);
time = t(rows(row));
end

function data = align_signal(signal,time)
[sourceTime,sourceData] = ts_matrix(signal);
if isequal(sourceTime,time)
    data = sourceData;
else
    data = interp1(sourceTime,sourceData,time,'linear');
end
end

function [time,data] = ts_matrix(signal)
assert(isa(signal,'timeseries'),'V003:SolverConv:Timeseries', ...
    'Expected a timeseries log.');
time = signal.Time(:);
data = squeeze(signal.Data);
if isvector(data)
    data = data(:);
elseif size(data,1) ~= numel(time) && size(data,2) == numel(time)
    data = data.';
end
[time,lastRow] = unique(time,'last');
data = data(lastRow,:);
end

function plot_common(data,plant,path)
figureValue = figure('Visible','off','Color','w','Position',[50 50 1100 800]);
cleanup = onCleanup(@() close(figureValue));
layout = tiledlayout(4,1,'TileSpacing','compact','Padding','compact');
ids = unique(data.configuration,'stable');
for index = 1:numel(ids)
    rows = data.configuration == ids(index);
    timeUs = (data.time_s(rows)-plant.targetLatch_s)*1.0e6;
    nexttile(1); hold on; plot(timeUs,data.IdcL_03_A(rows),'LineWidth',1.1);
    nexttile(2); hold on; plot(timeUs,data.Isec_03_A(rows),'LineWidth',1.1);
    nexttile(3); hold on; plot(timeUs,data.Vpri_03_V(rows),'LineWidth',1.1);
    nexttile(4); hold on; plot(timeUs,data.Vlv_V(rows),'LineWidth',1.1);
end
nexttile(1); ylabel('IdcL_3 (A)'); xline(0,'k:');
nexttile(2); ylabel('Isec_3 (A)'); xline(0,'k:');
nexttile(3); ylabel('Vpri_3 (V)'); xline(0,'k:');
nexttile(4); ylabel('LVdc (V)'); xlabel('Time from target latch (us)'); xline(0,'k:');
legend(nexttile(1),ids,'Location','best');
title(layout,'Fixed E6 action: solver convergence at source 0.498900 s');
exportgraphics(figureValue,path,'Resolution',160);
clear cleanup
end

function close_loaded(modelName)
if bdIsLoaded(modelName)
    close_system(modelName,0);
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
