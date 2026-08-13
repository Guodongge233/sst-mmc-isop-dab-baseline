function result = run_v003_micro_dab_case(caseId,balanceMode)
%RUN_V003_MICRO_DAB_CASE Validate the four-cell, 1 kW switching model.

arguments
    caseId (1,1) string = "M0_4cell_1kW_proposed"
    balanceMode (1,1) double {mustBeMember(balanceMode,0:3)} = 3
end

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
plant = v003_micro_dab_plant();
init_v003_micro_dab_defaults();
assert(isfile(plant.modelFile),'V003:MicroDab:MissingModel', ...
    'Build the micro model first.');

clear ISOP_DAB_Controller_v003_micro
clear ISOP_DAB_Controller_v003_comparison
in = Simulink.SimulationInput(plant.modelName);
in = in.setModelParameter('StopTime',num2str(plant.stopTime_s,17));
in = in.setVariable('MICRODAB_BalanceMode',balanceMode);

timer = tic;
out = sim(in);
elapsed = toc(timer);
result = compute_metrics(out,caseId,balanceMode,plant,elapsed);

outDir = fullfile(repoRoot,'results','micro_dab_v003',char(caseId));
if ~exist(outDir,'dir')
    mkdir(outDir);
end
metricsFile = fullfile(outDir,[char(caseId) '_metrics.csv']);
writetable(struct2table(result,'AsArray',true),metricsFile);
trace = compact_trace(out);
traceFile = fullfile(outDir,[char(caseId) '_trace.csv']);
writetable(trace,traceFile);
moduleTrace = compact_module_trace(out); %#ok<NASGU>
moduleFile = fullfile(outDir,[char(caseId) '_module_trace.mat']);
save(moduleFile,'moduleTrace','-v7');

manifest = struct();
manifest.schema = 'v003_micro_dab_case_v1';
manifest.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
manifest.case_id = char(caseId);
manifest.model_file = relative_path(plant.modelFile,repoRoot);
manifest.controller_file = relative_path(plant.controllerFile,repoRoot);
manifest.model_sha256 = v003_sha256_file(plant.modelFile);
manifest.controller_sha256 = v003_sha256_file(plant.controllerFile);
comparisonControllerFile = fullfile(repoRoot,'controllers', ...
    'ISOP_DAB_Controller_v003_comparison.m');
manifest.comparison_controller_file = relative_path( ...
    comparisonControllerFile,repoRoot);
manifest.comparison_controller_sha256 = v003_sha256_file( ...
    comparisonControllerFile);
manifest.balance_mode = balanceMode;
manifest.balance_mode_name = balance_mode_name(balanceMode);
manifest.module_count = plant.N;
manifest.rated_power_W = plant.P_rated_W;
manifest.input_voltage_V = plant.Vmvdc_nom_V;
manifest.output_voltage_V = plant.Vlv_ref_V;
manifest.Cpri_per_module_F = plant.Cpri_per_module_F;
manifest.Clv_per_module_F = plant.Clv_per_module_F;
manifest.Clv_equivalent_F = plant.N*plant.Clv_per_module_F;
manifest.Lsigma_H = plant.Lsigma_H;
manifest.turns_ratio = plant.turns_ratio;
manifest.has_mmc = false;
manifest.has_dedicated_mvdc_capacitor = false;
manifest.mvdc_source_numerical_series_resistance_Ohm = 1.0e-3;
manifest.metrics_file = relative_path(metricsFile,repoRoot);
manifest.trace_file = relative_path(traceFile,repoRoot);
manifest.module_trace_file = relative_path(moduleFile,repoRoot);
write_json(fullfile(outDir,[char(caseId) '_manifest.json']),manifest);
save(fullfile(outDir,[char(caseId) '_result.mat']), ...
    'result','manifest','-v7');

fprintf(['%s: pass=%d, Vlv %.3f..%.3f V (pp %.3f V), ' ...
    'Pfull %.2f W, Vpri std mean/max %.3f/%.3f V, ' ...
    'IdcL raw %.3f A\n'],caseId,result.pass, ...
    result.task_vlv_min_V,result.task_vlv_max_V, ...
    result.task_vlv_pp_V,result.Pload_full_mean_W, ...
    result.task_vpri_std_mean_V,result.task_vpri_std_max_V, ...
    result.IdcL_raw_peak_A);
end

function result = compute_metrics(out,caseId,mode,plant,elapsed)
[t,vLv] = ts_matrix(out.iso_vlv);
[~,iLoad] = ts_matrix(out.iso_iload);
[~,vMvdc] = ts_matrix(out.iso_mvdc_cmd);
[tVpri,vPri] = ts_matrix(out.iso_vpri);
[tIdc,idcL] = ts_matrix(out.iso_idcl);
[~,iPriDc] = ts_matrix(out.iso_ipridc);
[~,iSecDc] = ts_matrix(out.iso_isecdc);
[tDbg,dbg] = ts_matrix(out.iso_dbg);

