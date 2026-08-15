function audit = analyze_v003_ac2_peak_causality(writeArtifacts)
%ANALYZE_V003_AC2_PEAK_CAUSALITY Replay the E1 arm-current peak offline.

if nargin < 1
    writeArtifacts = true;
end
scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
caseDir = fullfile(repoRoot,'results','repaired_v003', ...
    'E1_no_mvdc_cap_preview_full');
saved = load(fullfile(caseDir,'E1_no_mvdc_cap_preview_full.mat'), ...
    'data','result','manifest');
data = saved.data;
peakTime = saved.result.arm_current_raw_peak_time_s;

[~,armIndex] = min(abs(data.tArm-peakTime));
[~,dbgIndex] = min(abs(data.t-peakTime));
task = data.taskEnergyTrace;
[~,taskIndex] = min(abs(task.time_s-peakTime));
armAtPeak = data.arm(armIndex,:);
dbgAtPeak = data.dbg(dbgIndex,:);
commonB = 0.5*(armAtPeak(3)+armAtPeak(4));
differentialB = armAtPeak(4)-armAtPeak(3);

changeMask = [true;abs(diff(task.delta_fbsm_J)) > 1.0e-9];
changeIndex = find(changeMask);
changeTime = task.time_s(changeIndex);
changeEnergy = task.delta_fbsm_J(changeIndex);
stepStart = changeTime(1:end-1);
stepEnd = changeTime(2:end);
stepEnergyStart = changeEnergy(1:end-1);
stepEnergyEnd = changeEnergy(2:end);
stepPower = diff(changeEnergy)./diff(changeTime);
stepTable = table(stepStart,stepEnd,stepEnergyStart,stepEnergyEnd, ...
    stepEnergyEnd-stepEnergyStart,stepPower, ...
    'VariableNames',{'start_time_s','end_time_s','start_energy_J', ...
    'end_energy_J','delta_energy_J','equivalent_power_W'});
stepWindow = stepEnd >= 0.22 & stepEnd <= peakTime;
[largestPositiveStepPower,localStepIndex] = max(stepPower(stepWindow));
windowIndices = find(stepWindow);
largestStepIndex = windowIndices(localStepIndex);
largestStepTime = stepEnd(largestStepIndex);
largestStepEnergy = stepEnergyEnd(largestStepIndex)- ...
    stepEnergyStart(largestStepIndex);

heldStepIndex = find(changeTime <= peakTime,1,'last');
targetHeldSince = changeTime(heldStepIndex);
targetAgeAtPeak = peakTime-targetHeldSince;

chargeRates = [75 100 150 200 250 300 400 500]*1.0e3;
candidateChargeLimit = 250.0e3;
sweepRows = zeros(numel(chargeRates),7);
limitedCandidate = zeros(size(task.delta_fbsm_J));
for k = 1:numel(chargeRates)
    [limited,activeFraction] = charge_slew_trace( ...
        task.time_s,task.delta_fbsm_J,chargeRates(k));
    targetAtPeak = limited(taskIndex);
    reductionAtPeak = task.delta_fbsm_J(taskIndex)-targetAtPeak;
    retention = targetAtPeak/max(task.delta_fbsm_J(taskIndex),1.0);
    impliedCurrent = chargeRates(k)/(3.0*dbgAtPeak(243));
    deliveryTime = max(task.delta_fbsm_J(taskIndex),0.0)/chargeRates(k);
    sweepRows(k,:) = [chargeRates(k),targetAtPeak,reductionAtPeak, ...
        retention,impliedCurrent,deliveryTime,activeFraction];
    if abs(chargeRates(k)-candidateChargeLimit) < 1.0
        limitedCandidate = limited;
    end
end
sweep = array2table(sweepRows,'VariableNames',{ ...
    'charge_limit_W','target_at_peak_J','target_reduction_at_peak_J', ...
    'reserve_retention_ratio','implied_common_current_A', ...
    'full_target_delivery_time_s','limiter_active_fraction'});
candidateIndex = find(abs(sweep.charge_limit_W-candidateChargeLimit) < 1.0,1);

