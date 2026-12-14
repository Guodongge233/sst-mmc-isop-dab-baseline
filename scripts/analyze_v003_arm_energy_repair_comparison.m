function comparison = analyze_v003_arm_energy_repair_comparison()
%ANALYZE_V003_ARM_ENERGY_REPAIR_COMPARISON Compare the same R0 prefix.
repoRoot = fileparts(fileparts(mfilename('fullpath')));
oldId = 'R0_repaired_no_preview_dq_slew_r2';
newId = 'R0_arm_energy_mpc_0p52_r1';
old = load(fullfile(repoRoot,'results','repaired_v003',oldId, ...
    [oldId '.mat']),'data');
new = load(fullfile(repoRoot,'results','repaired_v003',newId, ...
    [newId '.mat']),'data');
plant = v003_repaired_plant();

t = (0.220:50e-6:0.520).';
oldDbg = interp1(old.data.t,old.data.dbg,t,'linear');
newDbg = interp1(new.data.t,new.data.dbg,t,'linear');
assert(all(isfinite(oldDbg),'all') && all(isfinite(newDbg),'all'), ...
    'V003:W7:ComparisonFinite','Comparison trace contains nonfinite values.');

oldArmV = arm_equivalent_voltage(oldDbg(:,212:217),plant);
newArmV = arm_equivalent_voltage(newDbg(:,212:217),plant);
[oldArmT,oldArmEnvelope] = arm_current_envelope(old.data.tArm, ...
    old.data.arm,0.220,0.520);
[newArmT,newArmEnvelope] = arm_current_envelope(new.data.tArm, ...
    new.data.arm,0.220,0.520);

oldMetrics = comparison_row("old_noFF_without_arm_energy_MPC", ...
    oldDbg,oldArmEnvelope,oldArmT,oldArmV);
newMetrics = comparison_row("new_noFF_joint_arm_energy_MPC", ...
    newDbg,newArmEnvelope,newArmT,newArmV);
comparison = [oldMetrics;newMetrics];

outDir = fullfile(repoRoot,'results','repaired_v003','W7_fbsm_repair');
if ~exist(outDir,'dir')
    mkdir(outDir);
end
writetable(comparison,fullfile(outDir, ...
    'W7_arm_energy_repair_comparison.csv'));

fig = figure('Visible','off','Color','w','Position',[70 30 1450 1320]);
layout = tiledlayout(fig,6,1,'TileSpacing','compact','Padding','compact');
nexttile(layout);
plot(t,oldDbg(:,236)/1e6,'Color',[0.45 0.45 0.45], ...
    'LineWidth',1.0); hold on;
plot(t,newDbg(:,236)/1e6,'k','LineWidth',1.0);
grid on; ylabel('Load (MW)');
legend('Old noFF','Repaired noFF','Location','northwest');

nexttile(layout);
plot(t,oldDbg(:,33),'Color',[0.75 0.35 0.20],'LineWidth',0.8); hold on;
plot(t,newDbg(:,33),'Color',[0.00 0.45 0.74],'LineWidth',0.8);
yline(792,'k--'); yline(808,'k--');
grid on; ylabel('LVdc (V)');

nexttile(layout);
plot(t,oldDbg(:,11),'Color',[0.85 0.33 0.10],'LineWidth',0.9); hold on;
plot(t,oldDbg(:,10),'Color',[0.85 0.33 0.10], ...
    'LineStyle',':','LineWidth',0.9);
plot(t,newDbg(:,11),'Color',[0.00 0.45 0.74],'LineWidth',1.0);
plot(t,newDbg(:,10),'Color',[0.00 0.45 0.74], ...
    'LineStyle',':','LineWidth',1.0);
yline(0.90*plant.Vcap_nom_V,'k--');
yline(1.10*plant.Vcap_nom_V,'k--');
grid on; ylabel('FBSM cap (V)');
legend('Old min','Old max','New min','New max','Limits', ...
    'Location','southwest','NumColumns',3);

nexttile(layout);
plot(oldArmT,oldArmEnvelope,'Color',[0.85 0.33 0.10], ...
    'LineWidth',0.8); hold on;
plot(newArmT,newArmEnvelope,'Color',[0.00 0.45 0.74], ...
    'LineWidth',0.8);
yline(1200,'k--');
grid on; ylabel('|i_{arm}| peak (A)');

nexttile(layout);
plot(t,oldDbg(:,245)/1e3,'Color',[0.85 0.33 0.10], ...
    'LineWidth',0.8); hold on;
plot(t,newDbg(:,245)/1e3,'Color',[0.00 0.45 0.74], ...
    'LineWidth',0.9);
ylabel('max |W_U-W_L| (kJ)');
grid on;
legend('Old U/L energy','New U/L energy','Location','northwest');

nexttile(layout);
plot(t,newDbg(:,49),'Color',[0.47 0.67 0.19], ...
    'LineWidth',0.9);
ylabel('i_{Z,2w} envelope (A)');
grid on; xlabel('Time (s)');
title(layout,'W7 identical noFF prefix: constrained arm-energy repair');
exportgraphics(fig,fullfile(outDir, ...
    'W7_arm_energy_repair_comparison.png'),'Resolution',180);
close(fig);
disp(comparison);
end

function v = arm_equivalent_voltage(w,plant)
v = sqrt(max(2.0*w/(plant.Nmmc*plant.C0_F),0.0));
end

function [tWindow,envelope] = arm_current_envelope(t,arm,t0,t1)
keep = t >= t0 & t <= t1;
tWindow = t(keep);
raw = max(abs(arm(keep,:)),[],2);
sampleTime = median(diff(tWindow));
windowSamples = max(round(0.25e-3/sampleTime),1);
envelope = movmax(raw,windowSamples,'Endpoints','shrink');
end

function row = comparison_row(label,dbg,armEnvelope,armTime,armV)
[armPeak,armIndex] = max(armEnvelope);
row = table(string(label),min(dbg(:,33)),max(dbg(:,33)), ...
    max(dbg(:,33))-min(dbg(:,33)),min(dbg(:,11)),max(dbg(:,10)), ...
    min(armV,[],'all'),max(armV,[],'all'),armPeak,armTime(armIndex), ...
    max(dbg(:,244)),max(dbg(:,245)),max(dbg(:,49)), ...
    'VariableNames',{'case_label','LVdc_min_V','LVdc_max_V','LVdc_pp_V', ...
    'FBSM_module_min_V','FBSM_module_max_V','arm_eq_min_V', ...
    'arm_eq_max_V','raw_arm_peak_A','raw_arm_peak_time_s', ...
    'phase_energy_spread_max_J','upper_lower_energy_abs_max_J', ...
    'analytical_2w_amplitude_max_A'});
end
