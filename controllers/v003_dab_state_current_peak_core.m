function [primaryPeak,secondaryPeak,latchDelaySteps, ...
    predictionHorizonSteps,candidatePrimaryPeak,candidateSecondaryPeak, ...
    candidatePrimaryTerminal,candidateSecondaryTerminal] = ...
    v003_dab_state_current_peak_core(iPrimaryNow,iSecondaryNow, ...
    Vpri,Vlv,phiActive,phiCandidate,nps,Lsigma,Rseries,fs,carrierSlotNow, ...
    samplesPerPeriod,gateTimeStep,secondaryOffsetSamples)
%#codegen
% Predict the leakage-current extrema from the measured state. The active
% phase remains in force until this module reaches its next carrier-cycle
% boundary; the candidate phase is then integrated for one complete cycle.
% Bridge states are piecewise constant, so only switching-edge intervals
% are evaluated instead of every 1 us plant step. The winding and conducting
% switch resistance is referred to the primary so the measured current
% offset can decay over the prediction horizon.

vp = max(abs(real(Vpri)),10.0);
turnsRatio = abs(real(nps));
vs = max(turnsRatio*abs(real(Vlv)),10.0);
inductance = max(abs(real(Lsigma)),1.0e-9);
seriesResistance = max(real(Rseries),0.0);
timeStep = max(abs(real(gateTimeStep)),1.0e-9);
periodSteps = int32(max(round(real(samplesPerPeriod)),4.0));
slotNow = int32(round(real(carrierSlotNow)));
secondaryOffset = int32(round(real(secondaryOffsetSamples)));
phiQuantum = max(2.0*pi*abs(real(fs))*timeStep,1.0e-12);
activeShift = int32(round(real(phiActive)/phiQuantum))-secondaryOffset;
candidateShift = int32(round(real(phiCandidate)/phiQuantum))-secondaryOffset;

slotInPeriod = mod_positive(slotNow,periodSteps);
if slotInPeriod == 0
    latchDelay = int32(0);
else
    latchDelay = periodSteps-slotInPeriod;
end
horizon = latchDelay+periodSteps;
latchDelaySteps = double(latchDelay);
predictionHorizonSteps = double(horizon);

iPrimaryInitial = real(iPrimaryNow);
iSecondaryInitial = real(iSecondaryNow);
iPrimary = iPrimaryInitial;
iSecondary = iSecondaryInitial;
primaryPeak = abs(iPrimary);
secondaryPeak = abs(iSecondary);
candidatePrimaryPeak = 0.0;
candidateSecondaryPeak = 0.0;
step = int32(0);

while step < horizon
    if step < latchDelay
        shift = activeShift;
        stepsToLatch = latchDelay-step;
    else
        shift = candidateShift;
        stepsToLatch = horizon-step;
    end

    primarySlot = slotNow+step;
    secondarySlot = primarySlot-shift;
    primaryState = balanced_bridge_state_fast(primarySlot,periodSteps);
    secondaryState = balanced_bridge_state_fast(secondarySlot,periodSteps);
    primaryEdge = steps_to_bridge_edge(primarySlot,periodSteps);
    secondaryEdge = steps_to_bridge_edge(secondarySlot,periodSteps);
    runSteps = min([primaryEdge,secondaryEdge,stepsToLatch,horizon-step]);
    if runSteps <= 0
        runSteps = int32(1);
    end

    interval = double(runSteps)*timeStep;
    appliedVoltage = primaryState*vp-secondaryState*vs;
    iPrimaryBefore = iPrimary;
    if seriesResistance > 1.0e-12
        decay = exp(-seriesResistance*interval/inductance);
        iPrimary = decay*iPrimary+ ...
            (1.0-decay)*appliedVoltage/seriesResistance;
    else
        iPrimary = iPrimary+interval*appliedVoltage/inductance;
    end
    deltaCurrent = iPrimary-iPrimaryBefore;
    % E8 measurement audit established Isec ~= nps*IdcL plus the held
    % magnetizing-current offset. Preserve that measured offset while the
    % leakage-current increment is referred through the transformer.
    iSecondary = iSecondary+turnsRatio*deltaCurrent;
    primaryPeak = max(primaryPeak,abs(iPrimary));
    secondaryPeak = max(secondaryPeak,abs(iSecondary));
    if step+runSteps >= latchDelay
        candidatePrimaryPeak = max(candidatePrimaryPeak,abs(iPrimary));
        candidateSecondaryPeak = max(candidateSecondaryPeak,abs(iSecondary));
    end
    step = step+runSteps;
end
candidatePrimaryPeak = max(candidatePrimaryPeak,abs(iPrimaryNow));
candidateSecondaryPeak = max(candidateSecondaryPeak,abs(iSecondaryNow));
candidatePrimaryTerminal = abs(iPrimary);
candidateSecondaryTerminal = abs(iSecondary);
end

function state = balanced_bridge_state_fast(slot,periodSteps)
slotInPeriod = mod_positive(slot,periodSteps);
highSteps = int32(ceil(0.5*double(periodSteps)));
if slotInPeriod < highSteps
    state = 1.0;
else
    state = -1.0;
end
end

function steps = steps_to_bridge_edge(slot,periodSteps)
slotInPeriod = mod_positive(slot,periodSteps);
highSteps = int32(ceil(0.5*double(periodSteps)));
if slotInPeriod < highSteps
    steps = highSteps-slotInPeriod;
else
    steps = periodSteps-slotInPeriod;
end
steps = max(steps,int32(1));
end

function value = mod_positive(valueIn,modulus)
value = valueIn-modulus*idivide(valueIn,modulus,'floor');
end
