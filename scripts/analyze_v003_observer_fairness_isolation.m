function comparison = analyze_v003_observer_fairness_isolation(repoRoot)
%ANALYZE_V003_OBSERVER_FAIRNESS_ISOLATION Compare E21/E23/E24 on one window.

if nargin < 1 || strlength(string(repoRoot)) == 0
    repoRoot = fileparts(fileparts(mfilename('fullpath')));
end

caseIds = { ...
    'E21_no_mvdc_fair_boundary_no_load_0p12s', ...
    'E23_no_mvdc_mmc_energy_observer_50ms', ...
    'E24_no_mvdc_observer_strict_fair_50ms', ...
    'E25_no_mvdc_delay_comp_50ms'};
labels = ["raw_strict_fair","observer_wide_fair", ...
    "observer_strict_fair","observer_delay_comp_strict_fair"];
windowStart = 30.0e-3;
windowEnd = 50.0e-3;
moduleCount = 22;
capacitance = 1.8e-3;

rows = repmat(struct(),numel(caseIds),1);
plotData = cell(numel(caseIds),1);
for caseIndex = 1:numel(caseIds)
    caseId = caseIds{caseIndex};
    resultFile = fullfile(repoRoot,'results','repaired_v003',caseId, ...
        [caseId '.mat']);
    assert(isfile(resultFile),'V003:ObserverIsolation:MissingResult', ...
        'Missing result: %s',resultFile);
    saved = load(resultFile,'result','data','manifest');

    [tDbg,dbgIndex] = unique(saved.data.t,'last');
    dbg = saved.data.dbg(dbgIndex,:);
    dbgMask = tDbg >= windowStart & tDbg <= min(windowEnd,tDbg(end));
    assert(nnz(dbgMask) >= 3,'V003:ObserverIsolation:DebugWindow', ...
        'Insufficient debug samples for %s.',caseId);

    tCap = saved.data.tVcap;
    vcap = saved.data.vcap;
    capMask = tCap >= windowStart & tCap <= min(windowEnd,tCap(end));
    assert(nnz(capMask) >= 3,'V003:ObserverIsolation:CapWindow', ...
        'Insufficient capacitor samples for %s.',caseId);
    armEnergy = zeros(numel(tCap),6);
    armStd = zeros(numel(tCap),6);
    for arm = 1:6
        columns = (arm-1)*moduleCount+(1:moduleCount);
        armVoltage = vcap(:,columns);
        armEnergy(:,arm) = 0.5*capacitance*sum(armVoltage.^2,2);
        armStd(:,arm) = std(armVoltage,0,2);
    end
    phaseEnergy = [armEnergy(:,1)+armEnergy(:,2), ...
        armEnergy(:,3)+armEnergy(:,4),armEnergy(:,5)+armEnergy(:,6)];
    phaseSpread = max(phaseEnergy,[],2)-min(phaseEnergy,[],2);
    upperLowerPeak = max(abs(armEnergy(:,[1 3 5])- ...
        armEnergy(:,[2 4 6])),[],2);
    sixArmSpread = max(armEnergy,[],2)-min(armEnergy,[],2);
    withinArmStd = max(armStd,[],2);
    totalEnergy = sum(armEnergy,2);
    energyFit = polyfit(tCap(capMask),totalEnergy(capMask),1);
    vpriEnergyFit = polyfit(tDbg(dbgMask),dbg(dbgMask,226),1);
    mmcBufferFit = polyfit(tDbg(dbgMask),dbg(dbgMask,247),1);

    armMask = saved.data.tArm >= 0.0 & ...
        saved.data.tArm <= min(windowEnd,saved.data.tArm(end));
    rawArm = abs(saved.data.arm(armMask,:));
    [rawPeakByTime,rawArmColumn] = max(rawArm,[],2);
    [rawPeak,rawPeakIndex] = max(rawPeakByTime);

    rows(caseIndex).case_id = string(caseId);
    rows(caseIndex).label = labels(caseIndex);
    rows(caseIndex).controller_sha256 = ...
        string(saved.manifest.controller_sha256);
    rows(caseIndex).raw_arm_peak_0_50ms_A = rawPeak;
    rows(caseIndex).raw_arm_peak_time_s = ...
        saved.data.tArm(find(armMask,1,'first')+rawPeakIndex-1);
    rows(caseIndex).raw_arm_peak_channel = rawArmColumn(rawPeakIndex);
    rows(caseIndex).phase_spread_end_J = phaseSpread(find(capMask,1,'last'));
    rows(caseIndex).phase_spread_rms_30_50ms_J = rms_value(phaseSpread(capMask));
    rows(caseIndex).phase_spread_max_30_50ms_J = max(phaseSpread(capMask));
    rows(caseIndex).upper_lower_end_J = upperLowerPeak(find(capMask,1,'last'));
    rows(caseIndex).upper_lower_rms_30_50ms_J = ...
        rms_value(upperLowerPeak(capMask));
    rows(caseIndex).upper_lower_max_30_50ms_J = max(upperLowerPeak(capMask));
    rows(caseIndex).six_arm_spread_end_J = ...
        sixArmSpread(find(capMask,1,'last'));
    rows(caseIndex).six_arm_spread_rms_30_50ms_J = ...
        rms_value(sixArmSpread(capMask));
    rows(caseIndex).six_arm_spread_max_30_50ms_J = ...
        max(sixArmSpread(capMask));
    rows(caseIndex).within_arm_std_end_max_V = ...
        withinArmStd(find(capMask,1,'last'));
    rows(caseIndex).within_arm_std_rms_30_50ms_V = ...
        rms_value(withinArmStd(capMask));
    rows(caseIndex).within_arm_std_max_30_50ms_V = ...
        max(withinArmStd(capMask));
    rows(caseIndex).fbsm_min_30_50ms_V = min(vcap(capMask,:),[],'all');
    rows(caseIndex).fbsm_max_30_50ms_V = max(vcap(capMask,:),[],'all');
    rows(caseIndex).fbsm_energy_slope_30_50ms_W = energyFit(1);
    rows(caseIndex).vpri_energy_slope_30_50ms_W = vpriEnergyFit(1);
    rows(caseIndex).mmc_buffer_slope_30_50ms_W = mmcBufferFit(1);
    rows(caseIndex).fbsm_energy_error_start_J = ...
        dbg(find(dbgMask,1,'first'),221)-dbg(find(dbgMask,1,'first'),246);
    rows(caseIndex).fbsm_energy_error_end_J = ...
        dbg(find(dbgMask,1,'last'),221)-dbg(find(dbgMask,1,'last'),246);
    rows(caseIndex).pgrid_command_mean_W = mean(dbg(dbgMask,3));
    rows(caseIndex).pgrid_measured_mean_W = mean(dbg(dbgMask,72));
    rows(caseIndex).pmmc_dc_mean_W = mean(dbg(dbgMask,232));
    rows(caseIndex).loss_estimate_mean_W = mean(dbg(dbgMask,249));
    rows(caseIndex).common_energy_current_mean_A = mean(dbg(dbgMask,251));
    rows(caseIndex).common_energy_current_min_A = min(dbg(dbgMask,251));
    rows(caseIndex).common_energy_current_max_A = max(dbg(dbgMask,251));
    rows(caseIndex).distribution_reference_rms_A = ...
        rms_value(dbg(dbgMask,260:262));
    rows(caseIndex).distribution_reference_abs_max_A = ...
        max(abs(dbg(dbgMask,260:262)),[],'all');
    rows(caseIndex).icirc_raw_common_mean_A = ...
        mean(mean(dbg(dbgMask,73:75),2));
    rows(caseIndex).icirc_energy_common_mean_A = ...
        mean(mean(dbg(dbgMask,173:175),2));
    rows(caseIndex).icirc_reference_common_mean_A = ...
        mean(mean(dbg(dbgMask,257:259),2));
    rows(caseIndex).icirc_energy_reference_tracking_rms_A = ...
        rms_value(dbg(dbgMask,173:175)-dbg(dbgMask,257:259));
    rows(caseIndex).pmmdc_from_energy_current_mean_W = mean( ...
        -dbg(dbgMask,243).*sum(dbg(dbgMask,173:175),2));
    rows(caseIndex).pmmdc_from_reference_mean_W = mean( ...
        -dbg(dbgMask,243).*sum(dbg(dbgMask,257:259),2));
    rows(caseIndex).vcirc_abs_mean_V = mean(abs(dbg(dbgMask,77:79)),'all');
    rows(caseIndex).vcirc_abs_max_V = max(abs(dbg(dbgMask,77:79)),[],'all');
    rows(caseIndex).phase_rms_mismatch_ratio = ...
        saved.result.phase_rms_mismatch_ratio;
    rows(caseIndex).candidate_current_violation_A = ...
        saved.result.arm_candidate_current_violation_max_A;
    rows(caseIndex).candidate_energy_violation_J = ...
        saved.result.arm_candidate_energy_violation_max_J;
    rows(caseIndex).hamming_max = saved.result.arm_state_hamming_max;
    rows(caseIndex).hard_constraints_pass = ...
        saved.result.task_hard_constraints_pass;

    plotData{caseIndex} = struct('t',tCap(capMask), ...
        'phaseSpread',phaseSpread(capMask), ...
        'upperLowerPeak',upperLowerPeak(capMask), ...
        'sixArmSpread',sixArmSpread(capMask), ...
        'withinArmStd',withinArmStd(capMask));
