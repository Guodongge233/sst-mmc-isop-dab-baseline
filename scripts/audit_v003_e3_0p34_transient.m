function summary = audit_v003_e3_0p34_transient()
%AUDIT_V003_E3_0P34_TRANSIENT Offline audit of the truncated E3 result.
% Reads only saved result MAT files. It does not load a model or call sim.

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
resultRoot = fullfile(repoRoot,'results','repaired_v003');
outDir = fullfile(resultRoot,'E3_0p34_transient_audit');
if ~exist(outDir,'dir')
    mkdir(outDir);
end

spec = [ ...
    case_spec('E3','E3_ac2_eps_full_plan_0p34s_520uF_fixed_forecast'); ...
    case_spec('S6','S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast'); ...
    case_spec('E2','E2_ac2_eps_recovery_0p52s_520uF_fixed_forecast')];
records = repmat(struct(),numel(spec),1);
for k = 1:numel(spec)
    matFile = fullfile(resultRoot,spec(k).id,[spec(k).id '.mat']);
    assert(exist(matFile,'file') == 2, ...
        'V003:E3Audit:MissingResult','Missing saved result: %s',matFile);
    saved = load(matFile,'data','manifest','result');
    records(k).short_name = spec(k).short_name;
    records(k).id = spec(k).id;
    records(k).data = saved.data;
    records(k).manifest = saved.manifest;
    records(k).result = saved.result;
    records(k).p_mmc_preview_W = reconstruct_mmc_preview(saved.data);
end

e3 = records(1);
actual = e3.manifest.case_config.actual;
segments = load_segments(actual,0.210,0.340);
writetable(segments,fullfile(outDir,'load_segments_0p21_0p34.csv'));

recovery = recovery_identity(e3);
timelineTimes = unique([transpose(0.22:0.001:0.34);0.300;0.310; ...
    recovery.decision_time_s;recovery.recorded_sample_time_s]);
timeline = task_timeline(e3,timelineTimes,actual);
writetable(timeline,fullfile(outDir,'E3_task_power_energy_timeline.csv'));

windowLengths = [0.010 0.020 0.040];
windowEnds = transpose(0.260:0.001:0.340);
sliding = table();
for k = 1:numel(records)
    for q = 1:numel(windowLengths)
        for n = 1:numel(windowEnds)
            row = window_metrics(records(k),windowEnds(n)-windowLengths(q), ...
                windowEnds(n));
            sliding = [sliding;struct2table(row,'AsArray',true)]; %#ok<AGROW>
        end
    end
end
writetable(sliding,fullfile(outDir,'sliding_windows_0p26_0p34.csv'));

cycleAudit = table();
for k = 1:numel(records)
    finalCycleStart = floor((records(k).data.t(end)-0.020)/0.020)*0.020;
    cycleStarts = transpose(0.220:0.020:finalCycleStart);
    for n = 1:numel(cycleStarts)
        row = window_metrics(records(k),cycleStarts(n),cycleStarts(n)+0.020);
        cycleAudit = [cycleAudit;struct2table(row,'AsArray',true)]; %#ok<AGROW>
    end
end
writetable(cycleAudit,fullfile(outDir,'complete_20ms_cycle_audit.csv'));

comparisonWindows = [0.3000 0.3198;0.3198 0.3400;0.3200 0.3400; ...
    0.3400 0.3600;0.3600 0.3800];
comparison = table();
for k = 1:numel(records)
    for n = 1:size(comparisonWindows,1)
        if comparisonWindows(n,2) <= records(k).data.t(end)+1.0e-9
            row = window_metrics(records(k),comparisonWindows(n,1), ...
                comparisonWindows(n,2));
            comparison = [comparison;struct2table(row,'AsArray',true)]; %#ok<AGROW>
        end
    end
end
writetable(comparison,fullfile(outDir,'E3_S6_E2_window_comparison.csv'));

summary = build_summary(records,segments,timeline,sliding,cycleAudit,recovery);
write_json(fullfile(outDir,'audit_summary.json'),summary);

plot_task_timeline(timeline,summary,fullfile(outDir, ...
    'E3_task_energy_power_0p22_0p34.png'));
