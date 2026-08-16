function report = analyze_v003_ac2_f2_regression()
%ANALYZE_V003_AC2_F2_REGRESSION Isolate the rejected 200 kW regression.

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
addpath(genpath(repoRoot));
ids = {'E1_no_mvdc_cap_preview_full', ...
    'F1_ac2_fbsm_slew_250kW_full_720uF', ...
    'F2_ac2_fbsm_slew_200kW_full_720uF_fixed_forecast'};
labels = ["ac2be24 golden";"F1 250 kW rejected";"F2 200 kW rejected"];
chargeLimits = [NaN 250.0e3 200.0e3];
cases = cell(1,3);
for k = 1:3
    fileName = fullfile(repoRoot,'results','repaired_v003',ids{k}, ...
        [ids{k} '.mat']);
    cases{k} = load(fileName,'result','data','manifest');
end
outDir = fullfile(repoRoot,'results','repaired_v003',ids{3});
limits = v003_constraint_config();
plant = v003_ac2_minimal_plant();

rows = repmat(case_row_template(),3,1);
for k = 1:3
    rows(k) = case_row(cases{k},labels(k),chargeLimits(k),limits,plant);
end
caseTable = struct2table(rows);
writetable(caseTable,fullfile(outDir,[ids{3} '_regression_cases.csv']));

f2 = cases{3};
t = f2.data.t;
dbg = f2.data.dbg;
firstLow = find(t >= 0.22 & dbg(:,11) < limits.Vcap_min_V,1);
firstHigh = find(t >= 0.22 & dbg(:,10) > limits.Vcap_max_V,1);
[~,minLocal] = min(dbg(t >= 0.22,11));
taskIndex = find(t >= 0.22);
minIndex = taskIndex(minLocal);
[~,maxLocal] = max(dbg(t >= 0.22,10));
maxIndex = taskIndex(maxLocal);
eventTimes = [rows(3).original_window_peak_time_s; t(firstLow); ...
    t(firstHigh); f2.result.arm_current_raw_peak_time_s; ...
    f2.result.IdcL_raw_peak_time_s; t(minIndex); t(maxIndex)];
eventLabels = ["original-window arm peak";"first FBSM low violation"; ...
    "first FBSM high violation";"run-wide arm peak"; ...
    "DAB primary-current peak";"FBSM minimum";"FBSM maximum"];
eventRows = repmat(event_row_template(),numel(eventTimes),1);
for k = 1:numel(eventTimes)
    eventRows(k) = event_row(f2,eventLabels(k),eventTimes(k));
end
eventTable = struct2table(eventRows);
writetable(eventTable,fullfile(outDir,[ids{3} '_regression_events.csv']));

f2Mask = negative_recovery_mask(t,dbg(:,65),chargeLimits(3));
regressionMask = f2Mask & t(1:end-1) >= 0.45 & t(2:end) <= 0.70;
clipStart = t(find(regressionMask,1));
clipEnd = t(find(regressionMask,1,'last')+1);
maskTime = 0.5*(t(1:end-1)+t(2:end));
eventInsideClip = false(numel(eventTimes),1);
for k = 1:numel(eventTimes)
    eventInsideClip(k) = any(regressionMask & ...
        abs(maskTime-eventTimes(k)) <= 2.0e-3);
end

report = struct();
report.schema = 'v003_ac2_f2_regression_audit_v1';
report.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
report.dynamic_simulation_run = false;
report.golden_parent = 'ac2be24';
report.candidate_b_inherited_as_parent = false;
report.f2_raw_arm_peak_A = f2.result.arm_current_raw_peak_A;
report.f2_raw_arm_peak_time_s = f2.result.arm_current_raw_peak_time_s;
report.raw_arm_gate_pass = f2.result.arm_current_raw_peak_A < 1200.0;
report.f2_fbsm_min_V = f2.result.task_vcap_min_V;
report.f2_fbsm_max_V = f2.result.task_vcap_max_V;
report.f2_fbsm_logged_min_V = rows(3).FBSM_min_V;
report.f2_fbsm_logged_max_V = rows(3).FBSM_max_V;
report.fbsm_low_limit_V = limits.Vcap_min_V;
report.fbsm_high_limit_V = limits.Vcap_max_V;
report.first_fbsm_low_violation_s = t(firstLow);
report.first_fbsm_high_violation_s = t(firstHigh);
report.f2_dab_primary_peak_A = f2.result.IdcL_raw_peak_A;
report.dab_primary_peak_limit_A = plant.DAB_module_peak_current_limit_A;
report.dab_primary_peak_margin_A = ...
    plant.DAB_module_peak_current_limit_A-f2.result.IdcL_raw_peak_A;