assert(size(vPri,2) == plant.N,'V003:MicroDab:VpriWidth', ...
    'Vpri must contain four module voltages.');
assert(size(idcL,2) == plant.N,'V003:MicroDab:IdcLWidth', ...
    'IdcL must contain four module currents.');
assert(size(dbg,2) == 21,'V003:MicroDab:DbgWidth', ...
    'Micro controller DBG must have 21 channels.');

vLv = vLv(:,1);
iLoad = iLoad(:,1);
vMvdc = vMvdc(:,1);
pLoad = vLv.*max(iLoad,0.0);
pPri = sum(vPri.*iPriDc,2);
pSec = interp1(t,vLv,tVpri,'linear','extrap').*sum(iSecDc,2);
vPriStd = std(vPri,0,2);
wPri = 0.5*plant.Cpri_per_module_F*vPri.^2;
wPriStd = std(wPri,0,2);

normal = t >= 2.0e-3;
task = t >= 0.020 & t <= 0.160;
full = t >= 0.080 & t <= 0.100;
normalVpri = tVpri >= 2.0e-3;
taskVpri = tVpri >= 0.020 & tVpri <= 0.160;
taskIdc = tIdc >= 0.020 & tIdc <= 0.160;
taskDbg = tDbg >= 0.020 & tDbg <= 0.160;

[rawPeak,rawIndex] = max(abs(idcL),[],'all','linear');
[rawRow,rawModule] = ind2sub(size(idcL),rawIndex);
[normalPeak,normalIndex] = max(abs(idcL(normalVpri,:)), ...
    [],'all','linear');
normalRows = find(normalVpri);
[normalLocalRow,normalModule] = ind2sub( ...
    [numel(normalRows),plant.N],normalIndex);

result = struct();
result.case_id = char(caseId);
result.balance_mode = mode;
result.balance_mode_name = balance_mode_name(mode);
result.stop_time_s = t(end);
result.elapsed_s = elapsed;
result.module_count = plant.N;
result.rated_power_W = plant.P_rated_W;
result.mvdc_mean_V = mean(vMvdc(normal));
result.mvdc_min_V = min(vMvdc(normal));
result.mvdc_max_V = max(vMvdc(normal));
result.mvdc_pp_V = result.mvdc_max_V-result.mvdc_min_V;
result.task_vlv_mean_V = mean(vLv(task));
result.task_vlv_min_V = min(vLv(task));
result.task_vlv_max_V = max(vLv(task));
result.task_vlv_pp_V = result.task_vlv_max_V-result.task_vlv_min_V;
result.task_vlv_rms_error_V = sqrt(mean(( ...
    vLv(task)-plant.Vlv_ref_V).^2));
result.task_vlv_iae_Vs = trapz(t(task),abs( ...
    vLv(task)-plant.Vlv_ref_V));
result.task_vlv_within_2pct = result.task_vlv_min_V >= ...
    0.98*plant.Vlv_ref_V && result.task_vlv_max_V <= ...
    1.02*plant.Vlv_ref_V;
result.task_vlv_within_1pct = result.task_vlv_min_V >= ...
    0.99*plant.Vlv_ref_V && result.task_vlv_max_V <= ...
    1.01*plant.Vlv_ref_V;
result.Pload_peak_W = max(pLoad(task));
result.Pload_full_mean_W = mean(pLoad(full));
result.Pprimary_task_mean_W = mean(pPri(taskVpri));
result.Psecondary_task_mean_W = mean(pSec(taskVpri));
result.Vpri_raw_min_V = min(vPri,[],'all');
result.Vpri_raw_max_V = max(vPri,[],'all');
result.Vpri_normal_min_V = min(vPri(normalVpri,:),[],'all');
result.Vpri_normal_max_V = max(vPri(normalVpri,:),[],'all');
result.task_vpri_min_V = min(vPri(taskVpri,:),[],'all');
result.task_vpri_max_V = max(vPri(taskVpri,:),[],'all');
result.task_vpri_std_mean_V = mean(vPriStd(taskVpri));
result.task_vpri_std_max_V = max(vPriStd(taskVpri));
result.task_vpri_std_iae_Vs = trapz( ...
    tVpri(taskVpri),vPriStd(taskVpri));
