function replay = analyze_v003_boundary_module_replay(repoRoot,caseId)
%ANALYZE_V003_BOUNDARY_MODULE_REPLAY Replay bounded module-role rotation.
% The recorded FCS insertion-count trajectory is preserved. Only the module
% identities used for rapid count reversals are changed, so this isolates
% capacitor balancing from line/common-current control.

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
assert(isfile(resultFile),'V003:BoundaryReplay:MissingResult', ...
    'Missing result: %s',resultFile);
loaded = load(resultFile,'data');
data = loaded.data;

armNames = {'AP','AL','BP','BL','CP','CL'};
stateDbgColumns = [145 149 153 157 161 165];
moduleCount = 22;
capacitance = 1.8e-3;
newStateFraction = 0.70;
dwellSet = [10 25 50 100]*1.0e-6;
t = data.tVcap;
dt = diff(t);
startIndex = find(t >= 0.50e-3,1,'first');
[tDbg,dbgIndex] = unique(data.t,'last');
dbg = data.dbg(dbgIndex,:);
[tArm,armIndex] = unique(data.tArm,'last');
armCurrent = data.arm(armIndex,:);
rows = repmat(struct(),6*numel(dwellSet),1);
row = 0;

for arm = 1:6
    columns = (arm-1)*moduleCount+(1:moduleCount);
    measuredVoltage = data.vcap(:,columns);
    packed = interp1(tDbg,dbg(:,stateDbgColumns(arm)), ...
        t,'previous','extrap');
    packed = uint32(max(round(packed),0));
    recordedState = false(numel(t),moduleCount);
    for module = 1:moduleCount
        recordedState(:,module) = bitget(packed,module) > 0;
    end
    countTarget = sum(recordedState,2);
    current = interp1(tArm,armCurrent(:,arm),t,'linear','extrap');
    recordedTransitionCount = sum(xor(recordedState(startIndex+1:end,:), ...
        recordedState(startIndex:end-1,:)),1);

    for dwell = dwellSet
        row = row+1;
        voltage = measuredVoltage(startIndex,:);
        state = double(recordedState(startIndex,:));
        boundaryModule = zeros(1,moduleCount,'int32');
        transitionCount = zeros(1,moduleCount);
        lastBoundaryRefresh = t(startIndex);
        lastSameCountSwap = t(startIndex);
        maximumStd = std(voltage);
        maximumHamming = 0.0;
        sameCountSwapCount = 0.0;
        countStepCount = 0.0;
        voltageMinimum = min(voltage);
        voltageMaximum = max(voltage);
        for sample = startIndex+1:numel(t)
            if t(sample)-lastBoundaryRefresh >= dwell-1.0e-12
                boundaryModule(:) = int32(0);
                lastBoundaryRefresh = t(sample);
            end
            previousState = state;
            previousCount = round(sum(previousState));
            targetCount = round(countTarget(sample));
            assert(abs(targetCount-previousCount) <= 1, ...
                'V003:BoundaryReplay:CountTrajectoryChanged', ...
                ['Recorded insertion-count trajectory is not executable by ' ...
                'one module per sample at t = %.9g s.'],t(sample));
            iPredicted = 2.5*current(sample)-1.5*current(sample-1);
            if targetCount > previousCount
                boundary = min(previousCount+1,moduleCount);
                module = double(boundaryModule(boundary));
                if module < 1 || previousState(module) > 0.5
                    module = best_bypassed_module( ...
                        voltage,previousState,iPredicted,moduleCount);
                    boundaryModule(boundary) = int32(module);
                end
                state(module) = 1.0;
                countStepCount = countStepCount+1.0;
                lastSameCountSwap = t(sample);
            elseif targetCount < previousCount
                boundary = min(max(previousCount,1),moduleCount);
                module = double(boundaryModule(boundary));
                if module < 1 || previousState(module) < 0.5
                    module = worst_inserted_module( ...
                        voltage,previousState,iPredicted,moduleCount);
                    boundaryModule(boundary) = int32(module);
                end
                state(module) = 0.0;
                countStepCount = countStepCount+1.0;
                lastSameCountSwap = t(sample);
            elseif t(sample)-lastSameCountSwap >= dwell-1.0e-12
                [~,stateCandidate,~,~,swapApplied] = ...
                    v003_bounded_arm_state_candidates( ...
                    voltage,iPredicted,current(sample),state,moduleCount);
                if swapApplied >= 0.5
                    state = stateCandidate;
                    sameCountSwapCount = sameCountSwapCount+1.0;
                    boundaryModule(:) = int32(0);
                    lastBoundaryRefresh = t(sample);
                    lastSameCountSwap = t(sample);
                end
            end
            hamming = sum(abs(state-previousState));
            maximumHamming = max(maximumHamming,hamming);
            transitionCount = transitionCount+abs(state-previousState);
            effectiveState = (1.0-newStateFraction)*previousState+ ...
                newStateFraction*state;
            intervalCurrent = 0.5*(current(sample-1)+current(sample));
            voltage = voltage+dt(sample-1)*intervalCurrent/ ...
                capacitance*effectiveState;
            maximumStd = max(maximumStd,std(voltage));
            voltageMinimum = min(voltageMinimum,min(voltage));
            voltageMaximum = max(voltageMaximum,max(voltage));
        end
        rows(row).arm = string(armNames{arm});
        rows(row).boundary_refresh_us = 1.0e6*dwell;
        rows(row).new_state_fraction = newStateFraction;
        rows(row).count_step_count = countStepCount;
        rows(row).same_count_swap_count = sameCountSwapCount;
        rows(row).state_hamming_max = maximumHamming;
        rows(row).total_module_transitions = sum(transitionCount);
        rows(row).max_module_transitions = max(transitionCount);
        rows(row).std_module_transitions = std(transitionCount);
        rows(row).transition_max_to_mean_ratio = max(transitionCount)/ ...
            max(mean(transitionCount),1.0);
        rows(row).recorded_total_module_transitions = ...
            sum(recordedTransitionCount);
        rows(row).recorded_max_module_transitions = ...
            max(recordedTransitionCount);
        rows(row).recorded_transition_max_to_mean_ratio = ...
            max(recordedTransitionCount)/max(mean(recordedTransitionCount),1.0);
        rows(row).predicted_final_min_V = min(voltage);
        rows(row).predicted_final_max_V = max(voltage);
        rows(row).predicted_final_std_V = std(voltage);
        rows(row).predicted_max_std_V = maximumStd;
        rows(row).predicted_global_min_V = voltageMinimum;
        rows(row).predicted_global_max_V = voltageMaximum;
        rows(row).measured_final_min_V = min(measuredVoltage(end,:));
        rows(row).measured_final_max_V = max(measuredVoltage(end,:));
        rows(row).measured_final_std_V = std(measuredVoltage(end,:));
    end
