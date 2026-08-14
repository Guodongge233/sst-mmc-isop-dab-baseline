function [replay,summary] = ...
    analyze_v003_transition_debt_replay(repoRoot,caseId)
%ANALYZE_V003_TRANSITION_DEBT_REPLAY Replay identified switching loss.

if nargin < 1 || strlength(string(repoRoot)) == 0
    repoRoot = fileparts(fileparts(mfilename('fullpath')));
end
if nargin < 2 || strlength(string(caseId)) == 0
    caseId = 'E18_no_mvdc_boundary_cache_startup_12ms';
end
caseId = char(string(caseId));
caseTag = lower(regexp(caseId,'^[A-Za-z0-9]+','match','once'));
resultFile = fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '.mat']);
rootcauseDir = fullfile(repoRoot,'results','repaired_v003', ...
    ['no_mvdc_' caseTag '_rootcause']);
residualFile = fullfile(rootcauseDir, ...
    [caseTag '_fbsm_module_residual.csv']);
assert(isfile(resultFile),'V003:TransitionDebt:MissingResult', ...
    'Missing result: %s',resultFile);
assert(isfile(residualFile),'V003:TransitionDebt:MissingResidual', ...
    'Missing residual identification: %s',residualFile);

loaded = load(resultFile,'data');
data = loaded.data;
residual = readtable(residualFile);
armNames = {'AP','AL','BP','BL','CP','CL'};
stateDbgColumns = [145 149 153 157 161 165];
moduleCount = 22;
capacitance = 1.8e-3;
debtScales = [0 0.5 1.0 1.5 2.0];
refreshSet = [2 5 10 20]*1.0e-6;
t = data.tVcap;
dt = diff(t);
startIndex = find(t >= 0.50e-3,1,'first');
[tDbg,dbgIndex] = unique(data.t,'last');
dbg = data.dbg(dbgIndex,:);
[tArm,armIndex] = unique(data.tArm,'last');
armCurrent = data.arm(armIndex,:);
rows = repmat(struct(),6*numel(debtScales)*numel(refreshSet),1);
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
    armMask = strcmp(residual.arm,armNames{arm});
    x = residual.gate_transition_count(armMask);
    y = residual.integrated_residual_V(armMask);
    xCentered = x-mean(x);
    yCentered = y-mean(y);
    transitionBeta = (xCentered'*yCentered)/(xCentered'*xCentered);

    for refresh = refreshSet
        for debtScale = debtScales
            row = row+1;
            voltage = measuredVoltage(startIndex,:);
            state = double(recordedState(startIndex,:));
            boundaryModule = zeros(1,moduleCount,'int32');
            transitionDebt = zeros(1,moduleCount);
            lastBoundaryRefresh = t(startIndex);
            lastSameCountSwap = t(startIndex);
            maximumStd = std(voltage);
            maximumHamming = 0.0;
            sameCountSwapCount = 0.0;
            countStepCount = 0.0;
            for sample = startIndex+1:numel(t)
                if t(sample)-lastBoundaryRefresh >= refresh-1.0e-12
                    boundaryModule(:) = int32(0);
                    lastBoundaryRefresh = t(sample);
                end
                previousState = state;
                previousCount = round(sum(previousState));
                targetCount = round(countTarget(sample));
                assert(abs(targetCount-previousCount) <= 1, ...
                    'V003:TransitionDebt:CountTrajectoryChanged', ...
                    'Non-executable count step at t = %.9g s.',t(sample));
                iPredicted = 2.5*current(sample)-1.5*current(sample-1);
                debtPenalty = debtScale*abs(transitionBeta);
                if targetCount > previousCount
                    boundary = min(previousCount+1,moduleCount);
                    module = double(boundaryModule(boundary));
                    if module < 1 || previousState(module) > 0.5
                        module = best_bypassed_module(voltage,previousState, ...
                            iPredicted,transitionDebt,debtPenalty,moduleCount);
                        boundaryModule(boundary) = int32(module);
                    end
                    state(module) = 1.0;
                    countStepCount = countStepCount+1.0;
                    lastSameCountSwap = t(sample);
                elseif targetCount < previousCount
                    boundary = min(max(previousCount,1),moduleCount);
                    module = double(boundaryModule(boundary));
                    if module < 1 || previousState(module) < 0.5
                        module = worst_inserted_module(voltage,previousState, ...
                            iPredicted,transitionDebt,debtPenalty,moduleCount);
                        boundaryModule(boundary) = int32(module);
                    end
                    state(module) = 0.0;
                    countStepCount = countStepCount+1.0;
                    lastSameCountSwap = t(sample);
                elseif t(sample)-lastSameCountSwap >= refresh-1.0e-12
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
                transition = abs(state-previousState);
                hamming = sum(transition);
                maximumHamming = max(maximumHamming,hamming);
                transitionDebt = transitionDebt+transition;
                intervalCurrent = 0.5*(current(sample-1)+current(sample));
                voltage = voltage+dt(sample-1)*intervalCurrent/ ...
                    capacitance*state+transitionBeta*transition;
                maximumStd = max(maximumStd,std(voltage));
            end

            rows(row).arm = string(armNames{arm});
            rows(row).boundary_refresh_us = 1.0e6*refresh;
            rows(row).transition_beta_V_per_transition = transitionBeta;
            rows(row).debt_scale = debtScale;
            rows(row).debt_penalty_V_per_transition = ...
                debtScale*abs(transitionBeta);
            rows(row).count_step_count = countStepCount;
            rows(row).same_count_swap_count = sameCountSwapCount;
            rows(row).state_hamming_max = maximumHamming;
            rows(row).total_module_transitions = sum(transitionDebt);
            rows(row).max_module_transitions = max(transitionDebt);
            rows(row).transition_max_to_mean_ratio = ...
                max(transitionDebt)/max(mean(transitionDebt),1.0);
            rows(row).predicted_final_min_V = min(voltage);
            rows(row).predicted_final_max_V = max(voltage);
            rows(row).predicted_final_std_V = std(voltage);
            rows(row).predicted_max_std_V = maximumStd;
            rows(row).measured_final_min_V = min(measuredVoltage(end,:));
            rows(row).measured_final_max_V = max(measuredVoltage(end,:));
            rows(row).measured_final_std_V = std(measuredVoltage(end,:));
        end
    end
