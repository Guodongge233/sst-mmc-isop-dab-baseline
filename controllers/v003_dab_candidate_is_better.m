function better = v003_dab_candidate_is_better( ...
    currentHard,currentAggregate,vpriHard,vpriAggregate,currentRecovery, ...
    cost,currentHardBest,currentAggregateBest,vpriHardBest, ...
    vpriAggregateBest,currentRecoveryBest,costBest)
%V003_DAB_CANDIDATE_IS_BETTER Lexicographic physical-safety ordering.
%#codegen

candidate = [currentHard currentAggregate vpriHard vpriAggregate ...
    currentRecovery cost];
best = [currentHardBest currentAggregateBest vpriHardBest ...
    vpriAggregateBest currentRecoveryBest costBest];
better = false;
for k = 1:6
    tolerance = 1.0e-9*max([1.0,abs(candidate(k)),abs(best(k))]);
    if candidate(k) < best(k)-tolerance
        better = true;
        return;
    elseif candidate(k) > best(k)+tolerance
        return;
    end
end
end
