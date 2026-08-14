function report = analyze_v003_e11_fbsm_sorting(repoRoot,caseId)
%ANALYZE_V003_E11_FBSM_SORTING Identify startup FBSM imbalance cause.

if nargin < 1 || strlength(string(repoRoot)) == 0
    repoRoot = fileparts(fileparts(mfilename('fullpath')));
end
if nargin < 2 || strlength(string(caseId)) == 0
    caseId = 'E11_no_mvdc_bounded_swap_startup_12ms';
end
caseId = char(string(caseId));
caseTag = lower(regexp(caseId,'^[A-Za-z0-9]+','match','once'));
caseDir = fullfile(repoRoot,'results','repaired_v003',caseId);
sourceFile = fullfile(caseDir,[caseId '.mat']);
assert(isfile(sourceFile),'V003:E11:MissingResult', ...
    'E11 result is missing: %s',sourceFile);
loaded = load(sourceFile,'data','result');
data = loaded.data;

armNames = {'AP','AL','BP','BL','CP','CL'};
stateDbgColumns = [145 149 153 157 161 165];
moduleCount = 22;
capacitance = 1.8e-3;
plant = v003_repaired_plant();
nominalVoltage = plant.Vcap_nom_V;
lowerLimit = 0.90*nominalVoltage;
upperLimit = 1.10*nominalVoltage;

[tDbg,dbgIndex] = unique(data.t,'last');
dbg = data.dbg(dbgIndex,:);
[tArm,armIndex] = unique(data.tArm,'last');
armCurrent = data.arm(armIndex,:);
tCap = data.tVcap;
vcap = data.vcap;
tStep = tCap(1:end-1);
dt = diff(tCap);

