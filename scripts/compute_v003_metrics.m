function [result,data] = compute_v003_metrics(out,caseConfig,trace,opMetadata,elapsed)
%COMPUTE_V003_METRICS Compute Phase 1 metrics without frozen references.

limits = v003_constraint_config();
[tDbg,dbg] = v003_logged_signal(out,'log_DBG');
[tVlv,vlv] = v003_logged_signal(out,'log_Vlv');
[tVdcVec,vdcVec] = v003_logged_signal(out,'log_Vdc');
[tVpri,vpri] = v003_logged_signal(out,'log_Vpri');
[tILoad,iLoad] = v003_logged_signal(out,'log_ILoad');
assert(all(diff(tDbg) >= 0) && all(diff(tVlv) >= 0));

armNames = {'log_iAP','log_iAL','log_iBP','log_iBL','log_iCP','log_iCL'};
arm = [];
tArm = [];
for k = 1:numel(armNames)
    [tk,ik] = v003_logged_signal(out,armNames{k});
    if k == 1
        tArm = tk;
        arm = zeros(numel(tArm),numel(armNames));
    else
        assert(isequal(tArm,tk),'Arm-current time bases differ.');
    end
    arm(:,k) = ik; %#ok<AGROW>
end
armEnvelope = max(abs(arm),[],2);

