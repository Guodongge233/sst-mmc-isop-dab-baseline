function summary = analyze_v003_no_mvdc_endurance(repoRoot,caseId)
%ANALYZE_V003_NO_MVDC_ENDURANCE Audit a completed no-MVDC endurance case.

if nargin < 1 || strlength(string(repoRoot)) == 0
    repoRoot = fileparts(fileparts(mfilename('fullpath')));
end
if nargin < 2 || strlength(string(caseId)) == 0
    caseId = 'E26_no_mvdc_delay_comp_no_load_0p12s';
end
caseId = char(string(caseId));
resultFile = fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '.mat']);
assert(isfile(resultFile),'V003:NoMvdcEndurance:MissingResult', ...
    'Missing result: %s',resultFile);

saved = load(resultFile,'result','data','manifest');
data = saved.data;
[tDbg,dbgIndex] = unique(data.t,'last');
dbg = data.dbg(dbgIndex,:);
[tCap,capIndex] = unique(data.tVcap,'last');
vcap = data.vcap(capIndex,:);
[tArm,armIndex] = unique(data.tArm,'last');
arm = data.arm(armIndex,:);

moduleCount = 22;
capacitance = 1.8e-3;
armEnergy = zeros(numel(tCap),6);
armStd = zeros(numel(tCap),6);
for armIndex = 1:6
    columns = (armIndex-1)*moduleCount+(1:moduleCount);
    armVoltage = vcap(:,columns);
    armEnergy(:,armIndex) = 0.5*capacitance*sum(armVoltage.^2,2);
    armStd(:,armIndex) = std(armVoltage,0,2);
end
phaseEnergy = [armEnergy(:,1)+armEnergy(:,2), ...
    armEnergy(:,3)+armEnergy(:,4),armEnergy(:,5)+armEnergy(:,6)];
phaseSpread = max(phaseEnergy,[],2)-min(phaseEnergy,[],2);
upperLower = max(abs(armEnergy(:,[1 3 5])- ...
    armEnergy(:,[2 4 6])),[],2);
sixArmSpread = max(armEnergy,[],2)-min(armEnergy,[],2);
withinArmStd = max(armStd,[],2);
totalFbsmEnergy = sum(armEnergy,2);

windowStart = [0.0,50.0e-3,100.0e-3];
windowEnd = [min(120.0e-3,tDbg(end)), ...
    min(120.0e-3,tDbg(end)),min(120.0e-3,tDbg(end))];
windowName = ["startup_to_end","post_startup_50_120ms", ...
    "final_100_120ms"];
rows = repmat(struct(),numel(windowStart),1);
for k = 1:numel(windowStart)
    dbgMask = tDbg >= windowStart(k) & tDbg <= windowEnd(k);
    capMask = tCap >= windowStart(k) & tCap <= windowEnd(k);
    armMask = tArm >= windowStart(k) & tArm <= windowEnd(k);
    assert(nnz(dbgMask) >= 3 && nnz(capMask) >= 3 && nnz(armMask) >= 3, ...
        'V003:NoMvdcEndurance:Window','Insufficient samples in %s.', ...
        windowName(k));

    totalFit = polyfit(tCap(capMask),totalFbsmEnergy(capMask),1);
    vpriFit = polyfit(tDbg(dbgMask),dbg(dbgMask,226),1);
    bufferFit = polyfit(tDbg(dbgMask),dbg(dbgMask,247),1);
    armWindow = abs(arm(armMask,:));
    [peakByTime,peakChannel] = max(armWindow,[],2);
    [rawPeak,peakIndex] = max(peakByTime);
    armTimeIndex = find(armMask);
    capLast = find(capMask,1,'last');

    iLine = dbg(dbgMask,7:9);
    iLineRef = dbg(dbgMask,4:6);
    iCircObserved = dbg(dbgMask,173:175);
    iCircRef = dbg(dbgMask,257:259);
    rows(k).case_id = string(caseId);
    rows(k).window = windowName(k);
    rows(k).start_s = windowStart(k);
    rows(k).end_s = windowEnd(k);
    rows(k).raw_arm_peak_A = rawPeak;
    rows(k).raw_arm_peak_time_s = tArm(armTimeIndex(peakIndex));
    rows(k).raw_arm_peak_channel = peakChannel(peakIndex);
    rows(k).controller_sampled_arm_peak_A = ...
        max(abs(dbg(dbgMask,268)));
    rows(k).fbsm_min_V = min(vcap(capMask,:),[],'all');
    rows(k).fbsm_max_V = max(vcap(capMask,:),[],'all');
    rows(k).fbsm_mean_start_V = mean(vcap(find(capMask,1,'first'),:));
    rows(k).fbsm_mean_end_V = mean(vcap(capLast,:));
    rows(k).fbsm_energy_start_J = ...
        totalFbsmEnergy(find(capMask,1,'first'));
    rows(k).fbsm_energy_end_J = totalFbsmEnergy(capLast);
    rows(k).fbsm_energy_delta_J = rows(k).fbsm_energy_end_J- ...
        rows(k).fbsm_energy_start_J;
    rows(k).fbsm_energy_slope_W = totalFit(1);
    rows(k).vpri_energy_slope_W = vpriFit(1);
    rows(k).mmc_buffer_slope_W = bufferFit(1);
    rows(k).phase_spread_rms_J = rms_value(phaseSpread(capMask));
    rows(k).phase_spread_max_J = max(phaseSpread(capMask));
    rows(k).phase_spread_end_J = phaseSpread(capLast);
    rows(k).upper_lower_rms_J = rms_value(upperLower(capMask));
    rows(k).upper_lower_max_J = max(upperLower(capMask));
    rows(k).upper_lower_end_J = upperLower(capLast);
    rows(k).six_arm_spread_rms_J = rms_value(sixArmSpread(capMask));
    rows(k).six_arm_spread_max_J = max(sixArmSpread(capMask));
    rows(k).six_arm_spread_end_J = sixArmSpread(capLast);
    rows(k).within_arm_std_rms_V = rms_value(withinArmStd(capMask));
    rows(k).within_arm_std_max_V = max(withinArmStd(capMask));
    rows(k).within_arm_std_end_V = withinArmStd(capLast);
    rows(k).iline_rms_max_A = max(rms_columns(iLine));
    rows(k).iline_ref_rms_max_A = max(rms_columns(iLineRef));
    rows(k).iline_tracking_rms_A = rms_value(iLine-iLineRef);
    lineRms = rms_columns(iLine);
    rows(k).iline_phase_mismatch_ratio = ...
        (max(lineRms)-min(lineRms))/max(mean(lineRms),1.0e-9);
    rows(k).icirc_observed_common_mean_A = ...
        mean(mean(iCircObserved,2));
    rows(k).icirc_reference_common_mean_A = mean(mean(iCircRef,2));
    rows(k).icirc_tracking_rms_A = rms_value(iCircObserved-iCircRef);
    rows(k).pgrid_command_mean_W = mean(dbg(dbgMask,3));
    rows(k).pgrid_true_mean_W = mean(dbg(dbgMask,72));
    rows(k).pmmc_dc_mean_W = mean(dbg(dbgMask,232));
    rows(k).mvdc_mean_V = mean(dbg(dbgMask,243));
    rows(k).mvdc_min_V = min(dbg(dbgMask,243));
    rows(k).mvdc_max_V = max(dbg(dbgMask,243));
    rows(k).candidate_current_violation_max_A = ...
        max(dbg(dbgMask,263));
    rows(k).candidate_energy_violation_max_J = ...
        max(dbg(dbgMask,265));
    rows(k).hamming_max = max(dbg(dbgMask,266));
