function [g1,g2,g3,g4] = dab_eps_gates( ...
    t,fs,phiGate,deltaLevel,secondaryShift,gateTimeStep,samplesPerPeriod)
%DAB_EPS_GATES Module-interleaved symmetric primary-bridge EPS gates.
% g1/g2 are the two primary upper-leg commands; their physical lower
% switches are complementary in the plant.  Equal leg commands create a
% zero-voltage state.  g3/g4 retain the production secondary SPS bridge.

%#codegen
N = 24;
g1 = zeros(1,N); g2 = zeros(1,N);
g3 = zeros(1,N); g4 = zeros(1,N);
sampleIndex = floor(t/gateTimeStep+0.25);
phiQuantum = 2.0*pi*fs*gateTimeStep;
secondaryOffset = round(secondaryShift*samplesPerPeriod);
for j = 1:N
    carrierOffset = round((double(j)-1.0)*samplesPerPeriod/double(N));
    primarySlot = sampleIndex+carrierOffset;
    phiLevel = round(phiGate(j)/phiQuantum)-secondaryOffset;
    [~,secondaryState,primaryLegA,primaryLegB] = ...
        v003_dab_eps_bridge_state(primarySlot,phiLevel, ...
        deltaLevel(j),samplesPerPeriod);
    g1(j) = primaryLegA;
    g2(j) = primaryLegB;
    if secondaryState > 0.0
        g3(j) = 1.0;
        g4(j) = 0.0;
    else
        g3(j) = 0.0;
        g4(j) = 1.0;
    end
end
end
