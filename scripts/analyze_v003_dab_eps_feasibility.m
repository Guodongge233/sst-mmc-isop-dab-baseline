function report = analyze_v003_dab_eps_feasibility( ...
    s6Checkpoint,s8Checkpoint,outputDir)
%ANALYZE_V003_DAB_EPS_FEASIBILITY Offline periodic and reachable EPS study.
% Saved checkpoints are read directly; this function never invokes sim.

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
[s6Points,s6IdentityAudit] = extract_s6_points(s6Checkpoint,parameters);
[s8Point,s8Starts,riskSelection,s8IdentityAudit] = ...
    extract_s8_lock_and_reachability(s8Checkpoint,parameters);
points = [s6Points; s8Point];
identityAudit = [s6IdentityAudit; s8IdentityAudit];
options = struct('phi_level_limit',7,'delta_level_limit',24, ...
    'power_tolerance_ratio',0.03,'power_tolerance_floor_W',2.0e3);

summary = table();
pareto = table();
scanReports = cell(numel(points),1);
stateScans = cell(numel(points),1);
for pointIndex = 1:numel(points)
    point = points(pointIndex);
    periodic = v003_dab_eps_feasibility_scan(point.id,point.Vpri_V, ...
        point.Vlv_V,point.P_required_primary_W,parameters,options);
    stateAware = v003_dab_eps_state_aware_scan(point,parameters,options);
    summary = [summary; selected_summary(point,periodic,'periodic_steady'); ...
        selected_summary(point,stateAware,'state_aware_first_cycle')]; ...
        %#ok<AGROW>
    pareto = [pareto; periodic.pareto]; %#ok<AGROW>
    scanReports{pointIndex} = compact_scan_report(point,periodic,stateAware);
    stateScans{pointIndex} = stateAware;
end

reachabilityOptions = options;
reachabilityOptions.horizon_cycles = 4;
s8Reachability = run_reachability_starts( ...
    s8Starts,parameters,reachabilityOptions);
s6Peak = s6Points(strcmp({s6Points.id},'s6_2p4MW_ramp_module4'));
s6PeakInitial = point_initial(s6Peak,parameters);
s6PeakReachability = v003_dab_eps_reachability_search( ...
    s6PeakInitial,s6Peak.P_required_primary_W,parameters, ...
    reachabilityOptions);

s6PeakScan = stateScans{strcmp({points.id},s6Peak.id)};
s8LockScan = stateScans{strcmp({points.id},s8Point.id)};
s6Eps = s6PeakScan.eps_min_ipk;
s6Sps = s6PeakScan.sps_best;
s8Reviewer = s8LockScan.candidates( ...
    s8LockScan.candidates.phi_level == 2 & ...
    s8LockScan.candidates.delta_level == 6,:);
enterE1 = s6Eps.within_power_tolerance && s6Eps.current_feasible && ...
    s6Eps.C1_hold_pass && s6PeakReachability.reachable;

pointFile = fullfile(outputDir,'representative_points.csv');
summaryFile = fullfile(outputDir,'sps_eps_summary.csv');
paretoFile = fullfile(outputDir,'eps_pareto.csv');
lockGridFile = fullfile(outputDir,'state_aware_s8_lock_grid.csv');
s6GridFile = fullfile(outputDir,'state_aware_s6_module4_grid.csv');
reachFile = fullfile(outputDir,'state_aware_reachability_scan.csv');
identityFile = fullfile(outputDir,'current_identity_audit.csv');
parameterFile = fullfile(outputDir,'model_parameter_evidence.json');
reportFile = fullfile(outputDir,'eps_feasibility_report.json');
plotFile = fullfile(outputDir,'eps_pareto.png');
writetable(struct2table(points),pointFile);
writetable(summary,summaryFile);
writetable(pareto,paretoFile);
writetable(s8LockScan.candidates,lockGridFile);
writetable(s6PeakScan.candidates,s6GridFile);
writetable(s8Reachability,reachFile);
writetable(identityAudit,identityFile);
write_json(parameterFile,parameters);
make_comparison_figure(points,summary,plotFile);

