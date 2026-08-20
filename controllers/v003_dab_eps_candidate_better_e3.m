function better = v003_dab_eps_candidate_better_e3( ...
    candidateFullFeasible,candidateCost,candidatePlanViolation, ...
    candidateRecoveryResidual,bestInitialized,bestFullFeasible, ...
    bestCost,bestPlanViolation,bestRecoveryResidual)
%V003_DAB_EPS_CANDIDATE_BETTER_E3 Candidate-specific full-plan ordering.
% A feasible 24-module post-action plan is ordered by the unchanged E2
% cost. If no candidate is fully feasible, ordering degrades continuously
% to controllable future-plan violation, then terminal/SPS recovery, then
% the unchanged cost.

%#codegen
if bestInitialized < 0.5
    better = true;
elseif candidateFullFeasible > bestFullFeasible+0.5
    better = true;
elseif candidateFullFeasible+0.5 < bestFullFeasible
    better = false;
elseif candidateFullFeasible > 0.5
    better = candidateCost < bestCost-1.0e-12;
elseif candidatePlanViolation < bestPlanViolation-1.0e-12
    better = true;
elseif candidatePlanViolation > bestPlanViolation+1.0e-12
    better = false;
elseif candidateRecoveryResidual < bestRecoveryResidual-1.0e-12
    better = true;
elseif candidateRecoveryResidual > bestRecoveryResidual+1.0e-12
    better = false;
else
    better = candidateCost < bestCost-1.0e-12;
end
end
