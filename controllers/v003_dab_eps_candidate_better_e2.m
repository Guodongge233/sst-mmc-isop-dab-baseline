function better = v003_dab_eps_candidate_better_e2( ...
    candidateFeasible,candidateCost,candidateRecoveryResidual, ...
    bestInitialized,bestFeasible,bestCost,bestRecoveryResidual)
%V003_DAB_EPS_CANDIDATE_BETTER_E2 Local feasibility and recovery ordering.
% A candidate changes one module, so feasibility is evaluated for that
% module. If the held prefix makes every candidate infeasible, the same
% physical trajectory target degrades continuously to future-current and
% terminal-current contraction plus planned-power tracking.

%#codegen
if bestInitialized < 0.5
    better = true;
elseif candidateFeasible > bestFeasible+0.5
    better = true;
elseif candidateFeasible+0.5 < bestFeasible
    better = false;
elseif candidateFeasible > 0.5
    better = candidateCost < bestCost-1.0e-12;
elseif candidateRecoveryResidual < bestRecoveryResidual-1.0e-12
    better = true;
elseif candidateRecoveryResidual > bestRecoveryResidual+1.0e-12
    better = false;
else
    better = candidateCost < bestCost-1.0e-12;
end
end