report = struct();
report.schema = 'v003_offline_symmetric_eps_reachability_v2';
report.dynamic_switching_simulation_run = false;
report.production_route_modified = false;
report.source_s6_checkpoint = normalize_path(s6Checkpoint);
report.source_s8_checkpoint = normalize_path(s8Checkpoint);
report.bridge_definition = [ ...
    'Primary symmetric EPS uses +/-delta/2 leg shifts and secondary SPS ' ...
    'external shift phi. The requested delta_level=0..24 set maps to the ' ...
    'physically realizable even levels 0,2,...,24 because odd levels need ' ...
    'half of the fixed 1 us gate step. phi uses every integer -7..7.'];
report.candidate_grid = struct('phi_levels',-7:7, ...
    'requested_delta_levels',0:24,'realizable_delta_levels',0:2:24, ...
    'candidate_count',195);
report.periodic_definition = [ ...
    'The periodic scan solves i(T)=i(0) and compares Pprimary to the C1 ' ...
    'extraction target. It is an orbit target, not a reachability claim.'];
report.state_aware_definition = [ ...
    'The checkpoint scan first propagates active SPS to the module latch. ' ...
    'It propagates IdcL as the single forced reduced-order current and the ' ...
    'algebraic residual Imag=IdcL-Isec/n, then reconstructs ' ...
    'Isec=n*(IdcL-Imag). The raw ImagDab log validates the identity where ' ...
    'its channel is valid; Isec is never propagated as a second forced state.'];
report.current_equation = ...
    'di_p/dt=(Vp*sp-n*Vlv*ss-R*i_p)/L';
report.identity_equation = 'ImagDab=IdcL-Isec/n';
report.identity_validation = [ ...
    'The saved Multimeter log has known duplicated/missing channels in ' ...
    'parts of S6. Imag_state is therefore reconstructed algebraically from ' ...
    'IdcL-Isec/n; Imag_measured and the residual remain reported. The S6 ' ...
    'module-4 and S8 module-14 decision states agree at solver precision.'];
report.identity_audit_max_abs_error_A = ...
    max(abs(identityAudit.identity_error_A));
report.identity_audit_mismatched_channel_count = nnz( ...
    abs(identityAudit.identity_error_A) > 1.0e-3);
report.parameters = parameters;
report.options = options;
report.points = points;
report.scans = [scanReports{:}];
report.risk_selection = riskSelection;
report.s8_reviewer_reproduction = table2struct(s8Reviewer);
report.s8_lock_boundary = s8LockScan.boundary;
report.s8_lock_current_feasible_candidate_count = ...
    s8LockScan.current_feasible_count;
report.s8_lock_max_feasible_Pprimary_W = ...
    s8LockScan.current_feasible_power_max_W;
report.s8_lock_Pin_W = s8Point.Pinput_module_W;
report.s8_lock_periodic_target_is_not_reachability = true;
report.s8_reachability_scan_summary = struct( ...
    'evaluated_decision_count',height(s8Reachability), ...
    'scan_start_s',s8Reachability.time_s(1), ...
    'scan_end_s',s8Reachability.time_s(end), ...
    'first_cycle_reachable_count',nnz( ...
    s8Reachability.first_cycle_reachable), ...
    'four_cycle_reachable_count',nnz(s8Reachability.reachable));
report.s8_latest_safe_intervention = latest_reachable(s8Reachability);
report.s6_peak_state_aware_sps = table2struct(s6Sps);
report.s6_peak_state_aware_eps = table2struct(s6Eps);
report.s6_peak_reachability = compact_reachability(s6PeakReachability);
report.enter_isolated_E1 = enterE1;
if enterE1
    report.decision = [ ...
        'Proceed to an isolated E1 EPS controller candidate: the healthy ' ...
        'S6 peak has a current-feasible same-Pprimary EPS first cycle and ' ...
        'a four-cycle reachable sequence. No production route is changed.'];
