function report = analyze_v003_dab_eps_feasibility( ...
    s6Checkpoint,s8Checkpoint,outputDir)
%ANALYZE_V003_DAB_EPS_FEASIBILITY Offline SPS/EPS feasibility study.
% This function reads saved checkpoints. It never invokes sim or changes a
% production controller, model, case, or runner route.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
s6Id = 'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast';
s8Id = 'S8_ac2_sps_state_current_0p52s_520uF';
if nargin < 1 || strlength(string(s6Checkpoint)) == 0
    s6Checkpoint = fullfile(repoRoot,'results','repaired_v003',s6Id, ...
        [s6Id '_raw_checkpoint.mat']);
end
if nargin < 2 || strlength(string(s8Checkpoint)) == 0
    s8Checkpoint = fullfile(repoRoot,'results','repaired_v003',s8Id, ...
        [s8Id '_raw_checkpoint.mat']);
end
if nargin < 3 || strlength(string(outputDir)) == 0
    outputDir = fullfile(repoRoot,'results','offline_dab_v003', ...
        'EPS_S6_S8_feasibility');
end
s6Checkpoint = char(string(s6Checkpoint));
s8Checkpoint = char(string(s8Checkpoint));
outputDir = char(string(outputDir));
if ~exist(outputDir,'dir')
    mkdir(outputDir);
end

parameters = v003_dab_physical_parameters_from_model();
s6Points = extract_s6_points(s6Checkpoint,parameters);
s8Point = extract_s8_lock_point(s8Checkpoint,parameters);
points = [s6Points; s8Point];

options = struct('phi_limit_rad',0.30*pi,'delta_limit_rad',0.50*pi, ...
    'power_tolerance_ratio',0.03,'power_tolerance_floor_W',2.0e3);
summary = table();
pareto = table();
scanReports = cell(numel(points),1);
for pointIndex = 1:numel(points)
    point = points(pointIndex);
    scan = v003_dab_eps_feasibility_scan(point.id,point.Vpri_V, ...
        point.Vlv_V,point.P_required_W,parameters,options);
    pointSummary = selected_summary(point,scan);
    summary = [summary; pointSummary]; %#ok<AGROW>
    pareto = [pareto; scan.pareto]; %#ok<AGROW>
    scanReports{pointIndex} = compact_scan_report(point,scan);
end

pointTable = struct2table(points);
pointFile = fullfile(outputDir,'representative_points.csv');
summaryFile = fullfile(outputDir,'sps_eps_summary.csv');
paretoFile = fullfile(outputDir,'eps_pareto.csv');
parameterFile = fullfile(outputDir,'model_parameter_evidence.json');
reportFile = fullfile(outputDir,'eps_feasibility_report.json');
plotFile = fullfile(outputDir,'eps_pareto.png');
writetable(pointTable,pointFile);
writetable(summary,summaryFile);
writetable(pareto,paretoFile);
write_json(parameterFile,parameters);
make_pareto_figure(points,summary,pareto,plotFile);

peakRows = summary.point_id == "s6_2p4MW_ramp_module4";
peakSps = summary(peakRows & summary.strategy == "SPS_best",:);
peakEps = summary(peakRows & summary.strategy == "EPS_min_Ipk",:);
peakReductionA = peakEps.Ipk_reduction_vs_SPS_A;
peakReductionRatio = peakEps.Ipk_reduction_vs_SPS_ratio;
peakPowerOkay = peakEps.within_power_tolerance;
s8Rows = summary.point_id == "s8_module14_lock_onset";
s8Eps = summary(s8Rows & summary.strategy == "EPS_min_Ipk",:);
s8RecoveryExists = s8Eps.within_power_tolerance && ...
    s8Eps.primary_peak_pass && s8Eps.secondary_peak_pass && ...
    abs(s8Eps.phi_rad) > 1.0e-12;

