function [boundaryPrimary,boundarySecondaryRef, ...
    prefixPeakPrimary,prefixPeakSecondary] = ...
    v003_dab_eps_to_boundary_codegen(t,moduleIndex,iPrimaryMeasured, ...
    iSecondaryMeasured,vPrimaryMeasured,vLvMeasured, ...
    phiActiveElectricalLevel,deltaActiveLevel)
%V003_DAB_EPS_TO_BOUNDARY_CODEGEN Propagate held EPS to module boundary.

%#codegen
N = 24;
sampleCount = 50;
dt = 1.0e-6;
n = 833.0/800.0;
vPrimary = real(vPrimaryMeasured);
vSecondaryRef = n*real(vLvMeasured);
boundaryPrimary = real(iPrimaryMeasured);
boundarySecondaryRef = real(iSecondaryMeasured)/n;
sampleIndex = floor(t/dt+0.25);
carrierOffset = round((double(moduleIndex)-1.0)* ...
    double(sampleCount)/double(N));
localSlot = sampleIndex+carrierOffset;
stepsToBoundary = mod(-localSlot,sampleCount);
prefixPeakPrimary = abs(boundaryPrimary);
prefixPeakSecondary = n*abs(boundarySecondaryRef);
for step = 0:(stepsToBoundary-1)
    slot = localSlot+step;
    [primaryState,secondaryState] = v003_dab_eps_bridge_state( ...
        slot,phiActiveElectricalLevel,deltaActiveLevel,sampleCount);
    [boundaryPrimary,boundarySecondaryRef,~,~] = ...
        v003_dab_eps_step_codegen(boundaryPrimary,boundarySecondaryRef, ...
        vPrimary,vSecondaryRef,primaryState,secondaryState);
    prefixPeakPrimary = max(prefixPeakPrimary,abs(boundaryPrimary));
    prefixPeakSecondary = max(prefixPeakSecondary, ...
        n*abs(boundarySecondaryRef));
end
end
