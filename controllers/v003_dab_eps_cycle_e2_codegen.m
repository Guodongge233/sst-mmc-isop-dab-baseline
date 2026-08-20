function [iPeakPrimary,iPeakSecondary,pPrimary,pSecondary, ...
    iFuturePeakPrimary,iFuturePeakSecondary,iTerminalPrimary, ...
    iTerminalSecondary] = ...
    v003_dab_eps_cycle_e2_codegen(boundaryPrimary,boundarySecondaryRef, ...
    prefixPeakPrimary,prefixPeakSecondary,vPrimaryMeasured,vLvMeasured, ...
    phiCandidateElectricalLevel,deltaCandidateLevel)
%V003_DAB_EPS_CYCLE_E2_CODEGEN Propagate one controllable EPS cycle.

%#codegen
sampleCount = 50;
dt = 1.0e-6;
n = 833.0/800.0;
vPrimary = real(vPrimaryMeasured);
vLv = real(vLvMeasured);
vSecondaryRef = n*vLv;
iPrimary = boundaryPrimary;
iSecondaryRef = boundarySecondaryRef;
iPeakPrimary = prefixPeakPrimary;
iPeakSecondary = prefixPeakSecondary;
iFuturePeakPrimary = 0.0;
iFuturePeakSecondary = 0.0;
primaryEnergy = 0.0;
secondaryEnergy = 0.0;
for slot = 0:(sampleCount-1)
    [primaryState,secondaryState] = v003_dab_eps_bridge_state( ...
        slot,phiCandidateElectricalLevel,deltaCandidateLevel,sampleCount);
    [iPrimary,iSecondaryRef,intPrimary,intSecondaryRef] = ...
        v003_dab_eps_step_codegen(iPrimary,iSecondaryRef, ...
        vPrimary,vSecondaryRef,primaryState,secondaryState);
    primaryEnergy = primaryEnergy+vPrimary*primaryState*intPrimary;
    secondaryEnergy = secondaryEnergy+ ...
        vLv*secondaryState*n*intSecondaryRef;
    iPeakPrimary = max(iPeakPrimary,abs(iPrimary));
    iPeakSecondary = max(iPeakSecondary,n*abs(iSecondaryRef));
    iFuturePeakPrimary = max(iFuturePeakPrimary,abs(iPrimary));
    iFuturePeakSecondary = max(iFuturePeakSecondary, ...
        n*abs(iSecondaryRef));
end
period = double(sampleCount)*dt;
pPrimary = primaryEnergy/period;
pSecondary = secondaryEnergy/period;
iTerminalPrimary = iPrimary;
iTerminalSecondary = n*iSecondaryRef;
end