report = struct();
report.schema = 'v003_offline_symmetric_eps_feasibility_v1';
report.dynamic_switching_simulation_run = false;
report.production_route_modified = false;
report.source_s6_checkpoint = normalize_path(s6Checkpoint);
report.source_s8_checkpoint = normalize_path(s8Checkpoint);
report.bridge_definition = [ ...
    'Primary-side symmetric EPS uses leg shifts +/-delta/2. The primary ' ...
    'bridge is +V on [delta/2,pi-delta/2), zero around both half-cycle ' ...
    'boundaries, and -V on [pi+delta/2,2pi-delta/2). The secondary bridge ' ...
    'remains a square wave lagging the primary pulse center by external phi. ' ...
    'At 1 us resolution delta uses even edge-slot counts so both leg shifts ' ...
    'are integer slots and each cycle has exactly zero volt-seconds.'];
report.current_equation = 'di/dt=(Vp*sp-n*Vlv*ss-R*i)/L';
report.periodic_solution = [ ...
    'Each 1 us constant-voltage segment uses the exact RL exponential. ' ...
    'The affine one-cycle map is solved for i(T)=i(0); Ipk uses every ' ...
    'segment edge and Irms uses the exact integral of i(t)^2.'];
report.parameter_source = 'get_param on the production physical model';
report.parameters = parameters;
report.options = options;
report.points = points;
report.scans = [scanReports{:}];
report.peak_sps = table2struct(peakSps);
report.peak_eps_min_ipk = table2struct(peakEps);
report.peak_Ipk_reduction_A = peakReductionA;
report.peak_Ipk_reduction_ratio = peakReductionRatio;
report.peak_power_tolerance_pass = peakPowerOkay;
report.formal_eps_candidate_recommended = peakPowerOkay && ...
    (peakReductionA >= 5.0 || peakReductionRatio >= 0.03);
report.s8_lock_nonzero_eps_recovery_exists = s8RecoveryExists;
report.representative_points_csv = normalize_path(pointFile);
report.summary_csv = normalize_path(summaryFile);
report.pareto_csv = normalize_path(paretoFile);
report.parameter_evidence_json = normalize_path(parameterFile);
report.pareto_plot = normalize_path(plotFile);
write_json(reportFile,report);
report.report_json = normalize_path(reportFile);
disp(pointTable);
disp(summary);
disp(report);
end

function points = extract_s6_points(checkpointFile,parameters)
saved = load(checkpointFile,'out');
[tDbg,dbg] = v003_logged_signal(saved.out,'log_DBG');
[tVpri,vpri] = v003_logged_signal(saved.out,'log_Vpri');
[tIdcL,idcL] = v003_logged_signal(saved.out,'log_IdcL');
[tIsec,iSec] = v003_logged_signal(saved.out,'log_IdcSec');
controlTime = dbg(:,137);
decisionRows = find([false; diff(controlTime) > 0.5e-6]);

definitions = struct( ...
    'id',{'s6_low_load','s6_1p2MW_plateau', ...
    's6_2p4MW_ramp_module4','s6_2p4MW_plateau'}, ...
    'window',{[0.24 0.29],[0.33 0.37],[0.45665 0.45675],[0.49 0.515]}, ...
    'targetLoad',{0.30e6,1.20e6,2.12e6,2.40e6}, ...
    'center',{0.265,0.35,0.45670,0.5025}, ...
    'fixedModule',{0,0,4,0});
points = repmat(empty_point(),numel(definitions),1);
for index = 1:numel(definitions)
    definition = definitions(index);
    row = select_decision_row(dbg,controlTime,decisionRows, ...
        definition.window,definition.targetLoad,definition.center);
    snapshot = make_snapshot(dbg,row,tVpri,vpri,tIdcL,idcL,tIsec,iSec);
    [pRequired,pInput,pBalance] = module_power_targets( ...
        snapshot.Vpri_V,snapshot.Pload_W,parameters);
    if definition.fixedModule > 0
        module = definition.fixedModule;
        selectedPhi = sample_at(tDbg,dbg(:,112+module), ...
            snapshot.time_s+45.0e-6);
        selectedCycle = v003_dab_sps_cycle(snapshot.Vpri_V(module), ...
            snapshot.Vlv_V,selectedPhi,parameters);
        pRequired(module) = selectedCycle.Psecondary_W;
        targetBasis = 'executed SPS level at the next module boundary';
    else
        [~,module] = min(abs(pRequired-snapshot.Pload_W/24.0));
        targetBasis = 'series input share plus zero-sum C1 balance request';
    end
    points(index) = point_from_snapshot(definition.id, ...
        'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast', ...
        snapshot,module,pRequired,pInput,pBalance,targetBasis,parameters);
