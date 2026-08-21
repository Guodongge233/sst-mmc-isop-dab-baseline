function result = run_v003_e45_4cell_switched_case(caseId,mode)
%RUN_V003_E45_4CELL_SWITCHED_CASE Run the reduced switched S6/E4/E5 bench.

arguments
    caseId (1,1) string
    mode (1,1) double {mustBeMember(mode,0:2)}
end
repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
plant = v003_e45_4cell_switched_plant();
assert(isfile(plant.modelFile),'V003:E45Bench:MissingModel', ...
    'Build the four-cell switched model before running a case.');
values = init_v003_e45_4cell_defaults(mode);

clear ISOP_DAB_Controller_v003_e45_4cell
in = Simulink.SimulationInput(plant.modelName);
in = in.setModelParameter('StopTime',num2str(plant.stopTime_s,17));
names = fieldnames(values);
for index = 1:numel(names)
    in = in.setVariable(names{index},values.(names{index}));
end
for module = 1:plant.N
    capacitorBlock = sprintf('%s/ISOP_DAB_4/DAB%d/Series RLC Branch2', ...
        plant.modelName,module);
    in = in.setBlockParameter(capacitorBlock,'InitialVoltage', ...
        num2str(plant.initial_Vpri_V(module),17));
end

timer = tic;
out = sim(in);
elapsed = toc(timer);
result = compute_metrics(out,plant,mode,elapsed);
trace = compact_trace(out,plant);

outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'E45_4cell_switched',char(caseId));
if ~exist(outDir,'dir')
    mkdir(outDir);
end
metricsFile = fullfile(outDir,[char(caseId) '_metrics.csv']);
traceFile = fullfile(outDir,[char(caseId) '_trace.csv']);
manifestFile = fullfile(outDir,[char(caseId) '_manifest.json']);
plotFile = fullfile(outDir,[char(caseId) '_waveforms.png']);
writetable(struct2table(result,'AsArray',true),metricsFile);
writetable(trace,traceFile);
plot_trace(trace,plant,plotFile);

manifest = struct();
manifest.schema = 'v003_e45_4cell_switched_case_v1';
manifest.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
manifest.case_id = char(caseId);
manifest.mode = mode;
manifest.mode_name = mode_name(mode);
manifest.common_s6_warmup_s = values.E45TB_ModeSwitchTime_s;
manifest.electrical_warmup_s = plant.warmupTime_s;
manifest.switching_model = true;
manifest.full_sst = false;
manifest.module_count = plant.N;
manifest.model_file = relative_path(plant.modelFile,repoRoot);
manifest.controller_file = relative_path(plant.controllerFile,repoRoot);
manifest.shared_algorithm_file = ...
    'controllers/v003_dab_e5_select_one_codegen.m';
manifest.shared_gate_file = ...
    'controllers/v003_dab_eps_gates_n_codegen.m';
manifest.model_sha256 = v003_sha256_file(plant.modelFile);
manifest.controller_sha256 = v003_sha256_file(plant.controllerFile);
manifest.shared_algorithm_sha256 = v003_sha256_file(fullfile(repoRoot, ...
    'controllers','v003_dab_e5_select_one_codegen.m'));
manifest.physics = struct('C1_per_module_F',plant.C1_F, ...
    'C2_per_module_F',plant.C2_F,'Clv_equivalent_F',plant.Clv_eq_F, ...
    'fs_Hz',plant.fs_Hz,'gate_step_s',plant.Ts_power_s, ...
    'Vpri_nominal_V',plant.Vpri_nom_V,'Vlv_nominal_V',plant.Vlv_ref_V, ...
    'source_time_s',plant.source_time_s, ...
    'Vmvdc_nominal_V',plant.Vmvdc_nom_V, ...
    'initial_Vpri_V',plant.initial_Vpri_V, ...
    'initial_IdcL_A',plant.initial_IdcL_A, ...
    'initial_Isec_A',plant.initial_Isec_A, ...
    'initial_Imag_A',plant.initial_Imag_A, ...
    'initial_phi_level',plant.initial_phi_level, ...
    'initial_delta_level',plant.initial_delta_level, ...
    'electrical_current_state_restore','not_applied_dependent_SPS_state', ...
    'source_module_indices',plant.source_module_indices, ...
    'rated_power_W',plant.P_rated_W);
