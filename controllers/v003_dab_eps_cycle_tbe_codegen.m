function [iPeakPrimary,iPeakSecondary,pPrimary,pSecondary, ...
    iFuturePeakPrimary,iFuturePeakSecondary,iTerminalPrimary, ...
    iTerminalSecondary,iRmsPrimary,iRmsSecondary, ...
    iAfterLatchPrimary,iAfterLatchSecondary] = ...
    v003_dab_eps_cycle_tbe_codegen(boundaryPrimary, ...
    boundarySecondaryRef,prefixPeakPrimary,prefixPeakSecondary, ...
    lastActivePrimaryState,lastActiveSecondaryState, ...
    vPrimaryMeasured,vLvMeasured,phiCandidateLevel,deltaCandidateLevel)
%V003_DAB_EPS_CYCLE_TBE_CODEGEN Latch edge plus one closed EPS cycle.

%#codegen
sampleCount = 50;
period = 50.0e-6;
n = 833.0/800.0;
vPrimary = real(vPrimaryMeasured);
vLv = real(vLvMeasured);
vSecondaryRef = n*vLv;
iPrimary = boundaryPrimary;
iSecondaryRef = boundarySecondaryRef;
iPeakPrimary = prefixPeakPrimary;
iPeakSecondary = prefixPeakSecondary;
% The gate latch is visible to the electrical network one sample later.
[candidatePrimary0,candidateSecondary0] = v003_dab_eps_bridge_state( ...
    0,phiCandidateLevel,deltaCandidateLevel,sampleCount);
[iPrimary,iSecondaryRef,~,~,~,~] = v003_dab_tbe_edge_codegen( ...
    iPrimary,iSecondaryRef,vPrimary,vSecondaryRef, ...
    lastActivePrimaryState,lastActiveSecondaryState, ...
    candidatePrimary0,candidateSecondary0);
iAfterLatchPrimary = iPrimary;
iAfterLatchSecondary = n*iSecondaryRef;
iPeakPrimary = max(iPeakPrimary,abs(iPrimary));
iPeakSecondary = max(iPeakSecondary,n*abs(iSecondaryRef));
iFuturePeakPrimary = abs(iPrimary);
iFuturePeakSecondary = n*abs(iSecondaryRef);

primaryEnergy = 0.0;
secondaryEnergy = 0.0;
primarySquareIntegral = 0.0;
secondarySquareIntegral = 0.0;
for edge = 1:sampleCount
    [primaryPrevious,secondaryPrevious] = ...
        v003_dab_eps_bridge_state(edge-1,phiCandidateLevel, ...
        deltaCandidateLevel,sampleCount);
    [primaryCurrent,secondaryCurrent] = ...
        v003_dab_eps_bridge_state(edge,phiCandidateLevel, ...
        deltaCandidateLevel,sampleCount);
    [iPrimary,iSecondaryRef,ePrimary,eSecondary,qPrimary,qSecondary] = ...
        v003_dab_tbe_edge_codegen(iPrimary,iSecondaryRef, ...
        vPrimary,vSecondaryRef,primaryPrevious,secondaryPrevious, ...
        primaryCurrent,secondaryCurrent);
    primaryEnergy = primaryEnergy+ePrimary;
    secondaryEnergy = secondaryEnergy+eSecondary;
    primarySquareIntegral = primarySquareIntegral+qPrimary;
    secondarySquareIntegral = secondarySquareIntegral+qSecondary;
    iPeakPrimary = max(iPeakPrimary,abs(iPrimary));
    iPeakSecondary = max(iPeakSecondary,n*abs(iSecondaryRef));
    iFuturePeakPrimary = max(iFuturePeakPrimary,abs(iPrimary));
    iFuturePeakSecondary = max(iFuturePeakSecondary, ...
        n*abs(iSecondaryRef));
end

pPrimary = primaryEnergy/period;
pSecondary = secondaryEnergy/period;
iRmsPrimary = sqrt(max(primarySquareIntegral/period,0.0));
iRmsSecondary = sqrt(max(secondarySquareIntegral/period,0.0));
iTerminalPrimary = iPrimary;
iTerminalSecondary = n*iSecondaryRef;
end