else
    report.decision = [ ...
        'State-aware EPS evidence is not yet sufficient; continue the ' ...
        '520 uF investigation without claiming completion or reverting it.'];
end
report.representative_points_csv = normalize_path(pointFile);
report.summary_csv = normalize_path(summaryFile);
report.pareto_csv = normalize_path(paretoFile);
report.state_aware_lock_grid_csv = normalize_path(lockGridFile);
report.state_aware_s6_grid_csv = normalize_path(s6GridFile);
report.reachability_csv = normalize_path(reachFile);
report.current_identity_audit_csv = normalize_path(identityFile);
report.parameter_evidence_json = normalize_path(parameterFile);
report.pareto_plot = normalize_path(plotFile);
write_json(reportFile,report);
report.report_json = normalize_path(reportFile);
disp(struct2table(points));
disp(summary);
disp(s8Reachability);
disp(report.decision);
end

function [points,identityAudit] = extract_s6_points(checkpointFile,parameters)
saved = load(checkpointFile,'out');
[tDbg,dbg] = v003_logged_signal(saved.out,'log_DBG');
[tVpri,vpri] = v003_logged_signal(saved.out,'log_Vpri');
[tIdcL,idcL] = v003_logged_signal(saved.out,'log_IdcL');
[tIsec,iSec] = v003_logged_signal(saved.out,'log_IdcSec');
[tImag,iMag] = v003_logged_signal(saved.out,'log_ImagDab');
controlTime = dbg(:,137);
decisionRows = find([false; diff(controlTime) > 0.5e-6]);
definitions = struct( ...
    'id',{'s6_low_load','s6_1p2MW_plateau', ...
    's6_2p4MW_ramp_module4','s6_2p4MW_plateau'}, ...
    'window',{[0.24 0.29],[0.33 0.37],[0.45665 0.45675],[0.49 0.515]}, ...
    'targetLoad',{0.30e6,1.20e6,2.12e6,2.40e6}, ...
    'center',{0.265,0.35,0.45670,0.5025},'fixedModule',{0,0,4,0});
points = repmat(empty_point(),numel(definitions),1);
identityAudit = table();
for index = 1:numel(definitions)
    definition = definitions(index);
    row = select_decision_row(dbg,controlTime,decisionRows, ...
        definition.window,definition.targetLoad,definition.center);
    snapshot = make_snapshot(dbg,row,tVpri,vpri,tIdcL,idcL, ...
        tIsec,iSec,tImag,iMag);
    identityAudit = [identityAudit; identity_table( ...
        'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast', ...
        snapshot,parameters)]; %#ok<AGROW>
    [pRequired,pInput,pBalance] = module_power_targets( ...
        snapshot.Vpri_V,snapshot.Pload_W,parameters);
    if definition.fixedModule > 0
        module = definition.fixedModule;
        selectedPhi = sample_at(tDbg,dbg(:,112+module), ...
            snapshot.time_s+45.0e-6);
        selectedCycle = v003_dab_sps_cycle(snapshot.Vpri_V(module), ...
            snapshot.Vlv_V,selectedPhi,parameters);
        pRequired(module) = selectedCycle.Pprimary_W;
        targetBasis = 'executed next-boundary SPS level, primary power';
    else
        identityError = snapshot.IdcL_A-snapshot.Isec_A/ ...
            parameters.n_primary_secondary-snapshot.Imag_A;
        validIdentity = abs(identityError) <= 1.0e-3;
        score = abs(pRequired-snapshot.Pload_W/24.0);
        score(~validIdentity) = inf;
        [~,module] = min(score);
        targetBasis = 'series C1 input plus zero-sum C1 balance, primary power';
    end
    points(index) = point_from_snapshot(definition.id, ...
        'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast', ...
        snapshot,module,pRequired(module),pInput(module), ...
        pInput(module)+pBalance(module),pBalance(module),targetBasis,parameters);