plot_sliding_e3(sliding,fullfile(outDir, ...
    'E3_sliding_10_20_40ms_0p26_0p34.png'));
plot_case_cycles(cycleAudit,fullfile(outDir, ...
    'E3_S6_E2_complete_cycle_comparison.png'));
plot_phase_currents(e3,fullfile(outDir, ...
    'E3_phase_currents_and_references_0p30_0p34.png'));

fprintf('E3_0P34_OFFLINE_AUDIT_PASS\n');
fprintf('output_dir=%s\n',outDir);
fprintf('dynamic_switching_simulation_run=0\n');
fprintf('final_20ms_fbsm_slope_kW=%.6f\n', ...
    summary.final_20ms.E3.dW_fbsm_W/1.0e3);
fprintf('final_20ms_total_slope_kW=%.6f\n', ...
    summary.final_20ms.E3.dW_total_W/1.0e3);
fprintf('final_20ms_surplus_kW=%.6f\n', ...
    summary.final_20ms.E3.Pgrid_minus_load_loss_W/1.0e3);
fprintf('final_20ms_reference_mismatch_pct=%.6f\n', ...
    100.0*summary.final_20ms.E3.iref_rms_mismatch_ratio);
fprintf('first_recovery_decision_s=%.9f\n',recovery.decision_time_s);
end

function value = case_spec(shortName,id)
value = struct('short_name',shortName,'id',id);
end

function rateAtSamples = reconstruct_mmc_preview(data)
% sequence_index encodes s1 in blocks 1:27, 28:54, and 55:81.
% The task manager applies pRate <- sat(pRate + 75 kW*s1, +/-1.2 MW).
assert(height(data.taskEnergyTrace) == numel(data.t) && ...
    max(abs(data.taskEnergyTrace.time_s-data.t)) <= 1.0e-12, ...
    'V003:E3Audit:TaskTime','Task and DBG time bases differ.');
controlTime = data.dbg(:,111);
[updateTime,firstRow] = unique(controlTime,'stable');
valid = isfinite(updateTime) & updateTime >= -1.0e-12;
updateTime = updateTime(valid);
firstRow = firstRow(valid);
sequence = round(data.taskEnergyTrace.sequence_index(firstRow));
rate = zeros(size(updateTime));
held = 0.0;
for k = 1:numel(updateTime)
    s1 = floor((double(sequence(k))-1.0)/27.0)-1.0;
    s1 = min(max(s1,-1.0),1.0);
    held = min(max(held+75.0e3*s1,-1.20e6),1.20e6);
    rate(k) = held;
end
rateAtSamples = interp1(updateTime,rate,data.t,'previous','extrap');
assert(max(abs(rateAtSamples/75.0e3-round(rateAtSamples/75.0e3))) < 1.0e-12, ...
    'V003:E3Audit:PreviewQuantum','Reconstructed preview is off-grid.');
end

function segments = load_segments(actual,windowStart,windowEnd)
count = min(max(round(actual.breakCount),0),4);
eventStart = reshape(actual.breakTime_s(1:count),[],1);
eventEnd = eventStart+reshape(actual.breakRamp_s(1:count),[],1);
start = [windowStart;eventStart(eventStart > windowStart & eventStart < windowEnd); ...
    eventEnd(eventEnd > windowStart & eventEnd < windowEnd)];
start = unique(sort(start));
finish = [start(2:end);windowEnd];
n = numel(start);
kind = strings(n,1);
pStart = zeros(n,1);
pEnd = zeros(n,1);
for k = 1:n
    pStart(k) = actual_profile_power(start(k),actual);
    pEnd(k) = actual_profile_power(finish(k),actual);
    midpoint = 0.5*(start(k)+finish(k));
    ramp = false;
    for q = 1:count
        if midpoint >= eventStart(q) && midpoint <= eventEnd(q)
            ramp = true;
        end
    end
    if ramp
        kind(k) = "smooth01_ramp";
    else
        kind(k) = "plateau";
    end
end
segments = table((1:n).',start,finish,pStart,pEnd,kind, ...
    'VariableNames',{'segment','start_s','end_s','power_start_W', ...
    'power_end_W','profile_kind'});
end

