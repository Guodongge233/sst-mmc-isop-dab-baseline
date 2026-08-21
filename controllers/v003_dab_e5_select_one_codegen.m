function [phiSelected,deltaSelected,peakPrimary,peakSecondary, ...
    pPrimary,pSecondary,basePeakPrimary,basePeakSecondary, ...
    basePprimary,basePsecondary,feasibleCount,substitution, ...
    unresolved,candidateCount,selectedPowerError] = ...
    v003_dab_e5_select_one_codegen(t,moduleIndex,iPrimary,iSecondary, ...
    vPrimary,vLv,phiActive,deltaActive,phiPlan,levelLimit, ...
    carrierOffsetSamples,primaryLimit,secondaryLimit)
%V003_DAB_E5_SELECT_ONE_CODEGEN Joint EPS realization of one SPS target.

%#codegen
[boundaryPrimary,boundarySecondary,prefixPrimary,prefixSecondary] = ...
    v003_dab_eps_to_boundary_n_codegen(t,moduleIndex,iPrimary, ...
    iSecondary,vPrimary,vLv,phiActive,deltaActive,carrierOffsetSamples);
[basePeakPrimary,basePeakSecondary,~,~,baseFuturePrimary, ...
    baseFutureSecondary,baseTerminalPrimary,baseTerminalSecondary] = ...
    v003_dab_eps_cycle_e2_codegen(boundaryPrimary,boundarySecondary, ...
    prefixPrimary,prefixSecondary,vPrimary,vLv,phiPlan,0.0);
[basePprimary,basePsecondary] = ...
    v003_dab_eps_periodic_power_e5_codegen(boundaryPrimary, ...
    boundarySecondary,baseTerminalPrimary,baseTerminalSecondary, ...
    vPrimary,vLv,phiPlan,0.0);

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
baseViolation = baseFuturePrimary > primaryLimit || ...
    baseFutureSecondary > secondaryLimit;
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
        [candidatePeakPrimary,candidatePeakSecondary,~,~, ...
            candidateFuturePrimary,candidateFutureSecondary, ...
            candidateTerminalPrimary,candidateTerminalSecondary] = ...
            v003_dab_eps_cycle_e2_codegen(boundaryPrimary, ...
            boundarySecondary,prefixPrimary,prefixSecondary,vPrimary, ...
            vLv,double(phiCandidate),double(deltaCandidate));
        feasible = candidateFuturePrimary <= primaryLimit && ...
            candidateFutureSecondary <= secondaryLimit;
        if ~feasible
            continue;
        end
        feasibleCount = feasibleCount+1.0;
        [candidatePprimary,candidatePsecondary] = ...
            v003_dab_eps_periodic_power_e5_codegen(boundaryPrimary, ...
            boundarySecondary,candidateTerminalPrimary, ...
            candidateTerminalSecondary,vPrimary,vLv, ...
            double(phiCandidate),double(deltaCandidate));
        powerError = hypot(candidatePprimary-basePprimary, ...
            candidatePsecondary-basePsecondary);
        normalizedPeak = max(candidateFuturePrimary/primaryLimit, ...
            candidateFutureSecondary/secondaryLimit);
        phiMovement = abs(double(phiCandidate)-phiPlan);
        deltaMovement = abs(double(deltaCandidate)-deltaActive);
        if ~found || key_better(powerError,normalizedPeak,phiMovement, ...
                deltaMovement,double(deltaCandidate),bestPowerError, ...
                bestNormalizedPeak,bestPhiMovement,bestDeltaMovement, ...
                bestDelta)
            found = true;
            phiSelected = double(phiCandidate);
            deltaSelected = double(deltaCandidate);
            peakPrimary = candidatePeakPrimary;
            peakSecondary = candidatePeakSecondary;
            pPrimary = candidatePprimary;
            pSecondary = candidatePsecondary;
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
