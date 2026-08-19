function better = v003_dab_eps_candidate_better( ...
    candidateFeasible,candidateCost,candidateFallbackResidual, ...
    bestInitialized,bestFeasible,bestCost,bestFallbackResidual)
%V003_DAB_EPS_CANDIDATE_BETTER Feasible-first physical EPS ordering.
% Feasible candidates retain the original physical objective.  If every
% candidate violates a current boundary, the normalized current and power
% residuals degrade continuously; no arbitrary large penalty is inserted.

%#codegen
if bestInitialized < 0.5
    better = true;
elseif candidateFeasible > bestFeasible+0.5
    better = true;
elseif candidateFeasible+0.5 < bestFeasible
    better = false;
elseif candidateFeasible > 0.5
    better = candidateCost < bestCost-1.0e-12;
elseif candidateFallbackResidual < bestFallbackResidual-1.0e-12
    better = true;
elseif candidateFallbackResidual > bestFallbackResidual+1.0e-12
    better = false;
else
    better = candidateCost < bestCost-1.0e-12;
end
end
