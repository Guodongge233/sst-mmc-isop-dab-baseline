function comparison = compare_v003_no_mvdc_energy_path_repair(repoRoot)
%COMPARE_V003_NO_MVDC_ENERGY_PATH_REPAIR Compare E26 and E27 fairly.

if nargin < 1 || strlength(string(repoRoot)) == 0
    repoRoot = fileparts(fileparts(mfilename('fullpath')));
end
caseIds = { ...
    'E26_no_mvdc_delay_comp_no_load_0p12s', ...
    'E27_no_mvdc_energy_path_repair_no_load_0p12s'};
labels = ["before_energy_path_repair","after_energy_path_repair"];
colors = [0.75 0.25 0.20;0.10 0.42 0.68];
plotData = cell(2,1);
rows = repmat(struct(),2,1);

for caseIndex = 1:2
    caseId = caseIds{caseIndex};
    resultDir = fullfile(repoRoot,'results','repaired_v003',caseId);
    saved = load(fullfile(resultDir,[caseId '.mat']), ...
        'result','data','manifest');
    [t,dbgIndex] = unique(saved.data.t,'last');
    dbg = saved.data.dbg(dbgIndex,:);
    [tCap,capIndex] = unique(saved.data.tVcap,'last');
    vcap = saved.data.vcap(capIndex,:);
    [tArm,armIndex] = unique(saved.data.tArm,'last');
    arm = saved.data.arm(armIndex,:);
    finalMask = t >= 100.0e-3 & t <= min(120.0e-3,t(end));
    capFinalMask = tCap >= 100.0e-3 & ...
        tCap <= min(120.0e-3,tCap(end));
    armPostMask = tArm >= 50.0e-3 & ...
        tArm <= min(120.0e-3,tArm(end));
    assert(nnz(finalMask) >= 3 && nnz(capFinalMask) >= 3, ...
        'V003:NoMvdcRepairComparison:Window', ...
        'Missing final samples for %s.',caseId);

    totalFbsmEnergy = 0.5*1.8e-3*sum(vcap.^2,2);
    fbsmFit = polyfit(tCap(capFinalMask), ...
        totalFbsmEnergy(capFinalMask),1);
    totalFit = polyfit(t(finalMask), ...
        dbg(finalMask,247)+dbg(finalMask,227)+dbg(finalMask,229),1);
    iObserved = mean(dbg(:,173:175),2);
    iReference = mean(dbg(:,257:259),2);
    rows(caseIndex).case_id = string(caseId);
    rows(caseIndex).label = labels(caseIndex);
    rows(caseIndex).controller_sha256 = ...
        string(saved.manifest.controller_sha256);
    rows(caseIndex).elapsed_s = saved.result.elapsed_s;
    rows(caseIndex).raw_arm_peak_0_120ms_A = ...
        saved.result.arm_current_raw_peak_A;
    rows(caseIndex).raw_arm_peak_50_120ms_A = ...
        max(abs(arm(armPostMask,:)),[],'all');
    rows(caseIndex).fbsm_energy_slope_100_120ms_W = fbsmFit(1);
    rows(caseIndex).total_buffer_slope_100_120ms_W = totalFit(1);
    rows(caseIndex).fbsm_min_100_120ms_V = ...
        min(vcap(capFinalMask,:),[],'all');
    rows(caseIndex).fbsm_max_100_120ms_V = ...
        max(vcap(capFinalMask,:),[],'all');
    rows(caseIndex).pgrid_command_mean_100_120ms_W = ...
        mean(dbg(finalMask,3));
    rows(caseIndex).pgrid_true_mean_100_120ms_W = ...
        mean(dbg(finalMask,72));
    rows(caseIndex).pmmc_dc_mean_100_120ms_W = ...
        mean(dbg(finalMask,232));
    rows(caseIndex).icirc_observed_mean_100_120ms_A = ...
        mean(iObserved(finalMask));
    rows(caseIndex).icirc_reference_mean_100_120ms_A = ...
        mean(iReference(finalMask));
    rows(caseIndex).icirc_tracking_rms_100_120ms_A = ...
        rms_value(dbg(finalMask,173:175)-dbg(finalMask,257:259));
    rows(caseIndex).mvdc_min_100_120ms_V = min(dbg(finalMask,243));
    rows(caseIndex).mvdc_max_100_120ms_V = max(dbg(finalMask,243));
    rows(caseIndex).mvdc_pp_100_120ms_V = ...
        rows(caseIndex).mvdc_max_100_120ms_V- ...
        rows(caseIndex).mvdc_min_100_120ms_V;
    rows(caseIndex).vlv_min_100_120ms_V = ...
        saved.result.task_vlv_min_V;
    rows(caseIndex).vlv_max_100_120ms_V = ...
        saved.result.task_vlv_max_V;
    rows(caseIndex).vlv_pp_100_120ms_V = saved.result.task_vlv_pp_V;
    rows(caseIndex).hard_constraints_pass = ...
        saved.result.task_hard_constraints_pass;

    plotData{caseIndex} = struct('t',t,'tCap',tCap, ...
        'energyError',dbg(:,247)-dbg(:,248), ...
        'pGrid',dbg(:,3),'iObserved',iObserved, ...
        'iReference',iReference,'mvdc',dbg(:,243), ...
        'vlv',dbg(:,14),'meanVcap',mean(vcap,2));