meanByArm = zeros(numel(tCap),6);
stdByArm = zeros(numel(tCap),6);
actualDelta = zeros(6,moduleCount);
predictedDelta = zeros(6,moduleCount);
rows = repmat(struct(),6,1);
mappingRows = repmat(struct(),6*moduleCount,1);
mappingSummaryRows = repmat(struct(),6,1);
mappingScores = cell(1,6);
balanceDrive = zeros(numel(tStep),6);
optimalBalanceDrive = zeros(numel(tStep),6);
wrongModuleCount = zeros(numel(tStep),6);
insertedByArm = cell(1,6);
stepCurrentByArm = zeros(numel(tStep),6);
for arm = 1:6
    columns = (arm-1)*moduleCount+(1:moduleCount);
    voltage = vcap(:,columns);
    meanByArm(:,arm) = mean(voltage,2);
    stdByArm(:,arm) = std(voltage,0,2);
    current = interp1(tArm,armCurrent(:,arm),tStep,'linear','extrap');
    packed = interp1(tDbg,dbg(:,stateDbgColumns(arm)), ...
        tStep,'previous','extrap');
    inserted = false(numel(tStep),moduleCount);
    packed = uint32(max(round(packed),0));
    for module = 1:moduleCount
        inserted(:,module) = bitget(packed,module) > 0;
    end
    predictor = double(inserted).*current/capacitance;
    insertedByArm{arm} = inserted;
    stepCurrentByArm(:,arm) = current;
    derivative = diff(voltage,1,1)./dt;
    mask = tStep >= 0.50e-3 & abs(predictor) >= 100.0;
    x = predictor(mask);
    y = derivative(mask);
    slope = sum(x.*y)/max(sum(x.*x),eps);
    xCentered = x-mean(x);
    yCentered = y-mean(y);
    correlation = sum(xCentered.*yCentered)/max( ...
        sqrt(sum(xCentered.^2)*sum(yCentered.^2)),eps);
    residual = y-slope*x;
    actualDelta(arm,:) = voltage(end,:)-voltage(1,:);
    predictedDelta(arm,:) = sum(predictor.*dt,1);

    centeredVoltage = voltage(1:end-1,:)-mean(voltage(1:end-1,:),2);
    intervalCurrent = 0.5*(current+[current(2:end);current(end)]);
    balanceDrive(:,arm) = intervalCurrent.*sum( ...
        centeredVoltage.*double(inserted),2);
    insertionCount = sum(inserted,2);
    for sample = 1:numel(tStep)
        if intervalCurrent(sample) >= 0.0
            [~,priority] = sort(voltage(sample,:),'ascend');
        else
            [~,priority] = sort(voltage(sample,:),'descend');
        end
        optimalState = false(1,moduleCount);
        count = insertionCount(sample);
        if count > 0
            optimalState(priority(1:count)) = true;
        end
        wrongModuleCount(sample,arm) = 0.5*sum(xor( ...
            inserted(sample,:),optimalState));
        optimalBalanceDrive(sample,arm) = intervalCurrent(sample)*sum( ...
            centeredVoltage(sample,:).*double(optimalState));
    end

    scoreMatrix = zeros(moduleCount,moduleCount);
    for module = 1:moduleCount
        yModule = derivative(:,module);
        for gate = 1:moduleCount
            xGate = predictor(:,gate);
            pairMask = tStep >= 0.50e-3 & abs(xGate) >= 100.0;
            xPair = xGate(pairMask);
            yPair = yModule(pairMask);
            xPair = xPair-mean(xPair);
            yPair = yPair-mean(yPair);
            scoreMatrix(module,gate) = sum(xPair.*yPair)/max( ...
                sqrt(sum(xPair.^2)*sum(yPair.^2)),eps);
        end
        [sortedScore,sortedGate] = sort(scoreMatrix(module,:),'descend');
        row = (arm-1)*moduleCount+module;
        mappingRows(row).arm = string(armNames{arm});
        mappingRows(row).capacitor_module = module;
        mappingRows(row).best_gate_module = sortedGate(1);
        mappingRows(row).best_correlation = sortedScore(1);
        mappingRows(row).second_best_gate_module = sortedGate(2);
        mappingRows(row).correlation_margin = sortedScore(1)-sortedScore(2);
        mappingRows(row).identity_correlation = scoreMatrix(module,module);
        mappingRows(row).reverse_correlation = ...
            scoreMatrix(module,moduleCount-module+1);
    end
    mappingScores{arm} = scoreMatrix;
    [~,bestGateByModule] = max(scoreMatrix,[],2);
    mappingSummaryRows(arm).arm = string(armNames{arm});
    mappingSummaryRows(arm).identity_match_ratio = mean( ...
        bestGateByModule(:) == (1:moduleCount)');
    mappingSummaryRows(arm).reverse_match_ratio = mean( ...
        bestGateByModule(:) == (moduleCount:-1:1)');
    mappingSummaryRows(arm).median_identity_correlation = ...
        median(diag(scoreMatrix));
    mappingSummaryRows(arm).median_best_correlation = ...
        median(max(scoreMatrix,[],2));

    rows(arm).arm = string(armNames{arm});
    rows(arm).identified_polarity = sign(slope);
    rows(arm).identified_gain = slope;
    rows(arm).derivative_correlation = correlation;
    rows(arm).derivative_rmse_Vps = sqrt(mean(residual.^2));
    rows(arm).final_mean_V = mean(voltage(end,:));
    rows(arm).final_min_V = min(voltage(end,:));
    rows(arm).final_max_V = max(voltage(end,:));
    rows(arm).final_within_arm_std_V = std(voltage(end,:));
    rows(arm).max_within_arm_std_V = max(stdByArm(:,arm));
    activeCurrentMask = abs(intervalCurrent) >= 5.0;
    rows(arm).anti_balancing_fraction = mean( ...
        balanceDrive(activeCurrentMask,arm) > 0.0);
    rows(arm).mean_balance_drive_VA = mean( ...
        balanceDrive(activeCurrentMask,arm));
    rows(arm).mean_optimal_balance_drive_VA = mean( ...
        optimalBalanceDrive(activeCurrentMask,arm));
    rows(arm).median_wrong_module_count = median( ...
        wrongModuleCount(activeCurrentMask,arm));
    rows(arm).max_wrong_module_count = max( ...
        wrongModuleCount(activeCurrentMask,arm));
    currentSign = sign(intervalCurrent(activeCurrentMask));
    rows(arm).current_sign_changes_per_ms = sum( ...
        abs(diff(currentSign)) > 0.5)/(1000.0*sum(dt(activeCurrentMask)));
end
report = struct2table(rows);
mapping = struct2table(mappingRows);
mappingSummary = struct2table(mappingSummaryRows);
filterReplay = replay_balance_filter_sweep(tStep,vcap,insertedByArm, ...
    stepCurrentByArm,capacitance,armNames,moduleCount);
selectorLatency = identify_selector_latency(tStep,vcap,insertedByArm, ...
    stepCurrentByArm,armNames,moduleCount);
predictorReplay = replay_current_predictors(tStep,vcap,insertedByArm, ...
    stepCurrentByArm,capacitance,armNames,moduleCount);

[globalMin,minModule] = min(vcap,[],2);
[globalMax,maxModule] = max(vcap,[],2);
firstLowIndex = find(globalMin < lowerLimit,1,'first');
firstHighIndex = find(globalMax > upperLimit,1,'first');
summary = table( ...
    value_or_nan(tCap,firstLowIndex),value_or_nan(tCap,firstHighIndex), ...
    min(globalMin),max(globalMax),max(stdByArm,[],'all'), ...
    loaded.result.arm_current_raw_peak_A, ...
    loaded.result.arm_state_hamming_max, ...
    'VariableNames',{'first_below_0p90pu_s','first_above_1p10pu_s', ...
    'global_min_V','global_max_V','max_within_arm_std_V', ...
    'raw_arm_peak_A','state_hamming_max'});

outDir = fullfile(repoRoot,'results','repaired_v003', ...
    ['no_mvdc_' caseTag '_rootcause']);
if ~exist(outDir,'dir')
    mkdir(outDir);
end
writetable(report,fullfile(outDir, ...
    [caseTag '_arm_sorting_identification.csv']));
writetable(mapping,fullfile(outDir, ...
    [caseTag '_capacitor_gate_mapping.csv']));
writetable(mappingSummary,fullfile(outDir, ...
    [caseTag '_gate_mapping_summary.csv']));
writetable(filterReplay,fullfile(outDir, ...
    [caseTag '_balance_current_filter_replay.csv']));
writetable(selectorLatency,fullfile(outDir, ...
    [caseTag '_selector_latency_identification.csv']));
writetable(predictorReplay,fullfile(outDir, ...
    [caseTag '_one_step_current_predictor_replay.csv']));
writetable(summary,fullfile(outDir, ...
    [caseTag '_residual_failure_summary.csv']));

figureHandle = figure('Color','w','Position',[80 80 1500 900]);
tiledlayout(2,2,'TileSpacing','compact','Padding','compact');
nexttile;
plot(tCap,globalMax,'r','LineWidth',1.1); hold on;
plot(tCap,globalMin,'b','LineWidth',1.1);
yline(upperLimit,'r--'); yline(lowerLimit,'b--');
xline(loaded.result.breaker_close_time_s,'k:');
grid on; xlabel('Time (s)'); ylabel('Voltage (V)');
title('All 132 FBSM capacitor envelope');
legend('maximum','minimum','1.10 pu','0.90 pu','AC close', ...
    'Location','best');

nexttile;
plot(tCap,stdByArm,'LineWidth',1.0);
grid on; xlabel('Time (s)'); ylabel('Within-arm standard deviation (V)');
title('Individual-module imbalance within each arm');
legend(armNames,'Location','best');

nexttile;
plot(tCap,meanByArm,'LineWidth',1.0);
grid on; xlabel('Time (s)'); ylabel('Arm mean voltage (V)');
title('Six arm mean capacitor voltages');
legend(armNames,'Location','best');

nexttile;
colors = lines(6);
for arm = 1:6
    scatter(predictedDelta(arm,:),actualDelta(arm,:),32, ...
        colors(arm,:),'filled'); hold on;
end
axis equal; grid on;
xlabel('Integrated s i / C prediction (V)');
ylabel('Measured capacitor-voltage change (V)');
title('Empirical insertion-polarity check');
legend(armNames,'Location','best');
plotLimit = max(abs([xlim ylim]));
plot([-plotLimit plotLimit],[-plotLimit plotLimit],'k--');
plot([-plotLimit plotLimit],[plotLimit -plotLimit],'k:');

plotFile = fullfile(outDir,[caseTag '_fbsm_sorting_rootcause.png']);
exportgraphics(figureHandle,plotFile,'Resolution',180);
close(figureHandle);

mappingFigure = figure('Color','w','Position',[100 80 1500 900]);
tiledlayout(2,3,'TileSpacing','compact','Padding','compact');
for arm = 1:6
    nexttile;
    imagesc(1:moduleCount,1:moduleCount,mappingScores{arm},[-1 1]);
    hold on; plot(1:moduleCount,1:moduleCount,'w--','LineWidth',1.0);
    axis image; colorbar; colormap(parula);
    xlabel('Gate-vector module'); ylabel('Measured capacitor module');
    title([armNames{arm} ' derivative correlation']);
end
mappingPlotFile = fullfile(outDir, ...
    [caseTag '_capacitor_gate_mapping.png']);
exportgraphics(mappingFigure,mappingPlotFile,'Resolution',180);
close(mappingFigure);

balanceFigure = figure('Color','w','Position',[120 100 1500 850]);
tiledlayout(2,2,'TileSpacing','compact','Padding','compact');
nexttile;
plot(tStep,balanceDrive,'LineWidth',0.9); hold on; yline(0,'k--');
grid on; xlabel('Time (s)'); ylabel('Variance drive (V A)');
title('Actual selection: negative is balancing');
legend(armNames,'Location','best');
nexttile;
plot(tStep,wrongModuleCount,'LineWidth',0.9);
grid on; xlabel('Time (s)'); ylabel('Wrong inserted modules');
title('Distance from instantaneous global sorting');
legend(armNames,'Location','best');
nexttile;
actualVariance = stdByArm(1:end-1,:).^2;
predictedVariance = actualVariance(1,:)+cumtrapz(tStep, ...
    2.0*balanceDrive/(double(moduleCount)*capacitance));
plot(tStep,actualVariance,'LineWidth',0.9);
grid on; xlabel('Time (s)'); ylabel('Measured variance (V^2)');
title('Measured within-arm variance');
legend(armNames,'Location','best');
nexttile;
plot(tStep,predictedVariance,'LineWidth',0.9);
grid on; xlabel('Time (s)'); ylabel('Predicted variance (V^2)');
title('Variance reconstructed from gate state and current');
legend(armNames,'Location','best');
balancePlotFile = fullfile(outDir,[caseTag '_balancing_tendency.png']);
exportgraphics(balanceFigure,balancePlotFile,'Resolution',180);
close(balanceFigure);

filterFigure = figure('Color','w','Position',[140 120 1200 520]);
tiledlayout(1,2,'TileSpacing','compact','Padding','compact');
nexttile;
tauValues = unique(filterReplay.tau_us);
aggregateDrive = zeros(size(tauValues));
aggregateSignChanges = zeros(size(tauValues));
for k = 1:numel(tauValues)
    mask = filterReplay.tau_us == tauValues(k);
    aggregateDrive(k) = mean(filterReplay.mean_balance_drive_VA(mask));
    aggregateSignChanges(k) = mean( ...
        filterReplay.balance_sign_changes_per_ms(mask));
end
plot(tauValues,aggregateDrive,'o-','LineWidth',1.2); hold on;
yline(0,'k--'); grid on;
xlabel('Balancing-current filter time constant (us)');
ylabel('Six-arm mean variance drive (V A)');
title('Offline bounded-selector replay');
nexttile;
plot(tauValues,aggregateSignChanges,'o-','LineWidth',1.2);
grid on;
xlabel('Balancing-current filter time constant (us)');
ylabel('Direction changes per ms');
title('Removal of nonphysical sign chatter');
filterPlotFile = fullfile(outDir,[caseTag '_balance_filter_replay.png']);
exportgraphics(filterFigure,filterPlotFile,'Resolution',180);
close(filterFigure);

fprintf('%s FBSM sorting identification\n',caseId);
disp(report);
disp(mappingSummary);
disp(filterReplay);
disp(selectorLatency);
disp(predictorReplay);
disp(summary);
fprintf('Plot: %s\n',plotFile);
fprintf('Mapping plot: %s\n',mappingPlotFile);
fprintf('Balancing plot: %s\n',balancePlotFile);
fprintf('Filter replay plot: %s\n',filterPlotFile);
fprintf('Min channel at final envelope: %d; max channel: %d\n', ...
    minModule(end),maxModule(end));
end

function replay = replay_current_predictors(tStep,vcap,insertedByArm, ...
    currentByArm,capacitance,armNames,moduleCount)
predictorNames = {'hold','linear_start','linear_interval','quadratic_start'};
rows = repmat(struct(),numel(predictorNames)*6,1);
dt = [diff(tStep); median(diff(tStep))];
startIndex = max(find(tStep >= 0.55e-3,1,'first'),4);
row = 0;
for predictorIndex = 1:numel(predictorNames)
    for arm = 1:6
        row = row+1;
        voltage = vcap(1:end-1,(arm-1)*moduleCount+(1:moduleCount));
        current = currentByArm(:,arm);
        recordedState = insertedByArm{arm};
        replayState = recordedState(startIndex-1,:);
        drive = zeros(size(current));
        signCorrect = false(size(current));
        for sample = startIndex:(numel(current)-1)
            i1 = current(sample-1);
            i2 = current(sample-2);
            i3 = current(sample-3);
            if predictorIndex == 1
                predictedCurrent = i1;
            elseif predictorIndex == 2
                predictedCurrent = 2.0*i1-i2;
            elseif predictorIndex == 3
                predictedCurrent = 2.5*i1-1.5*i2;
            else
                predictedCurrent = 3.0*i1-3.0*i2+i3;
            end
            targetCount = sum(recordedState(sample,:));
            previousCount = sum(replayState);
            if abs(targetCount-previousCount) <= 1
                [stateMinus,stateSame,statePlus] = ...
                    v003_bounded_arm_state_candidates( ...
                    voltage(sample-1,:),predictedCurrent,i1, ...
                    replayState,moduleCount);
                if targetCount < previousCount
                    replayState = stateMinus;
                elseif targetCount > previousCount
                    replayState = statePlus;
                else
                    replayState = stateSame;
                end
            else
                replayState = recordedState(sample,:);
            end
            centered = voltage(sample,:)-mean(voltage(sample,:));
            chargeCurrent = 0.5*(current(sample)+current(sample+1));
            drive(sample) = chargeCurrent*sum(centered.*replayState);
            signCorrect(sample) = ...
                sign(predictedCurrent) == sign(chargeCurrent);
        end
        chargeCurrent = 0.5*(current+[current(2:end);current(end)]);
        active = (1:numel(current))' >= startIndex & ...
            (1:numel(current))' < numel(current) & abs(chargeCurrent) >= 5.0;
        rows(row).predictor = string(predictorNames{predictorIndex});
        rows(row).arm = string(armNames{arm});
        rows(row).interval_charge_sign_accuracy = mean(signCorrect(active));
        rows(row).anti_balancing_fraction = mean(drive(active) > 0.0);
        rows(row).mean_balance_drive_VA = mean(drive(active));
        rows(row).predicted_variance_delta_V2 = sum( ...
            2.0*drive.*dt/(double(moduleCount)*capacitance));
    end
end
replay = struct2table(rows);
end

function latency = identify_selector_latency(tStep,vcap,insertedByArm, ...
    currentByArm,armNames,moduleCount)
lags = -3:3;
rows = repmat(struct(),numel(lags)*6,1);
startIndex = find(tStep >= 0.55e-3,1,'first');
row = 0;
for arm = 1:6
    voltage = vcap(1:end-1,(arm-1)*moduleCount+(1:moduleCount));
    state = insertedByArm{arm};
    for lag = lags
        row = row+1;
        exact = 0.0;
        hamming = 0.0;
        samples = 0.0;
        firstSample = max(startIndex,2-lag);
        lastSample = min(numel(tStep),numel(tStep)-lag);
        for sample = firstSample:lastSample
            inputSample = sample+lag;
            previous = state(sample-1,:);
            target = state(sample,:);
            targetCount = sum(target);
            previousCount = sum(previous);
            if abs(targetCount-previousCount) > 1
                continue;
            end
            [stateMinus,stateSame,statePlus] = ...
                v003_bounded_arm_state_candidates( ...
                voltage(inputSample,:),currentByArm(inputSample,arm), ...
                currentByArm(inputSample,arm),previous,moduleCount);
            if targetCount < previousCount
                expected = stateMinus;
            elseif targetCount > previousCount
                expected = statePlus;
            else
                expected = stateSame;
            end
            difference = sum(abs(expected-target));
            exact = exact+double(difference < 0.5);
            hamming = hamming+difference;
            samples = samples+1.0;
        end
        rows(row).arm = string(armNames{arm});
        rows(row).input_lag_samples = lag;
        rows(row).exact_transition_match_ratio = exact/max(samples,1.0);
        rows(row).mean_state_difference = hamming/max(samples,1.0);
        rows(row).sample_count = samples;
    end
end
latency = struct2table(rows);
end

function replay = replay_balance_filter_sweep(tStep,vcap,insertedByArm, ...
    physicalCurrent,capacitance,armNames,moduleCount)
tauSet = [0.0 10.0e-6 25.0e-6 50.0e-6 100.0e-6];
rows = repmat(struct(),numel(tauSet)*6,1);
dt = [diff(tStep); median(diff(tStep))];
startIndex = find(tStep >= 0.50e-3,1,'first');
row = 0;
for tauIndex = 1:numel(tauSet)
    tau = tauSet(tauIndex);
    for arm = 1:6
        row = row+1;
        current = physicalCurrent(:,arm);
        filtered = zeros(size(current));
        filtered(1) = current(1);
        for sample = 2:numel(current)
            if tau <= 0.0
                alpha = 1.0;
            else
                alpha = dt(sample-1)/(tau+dt(sample-1));
            end
            filtered(sample) = filtered(sample-1)+alpha* ...
                (current(sample)-filtered(sample-1));
        end
        columns = (arm-1)*moduleCount+(1:moduleCount);
        voltage = vcap(1:end-1,columns);
        recordedState = insertedByArm{arm};
        replayState = recordedState(startIndex,:);
        drive = zeros(size(current));
        for sample = startIndex:numel(current)
            targetCount = sum(recordedState(sample,:));
            previousCount = sum(replayState);
            if sample > startIndex && abs(targetCount-previousCount) <= 1
                [stateMinus,stateSame,statePlus] = ...
                    v003_bounded_arm_state_candidates( ...
                    voltage(sample,:),filtered(sample),current(sample), ...
                    replayState,moduleCount);
                if targetCount < previousCount
                    replayState = stateMinus;
                elseif targetCount > previousCount
                    replayState = statePlus;
                else
                    replayState = stateSame;
                end
            elseif sample > startIndex
                replayState = recordedState(sample,:);
            end
            centered = voltage(sample,:)-mean(voltage(sample,:));
            drive(sample) = current(sample)*sum(centered.*replayState);
        end
        active = (1:numel(current))' >= startIndex & abs(current) >= 5.0;
        activeSign = sign(filtered(active));
        durationMs = 1000.0*sum(dt(active));
        rows(row).tau_us = 1.0e6*tau;
        rows(row).arm = string(armNames{arm});
        rows(row).balance_sign_changes_per_ms = sum( ...
            abs(diff(activeSign)) > 0.5)/max(durationMs,eps);
        rows(row).anti_balancing_fraction = mean(drive(active) > 0.0);
        rows(row).mean_balance_drive_VA = mean(drive(active));
        rows(row).predicted_variance_delta_V2 = sum( ...
            2.0*drive.*dt/(double(moduleCount)*capacitance));
    end
end
replay = struct2table(rows);
end

function value = value_or_nan(time,index)
if isempty(index)
    value = NaN;
else
    value = time(index);
end
end