netMmcChargePower = dbgAtPeak(88)-dbgAtPeak(233)-dbgAtPeak(249);
netMmcChargeCurrent = netMmcChargePower/(3.0*dbgAtPeak(243));
insertedCommonDriveB = dbgAtPeak(243)-dbgAtPeak(195)-dbgAtPeak(196);
targetCommonDriveB = dbgAtPeak(243)-dbgAtPeak(105)-dbgAtPeak(106);
referenceToActualRatio = dbgAtPeak(19)/max(abs(commonB),1.0);

audit = struct();
audit.schema = 'v003_ac2_peak_causality_v1';
audit.source_case = saved.manifest.case_config.id;
audit.source_chart_sha256 = saved.manifest.chart_text_sha256;
audit.raw_arm_peak_A = saved.result.arm_current_raw_peak_A;
audit.raw_arm_peak_time_s = peakTime;
audit.retained_arm_sample_time_s = data.tArm(armIndex);
audit.retained_arm_envelope_A = data.armEnvelope(armIndex);
audit.iBP_A = armAtPeak(3);
audit.iBL_A = armAtPeak(4);
audit.b_phase_common_current_A = commonB;
audit.b_phase_differential_current_A = differentialB;
audit.common_current_reference_max_A = dbgAtPeak(19);
audit.common_energy_current_A = dbgAtPeak(251);
audit.common_power_feedforward_A = dbgAtPeak(250);
audit.reference_to_actual_common_ratio = referenceToActualRatio;
audit.reserve_at_peak_J = task.reserve_J(taskIndex);
audit.fbsm_reserve_at_peak_J = task.delta_fbsm_J(taskIndex);
audit.vpri_reserve_at_peak_J = task.delta_vpri_J(taskIndex);
audit.fbsm_reserve_fraction = task.delta_fbsm_J(taskIndex)/ ...
    max(task.reserve_J(taskIndex),1.0);
audit.fbsm_target_held_since_s = targetHeldSince;
audit.fbsm_target_age_at_peak_s = targetAgeAtPeak;
audit.largest_positive_step_time_s = largestStepTime;
audit.largest_positive_step_energy_J = largestStepEnergy;
audit.largest_positive_step_equivalent_power_W = largestPositiveStepPower;
audit.step_to_peak_delay_s = peakTime-largestStepTime;
audit.grid_power_at_peak_W = dbgAtPeak(88);
audit.dab_primary_power_at_peak_W = dbgAtPeak(233);
audit.loss_estimate_at_peak_W = dbgAtPeak(249);
audit.net_mmc_charge_power_at_peak_W = netMmcChargePower;
audit.net_mmc_charge_common_current_A = netMmcChargeCurrent;
audit.nBP = dbgAtPeak(99);
audit.nBL = dbgAtPeak(100);
audit.inserted_common_drive_B_V = insertedCommonDriveB;
audit.target_common_drive_B_V = targetCommonDriveB;
audit.arm_voltage_mismatch_V = dbgAtPeak(188);
audit.candidate_charge_limit_W = candidateChargeLimit;
audit.candidate_target_at_peak_J = sweep.target_at_peak_J(candidateIndex);
audit.candidate_target_reduction_J = ...
    sweep.target_reduction_at_peak_J(candidateIndex);
audit.candidate_reserve_retention_ratio = ...
    sweep.reserve_retention_ratio(candidateIndex);
audit.candidate_implied_common_current_A = ...
    sweep.implied_common_current_A(candidateIndex);
audit.reserve_is_upstream_condition = true;
audit.reserve_is_direct_1p16kA_command = false;
audit.discrete_arm_voltage_execution_is_amplifier = true;
audit.offline_direction_pass = ...
    audit.candidate_target_reduction_J > 0.25*audit.fbsm_reserve_at_peak_J && ...
    audit.candidate_reserve_retention_ratio > 0.50 && ...
    audit.candidate_implied_common_current_A < 5.0;
audit.dynamic_peak_prediction_claimed = false;
audit.short_run_required = audit.offline_direction_pass;