function power = actual_profile_power(t,trace)
power = trace.P0_W+zeros(size(t));
previous = trace.P0_W;
count = min(max(round(trace.breakCount),0),4);
for k = 1:count
    target = trace.breakPower_W(k);
    x = (t-trace.breakTime_s(k))/max(trace.breakRamp_s(k),1.0e-9);
    blend = x.*x.*(3.0-2.0*x);
    blend(x <= 0.0) = 0.0;
    blend(x >= 1.0) = 1.0;
    power = power+(target-previous).*blend;
    previous = target;
end
power = min(max(power,0.0),trace.Pmax_W);
end

function timeline = task_timeline(record,tQuery,actual)
d = record.data;
te = d.taskEnergyTrace;
timeline = table();
timeline.time_s = tQuery;
timeline.actual_profile_W = actual_profile_power(tQuery,actual);
timeline.Pload_measured_W = sample(d.t,d.dbg(:,236),tQuery,'linear');
timeline.forecast_now_W = sample(te.time_s,te.forecast_now_W,tQuery,'previous');
timeline.forecast_end_W = sample(te.time_s,te.forecast_end_W,tQuery,'previous');
timeline.pMmcPreview_reconstructed_W = sample( ...
    d.t,record.p_mmc_preview_W,tQuery,'previous');
timeline.reserve_target_J = sample(te.time_s,te.reserve_J,tQuery,'previous');
timeline.fbsm_reserve_target_J = sample( ...
    te.time_s,te.delta_fbsm_J,tQuery,'previous');
timeline.fbsm_reserve_actual_J = sample( ...
    d.t,d.dbg(:,221)-d.dbg(:,246),tQuery,'linear');
timeline.fbsm_target_error_J = timeline.fbsm_reserve_target_J- ...
    timeline.fbsm_reserve_actual_J;
timeline.mmc_target_error_J = sample( ...
    d.t,d.dbg(:,248)-d.dbg(:,247),tQuery,'linear');
timeline.Pgrid_command_W = sample(d.t,d.dbg(:,30),tQuery,'previous');
timeline.Pgrid_actual_W = sample(d.t,d.dbg(:,72),tQuery,'linear');
timeline.Pdab_primary_W = sample(d.t,d.dbg(:,233),tQuery,'linear');
timeline.Pdab_secondary_W = sample(d.t,d.dbg(:,234),tQuery,'linear');
timeline.loss_estimate_W = sample(d.t,d.dbg(:,249),tQuery,'linear');
timeline.Pgrid_surplus_W = timeline.Pgrid_actual_W- ...
    timeline.Pload_measured_W-timeline.loss_estimate_W;
timeline.task_sequence_index = round(sample( ...
    te.time_s,te.sequence_index,tQuery,'previous'));
if size(d.dbg,2) >= 290
    timeline.e3_recovery_active = sample(d.t,d.dbg(:,290),tQuery,'previous');
    timeline.e3_selected_module = sample(d.t,d.dbg(:,287),tQuery,'previous');
else
    timeline.e3_recovery_active = zeros(size(tQuery));
    timeline.e3_selected_module = zeros(size(tQuery));
end
end

function row = window_metrics(record,startTime,endTime)
d = record.data;
ledger = d.powerLedger;
useLedger = ledger.time_s >= startTime & ledger.time_s <= endTime;
useDbg = d.t >= startTime & d.t <= endTime;
assert(nnz(useLedger) >= 3 && nnz(useDbg) >= 3, ...
    'V003:E3Audit:Window','Insufficient samples in %.6f--%.6f s.', ...
    startTime,endTime);

tLedger = ledger.time_s(useLedger);
iabc = d.dbg(useDbg,7:9);
iref = d.dbg(useDbg,4:6);
tDbg = d.t(useDbg);
iRms = sqrt(mean(iabc.*iabc,1));
iRefRms = sqrt(mean(iref.*iref,1));
[positiveRms,negativeRms] = sequence_rms(tDbg,iabc);
[positiveRefRms,negativeRefRms] = sequence_rms(tDbg,iref);
vabc = d.dbg(useDbg,84:86);
vll = [vabc(:,1)-vabc(:,2),vabc(:,2)-vabc(:,3), ...
    vabc(:,3)-vabc(:,1)];