result.task_wpri_std_mean_J = mean(wPriStd(taskVpri));
result.task_wpri_std_max_J = max(wPriStd(taskVpri));
result.IdcL_raw_peak_A = rawPeak;
result.IdcL_raw_peak_time_s = tIdc(rawRow);
result.IdcL_raw_peak_module = rawModule;
result.IdcL_normal_peak_A = normalPeak;
result.IdcL_normal_peak_time_s = tIdc(normalRows(normalLocalRow));
result.IdcL_normal_peak_module = normalModule;
result.IdcL_task_rms_max_A = max(sqrt(mean(idcL(taskIdc,:).^2,1)));
result.phi_min_rad = min(dbg(taskDbg,18:21),[],'all');
result.phi_max_rad = max(dbg(taskDbg,18:21),[],'all');
result.phi_saturation_ratio = mean(dbg(taskDbg,5));
result.Pcmd_saturation_ratio = mean(dbg(taskDbg,6));
result.controller_enabled_final = dbg(end,7);
result.numerical_initial_vpri_sample_max_V = max(vPri(1,:));
result.numerical_initial_vpri_settled_100us_max_V = ...
    max(vPri(find(tVpri >= 100e-6,1),:));
result.power_pass = result.Pload_full_mean_W >= ...
    0.98*plant.P_rated_W && result.Pload_full_mean_W <= ...
    1.02*plant.P_rated_W;
result.raw_current_pass = rawPeak <= plant.primary_peak_limit_A;
result.vpri_task_pass = result.task_vpri_min_V >= ...
    0.70*plant.Vpri_nom_V && result.task_vpri_max_V <= ...
    1.30*plant.Vpri_nom_V && result.task_vpri_std_max_V <= 12.0;
result.saturation_pass = result.phi_saturation_ratio < 0.10 && ...
    result.Pcmd_saturation_ratio < 0.10;
result.finite_pass = all(isfinite([vLv;vPri(:);idcL(:)]));
result.pass = result.task_vlv_within_2pct && result.power_pass && ...
    result.raw_current_pass && result.vpri_task_pass && ...
    result.saturation_pass && result.finite_pass;
end

function trace = compact_trace(out)
[t,vLv] = ts_matrix(out.iso_vlv);
[~,iLoad] = ts_matrix(out.iso_iload);
[~,vMvdc] = ts_matrix(out.iso_mvdc_cmd);
[~,vPri] = ts_matrix(out.iso_vpri);
[~,idcL] = ts_matrix(out.iso_idcl);
[~,iPriDc] = ts_matrix(out.iso_ipridc);
[~,iSecDc] = ts_matrix(out.iso_isecdc);
[~,dbg] = ts_matrix(out.iso_dbg);
keep = unique([1:50:numel(t),numel(t)]).';
trace = table(t(keep),vMvdc(keep),vLv(keep), ...
    vLv(keep).*max(iLoad(keep),0.0),mean(vPri(keep,:),2), ...
    min(vPri(keep,:),[],2),max(vPri(keep,:),[],2), ...
    std(vPri(keep,:),0,2),max(abs(idcL(keep,:)),[],2), ...
    sum(vPri(keep,:).*iPriDc(keep,:),2), ...
    vLv(keep).*sum(iSecDc(keep,:),2),dbg(keep,2), ...
    min(dbg(keep,18:21),[],2),max(dbg(keep,18:21),[],2), ...
    'VariableNames',{'time_s','Vmvdc_V','Vlv_V','Pload_W', ...
    'Vpri_mean_V','Vpri_min_V','Vpri_max_V','Vpri_std_V', ...
    'IdcL_abs_max_A','Pprimary_W','Psecondary_W','Pmodel_W', ...
    'phi_min_rad','phi_max_rad'});
end

function moduleTrace = compact_module_trace(out)
[t,vPri] = ts_matrix(out.iso_vpri);
[~,idcL] = ts_matrix(out.iso_idcl);
[~,dbg] = ts_matrix(out.iso_dbg);
keep = unique([1:50:numel(t),numel(t)]).';
moduleTrace = struct('time_s',t(keep),'Vpri_V',vPri(keep,:), ...
    'IdcL_A',idcL(keep,:),'phi_rad',dbg(keep,18:21));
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

function name = balance_mode_name(mode)
names = {'none','equal_power','voltage_deviation_zero_sum', ...
    'proposed_energy_zero_sum'};
name = names{mode+1};
end

function value = relative_path(path,root)
value = strrep(path,[root filesep],'');
value = strrep(value,'\','/');
end

function write_json(path,value)
textValue = jsonencode(value,'PrettyPrint',true);
fid = fopen(path,'w');
assert(fid >= 0,'V003:MicroDab:JsonOpen','Cannot open %s.',path);
cleanup = onCleanup(@() fclose(fid));
fwrite(fid,textValue,'char');
clear cleanup
end
