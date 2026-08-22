function [phiLevelBest,deltaLevelBest,predictedPrimaryPeakBest, ...
    predictedSecondaryPeakBest,substitutionCount,unresolvedCount, ...
    candidateCount,maxSelectedPowerError,pPrimaryModel,pSecondaryModel, ...
    feasibleCountTotal] = v003_dab_e6_joint_selector_codegen( ...
    t,moduleCount,vPrimary,vLvElectrical,iPrimary,iSecondary, ...
    phiActiveLevel,deltaActiveLevel,phiPlanLevel,levelLimit, ...
    carrierOffsetSamples,primaryLimit,secondaryLimit)
%V003_DAB_E6_JOINT_SELECTOR_CODEGEN Tustin-consistent EPS realization.

%#codegen
Nmax = 24;
phiLevelBest = zeros(1,Nmax);
deltaLevelBest = zeros(1,Nmax);
pPrimaryModel = zeros(1,Nmax);
pSecondaryModel = zeros(1,Nmax);
predictedPrimaryPeakBest = 0.0;
predictedSecondaryPeakBest = 0.0;
substitutionCount = 0.0;
unresolvedCount = 0.0;
candidateCount = 0.0;
maxSelectedPowerError = 0.0;
feasibleCountTotal = 0.0;

vp = fixed_vector(vPrimary,moduleCount,833.0);
iPri = fixed_vector(iPrimary,moduleCount,0.0);
iSec = fixed_vector(iSecondary,moduleCount,0.0);
phiActive = fixed_vector(phiActiveLevel,moduleCount,0.0);
deltaActive = fixed_vector(deltaActiveLevel,moduleCount,0.0);
phiPlan = fixed_vector(phiPlanLevel,moduleCount,0.0);

for module = 1:moduleCount
    [phiLevelBest(module),deltaLevelBest(module),peakPrimary, ...
        peakSecondary,pPrimaryModel(module),pSecondaryModel(module), ...
        ~,~,~,~,feasibleCount,substitution,unresolved, ...
        oneCandidateCount,powerError] = ...
        v003_dab_e6_select_one_codegen(t,module,iPri(module), ...
        iSec(module),vp(module),vLvElectrical,phiActive(module), ...
        deltaActive(module),phiPlan(module),levelLimit, ...
        carrierOffsetSamples,primaryLimit,secondaryLimit);
    predictedPrimaryPeakBest = max(predictedPrimaryPeakBest,peakPrimary);
    predictedSecondaryPeakBest = max(predictedSecondaryPeakBest, ...
        peakSecondary);
    substitutionCount = substitutionCount+substitution;
    unresolvedCount = unresolvedCount+unresolved;
    candidateCount = candidateCount+oneCandidateCount;
    feasibleCountTotal = feasibleCountTotal+feasibleCount;
    maxSelectedPowerError = max(maxSelectedPowerError,powerError);
end
end

function output = fixed_vector(input,n,defaultValue)
output = defaultValue*ones(1,24);
flat = input(:);
for index = 1:n
    if index <= numel(flat) && isfinite(flat(index))
        output(index) = real(flat(index));
    end
end
end