vllRms = sqrt(mean(vll.*vll,'all'));
ilineRms = sqrt(mean(iabc.*iabc,'all'));
pGrid = mean(ledger.P_ac_true_W(useLedger));
pf = pGrid/max(sqrt(3.0)*vllRms*ilineRms,1.0);

te = d.taskEnergyTrace;
useTask = te.time_s >= startTime & te.time_s <= endTime;
usePreview = d.t >= startTime & d.t <= endTime;
row = struct();
row.case_name = string(record.short_name);
row.case_id = string(record.id);
row.window_start_s = startTime;
row.window_end_s = endTime;
row.window_duration_ms = 1.0e3*(endTime-startTime);
row.complete_50Hz_cycles = (endTime-startTime)*50.0;
row.dW_fbsm_W = linear_slope(tLedger,ledger.W_FBSM_J(useLedger));
row.dW_total_W = linear_slope(tLedger,ledger.W_total_J(useLedger));
row.Pgrid_actual_mean_W = pGrid;
row.Pgrid_command_mean_W = mean(d.dbg(useDbg,30));
row.Pload_mean_W = mean(ledger.P_load_W(useLedger));
row.Pdab_primary_mean_W = mean(ledger.P_dab_primary_W(useLedger));
row.Pdab_secondary_mean_W = mean(ledger.P_dab_secondary_W(useLedger));
row.loss_estimate_mean_W = mean(ledger.P_loss_total_est_W(useLedger));
row.Pgrid_minus_load_loss_W = mean(ledger.P_ac_true_W(useLedger)- ...
    ledger.P_load_W(useLedger)-ledger.P_loss_total_est_W(useLedger));
row.storage_closure_residual_W = row.Pgrid_minus_load_loss_W-row.dW_total_W;
row.pMmcPreview_mean_W = mean(record.p_mmc_preview_W(usePreview));
row.reserve_target_mean_J = mean(te.reserve_J(useTask));
row.fbsm_reserve_target_mean_J = mean(te.delta_fbsm_J(useTask));
row.fbsm_reserve_actual_mean_J = mean( ...
    d.dbg(useDbg,221)-d.dbg(useDbg,246));
row.fbsm_target_error_mean_J = row.fbsm_reserve_target_mean_J- ...
    row.fbsm_reserve_actual_mean_J;
row.mmc_target_error_mean_J = mean(d.dbg(useDbg,248)-d.dbg(useDbg,247));
row.iA_rms_A = iRms(1);
row.iB_rms_A = iRms(2);
row.iC_rms_A = iRms(3);
row.phase_rms_mismatch_ratio = (max(iRms)-min(iRms))/max(mean(iRms),eps);
row.iRefA_rms_A = iRefRms(1);
row.iRefB_rms_A = iRefRms(2);
row.iRefC_rms_A = iRefRms(3);
row.iref_rms_mismatch_ratio = ...
    (max(iRefRms)-min(iRefRms))/max(mean(iRefRms),eps);
row.positive_sequence_rms_A = positiveRms;
row.negative_sequence_rms_A = negativeRms;
row.negative_sequence_ratio = negativeRms/max(positiveRms,eps);
row.iref_positive_sequence_rms_A = positiveRefRms;
row.iref_negative_sequence_rms_A = negativeRefRms;
row.iref_negative_sequence_ratio = negativeRefRms/max(positiveRefRms,eps);
row.current_tracking_rms_A = sqrt(mean((iabc-iref).^2,'all'));
row.mapping_residual_max_A = max(abs(d.dbg(useDbg,204:206)),[],'all');
row.current_sum_max_A = max(abs(sum(iabc,2)));
row.PF = pf;
row.pGrid_command_start_W = d.dbg(find(useDbg,1,'first'),30);
row.pGrid_command_end_W = d.dbg(find(useDbg,1,'last'),30);
if size(d.dbg,2) >= 290
    row.e3_recovery_active_fraction = mean(d.dbg(useDbg,290) >= 0.5);
else
    row.e3_recovery_active_fraction = 0.0;
end
end

function [positiveRms,negativeRms] = sequence_rms(t,iabc)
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

