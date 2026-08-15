function [currentHardMax,currentHardAggregate,currentRecovery, ...
    vpriHardMax,vpriHardAggregate] = ...
    v003_dab_candidate_safety_core(primaryPeak,secondaryPeak, ...
    primaryTerminal,secondaryTerminal,wPriPred,cPri,vpriNominal,N)
%V003_DAB_CANDIDATE_SAFETY_CORE Per-module hard metrics for DAB FCS-MPC.
% The maximum preserves the physical rating gate. The aggregate term keeps
% a pre-existing worst module from hiding a new violation in another module.
%#codegen

primaryLimit = 285.0;
secondaryLimit = 297.0;
cPrimary = max(abs(real(cPri)),1.0e-12);
vNominal = max(abs(real(vpriNominal)),10.0);
vMinimum = 0.70*vNominal;
vMaximum = 1.30*vNominal;

currentHardMax = 0.0;
currentHardAggregate = 0.0;
currentRecovery = 0.0;
vpriHardMax = 0.0;
vpriHardAggregate = 0.0;
for k = 1:N
    primaryExcess = max(real(primaryPeak(k))-primaryLimit,0.0);
    secondaryExcess = max(real(secondaryPeak(k))-secondaryLimit,0.0);
    currentHardMax = max(currentHardMax, ...
        max(primaryExcess,secondaryExcess));
    currentHardAggregate = currentHardAggregate+ ...
        (primaryExcess/primaryLimit)^2+ ...
        (secondaryExcess/secondaryLimit)^2;
    currentRecovery = currentRecovery+ ...
        (real(primaryTerminal(k))/primaryLimit)^2+ ...
        (real(secondaryTerminal(k))/secondaryLimit)^2;

    vPredicted = sqrt(max(2.0*real(wPriPred(k))/cPrimary,0.0));
    vpriExcess = max([vMinimum-vPredicted, ...
        vPredicted-vMaximum,0.0]);
    vpriHardMax = max(vpriHardMax,vpriExcess/vNominal);
    vpriHardAggregate = vpriHardAggregate+(vpriExcess/vNominal)^2;
end
currentHardAggregate = currentHardAggregate/double(N);
vpriHardAggregate = vpriHardAggregate/double(N);
if currentHardMax > 0.0
    currentRecovery = currentRecovery/double(N);
else
    currentRecovery = 0.0;
end
end