end
clear saved
end

function [point,starts,risk,identityAudit] = ...
    extract_s8_lock_and_reachability(checkpointFile,parameters)
saved = load(checkpointFile,'out');
[~,dbg] = v003_logged_signal(saved.out,'log_DBG');
[tVpri,vpri] = v003_logged_signal(saved.out,'log_Vpri');
[tIdcL,idcL] = v003_logged_signal(saved.out,'log_IdcL');
[tIsec,iSec] = v003_logged_signal(saved.out,'log_IdcSec');
[tImag,iMag] = v003_logged_signal(saved.out,'log_ImagDab');
controlTime = dbg(:,137);
decisionRows = find([false; diff(controlTime) > 0.5e-6]);

[~,linearPeak] = max(vpri(:));
[~,riskModule] = ind2sub(size(vpri),linearPeak);
quantum = 2.0*pi*parameters.fs_Hz*parameters.time_step_s;
phiAtDecision = round(dbg(max(decisionRows-1,1),112+riskModule)/quantum);
lastNonzeroIndex = find(phiAtDecision ~= 0,1,'last');
assert(~isempty(lastNonzeroIndex) && lastNonzeroIndex > 1 && ...
    lastNonzeroIndex < numel(decisionRows), ...
    'V003:DabEps:RiskLock','Cannot identify the persistent zero-phase tail.');
lockRow = decisionRows(lastNonzeroIndex);
scanEndIndex = lastNonzeroIndex-1;
scanEnd = controlTime(decisionRows(scanEndIndex));
trendDecisionIndex = max(1,scanEndIndex-6):scanEndIndex;
trendStart = controlTime(decisionRows(trendDecisionIndex(1)));
trendMask = tVpri >= trendStart & tVpri <= scanEnd;
trend = zeros(1,size(vpri,2));
for module = 1:size(vpri,2)
    fit = polyfit(tVpri(trendMask),vpri(trendMask,module),1);
    trend(module) = fit(1);
end
risk = struct('selection_method', ...
    ['module with largest future Vpri in saved failure; lock decision is ' ...
    'the last nonzero phase command before its persistent zero-phase tail'], ...
    'module',riskModule,'scan_end_s',scanEnd, ...
    'lock_decision_s',controlTime(lockRow), ...
    'pre_scan_Vpri_slope_V_per_s',trend(riskModule));

snapshot = make_snapshot(dbg,lockRow,tVpri,vpri,tIdcL,idcL, ...
    tIsec,iSec,tImag,iMag);
identityAudit = identity_table( ...
    'S8_ac2_sps_state_current_0p52s_520uF',snapshot,parameters);
[~,~,pBalance] = module_power_targets( ...
    snapshot.Vpri_V,snapshot.Pload_W,parameters);
recoveryPhi = snapshot.phiActive_rad;
recoveryPhi(riskModule) = recoveryPhi(riskModule)+quantum;
recoveryTotal = 0.0;
for module = 1:24
    cycle = v003_dab_sps_cycle(snapshot.Vpri_V(module), ...
        snapshot.Vlv_V,recoveryPhi(module),parameters);
    recoveryTotal = recoveryTotal+cycle.Psecondary_W;
end
pInput = snapshot.Vpri_V*recoveryTotal/max(sum(abs(snapshot.Vpri_V)),100.0);
point = point_from_snapshot('s8_risk_module_lock_onset', ...
    'S8_ac2_sps_state_current_0p52s_520uF',snapshot,riskModule, ...
    pInput(riskModule),pInput(riskModule), ...
    pInput(riskModule)+pBalance(riskModule),pBalance(riskModule), ...
    'minimum primary extraction to hold C1; recovery request reported separately', ...
    parameters);

reachRows = flipud(decisionRows(1:scanEndIndex));
starts = repmat(struct('point',empty_point(),'initial',struct()), ...
    numel(reachRows),1);