capNames = {'log_VaP','log_VaL','log_VbP','log_VbL','log_VcP','log_VcL'};
capInitial = zeros(0,1);
capFinalWindow = zeros(0,1);
for k = 1:numel(capNames)
    [tk,xk] = v003_logged_signal(out,capNames{k});
    capInitial = [capInitial; abs(xk(1,:)).']; %#ok<AGROW>
    finalMask = tk >= trace.stopTime_s-0.020;
    xFinal = abs(xk(finalMask,:));
    capFinalWindow = [capFinalWindow; xFinal(:)]; %#ok<AGROW>
end

vdcBus = channel(dbg,1);
pGridCmd = channel(dbg,3);
iA = channel(dbg,7); iB = channel(dbg,8); iC = channel(dbg,9);
vcapMax = channel(dbg,10); vcapMin = channel(dbg,11);
vcapStd = channel(dbg,12);
iCircPeak = channel(dbg,18);
pDabRef = channel(dbg,31); pLoad = channel(dbg,32);
phiMax = channel(dbg,34); phiMin = channel(dbg,35);
phiSat = channel(dbg,36); pCmdSat = channel(dbg,37);
pDabModel = channel(dbg,40); previewEnable = channel(dbg,51);
pTaskNow = channel(dbg,53); pTaskLong = channel(dbg,54);
pMmcPreview = channel(dbg,56); vdcRefTask = channel(dbg,57);
pGridPredicted = channel(dbg,70); pGridMeasured = channel(dbg,72);
reserveError = channel(dbg,76);

normalV = window_mask(tVlv,limits.normal_window_start_s,limits.normal_window_end_s);
normalD = window_mask(tDbg,limits.normal_window_start_s,limits.normal_window_end_s);
normalA = window_mask(tArm,limits.normal_window_start_s,limits.normal_window_end_s);
legacyV = window_mask(tVlv,0.25,0.35);
legacyA = window_mask(tArm,0.25,0.35);
plateauD = window_mask(tDbg,trace.segments.fullLoadPlateau(1), ...
    trace.segments.fullLoadPlateau(2));
afterDab2ms = tArm >= 0.202 & tArm <= trace.stopTime_s;

branchRawPeak = max(armEnvelope);
[~,branchRawIndex] = max(armEnvelope);
startupRawPeak = opMetadata.startup.raw_arm_current_peak_A;
if startupRawPeak >= branchRawPeak
    rawPeak = startupRawPeak;
    rawPeakTime = opMetadata.startup.raw_arm_current_peak_time_s;
else
    rawPeak = branchRawPeak;
    rawPeakTime = tArm(branchRawIndex);
end

result = struct();
result.case_id = caseConfig.id;
result.case_label = caseConfig.label;
result.preview_enable = caseConfig.previewEnable;
result.DAB_state = 'on_after_0p20s_voltage_FCS_MPC';
result.stop_time_s = trace.stopTime_s;
result.elapsed_s = elapsed;
result.common_op_hash = string(opMetadata.common_op_sha256);
result.common_branch_time_s = opMetadata.branch_time_s;
result.VdcBus_mean_V = mean(vdcBus(normalD));
result.VdcBus_pp_V = span(vdcBus(normalD));
result.VdcBus_min_V = min(vdcBus(normalD));
result.VdcBus_max_V = max(vdcBus(normalD));
result.Vlv_mean_V = mean(vlv(normalV));
result.Vlv_pp_V = span(vlv(normalV));
result.Vlv_min_V = min(vlv(normalV));
result.Vlv_max_V = max(vlv(normalV));
result.Vlv_max_abs_error_V = max(abs(vlv(normalV)-limits.Vlv_ref_V));
result.Vlv_rms_error_V = rms(vlv(normalV)-limits.Vlv_ref_V);
result.Vlv_IAE_Vs = trapz(tVlv(normalV),abs(vlv(normalV)-limits.Vlv_ref_V));
result.Vlv_ITAE_Vs2 = trapz(tVlv(normalV), ...
    (tVlv(normalV)-limits.normal_window_start_s).*abs(vlv(normalV)-limits.Vlv_ref_V));
result.Vlv_time_outside_792_808_s = outside_time(tVlv(normalV), ...
    vlv(normalV),limits.Vlv_min_V,limits.Vlv_max_V);
result.Vlv_legacy_rise_mean_V = mean(vlv(legacyV));
result.Vlv_legacy_rise_pp_V = span(vlv(legacyV));
result.Vlv_legacy_rise_min_V = min(vlv(legacyV));
result.Vlv_legacy_rise_max_V = max(vlv(legacyV));

result = add_segment_metrics(result,'precharge',tVlv,vlv,trace.segments.precharge,limits);
result = add_segment_metrics(result,'load_rise',tVlv,vlv,trace.segments.loadRise,limits);
result = add_segment_metrics(result,'full_load_plateau',tVlv,vlv,trace.segments.fullLoadPlateau,limits);
result = add_segment_metrics(result,'task_fall',tVlv,vlv,trace.segments.taskFall,limits);
result = add_segment_metrics(result,'recovery',tVlv,vlv,trace.segments.recovery,limits);

result.iA_rms_A = rms(iA(normalD)); result.iA_peak_A = max(abs(iA(normalD)));
result.iB_rms_A = rms(iB(normalD)); result.iB_peak_A = max(abs(iB(normalD)));
result.iC_rms_A = rms(iC(normalD)); result.iC_peak_A = max(abs(iC(normalD)));
result.arm_current_raw_peak_A = rawPeak;
result.arm_current_raw_peak_time_s = rawPeakTime;
result.arm_current_startup_peak_A = startupRawPeak;
result.arm_current_branch_raw_peak_A = branchRawPeak;
result.arm_current_normal_peak_A = max(armEnvelope(normalA));
result.arm_current_legacy_rise_peak_A = max(armEnvelope(legacyA));
result.arm_current_after_DAB_plus_2ms_peak_A = max(armEnvelope(afterDab2ms));
result.circulating_current_peak_A = max(iCircPeak(normalD));

result.FBSM_branch_initial_min_V = min(capInitial);
result.FBSM_branch_initial_max_V = max(capInitial);
result.FBSM_branch_initial_std_V = std(capInitial);
result.FBSM_final20ms_min_V = min(capFinalWindow);
result.FBSM_final20ms_max_V = max(capFinalWindow);
result.FBSM_final20ms_std_V = std(capFinalWindow);
result.FBSM_full_min_V = min(opMetadata.startup.FBSM_min_V,min(vcapMin));
result.FBSM_full_max_V = max(opMetadata.startup.FBSM_max_V,max(vcapMax));
result.FBSM_normal_min_V = min(vcapMin(normalD));
result.FBSM_normal_max_V = max(vcapMax(normalD));
result.FBSM_normal_std_max_V = max(vcapStd(normalD));

result.Vpri_full_min_V = min(abs(vpri),[],'all');
result.Vpri_full_max_V = max(abs(vpri),[],'all');
result.Vpri_full_std_V = std(abs(vpri),0,'all');
vpriFinal = abs(vpri(tVpri >= trace.stopTime_s-0.020,:));
result.Vpri_final20ms_min_V = min(vpriFinal,[],'all');
result.Vpri_final20ms_max_V = max(vpriFinal,[],'all');
result.Vpri_final20ms_std_V = std(vpriFinal,0,'all');

result.Pload_plateau_W = mean(pLoad(plateauD));
result.P_DAB_ref_plateau_W = mean(pDabRef(plateauD));
result.P_DAB_actual_model_plateau_W = mean(pDabModel(plateauD));
result.P_LV_inferred_plateau_W = result.Pload_plateau_W;
result.P_grid_command_plateau_W = mean(pGridCmd(plateauD));
result.P_grid_measured_plateau_W = mean(pGridMeasured(plateauD));
result.phi_min_rad = min(phiMin(normalD));
result.phi_max_rad = max(phiMax(normalD));
result.phi_saturation_ratio = mean(phiSat(normalD));
result.Pcmd_saturation_ratio = mean(pCmdSat(normalD));
result.reserve_error_peak_J = max(abs(reserveError(normalD)));
result.pMmcPreview_peak_W = max(abs(pMmcPreview));
result.VdcRefTask_max_V = max(vdcRefTask);
result.preview_enable_observed_max = max(previewEnable);

assert(isequal(tVdcVec,tVlv),'Vdc-vector and LVdc time bases differ.');
result.Vdc_vector_max_element_spread_V = max(max(vdcVec,[],2)-min(vdcVec,[],2));
result.Vdc_vector_vs_common_LVdc_max_error_V = ...
    max(abs(mean(vdcVec,2)-vlv));
assert(isequal(tILoad,tVlv),'ILoad and LVdc time bases differ.');
result.ILoad_min_A = min(iLoad(normalV));
result.ILoad_max_A = max(iLoad(normalV));
result.ILoad_power_sign_positive_fraction = mean((iLoad(normalV).*vlv(normalV)) >= 0);
result.forecast_vs_measured_load_rms_W = rms(pTaskNow(normalD)-pLoad(normalD));

result.Vlv_hard_pass = result.Vlv_min_V >= limits.Vlv_min_V && ...
    result.Vlv_max_V <= limits.Vlv_max_V;
result.FBSM_hard_pass = result.FBSM_full_min_V >= limits.Vcap_min_V && ...
    result.FBSM_full_max_V <= limits.Vcap_max_V;
result.Vpri_hard_pass = result.Vpri_full_min_V >= limits.Vpri_min_V && ...
    result.Vpri_full_max_V <= limits.Vpri_max_V;
result.raw_arm_current_hard_pass = rawPeak <= limits.arm_current_raw_limit_A;
result.phi_saturation_pass = result.phi_saturation_ratio <= limits.phi_saturation_ratio_max;
result.Pcmd_saturation_pass = result.Pcmd_saturation_ratio <= limits.power_command_saturation_ratio_max;
failures = strings(0,1);
if ~result.Vlv_hard_pass
    failures(end+1) = "LVdc outside 792..808 V"; %#ok<AGROW>
end
if ~result.FBSM_hard_pass
    failures(end+1) = "FBSM outside nominal +/-10%"; %#ok<AGROW>
end
if ~result.Vpri_hard_pass
    failures(end+1) = "Vpri outside 0.7..1.3 pu"; %#ok<AGROW>
end
if ~result.raw_arm_current_hard_pass
    failures(end+1) = "raw arm current above 1.2 kA"; %#ok<AGROW>
end
if ~result.phi_saturation_pass
    failures(end+1) = "phi saturation above 10%"; %#ok<AGROW>
end
if ~result.Pcmd_saturation_pass
    failures(end+1) = "reported power-command saturation above 10%"; %#ok<AGROW>
end
result.pass = isempty(failures);
if result.pass
    result.failure_class = "none";
else
    result.failure_class = strjoin(failures,"; ");
end

keepDbg = downsample_indices(numel(tDbg),20000);
keepV = downsample_indices(numel(tVlv),30000);
keepArm = downsample_indices(numel(tArm),30000);
data = struct();
data.t = tDbg(keepDbg);
data.VdcBus = vdcBus(keepDbg);
data.PgridCmd = pGridCmd(keepDbg);
data.PgridPredicted = pGridPredicted(keepDbg);
data.PgridMeasured = pGridMeasured(keepDbg);
data.PdabRef = pDabRef(keepDbg);
data.PdabModel = pDabModel(keepDbg);
data.Pload = pLoad(keepDbg);
data.PtaskNow = pTaskNow(keepDbg);
data.PtaskLong = pTaskLong(keepDbg);
data.PmmcPreviewDiagnostic = pMmcPreview(keepDbg);
data.VdcRefTaskDiagnostic = vdcRefTask(keepDbg);
data.VcapMin = vcapMin(keepDbg);
data.VcapMax = vcapMax(keepDbg);
data.VcapStd = vcapStd(keepDbg);
data.IcircPeak = iCircPeak(keepDbg);
data.phiMin = phiMin(keepDbg);
data.phiMax = phiMax(keepDbg);
data.tVlv = tVlv(keepV);
data.Vlv = vlv(keepV);
data.tArm = tArm(keepArm);
data.armEnvelope = armEnvelope(keepArm);
end

function result = add_segment_metrics(result,name,t,v,range,limits)
mask = window_mask(t,range(1),range(2));
prefix = ['Vlv_' name '_'];
result.([prefix 'mean_V']) = mean(v(mask));
result.([prefix 'pp_V']) = span(v(mask));
result.([prefix 'min_V']) = min(v(mask));
result.([prefix 'max_V']) = max(v(mask));
result.([prefix 'outside_band_s']) = outside_time(t(mask),v(mask), ...
    limits.Vlv_min_V,limits.Vlv_max_V);
end

function mask = window_mask(t,t0,t1)
mask = t >= t0 & t <= t1;
assert(any(mask),'Metric window %.6f..%.6f is empty.',t0,t1);
end

function y = channel(x,index)
y = x(:,index);
end

function value = span(x)
value = max(x)-min(x);
end

function duration = outside_time(t,x,lo,hi)
if numel(t) < 2
    duration = 0.0;
else
    duration = trapz(t,double(x < lo | x > hi));
end
end

function idx = downsample_indices(n,maxPoints)
stride = max(1,ceil(n/maxPoints));
idx = unique([1:stride:n n]);
end
