function [summary,trace] = ...
    analyze_v003_energy_objective_counterfactual(repoRoot,caseId)
%ANALYZE_V003_ENERGY_OBJECTIVE_COUNTERFACTUAL Compare weight-free objectives.

if nargin < 1 || strlength(string(repoRoot)) == 0
    repoRoot = fileparts(fileparts(mfilename('fullpath')));
end
if nargin < 2 || strlength(string(caseId)) == 0
    caseId = 'E23_no_mvdc_mmc_energy_observer_50ms';
end
caseId = char(string(caseId));
resultFile = fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '.mat']);
loaded = load(resultFile,'data');
[t,index] = unique(loaded.data.t,'last');
dbg = loaded.data.dbg(index,:);

wPhase = dbg(:,218:220);
wUl = dbg(:,222:224);
ePhase = dbg(:,27:29);
iLine = dbg(:,7:9);
iEnergy = dbg(:,173:175);
vdc = dbg(:,243);
distributionLogged = dbg(:,260:262);
controlTime = dbg(:,208);
updateIndex = find([true;diff(controlTime) > 0.5e-6]);
updateIndex = updateIndex(t(updateIndex) >= 15.0e-3 & ...
    t(updateIndex) <= t(end)-2.0e-3);

rows = repmat(row_template(),numel(updateIndex),1);
previousArm = distributionLogged(max(updateIndex(1)-1,1),:);
previousEnvelope = previousArm;
for k = 1:numel(updateIndex)
    sample = updateIndex(k);
    [armChoice,armMetrics] = select_candidate('arm', ...
        wPhase(sample,:),wUl(sample,:),ePhase(sample,:), ...
        iLine(sample,:),iEnergy(sample,:),vdc(sample),previousArm);
    [envelopeChoice,envelopeMetrics] = select_candidate('envelope', ...
        wPhase(sample,:),wUl(sample,:),ePhase(sample,:), ...
        iLine(sample,:),iEnergy(sample,:),vdc(sample),previousEnvelope);
    future = find(t >= t(sample)+2.0e-3,1,'first');
    actualNow = physical_metrics(wPhase(sample,:),wUl(sample,:));
    actualFuture = physical_metrics(wPhase(future,:),wUl(future,:));

    rows(k).time_s = t(sample);
    rows(k).logged_A = distributionLogged(sample,1);
    rows(k).logged_B = distributionLogged(sample,2);
    rows(k).logged_C = distributionLogged(sample,3);
    rows(k).arm_A = armChoice(1);
    rows(k).arm_B = armChoice(2);
    rows(k).arm_C = armChoice(3);
    rows(k).envelope_A = envelopeChoice(1);
    rows(k).envelope_B = envelopeChoice(2);
    rows(k).envelope_C = envelopeChoice(3);
    rows(k).choice_changed = double(max(abs(armChoice-envelopeChoice)) > 0.0);
    rows(k).arm_phase_spread_J = armMetrics.phaseSpread;
    rows(k).envelope_phase_spread_J = envelopeMetrics.phaseSpread;
    rows(k).arm_ul_peak_J = armMetrics.ulPeak;
    rows(k).envelope_ul_peak_J = envelopeMetrics.ulPeak;
    rows(k).arm_six_arm_spread_J = armMetrics.armSpread;
    rows(k).envelope_six_arm_spread_J = envelopeMetrics.armSpread;
    rows(k).arm_combined_envelope_J = armMetrics.envelope;
    rows(k).envelope_combined_envelope_J = envelopeMetrics.envelope;
    rows(k).actual_phase_spread_now_J = actualNow.phaseSpread;
    rows(k).actual_phase_spread_future_J = actualFuture.phaseSpread;
    rows(k).actual_ul_peak_now_J = actualNow.ulPeak;
    rows(k).actual_ul_peak_future_J = actualFuture.ulPeak;
    rows(k).actual_six_arm_spread_now_J = actualNow.armSpread;
    rows(k).actual_six_arm_spread_future_J = actualFuture.armSpread;
    previousArm = armChoice;
    previousEnvelope = envelopeChoice;
end
trace = struct2table(rows);

summary = table(height(trace),mean(trace.choice_changed), ...
    mean(trace.arm_phase_spread_J),mean(trace.envelope_phase_spread_J), ...
    mean(trace.arm_ul_peak_J),mean(trace.envelope_ul_peak_J), ...
    mean(trace.arm_six_arm_spread_J), ...
    mean(trace.envelope_six_arm_spread_J), ...
    mean(trace.arm_combined_envelope_J), ...
    mean(trace.envelope_combined_envelope_J), ...
    max(trace.arm_phase_spread_J),max(trace.envelope_phase_spread_J), ...
    max(trace.arm_ul_peak_J),max(trace.envelope_ul_peak_J), ...
    max(trace.arm_six_arm_spread_J), ...
    max(trace.envelope_six_arm_spread_J), ...
    'VariableNames',{'update_count','choice_change_ratio', ...
    'arm_mean_phase_spread_J','envelope_mean_phase_spread_J', ...
    'arm_mean_ul_peak_J','envelope_mean_ul_peak_J', ...
    'arm_mean_six_arm_spread_J','envelope_mean_six_arm_spread_J', ...
    'arm_mean_combined_envelope_J','envelope_mean_combined_envelope_J', ...
    'arm_max_phase_spread_J','envelope_max_phase_spread_J', ...
    'arm_max_ul_peak_J','envelope_max_ul_peak_J', ...
    'arm_max_six_arm_spread_J','envelope_max_six_arm_spread_J'});

