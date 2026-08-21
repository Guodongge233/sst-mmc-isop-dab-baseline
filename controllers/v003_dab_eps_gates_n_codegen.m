function [g1,g2,g3,g4] = v003_dab_eps_gates_n_codegen( ...
    t,moduleCount,fs,phiGate,deltaLevel,secondaryShift, ...
    gateTimeStep,samplesPerPeriod,carrierOffsetSamples)
%V003_DAB_EPS_GATES_N_CODEGEN Interleaved symmetric EPS gates for N cells.

%#codegen
g1 = zeros(1,moduleCount); g2 = zeros(1,moduleCount);
g3 = zeros(1,moduleCount); g4 = zeros(1,moduleCount);
sampleIndex = floor(t/gateTimeStep+0.25);
phiQuantum = 2.0*pi*fs*gateTimeStep;
secondaryOffset = round(secondaryShift*samplesPerPeriod);
for module = 1:moduleCount
    carrierOffset = round(carrierOffsetSamples(module));
    primarySlot = sampleIndex+carrierOffset;
    phiLevel = round(phiGate(module)/phiQuantum)-secondaryOffset;
    [~,secondaryState,primaryLegA,primaryLegB] = ...
        v003_dab_eps_bridge_state(primarySlot,phiLevel, ...
        deltaLevel(module),samplesPerPeriod);
    g1(module) = primaryLegA;
    g2(module) = primaryLegB;
    g3(module) = double(secondaryState > 0.0);
    g4(module) = double(secondaryState < 0.0);
end
end
