function report = analyze_v003_e7_circulating_reference_replay(caseId)
% Reconstruct the full three-phase circulating-current reference offline.
if nargin < 1 || strlength(string(caseId)) == 0
    caseId = 'E7_no_mvdc_repaired_baseline_full_720uF';
end
caseId = char(string(caseId));
repoRoot = fileparts(fileparts(mfilename('fullpath')));
caseDir = fullfile(repoRoot,'results','repaired_v003',caseId);
saved = load(fullfile(caseDir,[caseId '.mat']),'data','result');
t = saved.data.t;
dbg = saved.data.dbg;

hasExactReference = size(dbg,2) >= 262;
if hasExactReference
    distribution = dbg(:,260:262);
    reference = dbg(:,257:259);
else
    distribution = replay_distribution(t,dbg);
    commonReference = dbg(:,250)+dbg(:,251);
    reference = commonReference+distribution;
end
measured = dbg(:,73:75);
dt = median(diff(t));
filterSamples = max(round(0.2e-3/max(dt,eps)),1);
measuredFiltered = movmean(measured,filterSamples,1);
residual = measuredFiltered-reference;
distributionMarker = max(abs(distribution),[],2);
markerError = distributionMarker-dbg(:,252);

task = t >= 0.220;
preViolation = task & t < 0.35857;
fullLoad = t >= 0.480 & t < 0.680;
recovery = t >= 0.720;
windows = {task,preViolation,fullLoad,recovery};
labels = ["task";"pre_violation";"full_load";"recovery"];

referenceRms = zeros(4,3);
measuredRms = zeros(4,3);
residualRms = zeros(4,3);
for k = 1:4
    use = windows{k};
    referenceRms(k,:) = rms_rows(reference(use,:));
    measuredRms(k,:) = rms_rows(measuredFiltered(use,:));
    residualRms(k,:) = rms_rows(residual(use,:));
end

summary = table(labels,referenceRms(:,1),referenceRms(:,2), ...
    referenceRms(:,3),measuredRms(:,1),measuredRms(:,2), ...
    measuredRms(:,3),residualRms(:,1),residualRms(:,2), ...
    residualRms(:,3), ...
    'VariableNames',{'window','iRefA_rms_A','iRefB_rms_A', ...
    'iRefC_rms_A','iMeasuredA_rms_A','iMeasuredB_rms_A', ...
    'iMeasuredC_rms_A','residualA_rms_A','residualB_rms_A', ...
    'residualC_rms_A'});

report = struct();
report.case_id = caseId;
report.distribution_marker_max_error_A = max(abs(markerError));
firstMarkerMismatch = find(abs(markerError) > 1.0e-9,1,'first');
if hasExactReference || isempty(firstMarkerMismatch)
    report.distribution_replay_valid = true;
    report.first_distribution_mismatch_s = NaN;
else
    report.distribution_replay_valid = false;
    report.first_distribution_mismatch_s = t(firstMarkerMismatch);
end
report.task_reference_rms_max_A = max(referenceRms(1,:));
report.task_filtered_measured_rms_max_A = max(measuredRms(1,:));
report.task_tracking_residual_rms_max_A = max(residualRms(1,:));
report.full_load_tracking_residual_rms_max_A = max(residualRms(3,:));
report.task_reference_abs_max_A = max(abs(reference(task,:)),[],'all');
report.task_filtered_measured_abs_max_A = ...
    max(abs(measuredFiltered(task,:)),[],'all');
report.task_raw_measured_abs_max_A = max(abs(measured(task,:)),[],'all');
report.first_fbsm_low_s = first_time(t,dbg(:,11) < 0.90*1097.0 & task);
report.first_fbsm_high_s = first_time(t,dbg(:,10) > 1.10*1097.0 & task);
report.arm_energy_hard_active_ratio = mean(dbg(task,50) > 0.0);

if ~report.distribution_replay_valid
    report.task_reference_rms_max_A = NaN;
    report.task_tracking_residual_rms_max_A = NaN;
    report.full_load_tracking_residual_rms_max_A = NaN;
    report.task_reference_abs_max_A = NaN;
    summary{:,{'iRefA_rms_A','iRefB_rms_A','iRefC_rms_A', ...
        'residualA_rms_A','residualB_rms_A','residualC_rms_A'}} = NaN;
end

writetable(summary,fullfile(caseDir, ...
    [caseId '_circulating_reference_replay.csv']));
writetable(struct2table(report,'AsArray',true),fullfile(caseDir, ...
    [caseId '_circulating_reference_replay_summary.csv']));
replayTrace = table(t,dbg(:,208),dbg(:,252),distributionMarker, ...
    markerError,distribution(:,1),distribution(:,2),distribution(:,3), ...
    'VariableNames',{'time_s','controller_update_s', ...
    'logged_distribution_abs_max_A','replayed_distribution_abs_max_A', ...
    'marker_error_A','replayed_distribution_A_A', ...
    'replayed_distribution_B_A','replayed_distribution_C_A'});
writetable(replayTrace,fullfile(caseDir, ...
    [caseId '_circulating_reference_replay_trace.csv']));
write_figure(t,dbg,reference,measuredFiltered,residual, ...
    report.distribution_replay_valid,caseDir,caseId);
