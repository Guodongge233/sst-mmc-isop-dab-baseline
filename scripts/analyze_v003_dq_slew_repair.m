function summary = analyze_v003_dq_slew_repair()
% Compare the failed R0 run with the synchronous-frame reference-slew repair.
repoRoot = fileparts(fileparts(mfilename('fullpath')));
oldId = 'R0_repaired_no_preview';
newId = 'R0_dq_slew_repair_0p40';
oldDir = fullfile(repoRoot,'results','repaired_v003',oldId);
newDir = fullfile(repoRoot,'results','repaired_v003',newId);
old = load(fullfile(oldDir,[oldId '.mat']),'data','result');
repaired = load(fullfile(newDir,[newId '.mat']),'data','result');

windows = struct( ...
    'name',{'steady_1p2MW','ramp_after_1p2MW'}, ...
    'start_s',{0.340,0.380}, ...
    'end_s',{0.380,0.400});
rows = table();
for k = 1:numel(windows)
    rows = [rows; window_row(oldId,old,windows(k)); ...
        window_row(newId,repaired,windows(k))]; %#ok<AGROW>
end
summary = rows;
writetable(summary,fullfile(newDir, ...
    'R0_dq_slew_repair_platform_metrics.csv'));

write_comparison_figure(old,repaired,newDir);

steady = summary(summary.window == "steady_1p2MW" & ...
    summary.case_id == string(newId),:);
assert(abs(steady.phase_rms_mismatch_residual) < 0.002, ...
    'V003:W7:ReferenceTrackingMismatch', ...
    'Plant phase mismatch differs materially from its nonstationary reference.');
assert(abs(steady.negative_sequence_ratio_residual) < 0.002, ...
    'V003:W7:ReferenceTrackingNegativeSequence', ...
    'Plant negative-sequence ratio differs materially from its reference.');
assert(steady.current_tracking_rms_A < 0.05*mean([steady.iRefA_rms_A, ...
    steady.iRefB_rms_A,steady.iRefC_rms_A]), ...
    'V003:W7:ReferenceTrackingRms', ...
    'Current tracking RMS exceeds 5%% of the reference RMS.');
assert(repaired.result.arm_current_raw_peak_A < 1.2e3, ...
    'V003:W7:RawArmPeak', ...
    'Repaired continuous run still exceeds the 1.2 kA raw-arm limit.');
disp(summary);
end

function row = window_row(caseId,saved,window)
t = saved.data.t;
dbg = saved.data.dbg;
use = t >= window.start_s & t < window.end_s;
assert(nnz(use) >= 20,'V003:W7:AnalysisWindow', ...
    'Insufficient samples in %s for %s.',window.name,caseId);
tUse = t(use);
iabc = dbg(use,7:9);
iref = dbg(use,4:6);
iRms = sqrt(mean(iabc.^2,1));
iRefRms = sqrt(mean(iref.^2,1));
[positiveRms,negativeRms] = sequence_rms_50hz(tUse,iabc);
[refPositiveRms,refNegativeRms] = sequence_rms_50hz(tUse,iref);
phaseMismatch = (max(iRms)-min(iRms))/max(mean(iRms),1e-9);
refPhaseMismatch = (max(iRefRms)-min(iRefRms))/max(mean(iRefRms),1e-9);
tracking = sqrt(mean((iabc-iref).^2,'all'));
ilineRms = sqrt(mean(iabc.^2,'all'));
pTrue = mean(dbg(use,88));
sPhysical = sqrt(3.0)*saved.data.Vll_nominal_V*ilineRms;

useArm = saved.data.tArm >= window.start_s & ...
    saved.data.tArm < window.end_s;
armPeak = max(saved.data.armEnvelope(useArm));
wFbsmSlope = linear_slope(tUse,dbg(use,221));
wTotalSlope = linear_slope(tUse,dbg(use,247));

row = table(string(caseId),string(window.name),window.start_s,window.end_s, ...
    mean(dbg(use,236)),mean(dbg(use,3)),pTrue, ...
    mean(dbg(use,233)),mean(dbg(use,14)), ...
    min(dbg(use,14)),max(dbg(use,14)), ...
    min(dbg(use,243)),max(dbg(use,243)), ...
    min(dbg(use,11)),max(dbg(use,10)), ...
    iRms(1),iRms(2),iRms(3), ...
    iRefRms(1),iRefRms(2),iRefRms(3), ...
    phaseMismatch,refPhaseMismatch,phaseMismatch-refPhaseMismatch, ...
    positiveRms,negativeRms, ...
    negativeRms/max(positiveRms,1e-9), ...
    refNegativeRms/max(refPositiveRms,1e-9), ...
    negativeRms/max(positiveRms,1e-9)- ...
    refNegativeRms/max(refPositiveRms,1e-9),tracking, ...
    pTrue/max(sPhysical,1.0),armPeak, ...
    saved.result.arm_current_raw_peak_A, ...
    saved.result.arm_current_raw_peak_time_s,wFbsmSlope,wTotalSlope, ...
    'VariableNames',{'case_id','window','window_start_s','window_end_s', ...
    'Pload_mean_W','Pgrid_command_mean_W','Pgrid_true_mean_W', ...
    'Pdab_primary_mean_W','Vlv_mean_V','Vlv_min_V','Vlv_max_V', ...
    'Vmvdc_min_V','Vmvdc_max_V','Vcap_min_V','Vcap_max_V', ...
    'iA_rms_A','iB_rms_A','iC_rms_A', ...
    'iRefA_rms_A','iRefB_rms_A','iRefC_rms_A', ...
    'phase_rms_mismatch_ratio','reference_rms_mismatch_ratio', ...
    'phase_rms_mismatch_residual', ...
    'positive_sequence_rms_A','negative_sequence_rms_A', ...
    'negative_sequence_ratio','reference_negative_sequence_ratio', ...
    'negative_sequence_ratio_residual', ...
    'current_tracking_rms_A','PF','arm_peak_window_A', ...
    'raw_arm_peak_full_A','raw_arm_peak_full_time_s', ...
    'W_fbsm_slope_W','W_total_slope_W'});