end

replay = struct2table(rows);
summaryRows = repmat(struct(),numel(refreshSet)*numel(debtScales),1);
summaryRow = 0;
for refresh = refreshSet
    for debtScale = debtScales
        summaryRow = summaryRow+1;
        mask = abs(replay.boundary_refresh_us-1.0e6*refresh) < 1.0e-9 & ...
            abs(replay.debt_scale-debtScale) < 1.0e-12;
        summaryRows(summaryRow).boundary_refresh_us = 1.0e6*refresh;
        summaryRows(summaryRow).debt_scale = debtScale;
        summaryRows(summaryRow).mean_predicted_final_std_V = ...
            mean(replay.predicted_final_std_V(mask));
        summaryRows(summaryRow).worst_predicted_final_std_V = ...
            max(replay.predicted_final_std_V(mask));
        summaryRows(summaryRow).worst_predicted_max_std_V = ...
            max(replay.predicted_max_std_V(mask));
        summaryRows(summaryRow).mean_transition_max_to_mean_ratio = ...
            mean(replay.transition_max_to_mean_ratio(mask));
        summaryRows(summaryRow).worst_transition_max_to_mean_ratio = ...
            max(replay.transition_max_to_mean_ratio(mask));
    end
end
summary = struct2table(summaryRows);
writetable(replay,fullfile(rootcauseDir, ...
    [caseTag '_transition_debt_replay.csv']));
writetable(summary,fullfile(rootcauseDir, ...
    [caseTag '_transition_debt_summary.csv']));

stdGrid = reshape(summary.worst_predicted_final_std_V, ...
    numel(debtScales),numel(refreshSet))';
ratioGrid = reshape(summary.worst_transition_max_to_mean_ratio, ...
    numel(debtScales),numel(refreshSet))';
figureHandle = figure('Color','w','Position',[120 100 1120 440]);
tiledlayout(1,2,'TileSpacing','compact','Padding','compact');
nexttile;
imagesc(debtScales,1.0e6*refreshSet,stdGrid); axis xy; colorbar;
xlabel('Identified-loss compensation scale');
ylabel('Boundary refresh (us)'); title('Worst final module std (V)');
nexttile;
imagesc(debtScales,1.0e6*refreshSet,ratioGrid); axis xy; colorbar;
xlabel('Identified-loss compensation scale');
ylabel('Boundary refresh (us)'); title('Worst transition concentration');
exportgraphics(figureHandle,fullfile(rootcauseDir, ...
    [caseTag '_transition_debt_replay.png']),'Resolution',180);
close(figureHandle);
disp(summary);
end

function module = best_bypassed_module( ...
    voltage,state,current,transitionDebt,debtPenalty,moduleCount)
if current >= 0.0
    score = voltage+debtPenalty*transitionDebt;
else
    score = -voltage+debtPenalty*transitionDebt;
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

function module = worst_inserted_module( ...
    voltage,state,current,transitionDebt,debtPenalty,moduleCount)
if current >= 0.0
    score = voltage+debtPenalty*transitionDebt;
else
    score = -voltage+debtPenalty*transitionDebt;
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