for index = 1:numel(reachRows)
    snap = make_snapshot(dbg,reachRows(index),tVpri,vpri,tIdcL,idcL, ...
        tIsec,iSec,tImag,iMag);
    [~,pIn,pBal] = module_power_targets(snap.Vpri_V,snap.Pload_W,parameters);
    p = point_from_snapshot(sprintf('s8_reach_%06d',index), ...
        'S8_ac2_sps_state_current_0p52s_520uF',snap,riskModule, ...
        pIn(riskModule),pIn(riskModule),pIn(riskModule)+pBal(riskModule), ...
        pBal(riskModule),'minimum primary extraction to hold C1',parameters);
    starts(index).point = p;
    starts(index).initial = point_initial(p,parameters);
end
clear saved
end

function tableOut = run_reachability_starts(starts,parameters,options)
row = repmat(struct('time_s',0.0,'module',0,'Vpri_V',0.0, ...
    'Pinput_W',0.0,'Ptarget_W',0.0,'reachable',false, ...
    'first_cycle_reachable',false,'horizon_cycles',0, ...
    'final_node_count',0,'phi_sequence',"", ...
    'delta_sequence',"",'max_normalized_peak',NaN),numel(starts),1);
for index = 1:numel(starts)
    point = starts(index).point;
    oneCycleOptions = options;
    oneCycleOptions.horizon_cycles = 1;
    firstCycle = v003_dab_eps_reachability_search(starts(index).initial, ...
        point.P_required_primary_W,parameters,oneCycleOptions);
    search = firstCycle;
    if firstCycle.reachable
        search = v003_dab_eps_reachability_search(starts(index).initial, ...
            point.P_required_primary_W,parameters,options);
    end
    row(index).time_s = point.time_s;
    row(index).module = point.module;
    row(index).Vpri_V = point.Vpri_V;
    row(index).Pinput_W = point.Pinput_module_W;
    row(index).Ptarget_W = point.P_required_primary_W;
    row(index).first_cycle_reachable = firstCycle.reachable;
    row(index).reachable = search.reachable;
    row(index).horizon_cycles = search.horizon_cycles;
    row(index).final_node_count = search.final_node_count;
    if search.reachable
        row(index).phi_sequence = vector_text(search.best.phi_sequence);
        row(index).delta_sequence = vector_text(search.best.delta_sequence);
        row(index).max_normalized_peak = search.best.max_normalized_peak;
        row = row(1:index);
        break;
    end
end
tableOut = struct2table(row);
end

function latest = latest_reachable(scan)
latest = struct('exists',false,'time_s',NaN,'module',NaN, ...
    'phi_sequence','','delta_sequence','');
index = find(scan.reachable,1,'first');
if ~isempty(index)
    latest.exists = true;
    latest.time_s = scan.time_s(index);
    latest.module = scan.module(index);
    latest.phi_sequence = char(scan.phi_sequence(index));
    latest.delta_sequence = char(scan.delta_sequence(index));
end
end

function snapshot = make_snapshot(dbg,row,tVpri,vpri,tIdcL,idcL, ...
    tIsec,iSec,tImag,iMag)
time = dbg(row,137);
preRow = max(row-1,1);
snapshot = struct('time_s',time, ...
    'Vpri_V',sample_at(tVpri,vpri,time),'Vlv_V',dbg(row,138), ...
    'Pload_W',max(dbg(row,15),0.0)*max(dbg(row,138),10.0), ...
    'phiActive_rad',dbg(preRow,113:136), ...
    'IdcL_A',sample_at(tIdcL,idcL,time), ...
    'Isec_A',sample_at(tIsec,iSec,time), ...
    'Imag_A',sample_at(tImag,iMag,time));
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

function audit = identity_table(sourceCase,snapshot,parameters)
module = (1:numel(snapshot.IdcL_A)).';
inferred = (snapshot.IdcL_A-snapshot.Isec_A/ ...
    parameters.n_primary_secondary).';