end
summary = struct2table(rows);

outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'no_mvdc_endurance_audit');
if ~exist(outDir,'dir')
    mkdir(outDir);
end
caseTag = regexp(caseId,'^[^_]+','match','once');
if isempty(caseTag)
    caseTag = 'case';
end
writetable(summary,fullfile(outDir, ...
    [caseTag '_endurance_summary.csv']));

figureHandle = figure('Visible','off','Color','w', ...
    'Position',[100 60 1200 900]);
tiledlayout(4,1,'TileSpacing','compact','Padding','compact');
nexttile;
plot(1e3*tCap,totalFbsmEnergy-totalFbsmEnergy(1),'LineWidth',1.0);
grid on; ylabel('\DeltaW_{FBSM} (J)');
title('E26 no-MVDC continuous endurance audit');
nexttile;
plot(1e3*tCap,[phaseSpread,upperLower,sixArmSpread],'LineWidth',1.0);
grid on; ylabel('Energy error (J)');
legend('phase spread','max |upper-lower|','six-arm spread', ...
    'Location','best');
nexttile;
plot(1e3*tCap,withinArmStd,'LineWidth',1.0);
grid on; ylabel('Max arm std (V)');
nexttile;
plot(1e3*tDbg,mean(dbg(:,173:175),2),'LineWidth',1.0); hold on;
plot(1e3*tDbg,mean(dbg(:,257:259),2),'LineWidth',1.0);
grid on; ylabel('Common current (A)'); xlabel('Continuous time (ms)');
legend('1 ms causal observer','reference','Location','best');
exportgraphics(figureHandle,fullfile(outDir, ...
    [caseTag '_endurance_audit.png']),'Resolution',180);
close(figureHandle);

metadata = struct();
metadata.case_id = caseId;
metadata.controller_sha256 = saved.manifest.controller_sha256;
metadata.model_sha256 = saved.manifest.model_sha256;
metadata.elapsed_s = saved.result.elapsed_s;
metadata.raw_arm_peak_A = saved.result.arm_current_raw_peak_A;
metadata.raw_arm_peak_time_s = saved.result.arm_current_raw_peak_time_s;
metadata.hard_constraints_pass = saved.result.task_hard_constraints_pass;
metadata.runner_pass = saved.result.pass;
metadata.runner_failure_class = saved.result.failure_class;
fid = fopen(fullfile(outDir, ...
    [caseTag '_endurance_metadata.json']),'w');
assert(fid >= 0,'V003:NoMvdcEndurance:MetadataOpen', ...
    'Could not open endurance metadata output.');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(metadata,'PrettyPrint',true));

disp(summary);
end

function value = rms_value(x)
value = sqrt(mean(x(:).^2));
end

function value = rms_columns(x)
value = sqrt(mean(x.^2,1));
end
