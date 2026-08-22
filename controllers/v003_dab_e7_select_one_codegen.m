function [phiSelected,deltaSelected,peakPrimary,peakSecondary, ...
    pPrimary,pSecondary,basePeakPrimary,basePeakSecondary, ...
    basePprimary,basePsecondary,feasibleCount,substitution, ...
    unresolved,candidateCount,selectedPowerError] = ...
    v003_dab_e7_select_one_codegen(t,moduleIndex,iPrimary,iSecondary, ...
    vPrimary,vLv,phiActive,deltaActive,phiPlan,levelLimit, ...
    carrierOffsetSamples,primaryLimit,secondaryLimit)
%V003_DAB_E7_SELECT_ONE_CODEGEN TBE-companion joint EPS realization.

%#codegen
[boundaryPrimary,boundarySecondary,companionPrimary, ...
    companionSecondary,prefixPrimary,prefixSecondary,lastPrimaryState, ...
    lastSecondaryState] = ...
    v003_dab_eps_to_boundary_tbe_companion_codegen(t,moduleIndex,iPrimary, ...
    iSecondary,vPrimary,vLv,phiActive,deltaActive,carrierOffsetSamples);
base = zeros(1,12);
[base(1),base(2),base(3),base(4),base(5),base(6),base(7), ...
    base(8),base(9),base(10),base(11),base(12)] = ...
    v003_dab_eps_cycle_tbe_companion_codegen(boundaryPrimary, ...
    boundarySecondary,companionPrimary,companionSecondary,prefixPrimary, ...
    prefixSecondary,lastPrimaryState,lastSecondaryState,vPrimary,vLv, ...
    phiPlan,0.0);

basePeakPrimary = base(1);
basePeakSecondary = base(2);
basePprimary = base(3);
basePsecondary = base(4);
phiSelected = phiPlan;
deltaSelected = 0.0;
peakPrimary = basePeakPrimary;
peakSecondary = basePeakSecondary;
pPrimary = basePprimary;
pSecondary = basePsecondary;
feasibleCount = 0.0;
substitution = 0.0;
unresolved = 0.0;
candidateCount = 0.0;
selectedPowerError = 0.0;
baseViolation = base(5) > primaryLimit || base(6) > secondaryLimit;
if ~baseViolation
    return;
end

found = false;
bestPowerError = 1.0e30;
bestNormalizedPeak = 1.0e30;
bestPhiMovement = 1.0e30;
bestDeltaMovement = 1.0e30;
bestDelta = 1.0e30;
for phiCandidate = -round(levelLimit):round(levelLimit)
    for deltaCandidate = 0:2:24
        candidateCount = candidateCount+1.0;
        candidate = zeros(1,12);
        [candidate(1),candidate(2),candidate(3),candidate(4), ...
            candidate(5),candidate(6),candidate(7),candidate(8), ...
            candidate(9),candidate(10),candidate(11),candidate(12)] = ...
            v003_dab_eps_cycle_tbe_companion_codegen(boundaryPrimary, ...
            boundarySecondary,companionPrimary,companionSecondary, ...
            prefixPrimary,prefixSecondary,lastPrimaryState, ...
            lastSecondaryState,vPrimary,vLv, ...
            double(phiCandidate),double(deltaCandidate));
        feasible = candidate(5) <= primaryLimit && ...
            candidate(6) <= secondaryLimit;
        if ~feasible
            continue;
        end
        feasibleCount = feasibleCount+1.0;
        powerError = hypot(candidate(3)-basePprimary, ...
            candidate(4)-basePsecondary);
        normalizedPeak = max(candidate(5)/primaryLimit, ...
            candidate(6)/secondaryLimit);
        phiMovement = abs(double(phiCandidate)-phiPlan);
        deltaMovement = abs(double(deltaCandidate)-deltaActive);
        if ~found || key_better(powerError,normalizedPeak,phiMovement, ...
                deltaMovement,double(deltaCandidate),bestPowerError, ...
                bestNormalizedPeak,bestPhiMovement,bestDeltaMovement, ...
                bestDelta)
            found = true;
            phiSelected = double(phiCandidate);
            deltaSelected = double(deltaCandidate);
            peakPrimary = candidate(1);
            peakSecondary = candidate(2);
            pPrimary = candidate(3);
            pSecondary = candidate(4);
            bestPowerError = powerError;
            bestNormalizedPeak = normalizedPeak;
            bestPhiMovement = phiMovement;
            bestDeltaMovement = deltaMovement;
            bestDelta = double(deltaCandidate);
        end
    end
end
if found
    substitution = double(phiSelected ~= phiPlan || deltaSelected > 0.5);
    selectedPowerError = bestPowerError;
else
    unresolved = 1.0;
end
end

function better = key_better(powerError,normalizedPeak,phiMovement, ...
    deltaMovement,delta,bestPowerError,bestNormalizedPeak, ...
    bestPhiMovement,bestDeltaMovement,bestDelta)
left = [powerError normalizedPeak phiMovement deltaMovement delta];
right = [bestPowerError bestNormalizedPeak bestPhiMovement ...
    bestDeltaMovement bestDelta];
better = false;
for index = 1:5
    tolerance = 1.0e-12*max([1.0 abs(left(index)) abs(right(index))]);
    if left(index) < right(index)-tolerance
        better = true;
        return;
    elseif left(index) > right(index)+tolerance
        return;
    end
end
end
