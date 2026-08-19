function [primaryState,secondaryState,primaryLegA,primaryLegB] = ...
    v003_dab_eps_bridge_state(slot,phiLevel,deltaLevel,sampleCount)
%V003_DAB_EPS_BRIDGE_STATE Quantized symmetric primary-bridge EPS state.
% deltaLevel is the total separation of the two primary-leg edges.  The
% realizable production grid is even, so each leg moves deltaLevel/2 slots.

%#codegen
phaseSlot = mod(slot,sampleCount);
halfShift = 0.5*deltaLevel;
halfPeriod = 0.5*sampleCount;

primaryLegA = double(phaseSlot >= halfShift && ...
    phaseSlot < halfPeriod+halfShift);
primaryLegB = double(phaseSlot >= halfPeriod-halfShift && ...
    phaseSlot < sampleCount-halfShift);
primaryState = primaryLegA-primaryLegB;

secondarySlot = mod(slot-phiLevel,sampleCount);
secondaryState = 1.0;
if secondarySlot >= halfPeriod
    secondaryState = -1.0;
end
end