manifest.metrics_file = relative_path(metricsFile,repoRoot);
manifest.trace_file = relative_path(traceFile,repoRoot);
manifest.plot_file = relative_path(plotFile,repoRoot);
write_json(manifestFile,manifest);

fprintf(['%s (%s): runtime %.2f s, IdcL %.3f A, Isec %.3f A, ' ...
    'LVdc %.3f..%.3f V, substitutions %.0f, unresolved %.0f, ' ...
    'final delta max %.0f.\n'],caseId,mode_name(mode),elapsed, ...
    result.IdcL_peak_A,result.Isec_peak_A,result.Vlv_min_V, ...
    result.Vlv_max_V,result.substitution_action_count, ...
    result.unresolved_action_count,result.final_delta_max_level);
end

function result = compute_metrics(out,plant,mode,elapsed)
[t,Vlv] = ts_matrix(out.iso_vlv);
[~,ILoad] = ts_matrix(out.iso_iload);
[~,Vpri] = ts_matrix(out.iso_vpri);
[~,IdcL] = ts_matrix(out.iso_idcl);
[~,Isec] = ts_matrix(out.iso_idcsec);
[~,IpriDc] = ts_matrix(out.iso_ipridc);
[~,IsecDc] = ts_matrix(out.iso_isecdc);
[tDbg,dbg] = ts_matrix(out.iso_dbg);
assert(size(Vpri,2) == plant.N && size(IdcL,2) == plant.N && ...
    size(Isec,2) == plant.N,'V003:E45Bench:SignalWidth', ...
    'The switched bench must log four DAB modules.');
assert(size(dbg,2) == 36,'V003:E45Bench:DbgWidth', ...
    'The E45 controller DBG width must be 36.');

Vlv = Vlv(:,1); ILoad = ILoad(:,1);
task = t >= plant.warmupTime_s+0.001;
pPrimary = sum(Vpri.*IpriDc,2);
pSecondary = Vlv.*sum(IsecDc,2);
pNetLoad = Vlv.*ILoad;
pLoad = interp1(tDbg,dbg(:,5),t,'previous','extrap');
n = 833.0/800.0;
parameters = physical_parameter_struct();
matrices = v003_dab_coupled_matrices(parameters);
magneticEnergy = zeros(numel(t),1);
copperPower = zeros(numel(t),1);
for module = 1:plant.N
    x = [IdcL(:,module),(Isec(:,module)/n)];
    magneticEnergy = magneticEnergy+0.5*sum((x*matrices.M_H).*x,2);
    copperPower = copperPower+sum((x*matrices.R_Ohm).*x,2);
end
energyError = trapz(t(task),pPrimary(task)-pSecondary(task)- ...
    copperPower(task))-(magneticEnergy(find(task,1,'last'))- ...
    magneticEnergy(find(task,1,'first')));
throughEnergy = trapz(t(task),0.5*(abs(pPrimary(task))+ ...
    abs(pSecondary(task))));

