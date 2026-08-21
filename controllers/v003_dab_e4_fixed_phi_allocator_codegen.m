function [deltaSelectedLevel,iPeakPrimarySelected, ...
    iPeakSecondarySelected,pPrimarySelected,pSecondarySelected, ...
    basePeakPrimary,basePeakSecondary,basePrimaryPower, ...
    baseSecondaryPower,baseViolation,feasibleCount,unresolved] = ...
    v003_dab_e4_fixed_phi_allocator_codegen(t,moduleIndex, ...
    iPrimaryMeasured,iSecondaryMeasured,vPrimaryMeasured,vLvMeasured, ...
    phiActiveLevel,deltaActiveLevel,phiPlanLevel,phaseSign, ...
    secondaryShift,phiBias,fs)
%V003_DAB_E4_FIXED_PHI_ALLOCATOR_CODEGEN Replace only unsafe SPS waveforms.
% The outer production SPS phase plan is immutable here. If its coupled
% two-state prediction is safe, delta is exactly zero. If it is unsafe,
% feasible symmetric EPS deltas are ranked lexicographically by deviation
% from the SPS primary/secondary power trajectory, normalized current peak,
% waveform movement, and delta level. With no feasible delta, the original
% SPS waveform is retained and the unresolved condition is reported.

%#codegen
sampleCount = 50.0;
dt = 1.0e-6;
phiQuantum = 2.0*pi*fs*dt;
secondaryOffset = round(secondaryShift*sampleCount);
phiActiveElectrical = round((phiBias+phaseSign*phiActiveLevel* ...
    phiQuantum)/phiQuantum)-secondaryOffset;
phiPlanElectrical = round((phiBias+phaseSign*phiPlanLevel* ...
    phiQuantum)/phiQuantum)-secondaryOffset;
primaryLimit = 1.20*sqrt(2.0)*140.0e3/833.0;
secondaryLimit = 1.20*sqrt(2.0)*140.0e3/800.0;

[boundaryPrimary,boundarySecondaryRef,prefixPeakPrimary, ...
    prefixPeakSecondary] = v003_dab_eps_to_boundary_codegen( ...
    t,moduleIndex,iPrimaryMeasured,iSecondaryMeasured,vPrimaryMeasured, ...
    vLvMeasured,phiActiveElectrical,deltaActiveLevel);
[basePeakPrimary,basePeakSecondary,basePrimaryPower, ...
    baseSecondaryPower] = v003_dab_eps_cycle_e2_codegen( ...
    boundaryPrimary,boundarySecondaryRef,prefixPeakPrimary, ...
    prefixPeakSecondary,vPrimaryMeasured,vLvMeasured, ...
    phiPlanElectrical,0.0);

deltaSelectedLevel = 0.0;
iPeakPrimarySelected = basePeakPrimary;
iPeakSecondarySelected = basePeakSecondary;
pPrimarySelected = basePrimaryPower;
pSecondarySelected = baseSecondaryPower;
baseViolation = double(basePeakPrimary > primaryLimit || ...
    basePeakSecondary > secondaryLimit);
feasibleCount = 0.0;
unresolved = 0.0;
if baseViolation < 0.5
    return;
end

bestPowerError = 0.0;
bestNormalizedPeak = 0.0;
bestMovement = 0.0;
bestDelta = 0.0;
found = false;
for deltaLevel = 2:2:24
    [candidatePeakPrimary,candidatePeakSecondary, ...
        candidatePrimaryPower,candidateSecondaryPower] = ...
        v003_dab_eps_cycle_e2_codegen(boundaryPrimary, ...
        boundarySecondaryRef,prefixPeakPrimary,prefixPeakSecondary, ...
        vPrimaryMeasured,vLvMeasured,phiPlanElectrical, ...
        double(deltaLevel));
    feasible = candidatePeakPrimary <= primaryLimit && ...
        candidatePeakSecondary <= secondaryLimit;
    if feasible
        feasibleCount = feasibleCount+1.0;
        deltaPrimaryPower = candidatePrimaryPower-basePrimaryPower;
        deltaSecondaryPower = candidateSecondaryPower-baseSecondaryPower;
        powerError = sqrt(deltaPrimaryPower*deltaPrimaryPower+ ...
            deltaSecondaryPower*deltaSecondaryPower);
        normalizedPeak = max(candidatePeakPrimary/primaryLimit, ...
            candidatePeakSecondary/secondaryLimit);
        movement = abs(double(deltaLevel)-deltaActiveLevel);
        if ~found || e4_key_better(powerError,normalizedPeak,movement, ...
                double(deltaLevel),bestPowerError,bestNormalizedPeak, ...
                bestMovement,bestDelta)
            deltaSelectedLevel = double(deltaLevel);
            iPeakPrimarySelected = candidatePeakPrimary;
            iPeakSecondarySelected = candidatePeakSecondary;
            pPrimarySelected = candidatePrimaryPower;
            pSecondarySelected = candidateSecondaryPower;
            bestPowerError = powerError;
            bestNormalizedPeak = normalizedPeak;
            bestMovement = movement;
            bestDelta = double(deltaLevel);
            found = true;
        end
    end
end
if ~found
    % Preserve the stable production action; do not invent a recovery plan.
    deltaSelectedLevel = 0.0;
    iPeakPrimarySelected = basePeakPrimary;
    iPeakSecondarySelected = basePeakSecondary;
    pPrimarySelected = basePrimaryPower;
    pSecondarySelected = baseSecondaryPower;
    unresolved = 1.0;
end
end

function better = e4_key_better(powerError,normalizedPeak,movement, ...
    deltaLevel,bestPowerError,bestNormalizedPeak,bestMovement,bestDelta)
left = [powerError normalizedPeak movement deltaLevel];
right = [bestPowerError bestNormalizedPeak bestMovement bestDelta];
better = false;
for index = 1:4
    tolerance = 1.0e-12*max([1.0 abs(left(index)) abs(right(index))]);
    if left(index) < right(index)-tolerance
        better = true;
        return;
    elseif left(index) > right(index)+tolerance
        return;
    end
end
end