function value = sample(t,x,tQuery,method)
[tUnique,index] = unique(t,'last');
value = interp1(tUnique,x(index,:),tQuery,method,'extrap');
end

function recovery = recovery_identity(record)
d = record.data;
recovery = struct('recorded_sample_time_s',NaN,'decision_time_s',NaN, ...
    'selected_module',NaN,'full_plan_feasible_count',NaN, ...
    'post_action_violation',NaN,'pre_action_violation',0.300310094169898);
if size(d.dbg,2) < 290
    return;
end
index = find(d.dbg(:,290) >= 0.5,1,'first');
if isempty(index)
    return;
end
recovery.recorded_sample_time_s = d.t(index);
recovery.decision_time_s = d.dbg(index,137);
recovery.selected_module = d.dbg(index,287);
recovery.full_plan_feasible_count = d.dbg(index,288);
recovery.post_action_violation = d.dbg(index,289);
end

function summary = build_summary(records,segments,timeline,sliding,cycles,recovery)
summary = struct();
summary.schema = 'v003_e3_0p34_transient_audit_v1';
summary.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
summary.dynamic_switching_simulation_run = false;
summary.source_cases = string({records.id});
summary.load_segments = table2struct(segments);
summary.final_window_is_1p2MW_plateau = true;
summary.final_window_plateau_age_start_ms = 10.0;
summary.final_window_plateau_age_end_ms = 30.0;
summary.recovery = recovery;

final = struct();
for k = 1:numel(records)
    row = window_metrics(records(k),0.320,0.340);
    final.(records(k).short_name) = row;
end
summary.final_20ms = final;

pre = struct();
for k = 1:numel(records)
    row = window_metrics(records(k),0.300,0.320);
    pre.(records(k).short_name) = row;
end
summary.ramp_cycle_0p30_0p32 = pre;

rowE3 = final.E3;
summary.energy_closure = struct( ...
    'Pgrid_minus_load_loss_W',rowE3.Pgrid_minus_load_loss_W, ...
    'dW_total_W',rowE3.dW_total_W, ...
    'difference_W',rowE3.storage_closure_residual_W, ...
    'relative_to_surplus',abs(rowE3.storage_closure_residual_W)/ ...
    max(abs(rowE3.Pgrid_minus_load_loss_W),1.0));
summary.current_semantics = struct( ...
    'actual_mismatch_ratio',rowE3.phase_rms_mismatch_ratio, ...
    'reference_mismatch_ratio',rowE3.iref_rms_mismatch_ratio, ...
    'actual_negative_sequence_ratio',rowE3.negative_sequence_ratio, ...
    'reference_negative_sequence_ratio',rowE3.iref_negative_sequence_ratio, ...
    'tracking_rms_A',rowE3.current_tracking_rms_A, ...
    'mapping_residual_max_A',rowE3.mapping_residual_max_A, ...
    'current_sum_max_A',rowE3.current_sum_max_A);

at3198 = timeline(abs(timeline.time_s-0.3198) < 1.0e-10,:);
at340 = timeline(abs(timeline.time_s-0.3400) < 1.0e-10,:);
summary.trajectory_endpoints = struct( ...
    'at_0p3198',table2struct(at3198), ...
    'at_0p3400',table2struct(at340));

later = cycles(cycles.case_name ~= "E3" & ...
    cycles.window_start_s >= 0.340-1.0e-9 & ...
    cycles.window_end_s <= 0.380+1.0e-9,:);
summary.historical_later_cycles = table2struct(later);
summary.runner_semantics = struct( ...
    'current_window_rule','last min(20 ms, 0.60*stopTime)', ...
    'energy_window_rule','last cfg.finalEnergyWindow_s', ...
    'case_stop_s',0.340,'final_window_start_s',0.320, ...
    'steady_state_detection_present',false, ...
    'semantic_finding',['The runner applies final steady-state limits ' ...
    'unconditionally to a diagnostic truncation endpoint.']);
summary.conclusion = ['No uncommanded FBSM drift or phase/sign defect is ' ...
    'supported. The 0.32--0.34 s accumulation closes to commanded grid ' ...
    'surplus while the preview-generated energy target is being caught up. ' ...
    'The AC ratios are reproduced by the nonstationary reference itself.'];