end
clear saved
end

function point = extract_s8_lock_point(checkpointFile,parameters)
saved = load(checkpointFile,'out');
[~,dbg] = v003_logged_signal(saved.out,'log_DBG');
[tVpri,vpri] = v003_logged_signal(saved.out,'log_Vpri');
[tIdcL,idcL] = v003_logged_signal(saved.out,'log_IdcL');
[tIsec,iSec] = v003_logged_signal(saved.out,'log_IdcSec');
controlTime = dbg(:,137);
decisionRows = find([false; diff(controlTime) > 0.5e-6]);
[~,nearest] = min(abs(controlTime(decisionRows)-0.42615));
row = decisionRows(nearest);
snapshot = make_snapshot(dbg,row,tVpri,vpri,tIdcL,idcL,tIsec,iSec);
[~,~,pBalance] = module_power_targets( ...
    snapshot.Vpri_V,snapshot.Pload_W,parameters);
quantum = 2.0*pi*parameters.fs_Hz*parameters.time_step_s;
recoveryPhi = snapshot.phiActive_rad;
recoveryPhi(14) = recoveryPhi(14)+quantum;
recoveryTotal = 0.0;
for module = 1:24
    cycle = v003_dab_sps_cycle(snapshot.Vpri_V(module), ...
        snapshot.Vlv_V,recoveryPhi(module),parameters);
    recoveryTotal = recoveryTotal+cycle.Psecondary_W;
end
pInput = snapshot.Vpri_V*recoveryTotal/max(sum(abs(snapshot.Vpri_V)),100.0);
pRequired = pInput+pBalance;
point = point_from_snapshot('s8_module14_lock_onset', ...
    'S8_ac2_sps_state_current_0p52s_520uF',snapshot,14, ...
    pRequired,pInput,pBalance, ...
    'next SPS recovery total series share plus C1 balance request',parameters);
clear saved
end

function row = select_decision_row(dbg,controlTime,decisionRows, ...
    window,targetLoad,center)
within = decisionRows(controlTime(decisionRows) >= window(1) & ...
    controlTime(decisionRows) <= window(2));
pLoad = dbg(within,15).*dbg(within,138);
score = abs(pLoad-targetLoad)/max(abs(targetLoad),1.0)+ ...
    0.02*abs(controlTime(within)-center)/max(diff(window),1.0e-6);
[~,best] = min(score);
row = within(best);
end

function snapshot = make_snapshot(dbg,row,tVpri,vpri,tIdcL,idcL,tIsec,iSec)
time = dbg(row,137);
preRow = max(row-1,1);
snapshot = struct();
snapshot.time_s = time;
snapshot.Vpri_V = sample_at(tVpri,vpri,time);
snapshot.Vlv_V = dbg(row,138);
snapshot.Pload_W = max(dbg(row,15),0.0)*max(snapshot.Vlv_V,10.0);
snapshot.phiActive_rad = dbg(preRow,113:136);
snapshot.IdcL_A = sample_at(tIdcL,idcL,time);
snapshot.Isec_A = sample_at(tIsec,iSec,time);
end

function [pRequired,pInput,pBalance] = module_power_targets(vpri,pTotal,parameters)
wPri = 0.5*parameters.C1_per_module_F*vpri.^2;
wAverage = mean(wPri);
pLimit = 0.45*(2.4e6/24.0);
pBalance = min(max(50.0*(wPri-wAverage),-pLimit),pLimit);
pBalance = pBalance-mean(pBalance);
pInput = vpri*pTotal/max(sum(abs(vpri)),100.0);
pRequired = pInput+pBalance;
end

