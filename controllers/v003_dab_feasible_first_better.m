function better = v003_dab_feasible_first_better( ...
    candidateFeasible,candidateViolation,candidateCost,bestInitialized, ...
    bestFeasible,bestViolation,bestCost)
%V003_DAB_FEASIBLE_FIRST_BETTER Lexicographic current-safe candidate order.

if bestInitialized < 0.5
    better = true;
elseif candidateFeasible > 0.5 && bestFeasible < 0.5
    better = true;
elseif candidateFeasible < 0.5 && bestFeasible > 0.5
    better = false;
elseif candidateFeasible > 0.5
    better = candidateCost < bestCost;
elseif candidateViolation < bestViolation
    better = true;
elseif candidateViolation > bestViolation
    better = false;
else
    better = candidateCost < bestCost;
end
end
