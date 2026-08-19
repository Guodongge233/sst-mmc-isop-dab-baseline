function [candidates,detail] = ...
    v003_dab_s8_candidate_replay_core(snapshot,parameters)
%V003_DAB_S8_CANDIDATE_REPLAY_CORE One-step S8 replay on a saved snapshot.

[candidates,steadyDetail] = ...
    v003_dab_sps_candidate_replay_core(snapshot,parameters);
N = numel(snapshot.Vpri_V);
levelCurrent = steadyDetail.level_current;
phiQuantum = steadyDetail.phi_quantum_rad;
levelLimit = steadyDetail.level_limit;

steadyPri = zeros(3,N);
statePri = zeros(3,N);
fusedPri = zeros(3,N);
rmsPri = zeros(3,N);
steadySec = zeros(3,N);
stateSec = zeros(3,N);
fusedSec = zeros(3,N);
rmsSec = zeros(3,N);
predictionValid = false(3,N);
for module = 1:N
    for moveIndex = 1:3
        delta = move_delta(moveIndex);
        level = levelCurrent(module)+delta;
        if level >= 0.0 && level <= levelLimit
            [steadyPri(moveIndex,module),statePri(moveIndex,module), ...
                fusedPri(moveIndex,module),rmsPri(moveIndex,module), ...
                steadySec(moveIndex,module),stateSec(moveIndex,module), ...
                fusedSec(moveIndex,module),rmsSec(moveIndex,module)] = ...
                v003_dab_sps_state_current_predict( ...
                snapshot.time_s,module,N,snapshot.IdcL_A(module), ...
                snapshot.Isec_A(module),snapshot.Vpri_V(module), ...
                snapshot.Vlv_V,snapshot.phiActive_rad(module), ...
                level*phiQuantum,parameters.phaseSign, ...
                parameters.phiBias_rad,parameters.secondaryShift_cycles, ...
                parameters.nPriSec,parameters.nState,parameters.Lsigma_H, ...
                parameters.Lstate_H,parameters.Rstate_Ohm, ...
                parameters.fs_Hz,parameters.gateTimeStep_s);
            predictionValid(moveIndex,module) = true;
        end
    end
end

rowCount = height(candidates);
IpkState_A = nan(rowCount,1);
IpkFused_A = nan(rowCount,1);
IrmsState_A = nan(rowCount,1);
IsecPkState_A = nan(rowCount,1);
IsecPkFused_A = nan(rowCount,1);
IsecRmsState_A = nan(rowCount,1);
IpkStateMax_A = nan(rowCount,1);
IpkFusedMax_A = nan(rowCount,1);
IrmsStateMax_A = nan(rowCount,1);
IsecPkStateMax_A = nan(rowCount,1);
IsecPkFusedMax_A = nan(rowCount,1);
IsecRmsStateMax_A = nan(rowCount,1);
costPrimaryCenterS8 = inf(rowCount,1);
costSecondaryCenterS8 = inf(rowCount,1);
costHardOverS8 = inf(rowCount,1);
totalCostS8 = inf(rowCount,1);
currentFeasible = false(rowCount,1);
currentViolation = inf(rowCount,1);