measured = snapshot.Imag_A.';
audit = table(repmat(string(sourceCase),numel(module),1), ...
    repmat(snapshot.time_s,numel(module),1),module, ...
    snapshot.IdcL_A.',snapshot.Isec_A.',inferred,measured, ...
    inferred-measured,'VariableNames',{'source_case','time_s','module', ...
    'IdcL_A','Isec_A','Imag_inferred_A','Imag_measured_A', ...
    'identity_error_A'});
end

function point = point_from_snapshot(id,sourceCase,snapshot,module, ...
    pRequired,pInput,pRecovery,pBalance,targetBasis,parameters)
point = empty_point();
point.id = char(id);
point.source_case = sourceCase;
point.time_s = snapshot.time_s;
point.module = module;
point.Vpri_V = snapshot.Vpri_V(module);
point.Vlv_V = snapshot.Vlv_V;
point.Pload_total_W = snapshot.Pload_W;
point.Pinput_module_W = pInput;
point.Pbalance_request_W = pBalance;
point.P_required_primary_W = pRequired;
point.P_recovery_primary_W = pRecovery;
point.power_target_basis = targetBasis;
point.phi_active_rad = snapshot.phiActive_rad(module);
point.phi_active_level = round(snapshot.phiActive_rad(module)/ ...
    (2.0*pi*parameters.fs_Hz*parameters.time_step_s));
point.IdcL_A = snapshot.IdcL_A(module);
point.Isec_A = snapshot.Isec_A(module);
point.Imag_measured_A = snapshot.Imag_A(module);
point.Imag_state_A = point.IdcL_A-point.Isec_A/ ...
    parameters.n_primary_secondary;
point.current_identity_error_A = point.Imag_state_A-point.Imag_measured_A;
end

function point = empty_point()
point = struct('id','','source_case','','time_s',0.0,'module',0, ...
    'Vpri_V',0.0,'Vlv_V',0.0,'Pload_total_W',0.0, ...
    'Pinput_module_W',0.0,'Pbalance_request_W',0.0, ...
    'P_required_primary_W',0.0,'P_recovery_primary_W',0.0, ...
    'power_target_basis','','phi_active_rad',0.0,'phi_active_level',0, ...
    'IdcL_A',0.0,'Isec_A',0.0,'Imag_measured_A',0.0, ...
    'Imag_state_A',0.0, ...
    'current_identity_error_A',0.0);
end

function initial = point_initial(point,parameters)
initial = struct('decision_time_s',point.time_s, ...
    'module_index',point.module,'module_count',24, ...
    'i_primary_A',point.IdcL_A,'i_secondary_A',point.Isec_A, ...
    'i_magnetizing_A',point.Imag_state_A,'v_primary_V',point.Vpri_V, ...
    'v_lv_V',point.Vlv_V,'phi_active_level',point.phi_active_level, ...
    'input_power_W',point.Pinput_module_W, ...
    'C1_F',parameters.C1_per_module_F,'at_cycle_boundary',false);
end