report.negative_recovery_clip_limit_W = chargeLimits(3);
report.negative_recovery_clip_start_s = clipStart;
report.negative_recovery_clip_end_s = clipEnd;
report.negative_recovery_clip_duration_s = ...
    sum(diff(t).*double(regressionMask));
report.event_clip_neighborhood_s = 2.0e-3;
report.original_window_peak_inside_negative_clip = eventInsideClip(1);
report.first_low_inside_negative_clip = eventInsideClip(2);
report.first_high_inside_negative_clip = eventInsideClip(3);
report.arm_peak_inside_negative_clip = eventInsideClip(4);
report.dab_peak_inside_negative_clip = eventInsideClip(5);
report.fbsm_min_inside_negative_clip = eventInsideClip(6);
report.fbsm_max_inside_negative_clip = eventInsideClip(7);
report.governor_code_misclassifies_negative_recovery = true;
report.root_cause_supported = ~eventInsideClip(1) && ...
    all(eventInsideClip(2:end));
report.candidate_b_rejected = true;
report.rollback_reason = [ ...
    'F2 passes the 1200 A acceptance threshold but violates the frozen ' ...
    'FBSM voltage bound and DAB module peak-current rating.'];
report.next_candidate_single_mechanism = [ ...
    'Limit accumulation only while the FBSM reserve target is positive; ' ...
    'negative targets and their recovery must follow the raw manager.'];
report.protected_paths_to_preserve = [ ...
    'DAB FCS, Vpri balancing, FBSM sorting, AC-current MPC, circulating ' ...
    'MPC, and startup remain byte-identical to ac2be24.'];

jsonFile = fullfile(outDir,[ids{3} '_regression_audit.json']);
fid = fopen(jsonFile,'w');
assert(fid >= 0,'V003:Ac2Minimal:F2RegressionJson', ...
    'Cannot open F2 regression JSON.');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(report,'PrettyPrint',true));
clear cleanup
write_figure(cases,labels,chargeLimits,limits,plant, ...
    fullfile(outDir,[ids{3} '_regression_comparison.png']));
disp(report);
end

function row = case_row(caseData,label,chargeLimit,limits,plant)
t = caseData.data.t;
dbg = caseData.data.dbg;
task = t >= 0.22;
taskIndex = find(task);
[rowMin,minLocal] = min(dbg(task,11));
[rowMax,maxLocal] = max(dbg(task,10));
window = caseData.data.tArm >= 0.28 & caseData.data.tArm <= 0.32;
[windowPeak,windowLocal] = max(caseData.data.armEnvelope(window));
windowIndex = find(window);
windowIndex = windowIndex(windowLocal);
low = find(task & dbg(:,11) < limits.Vcap_min_V,1);
high = find(task & dbg(:,10) > limits.Vcap_max_V,1);
mask = negative_recovery_mask(t,dbg(:,65),chargeLimit);
row = case_row_template();
row.strategy = label;
row.charge_limit_W = chargeLimit;
row.raw_arm_peak_A = caseData.result.arm_current_raw_peak_A;
row.raw_arm_peak_time_s = caseData.result.arm_current_raw_peak_time_s;
row.original_window_peak_A = windowPeak;
row.original_window_peak_time_s = caseData.data.tArm(windowIndex);
row.FBSM_min_V = rowMin;
row.FBSM_min_time_s = t(taskIndex(minLocal));
row.FBSM_max_V = rowMax;
row.FBSM_max_time_s = t(taskIndex(maxLocal));
row.first_FBSM_low_violation_s = nan_if_empty(t,low);
row.first_FBSM_high_violation_s = nan_if_empty(t,high);
row.negative_recovery_clip_duration_s = sum(diff(t).*double(mask));
row.DAB_primary_peak_A = caseData.result.IdcL_raw_peak_A;
row.DAB_primary_peak_time_s = caseData.result.IdcL_raw_peak_time_s;
row.DAB_primary_peak_margin_A = plant.DAB_module_peak_current_limit_A- ...
    caseData.result.IdcL_raw_peak_A;