end
comparison = struct2table(rows);

outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'no_mvdc_energy_path_repair_comparison');
if ~exist(outDir,'dir')
    mkdir(outDir);
end
writetable(comparison,fullfile(outDir,'E26_E27_comparison.csv'));

figureHandle = figure('Visible','off','Color','w', ...
    'Position',[100 40 1200 1080]);
tiledlayout(5,1,'TileSpacing','compact','Padding','compact');
nexttile; hold on;
for k = 1:2
    use = plotData{k}.t >= 50.0e-3;
    plot(1e3*plotData{k}.t(use),plotData{k}.energyError(use), ...
        'Color',colors(k,:),'LineWidth',1.1);
end
grid on; ylabel('W-Wref (J)');
title('No-MVDC energy-path repair: identical E26/E27 plant and case');
legend(labels,'Interpreter','none','Location','best');
nexttile; hold on;
for k = 1:2
    use = plotData{k}.t >= 50.0e-3;
    plot(1e3*plotData{k}.t(use),1e-3*plotData{k}.pGrid(use), ...
        'Color',colors(k,:),'LineWidth',1.1);
end
grid on; ylabel('MMC Pgrid ref (kW)');
nexttile; hold on;
for k = 1:2
    use = plotData{k}.t >= 80.0e-3;
    plot(1e3*plotData{k}.t(use), ...
        plotData{k}.iReference(use)-plotData{k}.iObserved(use), ...
        'Color',colors(k,:),'LineWidth',1.1);
end
grid on; ylabel('iCirc ref-state (A)');
nexttile; hold on;
for k = 1:2
    use = plotData{k}.t >= 80.0e-3;
    plot(1e3*plotData{k}.t(use),1e-3*plotData{k}.mvdc(use), ...
        'Color',colors(k,:),'LineWidth',1.1);
end
grid on; ylabel('C1 stack (kV)'); xlabel('Continuous time (ms)');
nexttile; hold on;
for k = 1:2
    use = plotData{k}.t >= 80.0e-3;
    plot(1e3*plotData{k}.t(use),plotData{k}.vlv(use), ...
        'Color',colors(k,:),'LineWidth',1.1);
end
grid on; ylabel('LVdc (V)'); xlabel('Continuous time (ms)');
exportgraphics(figureHandle,fullfile(outDir, ...
    'E26_E27_energy_path_repair.png'),'Resolution',180);
close(figureHandle);

disp(comparison);
end

function value = rms_value(x)
value = sqrt(mean(x(:).^2));
end