end

comparison = struct2table(rows);
outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'no_mvdc_observer_fairness_isolation');
if ~exist(outDir,'dir')
    mkdir(outDir);
end
writetable(comparison,fullfile(outDir, ...
    'observer_fairness_isolation.csv'));

figureHandle = figure('Visible','off','Color','w', ...
    'Position',[100 60 1200 940]);
tiledlayout(4,1,'TileSpacing','compact','Padding','compact');
fields = {'phaseSpread','upperLowerPeak','sixArmSpread','withinArmStd'};
yLabels = {'Phase spread (J)','Max |upper-lower| (J)', ...
    'Six-arm spread (J)','Max within-arm std (V)'};
for fieldIndex = 1:numel(fields)
    nexttile; hold on;
    for caseIndex = 1:numel(caseIds)
        plot(1e3*plotData{caseIndex}.t, ...
            plotData{caseIndex}.(fields{fieldIndex}),'LineWidth',1.0);
    end
    grid on;
    ylabel(yLabels{fieldIndex});
end
xlabel('Time from continuous start (ms)');
legend(labels,'Interpreter','none','Location','best');
exportgraphics(figureHandle,fullfile(outDir, ...
    'observer_fairness_isolation.png'),'Resolution',180);
close(figureHandle);

disp(comparison);
end

function value = rms_value(x)
value = sqrt(mean(x(:).^2));
end