row.LVdc_min_V = caseData.result.task_vlv_min_V;
row.LVdc_max_V = caseData.result.task_vlv_max_V;
row.Vpri_min_V = caseData.result.task_vpri_min_V;
row.Vpri_max_V = caseData.result.task_vpri_max_V;
end

function row = event_row(caseData,label,eventTime)
t = caseData.data.t;
dbg = caseData.data.dbg;
[~,index] = min(abs(t-eventTime));
[~,armIndex] = min(abs(caseData.data.tArm-eventTime));
arm = caseData.data.arm(armIndex,:);
common = 0.5*(arm([1 3 5])+arm([2 4 6]));
differential = arm([2 4 6])-arm([1 3 5]);
[slope,slopeTime] = target_slope(t,dbg(:,65));
[~,slopeIndex] = min(abs(slopeTime-eventTime));
dabEnvelope = dab_primary_envelope(caseData.data.dabTrace);
[~,dabIndex] = min(abs(caseData.data.dabTrace.time_s-eventTime));
row = event_row_template();
row.event = label;
row.time_s = eventTime;
row.debug_time_s = t(index);
row.FBSM_min_V = dbg(index,11);
row.FBSM_max_V = dbg(index,10);
row.FBSM_target_J = dbg(index,65);
row.FBSM_target_slope_W = slope(slopeIndex);
row.reserve_total_J = dbg(index,57);
row.grid_command_W = dbg(index,69);
row.grid_true_W = dbg(index,88);
row.arm_envelope_A = caseData.data.armEnvelope(armIndex);
row.common_A_A = common(1);
row.common_B_A = common(2);
row.common_C_A = common(3);
row.differential_A_A = differential(1);
row.differential_B_A = differential(2);
row.differential_C_A = differential(3);
row.DAB_primary_envelope_A = dabEnvelope(dabIndex);
end

function mask = negative_recovery_mask(t,target,limit)
if ~isfinite(limit)
    mask = false(max(numel(t)-1,0),1);
    return;
end
dt = diff(t);
slope = diff(target)./max(dt,eps);
mask = target(1:end-1) < 0.0 & target(2:end) <= 0.0 & ...
    slope >= 0.95*limit & slope <= 1.05*limit;
end

function [slope,time] = target_slope(t,target)
slope = diff(target)./max(diff(t),eps);
time = 0.5*(t(1:end-1)+t(2:end));
end

function envelope = dab_primary_envelope(trace)
names = string(trace.Properties.VariableNames);
use = startsWith(names,"IdcL_");
envelope = max(abs(table2array(trace(:,use))),[],2);
end

function value = nan_if_empty(t,index)
if isempty(index)
    value = NaN;
else
    value = t(index);
end
end

function row = case_row_template()
row = struct('strategy',"",'charge_limit_W',NaN, ...
    'raw_arm_peak_A',0.0,'raw_arm_peak_time_s',0.0, ...
    'original_window_peak_A',0.0,'original_window_peak_time_s',0.0, ...
    'FBSM_min_V',0.0,'FBSM_min_time_s',0.0, ...
    'FBSM_max_V',0.0,'FBSM_max_time_s',0.0, ...
    'first_FBSM_low_violation_s',NaN, ...
    'first_FBSM_high_violation_s',NaN, ...
    'negative_recovery_clip_duration_s',0.0, ...
    'DAB_primary_peak_A',0.0,'DAB_primary_peak_time_s',0.0, ...
    'DAB_primary_peak_margin_A',0.0,'LVdc_min_V',0.0, ...
    'LVdc_max_V',0.0,'Vpri_min_V',0.0,'Vpri_max_V',0.0);
end