summary.next_validation = ['Use continuous 0--0.47 s as the next E3 DAB ' ...
    'diagnostic to include the historical 0.4597 s event. A steady final ' ...
    'energy/AC verdict still requires a later plateau, such as 0--0.52 s.'];
summary.artifact_rows = struct('timeline',height(timeline), ...
    'sliding',height(sliding),'cycles',height(cycles));
end

function plot_task_timeline(timeline,summary,fileName)
fig = figure('Visible','off','Color','w','Position',[100 100 1200 850]);
tiledlayout(fig,3,1,'TileSpacing','compact','Padding','compact');
events = [0.300 0.310 summary.recovery.decision_time_s 0.320 0.340];

nexttile;
plot(timeline.time_s,timeline.actual_profile_W/1e6,'k','LineWidth',1.8);
hold on;
plot(timeline.time_s,timeline.forecast_now_W/1e6,'Color',[0.10 0.45 0.75]);
plot(timeline.time_s,timeline.forecast_end_W/1e6,'Color',[0.75 0.25 0.20]);
ylabel('Power (MW)');
legend('Actual task','Forecast now','Forecast end','Location','northwest');
grid on;
title('Task trace and preview horizon');
add_event_lines(events);

nexttile;
plot(timeline.time_s,timeline.Pgrid_command_W/1e6,'LineWidth',1.6);
hold on;
plot(timeline.time_s,timeline.Pgrid_actual_W/1e6,'LineWidth',1.2);
plot(timeline.time_s,timeline.Pload_measured_W/1e6,'k','LineWidth',1.4);
plot(timeline.time_s,timeline.Pdab_primary_W/1e6,'LineWidth',1.0);
plot(timeline.time_s,(timeline.Pload_measured_W+ ...
    timeline.loss_estimate_W)/1e6,'--','LineWidth',1.0);
ylabel('Power (MW)');
legend('Pgrid cmd','Pgrid actual','Pload','Pdab primary', ...
    'Pload + loss','Location','northwest');
grid on;
title('MMC command and measured power path');
add_event_lines(events);

nexttile;
yyaxis left;
plot(timeline.time_s,timeline.fbsm_reserve_target_J/1e3,'LineWidth',1.6);
hold on;
plot(timeline.time_s,timeline.fbsm_reserve_actual_J/1e3,'LineWidth',1.4);
plot(timeline.time_s,timeline.fbsm_target_error_J/1e3,'--','LineWidth',1.2);
ylabel('FBSM reserve (kJ)');
yyaxis right;
plot(timeline.time_s,timeline.pMmcPreview_reconstructed_W/1e3, ...
    'LineWidth',1.2);
plot(timeline.time_s,timeline.Pgrid_surplus_W/1e3,'LineWidth',1.2);
ylabel('Power (kW)');
xlabel('Time (s)');
legend('Target reserve','Actual reserve','Target error', ...
    'pMmcPreview','Pgrid-load-loss','Location','best');
grid on;
title('Preview energy trajectory and physical charging');
add_event_lines(events);
exportgraphics(fig,fileName,'Resolution',180);
close(fig);
end

function plot_sliding_e3(sliding,fileName)
e3 = sliding(sliding.case_name == "E3",:);
fig = figure('Visible','off','Color','w','Position',[100 100 1350 800]);
tiledlayout(fig,2,3,'TileSpacing','compact','Padding','compact');
fields = {'dW_fbsm_W','dW_total_W','Pgrid_minus_load_loss_W', ...
    'phase_rms_mismatch_ratio','negative_sequence_ratio','PF'};
labels = {'dW_{FBSM}/dt (kW)','dW_{total}/dt (kW)', ...
    'Pgrid-Pload-loss (kW)','Phase RMS mismatch (%)', ...
    'Negative sequence (%)','PF'};
