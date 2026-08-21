function [controlCycle,carrierCycle,stepsToBoundary] = ...
    v003_dab_schedule_indices_codegen(t,moduleCount,carrierOffsetSamples)
%V003_DAB_SCHEDULE_INDICES_CODEGEN Production-equivalent DAB timing indices.

%#codegen
sampleCount = 50;
sampleIndex = floor(t/1.0e-6+0.25);
controlCycle = floor(sampleIndex/sampleCount);
carrierCycle = zeros(1,24);
stepsToBoundary = zeros(1,24);
for module = 1:moduleCount
    offset = round(carrierOffsetSamples(module));
    localSlot = sampleIndex+offset;
    carrierCycle(module) = floor(localSlot/sampleCount);
    stepsToBoundary(module) = mod(-localSlot,sampleCount);
end
end