function row = event_row_template()
row = struct('event',"",'time_s',0.0,'debug_time_s',0.0, ...
    'FBSM_min_V',0.0,'FBSM_max_V',0.0,'FBSM_target_J',0.0, ...
    'FBSM_target_slope_W',0.0,'reserve_total_J',0.0, ...
    'grid_command_W',0.0,'grid_true_W',0.0,'arm_envelope_A',0.0, ...
    'common_A_A',0.0,'common_B_A',0.0,'common_C_A',0.0, ...
    'differential_A_A',0.0,'differential_B_A',0.0, ...
    'differential_C_A',0.0,'DAB_primary_envelope_A',0.0);
end

function write_figure(cases,labels,chargeLimits,limits,plant,fileName)
colors = [0.10 0.10 0.10; 0.78 0.32 0.12; 0.05 0.43 0.67];
f = figure('Visible','off','Color','w','Position',[80 60 1500 1150]);
layout = tiledlayout(3,2,'TileSpacing','compact','Padding','compact');

ax = nexttile(layout); hold(ax,'on');
for k = 1:3
    plot(ax,cases{k}.data.tArm,cases{k}.data.armEnvelope, ...
        'Color',colors(k,:),'LineWidth',0.9);
end
yline(ax,1200,'--','1200 A'); xlim(ax,[0.27 0.33]);
ylabel(ax,'Raw arm envelope (A)'); title(ax,'Original reserve-charge event');
legend(ax,labels,'Location','northwest'); grid(ax,'on');

ax = nexttile(layout); hold(ax,'on');
for k = 1:3
    plot(ax,cases{k}.data.tArm,cases{k}.data.armEnvelope, ...
        'Color',colors(k,:),'LineWidth',0.9);
end
yline(ax,1200,'--','1200 A'); xlim(ax,[0.48 0.68]);
ylabel(ax,'Raw arm envelope (A)'); title(ax,'Late F2 regression interval');
grid(ax,'on');

ax = nexttile(layout); hold(ax,'on');
for k = 1:3
    plot(ax,cases{k}.data.t,cases{k}.data.dbg(:,10), ...
        'Color',colors(k,:),'LineWidth',0.9);
    plot(ax,cases{k}.data.t,cases{k}.data.dbg(:,11),'--', ...
        'Color',colors(k,:),'LineWidth',0.9,'HandleVisibility','off');
end
yline(ax,limits.Vcap_min_V,'--','low bound');
yline(ax,limits.Vcap_max_V,'--','high bound'); xlim(ax,[0.45 0.70]);
ylabel(ax,'FBSM min/max (V)'); title(ax,'FBSM voltage envelope');
grid(ax,'on');

ax = nexttile(layout); hold(ax,'on');
for k = 1:3
    plot(ax,cases{k}.data.t,cases{k}.data.dbg(:,65)/1.0e3, ...
        'Color',colors(k,:),'LineWidth',0.9);
end
yline(ax,0,'--'); xlim(ax,[0.45 0.70]);
ylabel(ax,'FBSM reserve target (kJ)');
title(ax,'Negative target recovery'); grid(ax,'on');

ax = nexttile(layout); hold(ax,'on');
for k = 2:3
    [slope,slopeTime] = target_slope( ...
        cases{k}.data.t,cases{k}.data.dbg(:,65));
    plot(ax,slopeTime,slope/1.0e3,'Color',colors(k,:),'LineWidth',0.8);
    yline(ax,chargeLimits(k)/1.0e3,':','Color',colors(k,:), ...
        'HandleVisibility','off');
end
xlim(ax,[0.45 0.70]); ylim(ax,[-2000 1200]);
ylabel(ax,'Target slope (kW)'); title(ax,'Misclassified +rate limit');
grid(ax,'on');

ax = nexttile(layout); hold(ax,'on');
for k = 1:3
    envelope = dab_primary_envelope(cases{k}.data.dabTrace);
    plot(ax,cases{k}.data.dabTrace.time_s,envelope, ...
        'Color',colors(k,:),'LineWidth',0.8);
end
yline(ax,plant.DAB_module_peak_current_limit_A,'--','peak rating');
xlim(ax,[0.45 0.70]); ylabel(ax,'Max |IdcL_j| (A)');
title(ax,'DAB primary module current'); grid(ax,'on');

xlabel(layout,'Continuous simulation time (s)');
title(layout,'F2 stop-loss: current target met, physical state regressed');
exportgraphics(f,fileName,'Resolution',180);
close(f);
end