taskDbg = tDbg >= plant.warmupTime_s+0.001;
delta = dbg(:,25:28);
phi = dbg(:,21:24);
phiNext = dbg(:,29:32);
deltaNext = dbg(:,33:36);
decision = [true;diff(dbg(:,14)) > 0.5*plant.Ts_power_s] & taskDbg;
result = struct();
result.case_mode = mode_name(mode);
result.mode = mode;
result.module_count = plant.N;
result.stop_time_s = t(end);
result.runtime_s = elapsed;
result.C1_per_module_F = plant.C1_F;
result.C2_per_module_F = plant.C2_F;
result.Clv_equivalent_F = plant.Clv_eq_F;
result.Pload_mean_W = mean(pLoad(task));
result.Pload_peak_W = max(pLoad(task));
result.Pprimary_mean_W = mean(pPrimary(task));
result.Psecondary_mean_W = mean(pSecondary(task));
result.power_tracking_rms_W = sqrt(mean((pSecondary(task)-pLoad(task)).^2));
result.power_closure_error_J = energyError;
result.power_closure_ratio = abs(energyError)/max(throughEnergy,1.0);
result.IdcL_peak_A = max(abs(IdcL(task,:)),[],'all');
result.Isec_peak_A = max(abs(Isec(task,:)),[],'all');
result.IdcL_rms_max_A = max(sqrt(mean(IdcL(task,:).^2,1)));
result.Isec_rms_max_A = max(sqrt(mean(Isec(task,:).^2,1)));
result.IdcL_limit_A = plant.primary_limit_A;
result.Isec_limit_A = plant.secondary_limit_A;
result.Vlv_mean_V = mean(Vlv(task));
result.Vlv_min_V = min(Vlv(task));
result.Vlv_max_V = max(Vlv(task));
result.Vlv_pp_V = result.Vlv_max_V-result.Vlv_min_V;
result.Vpri_min_V = min(Vpri(task,:),[],'all');
result.Vpri_max_V = max(Vpri(task,:),[],'all');
result.Vpri_std_mean_V = mean(std(Vpri(task,:),0,2));
result.phi_max_level = max(round(phi(taskDbg,:)/(2.0*pi/50.0)), ...
    [],'all');
result.delta_max_level = max(delta(taskDbg,:),[],'all');
result.nonzero_delta_fraction = mean(delta(taskDbg,:) > 0.5,'all');
result.control_decision_count = sum(decision);
if round(mode) == 2
    result.substitution_action_count = dbg(end,10);
    result.unresolved_action_count = dbg(end,11);
    result.first_substitution_s = first_event_time(tDbg, ...
        [false;diff(dbg(:,10)) > 0.5]);
    result.first_unresolved_s = first_event_time(tDbg, ...
        [false;diff(dbg(:,11)) > 0.5]);
else
    result.substitution_action_count = sum(dbg(decision,10));
    result.unresolved_action_count = sum(dbg(decision,11));
    result.first_substitution_s = first_event_time(tDbg, ...
        decision & dbg(:,10) > 0.5);
    result.first_unresolved_s = first_event_time(tDbg, ...
        decision & dbg(:,11) > 0.5);
end
result.simultaneous_phi_delta_plan_count = sum(decision & ...
    any(abs(phiNext-phi) > 1.0e-12,2) & ...
    any(abs(deltaNext-delta) > 0.5,2));
result.final_delta_max_level = max(delta(end,:));
result.model_primary_error_rms_W = sqrt(mean(( ...
    dbg(taskDbg,3)-dbg(taskDbg,2)).^2));
result.Pnet_load_mean_W = mean(pNetLoad(task));
result.e5_candidate_evaluation_count = dbg(end,17);
result.finite = all(isfinite([Vlv;Vpri(:);IdcL(:);Isec(:)]));
end

function trace = compact_trace(out,plant)
[t,Vlv] = ts_matrix(out.iso_vlv);
[~,ILoad] = ts_matrix(out.iso_iload);
[~,Vpri] = ts_matrix(out.iso_vpri);
[~,IdcL] = ts_matrix(out.iso_idcl);
[~,Isec] = ts_matrix(out.iso_idcsec);
[~,IpriDc] = ts_matrix(out.iso_ipridc);
[~,IsecDc] = ts_matrix(out.iso_isecdc);
[tDbg,dbg] = ts_matrix(out.iso_dbg);
keep = unique([1:10:numel(t),numel(t)]).';
dbgKeep = interp1(tDbg,dbg,t(keep),'previous','extrap');
trace = table(t(keep),Vlv(keep),dbgKeep(:,5),Vlv(keep).*ILoad(keep), ...
    sum(Vpri(keep,:).*IpriDc(keep,:),2), ...
    Vlv(keep).*sum(IsecDc(keep,:),2), ...
    min(Vpri(keep,:),[],2),max(Vpri(keep,:),[],2), ...
    max(abs(IdcL(keep,:)),[],2),max(abs(Isec(keep,:)),[],2), ...
    max(dbgKeep(:,21:24),[],2),max(dbgKeep(:,25:28),[],2), ...
    dbgKeep(:,10),dbgKeep(:,11),dbgKeep(:,2),dbgKeep(:,3), ...
    repmat(plant.C2_F,numel(keep),1), ...
    'VariableNames',{'time_s','Vlv_V','Pload_W','Pnet_load_W', ...
    'Pprimary_W', ...
    'Psecondary_W','Vpri_min_V','Vpri_max_V','IdcL_abs_max_A', ...
    'Isec_abs_max_A','phi_active_max_rad','delta_active_max_level', ...
    'substitution_count','unresolved_count','Pmodel_W', ...
    'Pprimary_filter_W','C2_per_module_F'});