disp(struct2table(report,'AsArray',true));
disp(summary);
end

function distribution = replay_distribution(t,dbg)
distribution = zeros(numel(t),3);
holdValue = zeros(1,3);
lastControlMarker = -inf;
for row = 1:numel(t)
    marker = dbg(row,208);
    if marker > lastControlMarker+1.0e-12
        stateAtUpdate = dbg(row,:);
        if row > 1 && marker >= t(row-1) && marker <= t(row) && ...
                t(row) > t(row-1)
            blend = (marker-t(row-1))/(t(row)-t(row-1));
            stateAtUpdate = dbg(row-1,:)+blend*(dbg(row,:)-dbg(row-1,:));
        end
        holdValue = select_distribution(holdValue,stateAtUpdate);
        lastControlMarker = marker;
    end
    distribution(row,:) = holdValue;
end
end

function bestDistribution = select_distribution(previous,dbg)
N = 22;
Csm = 1.8e-3;
VcapNom = 1097.0;
iLimit = 320.0;
distributionLimit = 0.5*iLimit;
wPhase = dbg(218:220);
wUl = dbg(222:224);
ePhase = dbg(27:29);
iLine = dbg(7:9);
iCirc = dbg(73:75);
Vdc = dbg(243);
commonCurrent = mean(iCirc);
armNominal = double(N)*0.5*Csm*VcapNom*VcapNom;
hardLow = 0.90^2*armNominal;
hardHigh = 1.10^2*armNominal;
horizon = 2.0e-3;

bestHard = inf;
bestSpread = inf;
bestMove = inf;
bestDistribution = previous;
candidateStep = distributionLimit/8.0;
for qa = -8:8
    for qb = -8:8
        candidate = candidateStep*[double(qa),double(qb), ...
            -double(qa)-double(qb)];
        if max(abs(candidate)) > distributionLimit+1.0e-9
            continue;
        end
        wPhasePred = zeros(1,3);
        wUlPred = zeros(1,3);
        for phase = 1:3
            iCandidate = commonCurrent+candidate(phase);
            wPhasePred(phase) = wPhase(phase)+horizon*( ...
                ePhase(phase)*iLine(phase)+Vdc*iCandidate);
            wUlPred(phase) = wUl(phase)+horizon*( ...
                -2.0*ePhase(phase)*iCandidate-0.5*Vdc*iLine(phase));
        end
        wArmPred = [0.5*(wPhasePred+wUlPred), ...
            0.5*(wPhasePred-wUlPred)];
        candidateHard = max([max(hardLow-wArmPred), ...
            max(wArmPred-hardHigh),0.0]);
        candidateSpread = max(wArmPred)-min(wArmPred);
        candidateMove = sum((candidate-previous).^2);
        if candidateHard < bestHard-1.0e-9 || ...
                (abs(candidateHard-bestHard) <= 1.0e-9 && ...
                (candidateSpread < bestSpread-1.0e-9 || ...
                (abs(candidateSpread-bestSpread) <= 1.0e-9 && ...
                candidateMove < bestMove)))
            bestHard = candidateHard;
            bestSpread = candidateSpread;
            bestMove = candidateMove;
            bestDistribution = candidate;
        end
    end
end
end

function value = rms_rows(x)
value = sqrt(mean(x.^2,1));
end

function value = first_time(t,condition)
index = find(condition,1,'first');
if isempty(index)
    value = NaN;
else
    value = t(index);
end
end

function write_figure(t,dbg,reference,measured,residual,replayValid,outDir,caseId)
fig = figure('Visible','off','Color','w','Position',[80 60 1320 900]);
layout = tiledlayout(fig,4,1,'TileSpacing','compact','Padding','compact');
nexttile(layout);
plot(t,reference,'LineWidth',0.9); grid on;
ylabel('iZ ref (A)');
legend('A','B','C','Location','northwest','NumColumns',3);
nexttile(layout);
plot(t,measured,'LineWidth',0.9); grid on;
ylabel('iZ 0.2 ms mean (A)');
nexttile(layout);
plot(t,residual,'LineWidth',0.9); grid on;
ylabel('tracking residual (A)');
nexttile(layout);
yyaxis left;
plot(t,dbg(:,11),'LineWidth',1.0); hold on;
plot(t,dbg(:,10),'LineWidth',1.0);
yline(0.90*1097.0,'k--'); yline(1.10*1097.0,'k--');
ylabel('FBSM capacitor (V)');
yyaxis right;
plot(t,dbg(:,50)/1e3,'LineWidth',0.9);
ylabel('predicted hard violation (kJ)');
grid on; xlabel('Time (s)');
legend('minimum','maximum','limits','energy hard violation', ...
    'Location','northwest','NumColumns',4);
for ax = reshape(findall(fig,'Type','axes'),1,[])
    xlim(ax,[0.20 max(t)]);
end
validity = 'INVALID legacy-log replay';
if replayValid
    validity = 'validated exact-reference log';
end
title(layout,[caseId ' circulating reference: ' validity], ...
    'Interpreter','none');
exportgraphics(fig,fullfile(outDir, ...
    [caseId '_circulating_reference_replay.png']),'Resolution',180);
close(fig);
end
