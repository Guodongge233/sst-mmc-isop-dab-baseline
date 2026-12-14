function report = analyze_v003_r0_full_repair_failure(caseId)
% Classify the remaining FBSM constraint failure after the dq-slew repair.
if nargin < 1 || strlength(string(caseId)) == 0
    caseId = 'R0_repaired_no_preview_dq_slew_r2';
end
caseId = char(string(caseId));
repoRoot = fileparts(fileparts(mfilename('fullpath')));
caseDir = fullfile(repoRoot,'results','repaired_v003',caseId);
saved = load(fullfile(caseDir,[caseId '.mat']),'data','result');
t = saved.data.t;
dbg = saved.data.dbg;
plant = v003_repaired_plant();
lower = 0.90*plant.Vcap_nom_V;
upper = 1.10*plant.Vcap_nom_V;

vCapMin = dbg(:,11);
vCapMax = dbg(:,10);
vCapAvg = dbg(:,2);
vCapStd = dbg(:,12);
wArm = dbg(:,212:217);
vArmEq = sqrt(max(2.0*wArm/(plant.Nmmc*plant.C0_F),0.0));
wPhase = dbg(:,218:220);
wUl = dbg(:,222:224);

[globalMin,minIndex] = min(vCapMin);
[globalMax,maxIndex] = max(vCapMax);
firstUnderIndex = find(t >= 0.220 & vCapMin < lower,1,'first');
firstOverIndex = find(t >= 0.220 & vCapMax > upper,1,'first');
if isempty(firstUnderIndex)
    firstUnderTime = NaN;
else
    firstUnderTime = t(firstUnderIndex);
end
if isempty(firstOverIndex)
    firstOverTime = NaN;
else
    firstOverTime = t(firstOverIndex);
end

report = struct();
report.case_id = caseId;
report.first_under_voltage_s = firstUnderTime;
report.first_over_voltage_s = firstOverTime;
report.global_min_V = globalMin;
report.global_min_time_s = t(minIndex);
report.global_max_V = globalMax;
report.global_max_time_s = t(maxIndex);
report.cap_std_at_global_min_V = vCapStd(minIndex);
report.arm_equivalent_min_at_global_min_V = min(vArmEq(minIndex,:));
report.arm_equivalent_max_at_global_min_V = max(vArmEq(minIndex,:));
report.phase_spread_at_global_min_J = ...
    max(wPhase(minIndex,:))-min(wPhase(minIndex,:));
report.upper_lower_abs_max_at_global_min_J = max(abs(wUl(minIndex,:)));
report.total_fbsm_energy_at_global_min_J = dbg(minIndex,221);
report.total_fbsm_target_J = dbg(minIndex,246);
report.raw_arm_peak_A = saved.result.arm_current_raw_peak_A;
report.raw_arm_peak_time_s = saved.result.arm_current_raw_peak_time_s;

if report.arm_equivalent_min_at_global_min_V >= 0.95*plant.Vcap_nom_V
    report.classification = ...
        'intra_arm_module_dispersion_or_sorting';
elseif report.phase_spread_at_global_min_J > ...
        0.02*report.total_fbsm_energy_at_global_min_J
    report.classification = 'phase_energy_distribution';
elseif report.upper_lower_abs_max_at_global_min_J > ...
        0.02*report.total_fbsm_energy_at_global_min_J
    report.classification = 'upper_lower_arm_energy_distribution';
else
    report.classification = 'combined_arm_and_module_distribution';
end

eventTimes = [0.220 0.300 0.310 0.380 0.480 0.550 0.600 ...
    t(minIndex) 0.680 0.720 0.800 0.900].';
eventTimes = unique(min(max(eventTimes,t(1)),t(end)));
timeline = table(eventTimes, ...
    sample_previous(t,dbg(:,236),eventTimes)/1e6, ...
    sample_previous(t,dbg(:,3),eventTimes)/1e6, ...
    sample_previous(t,dbg(:,88),eventTimes)/1e6, ...
    sample_previous(t,dbg(:,233),eventTimes)/1e6, ...
    sample_previous(t,vCapAvg,eventTimes), ...
    sample_previous(t,vCapMin,eventTimes), ...
    sample_previous(t,vCapMax,eventTimes), ...
    sample_previous(t,vCapStd,eventTimes), ...
    sample_previous(t,dbg(:,221),eventTimes)/1e3, ...
    sample_previous(t,dbg(:,246),eventTimes)/1e3, ...
    sample_previous(t,dbg(:,244),eventTimes)/1e3, ...
    sample_previous(t,dbg(:,245),eventTimes)/1e3, ...
    sample_previous(t,dbg(:,250),eventTimes), ...
    sample_previous(t,dbg(:,251),eventTimes), ...
    sample_previous(t,dbg(:,252),eventTimes), ...
    sample_previous(t,dbg(:,73),eventTimes), ...
    sample_previous(t,dbg(:,74),eventTimes), ...
    sample_previous(t,dbg(:,75),eventTimes), ...
    sample_previous(t,vArmEq(:,1),eventTimes), ...
    sample_previous(t,vArmEq(:,2),eventTimes), ...
    sample_previous(t,vArmEq(:,3),eventTimes), ...
    sample_previous(t,vArmEq(:,4),eventTimes), ...
    sample_previous(t,vArmEq(:,5),eventTimes), ...
    sample_previous(t,vArmEq(:,6),eventTimes), ...
    'VariableNames',{'time_s','Pload_MW','Pgrid_command_MW', ...
    'Pgrid_true_MW','Pdab_primary_MW','Vcap_avg_V','Vcap_min_V', ...
    'Vcap_max_V','Vcap_std_V','W_fbsm_kJ','W_fbsm_target_kJ', ...
    'W_phase_spread_kJ','W_upper_lower_abs_max_kJ', ...
    'iZ_common_ff_A','iZ_total_energy_A','iZ_phase_abs_max_A', ...
    'iCircA_A','iCircB_A','iCircC_A','Veq_AP_V','Veq_AL_V', ...
    'Veq_BP_V','Veq_BL_V','Veq_CP_V','Veq_CL_V'});