end

function [positiveRms,negativeRms] = sequence_rms_50hz(t,iabc)
kernel = exp(-1i*2.0*pi*50.0*t);
phasor = zeros(1,3);
for phase = 1:3
    phasor(phase) = sqrt(2.0)*mean(iabc(:,phase).*kernel);
end
a = exp(1i*2.0*pi/3.0);
positiveRms = abs((phasor(1)+a*phasor(2)+a*a*phasor(3))/3.0);
negativeRms = abs((phasor(1)+a*a*phasor(2)+a*phasor(3))/3.0);
end

function slope = linear_slope(t,x)
t0 = t-mean(t);
slope = sum(t0.*(x-mean(x)))/max(sum(t0.*t0),eps);
end

function write_comparison_figure(old,repaired,outDir)
fig = figure('Visible','off','Color','w','Position',[80 80 1240 940]);
layout = tiledlayout(fig,5,1,'TileSpacing','compact','Padding','compact');
oldColor = [0.72 0.20 0.18];
newColor = [0.00 0.45 0.74];

nexttile(layout);
plot(old.data.t,old.data.dbg(:,236)/1e6,'k','LineWidth',1.2); hold on;
plot(old.data.t,old.data.dbg(:,88)/1e6,'Color',oldColor,'LineWidth',1.0);
plot(repaired.data.t,repaired.data.dbg(:,88)/1e6,'Color',newColor,'LineWidth',1.0);
plot(repaired.data.t,repaired.data.dbg(:,3)/1e6,'--','Color',newColor,'LineWidth',0.9);
grid on; ylabel('Power (MW)'); xlim([0.28 0.40]);
legend('Load','Old grid true','Repaired grid true','Repaired MMC command', ...
    'Location','northwest','NumColumns',4);

nexttile(layout);
plot(old.data.t,old.data.dbg(:,7),'Color',[0.80 0.55 0.52]); hold on;
plot(old.data.t,old.data.dbg(:,4),'--','Color',oldColor);
plot(repaired.data.t,repaired.data.dbg(:,7),'Color',newColor,'LineWidth',1.0);
plot(repaired.data.t,repaired.data.dbg(:,4),'--','Color',[0.10 0.65 0.45]);
grid on; ylabel('Phase A (A)'); xlim([0.28 0.40]);
legend('Old iA','Old iA ref','Repaired iA','Repaired iA ref', ...
    'Location','northwest','NumColumns',4);

nexttile(layout);
plot(old.data.tArm,old.data.armEnvelope/1e3,'Color',oldColor); hold on;
plot(repaired.data.tArm,repaired.data.armEnvelope/1e3,'Color',newColor);
yline(1.2,'k--'); grid on; ylabel('Arm peak (kA)'); xlim([0.28 0.40]);
legend('Old','Repaired','1.2 kA limit','Location','northwest', ...
    'NumColumns',3);

nexttile(layout);
plot(old.data.t,old.data.dbg(:,11),'Color',[0.85 0.55 0.50]); hold on;
plot(old.data.t,old.data.dbg(:,10),'Color',oldColor);
plot(repaired.data.t,repaired.data.dbg(:,11),'Color',[0.35 0.70 0.88]);
plot(repaired.data.t,repaired.data.dbg(:,10),'Color',newColor);
yline(0.9*1097.0,'k--'); yline(1.1*1097.0,'k--');
grid on; ylabel('FBSM cap (V)'); xlim([0.28 0.40]);
legend('Old min','Old max','Repaired min','Repaired max', ...
    'Location','southwest','NumColumns',4);

nexttile(layout);
plot(old.data.t,old.data.dbg(:,14),'Color',oldColor); hold on;
plot(repaired.data.t,repaired.data.dbg(:,14),'Color',newColor);
yline(792,'k--'); yline(808,'k--');
grid on; ylabel('LVdc (V)'); xlabel('Time (s)'); xlim([0.28 0.40]);
legend('Old','Repaired','792 V','808 V','Location','northwest', ...
    'NumColumns',4);

xline_all(layout,0.340);
xline_all(layout,0.380);
title(layout,'W7 no-preview current-reference execution repair');
exportgraphics(fig,fullfile(outDir, ...
    'R0_dq_slew_repair_comparison.png'),'Resolution',180);
close(fig);
end

function xline_all(layout,x)
axesList = findall(layout.Parent,'Type','axes');
for k = 1:numel(axesList)
    xline(axesList(k),x,':','Color',[0.25 0.25 0.25], ...
        'HandleVisibility','off');
end
end