bestInitialized = false;
bestFeasible = false;
bestViolation = inf;
bestCost = inf;
chosenRowS8 = 0;
steadySelectedPrimary = zeros(1,N);
steadySelectedSecondary = zeros(1,N);
s8SelectedSteadyPrimary = zeros(1,N);
s8SelectedStatePrimary = zeros(1,N);
s8SelectedFusedPrimary = zeros(1,N);
s8SelectedRmsPrimary = zeros(1,N);
s8SelectedSteadySecondary = zeros(1,N);
s8SelectedStateSecondary = zeros(1,N);
s8SelectedFusedSecondary = zeros(1,N);
s8SelectedRmsSecondary = zeros(1,N);
for row = 1:rowCount
    if ~candidates.valid(row)
        continue;
    end
    changedModule = candidates.module(row);
    moveIndexChanged = action_move_index(candidates.candidate_action(row));
    predictedSteadyPrimary = zeros(1,N);
    predictedStatePrimary = zeros(1,N);
    predictedFusedPrimary = zeros(1,N);
    predictedRmsPrimary = zeros(1,N);
    predictedSteadySecondary = zeros(1,N);
    predictedStateSecondary = zeros(1,N);
    predictedFusedSecondary = zeros(1,N);
    predictedRmsSecondary = zeros(1,N);
    rowValid = true;
    for module = 1:N
        moveIndex = 1;
        if module == changedModule
            moveIndex = moveIndexChanged;
        end
        rowValid = rowValid && predictionValid(moveIndex,module);
        predictedSteadyPrimary(module) = steadyPri(moveIndex,module);
        predictedStatePrimary(module) = statePri(moveIndex,module);
        predictedFusedPrimary(module) = fusedPri(moveIndex,module);
        predictedRmsPrimary(module) = rmsPri(moveIndex,module);
        predictedSteadySecondary(module) = steadySec(moveIndex,module);
        predictedStateSecondary(module) = stateSec(moveIndex,module);
        predictedFusedSecondary(module) = fusedSec(moveIndex,module);
        predictedRmsSecondary(module) = rmsSec(moveIndex,module);
    end
    if ~rowValid
        continue;
    end
    IpkStateMax_A(row) = max(predictedStatePrimary);
    IpkFusedMax_A(row) = max(predictedFusedPrimary);
    IrmsStateMax_A(row) = max(predictedRmsPrimary);
    IsecPkStateMax_A(row) = max(predictedStateSecondary);
    IsecPkFusedMax_A(row) = max(predictedFusedSecondary);
    IsecRmsStateMax_A(row) = max(predictedRmsSecondary);
    if changedModule > 0
        IpkState_A(row) = predictedStatePrimary(changedModule);
        IpkFused_A(row) = predictedFusedPrimary(changedModule);
        IrmsState_A(row) = predictedRmsPrimary(changedModule);
        IsecPkState_A(row) = predictedStateSecondary(changedModule);
        IsecPkFused_A(row) = predictedFusedSecondary(changedModule);
        IsecRmsState_A(row) = predictedRmsSecondary(changedModule);
    end
    if candidates.chosen(row)
        steadySelectedPrimary = predictedSteadyPrimary;
        steadySelectedSecondary = predictedSteadySecondary;
    end

    primaryCenterMetric = mean((predictedFusedPrimary/ ...
        parameters.primaryCenter_A).^2);
    secondaryCenterMetric = mean((predictedFusedSecondary/ ...
        parameters.secondaryCenter_A).^2);
    primaryOver = max(max((predictedFusedPrimary- ...
        parameters.primaryCenter_A)/parameters.primaryOverScale_A,0.0));
    secondaryOver = max(max((predictedFusedSecondary- ...
        parameters.secondaryCenter_A)/parameters.secondaryOverScale_A,0.0));
    costPrimaryCenterS8(row) = 0.02*primaryCenterMetric;
    costSecondaryCenterS8(row) = 0.02*secondaryCenterMetric;
    costHardOverS8(row) = 80.0*(primaryOver^2+secondaryOver^2);
    totalCostS8(row) = candidates.total_cost(row)- ...
        candidates.cost_primary_center(row)- ...
        candidates.cost_secondary_center(row)- ...
        candidates.cost_hard_over(row)+costPrimaryCenterS8(row)+ ...
        costSecondaryCenterS8(row)+costHardOverS8(row);
    currentFeasible(row) = IpkFusedMax_A(row) <= ...
        parameters.primaryFeasibleLimit_A && ...
        IsecPkFusedMax_A(row) <= parameters.secondaryFeasibleLimit_A;
    currentViolation(row) = max(max( ...
        (IpkFusedMax_A(row)-parameters.primaryFeasibleLimit_A)/ ...
        parameters.primaryFeasibleLimit_A,0.0),max( ...
        (IsecPkFusedMax_A(row)-parameters.secondaryFeasibleLimit_A)/ ...
        parameters.secondaryFeasibleLimit_A,0.0));
    if v003_dab_feasible_first_better(currentFeasible(row), ...
            currentViolation(row),totalCostS8(row),bestInitialized, ...
            bestFeasible,bestViolation,bestCost)
        chosenRowS8 = row;
        bestInitialized = true;
        bestFeasible = currentFeasible(row);
        bestViolation = currentViolation(row);
        bestCost = totalCostS8(row);
        s8SelectedSteadyPrimary = predictedSteadyPrimary;
        s8SelectedStatePrimary = predictedStatePrimary;
        s8SelectedFusedPrimary = predictedFusedPrimary;
        s8SelectedRmsPrimary = predictedRmsPrimary;
        s8SelectedSteadySecondary = predictedSteadySecondary;
        s8SelectedStateSecondary = predictedStateSecondary;
        s8SelectedFusedSecondary = predictedFusedSecondary;
        s8SelectedRmsSecondary = predictedRmsSecondary;
    end