if writeArtifacts
    outDir = fullfile(repoRoot,'results','repaired_v003', ...
        'ac2_peak_causality');
    if ~exist(outDir,'dir')
        mkdir(outDir);
    end
    event = struct2table(audit,'AsArray',true);
    writetable(event,fullfile(outDir,'ac2_peak_event.csv'));
    writetable(stepTable,fullfile(outDir,'ac2_reserve_step_events.csv'));
    writetable(sweep,fullfile(outDir,'ac2_reserve_slew_sweep.csv'));
    fid = fopen(fullfile(outDir,'ac2_peak_causality.json'),'w');
    assert(fid >= 0,'V003:PeakCausality:Write','Cannot write audit JSON.');
    cleanup = onCleanup(@() fclose(fid));
    fprintf(fid,'%s\n',jsonencode(audit,'PrettyPrint',true));
    clear cleanup
    make_figure(outDir,data,task,limitedCandidate,largestStepTime,peakTime);
end
end

function [limited,activeFraction] = charge_slew_trace(time,raw,chargeLimit)
limited = zeros(size(raw));
limited(1) = raw(1);
activeCount = 0;
for k = 2:numel(raw)
    dt = max(time(k)-time(k-1),0.0);
    delta = raw(k)-limited(k-1);
    if delta > chargeLimit*dt
        delta = chargeLimit*dt;
        activeCount = activeCount+1;
    end
    limited(k) = limited(k-1)+delta;
end
activeFraction = activeCount/max(numel(raw)-1,1);
end

function make_figure(outDir,data,task,limited,stepTime,peakTime)
window = [0.275 0.305];
figureHandle = figure('Visible','off','Color','w', ...
    'Position',[80 80 1280 860]);
layout = tiledlayout(4,1,'TileSpacing','compact','Padding','compact');

nexttile;
plot(task.time_s,task.delta_fbsm_J/1.0e3,'Color',[0.18 0.35 0.63], ...
    'LineWidth',1.4); hold on;
plot(task.time_s,limited/1.0e3,'Color',[0.82 0.24 0.18], ...
    'LineWidth',1.4);
ylabel('\DeltaE_{FBSM} (kJ)');
legend('ac2 raw target','250 kW charge slew','Location','northwest');
grid on;

nexttile;
plot(data.tArm,data.armEnvelope,'Color',[0.18 0.18 0.18], ...
    'LineWidth',1.0); hold on;
plot(data.t,data.dbg(:,74),'Color',[0.13 0.55 0.40],'LineWidth',1.0);
yline(1200,'--','1200 A acceptance','Color',[0.72 0.16 0.16], ...
    'HandleVisibility','off');
ylabel('Current (A)');
legend('raw arm envelope','B-phase common current','Location','northwest');
grid on;

nexttile;
plot(data.t,data.dbg(:,19),'Color',[0.48 0.30 0.68],'LineWidth',1.2); hold on;
plot(data.t,data.dbg(:,251),'Color',[0.91 0.55 0.13],'LineWidth',1.2);
ylabel('Reference (A)');
legend('max common-current reference','total-energy component', ...
    'Location','northwest');
grid on;

nexttile;
plot(data.t,data.dbg(:,30)/1.0e6,'Color',[0.18 0.35 0.63], ...
    'LineWidth',1.2); hold on;
plot(data.t,data.dbg(:,236)/1.0e6,'Color',[0.82 0.24 0.18], ...
    'LineWidth',1.2);
ylabel('Power (MW)');
xlabel('Time (s)');
legend('MMC grid-power command','load power','Location','northwest');
grid on;

axesList = findall(layout,'Type','axes');
for k = 1:numel(axesList)
    xlim(axesList(k),window);
    xline(axesList(k),stepTime,':','largest reserve step', ...
        'Color',[0.30 0.30 0.30],'HandleVisibility','off');
    xline(axesList(k),peakTime,'--','raw peak', ...
        'Color',[0.72 0.16 0.16],'HandleVisibility','off');
end
title(layout,'ac2be24 saved-trace causal replay (no plant simulation)');
exportgraphics(figureHandle,fullfile(outDir,'ac2_peak_causality.png'), ...
    'Resolution',180);
close(figureHandle);
end