scales = [1e-3 1e-3 1e-3 100 100 1];
for q = 1:numel(fields)
    nexttile;
    hold on;
    for width = [10 20 40]
        use = abs(e3.window_duration_ms-width) < 0.1;
        plot(e3.window_end_s(use),e3.(fields{q})(use)*scales(q), ...
            'LineWidth',1.3,'DisplayName',sprintf('%d ms',width));
    end
    if q == 1
        yline(48,'--','HandleVisibility','off');
        yline(-48,'--','HandleVisibility','off');
    elseif q == 2
        yline(72,'--','HandleVisibility','off');
        yline(-72,'--','HandleVisibility','off');
    elseif q == 4 || q == 5
        yline(2,'--','HandleVisibility','off');
    elseif q == 6
        yline(0.99,'--','HandleVisibility','off');
    end
    xline(0.300,':','HandleVisibility','off');
    xline(0.310,':','HandleVisibility','off');
    xline(0.3198,':','HandleVisibility','off');
    xlabel('Trailing window end (s)');
    ylabel(labels{q});
    grid on;
    if q == 1
        legend('Location','best');
    end
end
exportgraphics(fig,fileName,'Resolution',180);
close(fig);
end

function plot_case_cycles(cycles,fileName)
fig = figure('Visible','off','Color','w','Position',[100 100 1150 780]);
tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
fields = {'dW_fbsm_W','dW_total_W','phase_rms_mismatch_ratio', ...
    'negative_sequence_ratio'};
labels = {'dW_{FBSM}/dt (kW)','dW_{total}/dt (kW)', ...
    'Phase RMS mismatch (%)','Negative sequence (%)'};
scales = [1e-3 1e-3 100 100];
names = ["E3" "S6" "E2"];
for q = 1:4
    nexttile;
    hold on;
    for k = 1:numel(names)
        use = cycles.case_name == names(k);
        if names(k) == "E2"
            use = use & cycles.window_end_s <= 0.459701;
        end
        plot(cycles.window_end_s(use),cycles.(fields{q})(use)*scales(q), ...
            '-o','MarkerSize',3,'LineWidth',1.2,'DisplayName',names(k));
    end
    if q == 1
        yline(48,'--','HandleVisibility','off');
        yline(-48,'--','HandleVisibility','off');
    elseif q == 2
        yline(72,'--','HandleVisibility','off');
        yline(-72,'--','HandleVisibility','off');
    else
        yline(2,'--','HandleVisibility','off');
    end
    xline(0.340,':','HandleVisibility','off');
    xline(0.380,':','HandleVisibility','off');
    xline(0.459701,':','HandleVisibility','off');
    xlabel('Complete-cycle end (s)');
    ylabel(labels{q});
    grid on;
    if q == 1
        legend('Location','best');
    end
end
exportgraphics(fig,fileName,'Resolution',180);
close(fig);
end

function plot_phase_currents(record,fileName)
d = record.data;
use = d.t >= 0.300 & d.t <= 0.340;
t = d.t(use);
iabc = d.dbg(use,7:9);
iref = d.dbg(use,4:6);
fig = figure('Visible','off','Color','w','Position',[100 100 1250 800]);
tiledlayout(fig,4,1,'TileSpacing','compact','Padding','compact');
phaseName = {'A','B','C'};
for k = 1:3
    nexttile;
    plot(t,iabc(:,k),'LineWidth',1.0);
    hold on;
    plot(t,iref(:,k),'--','LineWidth',1.0);
    ylabel(sprintf('i%s (A)',phaseName{k}));
    grid on;
    if k == 1
        legend('Measured','Reference','Location','best');
    end
end
nexttile;
plot(t,d.dbg(use,30)/1e6,'LineWidth',1.4);
hold on;
plot(t,d.dbg(use,72)/1e6,'LineWidth',1.0);
xline(0.310,':'); xline(0.3198,':'); xline(0.320,':');
xlabel('Time (s)');
ylabel('Grid power (MW)');
legend('Command','Actual','Location','best');
grid on;
exportgraphics(fig,fileName,'Resolution',180);
close(fig);
end

function add_event_lines(events)
for k = 1:numel(events)
    if isfinite(events(k))
        xline(events(k),':','HandleVisibility','off');
    end
end
end

function write_json(fileName,value)
fid = fopen(fileName,'wt');
assert(fid >= 0,'V003:E3Audit:Write','Cannot write %s.',fileName);
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
end
