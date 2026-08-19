function [pPrimaryPlan,pSecondaryPlan,iPeakPrimaryPlan, ...
    iPeakSecondaryPlan,feasiblePlan,currentViolationPlan] = ...
    v003_dab_eps_plan_codegen(t,iPrimaryMeasured,iSecondaryMeasured, ...
    vPrimary,vLv,phiActiveLevel,deltaActiveLevel,phiPlanLevel, ...
    deltaPlanLevel,phaseSign,secondaryShift,phiBias,fs)
%V003_DAB_EPS_PLAN_CODEGEN Refresh all held/planned module predictions.

%#codegen
N = 24;
sampleCount = 50.0;
dt = 1.0e-6;
phiQuantum = 2.0*pi*fs*dt;
secondaryOffset = round(secondaryShift*sampleCount);
primaryLimit = 1.20*sqrt(2.0)*140.0e3/833.0;
secondaryLimit = 1.20*sqrt(2.0)*140.0e3/800.0;
pPrimaryPlan = zeros(1,N);
pSecondaryPlan = zeros(1,N);
iPeakPrimaryPlan = zeros(1,N);
iPeakSecondaryPlan = zeros(1,N);
feasiblePlan = zeros(1,N);
currentViolationPlan = zeros(1,N);
for j = 1:N
    phiActiveGate = phiBias+phaseSign*phiActiveLevel(j)*phiQuantum;
    phiPlanGate = phiBias+phaseSign*phiPlanLevel(j)*phiQuantum;
    phiActiveElectrical = round(phiActiveGate/phiQuantum)- ...
        secondaryOffset;
    phiPlanElectrical = round(phiPlanGate/phiQuantum)-secondaryOffset;
    [iPeakPrimaryPlan(j),iPeakSecondaryPlan(j),pPrimaryPlan(j), ...
        pSecondaryPlan(j)] = v003_dab_eps_candidate_predict_codegen( ...
        t,j,iPrimaryMeasured(j),iSecondaryMeasured(j),vPrimary(j),vLv, ...
        phiActiveElectrical,deltaActiveLevel(j),phiPlanElectrical, ...
        deltaPlanLevel(j));
    primaryViolation = max(iPeakPrimaryPlan(j)/primaryLimit-1.0,0.0);
    secondaryViolation = max( ...
        iPeakSecondaryPlan(j)/secondaryLimit-1.0,0.0);
    currentViolationPlan(j) = sqrt(primaryViolation^2+ ...
        secondaryViolation^2);
    feasiblePlan(j) = double(currentViolationPlan(j) <= 1.0e-12);
end
end
