function [candidatePeak_A,candidateRms_A,boundaryCurrent_A, ...
    endCurrent_A,preBoundaryPeak_A,stepsToBoundary,edgeCurrent_A, ...
    primaryState,secondaryState] = ...
    v003_dab_sps_boundary_propagator( ...
    decisionTime_s,moduleIndex,moduleCount,current_A,vPri_V,vLv_V, ...
    phiActiveGate_rad,phiCandidateGate_rad,nPriSec,Lsigma_H, ...
    Rseries_Ohm,fs_Hz,gateTimeStep_s,secondaryShift_cycles)
%V003_DAB_SPS_BOUNDARY_PROPAGATOR Normalize an SPS candidate to its latch.
% The measured state first follows the active bridge sequence to this
% module's next carrier boundary. Every candidate is then evaluated over
% exactly one complete switching period beginning at local carrier phase 0.

maxPeriodSteps = 256;
edgeCurrent_A = zeros(1,maxPeriodSteps+1);
primaryState = zeros(1,maxPeriodSteps);
secondaryState = zeros(1,maxPeriodSteps);

periodSteps = max(round(1.0/max(fs_Hz*gateTimeStep_s,1.0e-12)),4.0);
periodSteps = min(periodSteps,double(maxPeriodSteps));
sampleIndex = floor(decisionTime_s/gateTimeStep_s+0.25);
carrierOffset = round((double(moduleIndex)-1.0)*periodSteps/ ...
    double(moduleCount));
localSlot = sampleIndex+carrierOffset;
slotInCycle = localSlot-periodSteps*floor(localSlot/periodSteps);
if slotInCycle <= 0.0
    stepsToBoundary = 0.0;
else
    stepsToBoundary = periodSteps-slotInCycle;
end

phiQuantum = 2.0*pi*fs_Hz*gateTimeStep_s;
secondaryOffset = round(secondaryShift_cycles*periodSteps);
activeShift = round(phiActiveGate_rad/phiQuantum)-secondaryOffset;
candidateShift = round(phiCandidateGate_rad/phiQuantum)-secondaryOffset;

current = current_A;
preBoundaryPeak_A = abs(current);
inductance = max(Lsigma_H,1.0e-12);
if Rseries_Ohm > 1.0e-12
    decayRate = Rseries_Ohm/inductance;
    decay = exp(-decayRate*gateTimeStep_s);
else
    decayRate = 0.0;
    decay = 1.0;
end
for step = 0:(stepsToBoundary-1)
    primarySlot = localSlot+double(step);
    priState = bridge_state(primarySlot,periodSteps);
    secState = bridge_state(primarySlot-activeShift,periodSteps);
    appliedVoltage = priState*vPri_V-secState*nPriSec*vLv_V;
    current = exact_rl_step(current,appliedVoltage,inductance, ...
        Rseries_Ohm,gateTimeStep_s,decay);
    preBoundaryPeak_A = max(preBoundaryPeak_A,abs(current));
end
boundaryCurrent_A = current;

candidatePeak_A = abs(boundaryCurrent_A);
candidateEnergy_A2s = 0.0;
edgeCurrent_A(1) = boundaryCurrent_A;
boundarySlot = localSlot+stepsToBoundary;
for step = 0:(periodSteps-1)
    primarySlot = boundarySlot+double(step);
    priState = bridge_state(primarySlot,periodSteps);
    secState = bridge_state(primarySlot-candidateShift,periodSteps);
    appliedVoltage = priState*vPri_V-secState*nPriSec*vLv_V;
    [currentNext,segmentEnergy] = exact_rl_step_with_energy( ...
        current,appliedVoltage,inductance,Rseries_Ohm, ...
        gateTimeStep_s,decayRate,decay);
    primaryState(step+1) = priState;
    secondaryState(step+1) = secState;
    edgeCurrent_A(step+2) = currentNext;
    candidatePeak_A = max(candidatePeak_A,abs(currentNext));
    candidateEnergy_A2s = candidateEnergy_A2s+segmentEnergy;
    current = currentNext;
end
endCurrent_A = current;
candidateRms_A = sqrt(max(candidateEnergy_A2s/ ...
    max(periodSteps*gateTimeStep_s,1.0e-12),0.0));
end

function state = bridge_state(sampleIndex,periodSteps)
superPeriod = 2.0*periodSteps;
slot = sampleIndex-superPeriod*floor(sampleIndex/superPeriod);
firstHighEnd = ceil(0.5*periodSteps);
firstCycleEnd = periodSteps;
secondHighEnd = periodSteps+floor(0.5*periodSteps);
if slot < firstHighEnd || ...
        (slot >= firstCycleEnd && slot < secondHighEnd)
    state = 1.0;
else
    state = -1.0;
end
end

function currentNext = exact_rl_step( ...
    current,appliedVoltage,Lsigma,Rseries,dt,decay)
if Rseries > 1.0e-12
    equilibrium = appliedVoltage/Rseries;
    currentNext = equilibrium+(current-equilibrium)*decay;
else
    currentNext = current+dt*appliedVoltage/max(Lsigma,1.0e-12);
end
end

function [currentNext,energy_A2s] = exact_rl_step_with_energy( ...
    current,appliedVoltage,Lsigma,Rseries,dt,decayRate,decay)
if Rseries > 1.0e-12
    equilibrium = appliedVoltage/Rseries;
    transient = current-equilibrium;
    currentNext = equilibrium+transient*decay;
    energy_A2s = equilibrium*equilibrium*dt+ ...
        2.0*equilibrium*transient*(1.0-decay)/decayRate+ ...
        transient*transient*(1.0-decay*decay)/(2.0*decayRate);
else
    currentNext = current+dt*appliedVoltage/max(Lsigma,1.0e-12);
    energy_A2s = dt*(current*current+current*currentNext+ ...
        currentNext*currentNext)/3.0;
end
end