end
replay = struct2table(rows);

outDir = fullfile(repoRoot,'results','repaired_v003', ...
    ['no_mvdc_' caseTag '_rootcause']);
if ~exist(outDir,'dir')
    mkdir(outDir);
end
csvFile = fullfile(outDir,[caseTag '_boundary_module_replay.csv']);
writetable(replay,csvFile);
summary = groupsummary(replay,'boundary_refresh_us','mean', ...
    {'transition_max_to_mean_ratio','predicted_max_std_V', ...
    'predicted_final_std_V'});
figureHandle = figure('Color','w','Position',[140 100 1200 480]);
tiledlayout(1,2,'TileSpacing','compact','Padding','compact');
nexttile;
plot(summary.boundary_refresh_us, ...
    summary.mean_transition_max_to_mean_ratio,'o-','LineWidth',1.2);
grid on; xlabel('Boundary-role refresh (us)');
ylabel('Maximum / mean transitions');
title('Module switching concentration');
nexttile;
plot(summary.boundary_refresh_us,summary.mean_predicted_max_std_V, ...
    'o-','LineWidth',1.2); hold on;
plot(summary.boundary_refresh_us,summary.mean_predicted_final_std_V, ...
    's-','LineWidth',1.2);
grid on; xlabel('Boundary-role refresh (us)'); ylabel('Voltage std (V)');
title('Reduced capacitor-model replay');
legend('maximum','final','Location','best');
plotFile = fullfile(outDir,[caseTag '_boundary_module_replay.png']);
exportgraphics(figureHandle,plotFile,'Resolution',180);
close(figureHandle);

disp(summary);
fprintf('Replay: %s\n',csvFile);
fprintf('Plot: %s\n',plotFile);
end

function module = best_bypassed_module(voltage,state,current,moduleCount)
if current >= 0.0
    score = voltage;
else
    score = -voltage;
end
[~,priority] = sort(score,'ascend');
module = 1;
for rank = 1:moduleCount
    candidate = priority(rank);
    if state(candidate) < 0.5
        module = candidate;
        return;
    end
end
end

function module = worst_inserted_module(voltage,state,current,moduleCount)
if current >= 0.0
    score = voltage;
else
    score = -voltage;
end
[~,priority] = sort(score,'descend');
module = 1;
for rank = 1:moduleCount
    candidate = priority(rank);
    if state(candidate) >= 0.5
        module = candidate;
        return;
    end
end
end