function point = point_from_snapshot(id,sourceCase,snapshot,module, ...
    pRequired,pInput,pBalance,targetBasis,parameters)
point = empty_point();
point.id = char(id);
point.source_case = sourceCase;
point.time_s = snapshot.time_s;
point.module = module;
point.Vpri_V = snapshot.Vpri_V(module);
point.Vlv_V = snapshot.Vlv_V;
point.Pload_total_W = snapshot.Pload_W;
point.Pinput_module_W = pInput(module);
point.Pbalance_request_W = pBalance(module);
point.P_required_W = pRequired(module);
point.power_target_basis = targetBasis;
point.phi_active_rad = snapshot.phiActive_rad(module);
point.phi_active_level = round(snapshot.phiActive_rad(module)/ ...
    (2.0*pi*parameters.fs_Hz*parameters.time_step_s));
point.IdcL_A = snapshot.IdcL_A(module);
point.Isec_A = snapshot.Isec_A(module);
end

function point = empty_point()
point = struct('id','','source_case','','time_s',0.0,'module',0, ...
    'Vpri_V',0.0,'Vlv_V',0.0,'Pload_total_W',0.0, ...
    'Pinput_module_W',0.0,'Pbalance_request_W',0.0, ...
    'P_required_W',0.0,'power_target_basis','', ...
    'phi_active_rad',0.0,'phi_active_level',0, ...
    'IdcL_A',0.0,'Isec_A',0.0);
end

function result = selected_summary(point,scan)
strategies = ["SPS_best";"EPS_min_Ipk";"EPS_min_Irms"];
rows = [scan.sps_best; scan.eps_min_ipk; scan.eps_min_irms];
selectionStatus = repmat("within_power_tolerance",3,1);
selectionStatus(~rows.within_power_tolerance) = "closest_power_fallback";
spsPeak = rows.Ipk_primary_A(1);
spsRms = rows.Irms_primary_A(1);
pointId = repmat(string(point.id),3,1);
sourceCase = repmat(string(point.source_case),3,1);
time = repmat(point.time_s,3,1);
module = repmat(point.module,3,1);
Vpri = repmat(point.Vpri_V,3,1);
Vlv = repmat(point.Vlv_V,3,1);
result = table(pointId,sourceCase,time,module,Vpri,Vlv,strategies, ...
    selectionStatus,rows.modulation,rows.phi_level,rows.delta_level, ...
    rows.phi_rad, ...
    rows.delta_rad,rows.P_required_W,rows.Pprimary_W,rows.Psecondary_W, ...
    rows.power_error_W,rows.power_tolerance_W, ...
    rows.within_power_tolerance,rows.Ipk_primary_A,rows.Irms_primary_A, ...
    rows.Ipk_secondary_A,rows.Irms_secondary_A,rows.primary_peak_pass, ...
    rows.secondary_peak_pass,spsPeak-rows.Ipk_primary_A, ...
    (spsPeak-rows.Ipk_primary_A)/max(spsPeak,1.0), ...
    spsRms-rows.Irms_primary_A, ...
    (spsRms-rows.Irms_primary_A)/max(spsRms,1.0), ...
    rows.Pcopper_W,rows.boundary_error_A,rows.power_balance_error_W, ...
    'VariableNames',{'point_id','source_case','time_s','module','Vpri_V', ...
    'Vlv_V','strategy','selection_status','modulation','phi_level', ...
    'delta_level','phi_rad', ...
    'delta_rad','P_required_W','Pprimary_W','Psecondary_W', ...
    'power_error_W','power_tolerance_W','within_power_tolerance', ...
    'Ipk_primary_A','Irms_primary_A','Ipk_secondary_A','Irms_secondary_A', ...
    'primary_peak_pass','secondary_peak_pass','Ipk_reduction_vs_SPS_A', ...
    'Ipk_reduction_vs_SPS_ratio','Irms_reduction_vs_SPS_A', ...
    'Irms_reduction_vs_SPS_ratio','Pcopper_W','boundary_error_A', ...
    'power_balance_error_W'});