function result = selected_summary(point,scan,mode)
strategies = ["SPS_best";"EPS_min_Ipk";"EPS_min_Irms"];
rows = [scan.sps_best; scan.eps_min_ipk; scan.eps_min_irms];
selectionStatus = repmat("within_power_tolerance",3,1);
selectionStatus(~rows.within_power_tolerance) = "closest_power_fallback";
spsPeak = rows.Ipk_primary_A(1);
spsRms = rows.Irms_primary_A(1);
result = table(repmat(string(point.id),3,1),repmat(string(mode),3,1), ...
    repmat(string(point.source_case),3,1),repmat(point.time_s,3,1), ...
    repmat(point.module,3,1),repmat(point.Vpri_V,3,1), ...
    repmat(point.Vlv_V,3,1),strategies,selectionStatus,rows.modulation, ...
    rows.phi_level,rows.delta_level,rows.phi_rad,rows.delta_rad, ...
    rows.P_required_W,rows.Pprimary_W,rows.Psecondary_W, ...
    rows.power_error_W,rows.power_tolerance_W,rows.within_power_tolerance, ...
    rows.Ipk_primary_A,rows.Irms_primary_A,rows.Ipk_secondary_A, ...
    rows.Irms_secondary_A,rows.primary_peak_pass,rows.secondary_peak_pass, ...
    spsPeak-rows.Ipk_primary_A, ...
    (spsPeak-rows.Ipk_primary_A)/max(spsPeak,1.0), ...
    spsRms-rows.Irms_primary_A, ...
    (spsRms-rows.Irms_primary_A)/max(spsRms,1.0), ...
    'VariableNames',{'point_id','analysis_mode','source_case','time_s', ...
    'module','Vpri_V','Vlv_V','strategy','selection_status','modulation', ...
    'phi_level','delta_level','phi_rad','delta_rad', ...
    'P_required_primary_W','Pprimary_W','Psecondary_W','power_error_W', ...
    'power_tolerance_W','within_power_tolerance','Ipk_primary_A', ...
    'Irms_primary_A','Ipk_secondary_A','Irms_secondary_A', ...
    'primary_peak_pass','secondary_peak_pass','Ipk_reduction_vs_SPS_A', ...
    'Ipk_reduction_vs_SPS_ratio','Irms_reduction_vs_SPS_A', ...
    'Irms_reduction_vs_SPS_ratio'});
end

function report = compact_scan_report(point,periodic,stateAware)
report = struct('point',point,'periodic_candidate_count', ...
    height(periodic.candidates),'state_candidate_count', ...
    height(stateAware.candidates),'state_current_feasible_count', ...
    stateAware.current_feasible_count,'state_max_feasible_Pprimary_W', ...
    stateAware.current_feasible_power_max_W,'state_boundary', ...
    stateAware.boundary,'periodic_sps_best',table2struct(periodic.sps_best), ...
    'periodic_eps_min_ipk',table2struct(periodic.eps_min_ipk), ...
    'state_sps_best',table2struct(stateAware.sps_best), ...
    'state_eps_min_ipk',table2struct(stateAware.eps_min_ipk));
end

function compact = compact_reachability(search)
compact = search;
if ~search.reachable
    compact.best = struct();
end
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

function make_comparison_figure(points,summary,fileName)
figureHandle = figure('Visible','off','Color','w','Position',[80 80 1350 760]);
cleanup = onCleanup(@() close(figureHandle));
layout = tiledlayout(2,3,'TileSpacing','compact','Padding','compact');
for pointIndex = 1:numel(points)
    point = points(pointIndex);
    axesHandle = nexttile;
    use = summary.point_id == string(point.id);
    rows = summary(use,:);
    periodic = rows.analysis_mode == "periodic_steady";
    state = rows.analysis_mode == "state_aware_first_cycle";
    scatter(axesHandle,rows.Pprimary_W(periodic)/1.0e3, ...
        rows.Ipk_primary_A(periodic),65,'filled');
    hold(axesHandle,'on');
    scatter(axesHandle,rows.Pprimary_W(state)/1.0e3, ...
        rows.Ipk_primary_A(state),65,'x','LineWidth',1.5);
    xline(axesHandle,point.P_required_primary_W/1.0e3,'k--');
    yline(axesHandle,285.219542,'k:');
    grid(axesHandle,'on');
    xlabel(axesHandle,'Primary power (kW)');
    ylabel(axesHandle,'Primary Ipk (A)');
    title(axesHandle,strrep(point.id,'_',' '));
    if pointIndex == 1
        legend(axesHandle,{'periodic','state-aware','target','screen'}, ...
            'Location','best');
    end
end
title(layout,'Periodic target versus checkpoint-state EPS reachability');
exportgraphics(figureHandle,fileName,'Resolution',160);
clear cleanup
end

function row = sample_at(time,data,target)
[~,index] = min(abs(time-target));
row = data(index,:);
end

function value = vector_text(vector)
value = string(strtrim(sprintf('%g ',vector)));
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