end

candidates.Properties.VariableNames{'chosen'} = 'chosen_steady';
chosenS8 = false(rowCount,1);
chosenS8(chosenRowS8) = true;
candidates.Ipk_state_A = IpkState_A;
candidates.Ipk_fused_A = IpkFused_A;
candidates.Irms_state_A = IrmsState_A;
candidates.Isec_pk_state_A = IsecPkState_A;
candidates.Isec_pk_fused_A = IsecPkFused_A;
candidates.Isec_rms_state_A = IsecRmsState_A;
candidates.Ipk_state_max_A = IpkStateMax_A;
candidates.Ipk_fused_max_A = IpkFusedMax_A;
candidates.Irms_state_max_A = IrmsStateMax_A;
candidates.Isec_pk_state_max_A = IsecPkStateMax_A;
candidates.Isec_pk_fused_max_A = IsecPkFusedMax_A;
candidates.Isec_rms_state_max_A = IsecRmsStateMax_A;
candidates.current_feasible = currentFeasible;
candidates.current_violation = currentViolation;
candidates.cost_primary_center_s8 = costPrimaryCenterS8;
candidates.cost_secondary_center_s8 = costSecondaryCenterS8;
candidates.cost_hard_over_s8 = costHardOverS8;
candidates.total_cost_s8 = totalCostS8;
candidates.chosen_s8 = chosenS8;

detail = steadyDetail;
detail.steady_chosen_row = find(candidates.chosen_steady,1);
detail.s8_chosen_row = chosenRowS8;
detail.s8_phi_selected_rad = candidate_phi_vector( ...
    candidates(chosenRowS8,:),levelCurrent,phiQuantum);
detail.s8_chosen_cost = bestCost;
detail.s8_chosen_feasible = bestFeasible;
detail.s8_chosen_violation = bestViolation;
detail.steady_selected_primary_A = steadySelectedPrimary;
detail.steady_selected_secondary_A = steadySelectedSecondary;
detail.s8_selected_steady_primary_A = s8SelectedSteadyPrimary;
detail.s8_selected_state_primary_A = s8SelectedStatePrimary;
detail.s8_selected_fused_primary_A = s8SelectedFusedPrimary;
detail.s8_selected_rms_primary_A = s8SelectedRmsPrimary;
detail.s8_selected_steady_secondary_A = s8SelectedSteadySecondary;
detail.s8_selected_state_secondary_A = s8SelectedStateSecondary;
detail.s8_selected_fused_secondary_A = s8SelectedFusedSecondary;
detail.s8_selected_rms_secondary_A = s8SelectedRmsSecondary;
detail.option_steady_primary_A = steadyPri;
detail.option_state_primary_A = statePri;
detail.option_fused_primary_A = fusedPri;
detail.option_rms_primary_A = rmsPri;
detail.option_steady_secondary_A = steadySec;
detail.option_state_secondary_A = stateSec;
detail.option_fused_secondary_A = fusedSec;
detail.option_rms_secondary_A = rmsSec;
end

function delta = move_delta(moveIndex)
if moveIndex == 2
    delta = 1.0;
elseif moveIndex == 3
    delta = -1.0;
else
    delta = 0.0;
end
end

function moveIndex = action_move_index(action)
if action == "increase"
    moveIndex = 2;
elseif action == "decrease"
    moveIndex = 3;
else
    moveIndex = 1;
end
end

function phi = candidate_phi_vector(row,levelCurrent,phiQuantum)
level = levelCurrent;
module = row.module;
if module > 0
    level(module) = row.candidate_level;
end
phi = level*phiQuantum;
end