outDir = fullfile(repoRoot,'results','repaired_v003', ...
    ['diagnostic_' caseId '_arm_energy']);
if ~exist(outDir,'dir')
    mkdir(outDir);
end
writetable(summary,fullfile(outDir,'energy_objective_summary.csv'));
writetable(trace,fullfile(outDir,'energy_objective_trace.csv'));

figureHandle = figure('Color','w','Position',[100 80 1150 760]);
tiledlayout(3,1,'TileSpacing','compact','Padding','compact');
nexttile;
plot(1e3*trace.time_s,trace.arm_phase_spread_J,'LineWidth',1.0); hold on;
plot(1e3*trace.time_s,trace.envelope_phase_spread_J,'LineWidth',1.0);
grid on; ylabel('Phase spread (J)');
legend('six-arm objective','component envelope','Location','best');
nexttile;
plot(1e3*trace.time_s,trace.arm_ul_peak_J,'LineWidth',1.0); hold on;
plot(1e3*trace.time_s,trace.envelope_ul_peak_J,'LineWidth',1.0);
grid on; ylabel('Upper/lower peak (J)');
nexttile;
plot(1e3*trace.time_s,trace.arm_six_arm_spread_J,'LineWidth',1.0); hold on;
plot(1e3*trace.time_s,trace.envelope_six_arm_spread_J,'LineWidth',1.0);
grid on; ylabel('Six-arm spread (J)'); xlabel('Time (ms)');
exportgraphics(figureHandle,fullfile(outDir, ...
    'energy_objective_counterfactual.png'),'Resolution',180);
close(figureHandle);

disp(summary);
end

function row = row_template()
row = struct('time_s',0.0,'logged_A',0.0,'logged_B',0.0, ...
    'logged_C',0.0,'arm_A',0.0,'arm_B',0.0,'arm_C',0.0, ...
    'envelope_A',0.0,'envelope_B',0.0,'envelope_C',0.0, ...
    'choice_changed',0.0,'arm_phase_spread_J',0.0, ...
    'envelope_phase_spread_J',0.0,'arm_ul_peak_J',0.0, ...
    'envelope_ul_peak_J',0.0,'arm_six_arm_spread_J',0.0, ...
    'envelope_six_arm_spread_J',0.0,'arm_combined_envelope_J',0.0, ...
    'envelope_combined_envelope_J',0.0, ...
    'actual_phase_spread_now_J',0.0,'actual_phase_spread_future_J',0.0, ...
    'actual_ul_peak_now_J',0.0,'actual_ul_peak_future_J',0.0, ...
    'actual_six_arm_spread_now_J',0.0, ...
    'actual_six_arm_spread_future_J',0.0);
end

function [bestDistribution,bestMetrics] = select_candidate( ...
    objective,wPhase,wUl,ePhase,iLine,iEnergy,Vdc,previousDistribution)
armNominal = 22.0*0.5*1.8e-3*1097.0^2;
hardLow = 0.90^2*armNominal;
hardHigh = 1.10^2*armNominal;
bestHard = 1.0e30;
bestPrimary = 1.0e30;
bestSecondary = 1.0e30;
bestMove = 1.0e30;
bestDistribution = previousDistribution;
bestMetrics = physical_metrics(wPhase,wUl);
for qa = -8:8
    for qb = -8:8
        distribution = 20.0*[qa,qb,-qa-qb];
        if max(abs(distribution)) > 160.0+1.0e-9
            continue;
        end
        metrics = predict_metrics(wPhase,wUl,ePhase,iLine,iEnergy, ...
            Vdc,distribution);
        hard = max([hardLow-metrics.armEnergy, ...
            metrics.armEnergy-hardHigh,0.0]);
        if strcmp(objective,'envelope')
            primary = metrics.envelope;
            secondary = metrics.armSpread;
        else
            primary = metrics.armSpread;
            secondary = metrics.envelope;
        end
        move = sum((distribution-previousDistribution).^2);
        if hard < bestHard-1.0e-9 || ...
                (abs(hard-bestHard) <= 1.0e-9 && ...
                (primary < bestPrimary-1.0e-9 || ...
                (abs(primary-bestPrimary) <= 1.0e-9 && ...
                (secondary < bestSecondary-1.0e-9 || ...
                (abs(secondary-bestSecondary) <= 1.0e-9 && ...
                move < bestMove)))))
            bestHard = hard;
            bestPrimary = primary;
            bestSecondary = secondary;
            bestMove = move;
            bestDistribution = distribution;
            bestMetrics = metrics;
        end
    end
end
end

function metrics = predict_metrics( ...
    wPhase,wUl,ePhase,iLine,iEnergy,Vdc,distribution)
horizon = 2.0e-3;
iCandidate = mean(iEnergy)+distribution;
wPhasePred = wPhase+horizon*(ePhase.*iLine+Vdc*iCandidate);
wUlPred = wUl+horizon*(-2.0*ePhase.*iCandidate-0.5*Vdc*iLine);
metrics = physical_metrics(wPhasePred,wUlPred);
end

function metrics = physical_metrics(wPhase,wUl)
armEnergy = [0.5*(wPhase+wUl),0.5*(wPhase-wUl)];
metrics = struct();
metrics.phaseSpread = max(wPhase)-min(wPhase);
metrics.ulPeak = max(abs(wUl));
metrics.armSpread = max(armEnergy)-min(armEnergy);
metrics.envelope = max(metrics.phaseSpread,metrics.ulPeak);
metrics.armEnergy = armEnergy;
end