end

function report = compact_scan_report(point,scan)
report = struct();
report.point = point;
report.quantum_rad = scan.quantum_rad;
report.candidate_count = height(scan.candidates);
report.sps_power_tolerance_count = nnz(scan.candidates.modulation == "SPS" & ...
    scan.candidates.within_power_tolerance);
report.eps_power_tolerance_count = nnz(scan.candidates.modulation == "EPS" & ...
    scan.candidates.within_power_tolerance);
report.sps_all_constraint_count = nnz(scan.candidates.modulation == "SPS" & ...
    scan.candidates.within_power_tolerance & ...
    scan.candidates.primary_peak_pass & scan.candidates.secondary_peak_pass);
report.eps_all_constraint_count = nnz(scan.candidates.modulation == "EPS" & ...
    scan.candidates.within_power_tolerance & ...
    scan.candidates.primary_peak_pass & scan.candidates.secondary_peak_pass);
report.max_boundary_error_A = max(abs(scan.candidates.boundary_error_A));
report.max_power_balance_error_W = ...
    max(abs(scan.candidates.power_balance_error_W));
report.max_primary_zero_volt_seconds = ...
    max(abs(scan.candidates.primary_zero_volt_seconds));
report.max_secondary_zero_volt_seconds = ...
    max(abs(scan.candidates.secondary_zero_volt_seconds));
report.sps_best = table2struct(scan.sps_best);
report.eps_min_ipk = table2struct(scan.eps_min_ipk);
report.eps_min_irms = table2struct(scan.eps_min_irms);
end

function make_pareto_figure(points,summary,pareto,fileName)
figureHandle = figure('Visible','off','Color','w','Position',[80 80 1300 760]);
cleanup = onCleanup(@() close(figureHandle));
layout = tiledlayout(2,3,'TileSpacing','compact','Padding','compact');
legendHandles = gobjects(4,1);
legendAxes = gobjects(1);
for pointIndex = 1:numel(points)
    point = points(pointIndex);
    axesHandle = nexttile;
    use = summary.point_id == string(point.id);
    rows = summary(use,:);
    selectedHandle = scatter(rows.Psecondary_W/1.0e3, ...
        rows.Ipk_primary_A,70,'filled');
    hold on;
    usePareto = pareto.point_id == string(point.id);
    if any(usePareto)
        paretoHandle = scatter(pareto.Psecondary_W(usePareto)/1.0e3, ...
            pareto.Ipk_primary_A(usePareto),35,[0.85 0.20 0.16],'filled');
    else
        paretoHandle = scatter(NaN,NaN,35,[0.85 0.20 0.16],'filled');
    end
    requiredHandle = xline(point.P_required_W/1.0e3,'k--');
    screenHandle = yline(285.219542,'k:');
    grid on;
    xlabel('Secondary power (kW)');
    ylabel('Primary Ipk (A)');
    title(strrep(point.id,'_',' '));
    if pointIndex == 1
        legendAxes = axesHandle;
        legendHandles = [selectedHandle;paretoHandle;requiredHandle;screenHandle];
    end
end
legend(legendAxes,legendHandles,{'selected SPS/EPS','EPS Pareto', ...
    'required power','primary screen'},'Location','best');
title(layout,'Offline 1 us symmetric-EPS feasibility');
exportgraphics(figureHandle,fileName,'Resolution',160);
clear cleanup
end

function row = sample_at(time,data,target)
[~,index] = min(abs(time-target));
row = data(index,:);
end

function write_json(fileName,value)
fid = fopen(fileName,'w');
assert(fid >= 0,'V003:DabEps:Json','Cannot open EPS JSON output.');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
clear cleanup
end

function value = normalize_path(value)
value = strrep(value,'\','/');
end
