function replay = analyze_v003_nlm_hysteresis_replay(repoRoot,caseId)
%ANALYZE_V003_NLM_HYSTERESIS_REPLAY Replay the arm-count actuator offline.

if nargin < 1 || strlength(string(repoRoot)) == 0
    repoRoot = fileparts(fileparts(mfilename('fullpath')));
end
if nargin < 2 || strlength(string(caseId)) == 0
    caseId = 'E13_no_mvdc_interval_charge_sorting_startup_12ms';
end
caseId = char(string(caseId));
caseTag = lower(regexp(caseId,'^[A-Za-z0-9]+','match','once'));
resultFile = fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '.mat']);
assert(isfile(resultFile),'V003:NlmReplay:MissingResult', ...
    'Missing result: %s',resultFile);
loaded = load(resultFile,'data');
data = loaded.data;

[tDbg,dbgIndex] = unique(data.t,'last');
dbg = data.dbg(dbgIndex,:);
t = data.tVcap;
vRef = interp1(tDbg,dbg(:,103:108),t,'previous','extrap');
nRecorded = interp1(tDbg,dbg(:,97:102),t,'previous','extrap');
vMean = zeros(numel(t),6);
for arm = 1:6
    columns = (arm-1)*22+(1:22);
    vMean(:,arm) = mean(data.vcap(:,columns),2);
end
m = max(min(vRef./max(vMean,50.0),22.0),0.0);

penalties = [0.0 0.02 0.05 0.10 0.20 0.40 0.80];
phaseNames = {'A','B','C'};
startIndex = find(t >= 0.50e-3,1,'first');
rows = repmat(struct(),numel(penalties)*3,1);
row = 0;
for penalty = penalties
    for phase = 1:3
        row = row+1;
        upperColumn = 2*phase-1;
        lowerColumn = 2*phase;
        nReplay = zeros(numel(t),2);
        nReplay(1:startIndex,:) = round(nRecorded(1:startIndex, ...
            [upperColumn lowerColumn]));
        targetError = zeros(numel(t),1);
        voltageError = zeros(numel(t),1);
        for sample = startIndex+1:numel(t)
            previous = int32(round(nReplay(sample-1,:)));
            target = m(sample,[upperColumn lowerColumn]);
            [nUpper,nLower] = choose_count_pair(previous,target, ...
                penalty,22);
            nReplay(sample,:) = [double(nUpper) double(nLower)];
            targetError(sample) = sqrt(sum((nReplay(sample,:)-target).^2));
            voltageError(sample) = sqrt(sum(((nReplay(sample,:)-target).* ...
                vMean(sample,[upperColumn lowerColumn])).^2));
        end
        active = startIndex+1:numel(t);
        delta = diff(nReplay(startIndex:end,:),1,1);
        changed = any(abs(delta) > 0.5,2);
        changeIndex = find(changed);
        if numel(changeIndex) >= 2
            medianDwell = median(diff(t(startIndex+changeIndex)));
        else
            medianDwell = NaN;
        end
        duration = t(end)-t(startIndex);
        rows(row).switch_penalty = penalty;
        rows(row).phase = string(phaseNames{phase});
        rows(row).changed_samples = sum(changed);
        rows(row).count_toggles = sum(abs(delta),'all');
        rows(row).count_toggles_per_ms = ...
            rows(row).count_toggles/max(1000.0*duration,eps);
        rows(row).median_level_dwell_us = 1.0e6*medianDwell;
        rows(row).rms_target_error_modules = sqrt(mean( ...
            targetError(active).^2));
        rows(row).max_target_error_modules = max(targetError(active));
        rows(row).rms_arm_voltage_error_V = sqrt(mean( ...
            voltageError(active).^2));
        rows(row).max_arm_voltage_error_V = max(voltageError(active));
    end
end
replay = struct2table(rows);

outDir = fullfile(repoRoot,'results','repaired_v003', ...
    ['no_mvdc_' caseTag '_rootcause']);
if ~exist(outDir,'dir')
    mkdir(outDir);
end
csvFile = fullfile(outDir,[caseTag '_nlm_hysteresis_replay.csv']);
writetable(replay,csvFile);

summary = groupsummary(replay,'switch_penalty','mean', ...
    {'count_toggles_per_ms','rms_target_error_modules', ...
    'rms_arm_voltage_error_V'});
figureHandle = figure('Color','w','Position',[140 100 1200 480]);
tiledlayout(1,2,'TileSpacing','compact','Padding','compact');
nexttile;
plot(summary.switch_penalty,summary.mean_count_toggles_per_ms, ...
    'o-','LineWidth',1.2); grid on;
xlabel('Physical switching penalty');
ylabel('Mean count toggles per ms');
title('Insertion-count chatter');
nexttile;
yyaxis left;
plot(summary.switch_penalty,summary.mean_rms_target_error_modules, ...
    'o-','LineWidth',1.2);
ylabel('RMS count error (modules)');
yyaxis right;
plot(summary.switch_penalty,summary.mean_rms_arm_voltage_error_V, ...
    's-','LineWidth',1.2);
ylabel('RMS two-arm voltage error (V)');
grid on; xlabel('Physical switching penalty');
title('NLM quantization tradeoff');
plotFile = fullfile(outDir,[caseTag '_nlm_hysteresis_replay.png']);
exportgraphics(figureHandle,plotFile,'Resolution',180);
close(figureHandle);

disp(summary);
fprintf('Replay: %s\n',csvFile);
fprintf('Plot: %s\n',plotFile);
end

function [nUpperBest,nLowerBest] = choose_count_pair(previous,target, ...
    switchPenalty,moduleCount)
nUpperPrevious = previous(1);
nLowerPrevious = previous(2);
mUpper = target(1);
mLower = target(2);
pairFloor = int32(floor(mUpper+mLower));
pairCeil = int32(ceil(mUpper+mLower));
upperCenter = int32(round(mUpper));
bestCost = inf;
bestSwitches = inf;
nUpperBest = nUpperPrevious;
nLowerBest = nLowerPrevious;
for nPair = pairFloor:pairCeil
    for upperOffset = -2:2
        nUpper = int32(min(max(double(upperCenter)+upperOffset,0.0), ...
            double(moduleCount)));
        nLower = nPair-nUpper;
        executable = nLower >= 0 && nLower <= moduleCount && ...
            abs(double(nUpper-nUpperPrevious)) <= 1.0 && ...
            abs(double(nLower-nLowerPrevious)) <= 1.0;
        if ~executable
            continue;
        end
        switches = abs(double(nUpper-nUpperPrevious))+ ...
            abs(double(nLower-nLowerPrevious));
        targetError = (double(nUpper)-mUpper)^2+ ...
            (double(nLower)-mLower)^2;
        cost = targetError+switchPenalty*switches;
        if cost < bestCost-1.0e-12 || ...
                (abs(cost-bestCost) <= 1.0e-12 && switches < bestSwitches)
            bestCost = cost;
            bestSwitches = switches;
            nUpperBest = nUpper;
            nLowerBest = nLower;
        end
    end
end
end