for module = 1:plant.N
    trace.(sprintf('Vpri_%02d_V',module)) = Vpri(keep,module);
    trace.(sprintf('IdcL_%02d_A',module)) = IdcL(keep,module);
    trace.(sprintf('Isec_%02d_A',module)) = Isec(keep,module);
    trace.(sprintf('phi_active_%02d_rad',module)) = dbgKeep(:,20+module);
    trace.(sprintf('delta_active_%02d_level',module)) = dbgKeep(:,24+module);
    trace.(sprintf('phi_next_%02d_rad',module)) = dbgKeep(:,28+module);
    trace.(sprintf('delta_next_%02d_level',module)) = dbgKeep(:,32+module);
end
end

function value = first_event_time(time,mask)
index = find(mask,1);
if isempty(index)
    value = NaN;
else
    value = time(index);
end
end

function plot_trace(trace,plant,path)
figure('Visible','off','Color','w','Position',[100 100 1150 850]);
tiledlayout(3,1,'TileSpacing','compact','Padding','compact');
nexttile;
plot(trace.time_s,trace.IdcL_abs_max_A,'LineWidth',1.2); hold on;
plot(trace.time_s,trace.Isec_abs_max_A,'LineWidth',1.2);
yline(plant.primary_limit_A,'--'); yline(plant.secondary_limit_A,'--');
ylabel('current (A)'); legend('IdcL','Isec','IdcL limit','Isec limit'); grid on;
nexttile;
plot(trace.time_s,trace.Vlv_V,'LineWidth',1.2); hold on;
plot(trace.time_s,trace.Vpri_min_V,'LineWidth',1.0);
plot(trace.time_s,trace.Vpri_max_V,'LineWidth',1.0);
ylabel('voltage (V)'); legend('LVdc','Vpri min','Vpri max'); grid on;
nexttile;
stairs(trace.time_s,trace.phi_active_max_rad,'LineWidth',1.1); hold on;
stairs(trace.time_s,trace.delta_active_max_level,'LineWidth',1.1);
plot(trace.time_s,trace.unresolved_count,'LineWidth',1.0);
xlabel('time (s)'); ylabel('command / count');
legend('phi max (rad)','delta max level','unresolved'); grid on;
exportgraphics(gcf,path,'Resolution',160);
close(gcf);
end

function parameters = physical_parameter_struct()
parameters = struct('time_step_s',1.0e-6, ...
    'n_primary_secondary',833.0/800.0,'L_external_H',2.5e-6, ...
    'L_primary_leakage_H',5.3e-6,'L_secondary_leakage_H',5.0e-6, ...
    'L_magnetizing_H',0.5e-3,'R_primary_winding_Ohm',5.0e-3, ...
    'R_secondary_winding_Ohm',4.8e-3,'switch_Ron_Ohm',1.0e-5);
end

function name = mode_name(mode)
names = {'S6_SPS','E4_fixed_phi_allocator','E5_joint_candidate'};
name = names{round(mode)+1};
end

function [t,data] = ts_matrix(signal)
t = signal.Time(:);
data = signal.Data;
if ndims(data) == 3 && size(data,3) == numel(t)
    data = squeeze(data(:,1,:)).';
elseif isvector(data)
    data = data(:);
else
    data = reshape(data,numel(t),[]);
end
end

function value = relative_path(path,root)
value = strrep(path,[root filesep],'');
value = strrep(value,'\','/');
end

function write_json(path,value)
textValue = jsonencode(value,'PrettyPrint',true);
fid = fopen(path,'w');
assert(fid >= 0,'V003:E45Bench:JsonOpen','Cannot write %s.',path);
cleanup = onCleanup(@() fclose(fid));
fwrite(fid,textValue,'char');
clear cleanup
end