writetable(timeline,fullfile(caseDir, ...
    [caseId '_fbsm_failure_timeline.csv']));
writetable(struct2table(report,'AsArray',true),fullfile(caseDir, ...
    [caseId '_fbsm_failure_report.csv']));
write_failure_figure(t,dbg,vCapAvg,vCapMin,vCapMax,vCapStd, ...
    vArmEq,wPhase,wUl,lower,upper,t(minIndex),caseDir,caseId);
disp(struct2table(report,'AsArray',true));
disp(timeline);
end

function y = sample_previous(t,x,tq)
y = interp1(t,x,tq,'previous','extrap');
end

function write_failure_figure(t,dbg,vAvg,vMin,vMax,vStd, ...
    vArmEq,wPhase,wUl,lower,upper,tMin,outDir,caseId)
fig = figure('Visible','off','Color','w','Position',[60 40 1320 1080]);
layout = tiledlayout(fig,6,1,'TileSpacing','compact','Padding','compact');
nexttile(layout);
plot(t,dbg(:,236)/1e6,'k','LineWidth',1.2); hold on;
plot(t,dbg(:,3)/1e6,'--','LineWidth',1.0);
plot(t,dbg(:,88)/1e6,'LineWidth',1.0);
plot(t,dbg(:,233)/1e6,'LineWidth',1.0);
grid on; ylabel('Power (MW)');
legend('Load','MMC command','Grid true','DAB primary', ...
    'Location','northwest','NumColumns',4);

nexttile(layout);
plot(t,vMin,'LineWidth',1.0); hold on;
plot(t,vAvg,'k','LineWidth',1.0); plot(t,vMax,'LineWidth',1.0);
yline(lower,'k--'); yline(upper,'k--');
grid on; ylabel('FBSM cap (V)');
legend('min','mean','max','limits','Location','southwest', ...
    'NumColumns',4);

nexttile(layout);
plot(t,vArmEq,'LineWidth',0.9); hold on; yline(lower,'k--');
grid on; ylabel('Arm V_{eq} (V)');
legend('AP','AL','BP','BL','CP','CL','Location','southwest', ...
    'NumColumns',6);

nexttile(layout);
yyaxis left; plot(t,(wPhase-mean(wPhase,2))/1e3,'LineWidth',0.9);
ylabel('Phase deviation (kJ)');
yyaxis right; plot(t,wUl/1e3,'--','LineWidth',0.9);
ylabel('Upper-lower (kJ)'); grid on;
legend('A phase','B phase','C phase','A U-L','B U-L','C U-L', ...
    'Location','northwest','NumColumns',6);

nexttile(layout);
plot(t,dbg(:,250),'LineWidth',0.9); hold on;
plot(t,dbg(:,251),'LineWidth',0.9); plot(t,dbg(:,252),'LineWidth',0.9);
plot(t,dbg(:,73:75),'--','LineWidth',0.7);
grid on; ylabel('Current (A)');
legend('iZ common FF','iZ energy','|iZ phase| max', ...
    'iCirc A','iCirc B','iCirc C','Location','northwest','NumColumns',3);

nexttile(layout);
yyaxis left; plot(t,vStd,'LineWidth',1.0); ylabel('Cap std (V)');
yyaxis right; plot(t,dbg(:,14),'LineWidth',1.0); hold on;
plot(t,dbg(:,243)/25,'--','LineWidth',0.9);
ylabel('LVdc / MVDC/25 (V)'); grid on; xlabel('Time (s)');
legend('FBSM std','LVdc','MVDC/25','Location','northwest', ...
    'NumColumns',3);

axesList = findall(fig,'Type','axes');
for k = 1:numel(axesList)
    xline(axesList(k),tMin,':','Color',[0.75 0.15 0.10], ...
        'HandleVisibility','off');
    xlim(axesList(k),[0.20 max(t)]);
end
title(layout,'W7 full R0 remaining FBSM constraint failure');
exportgraphics(fig,fullfile(outDir, ...
    [caseId '_fbsm_failure.png']),'Resolution',180);
close(fig);
end
