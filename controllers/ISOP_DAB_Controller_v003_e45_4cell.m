function [g1,g2,g3,g4,DBG] = ...
    ISOP_DAB_Controller_v003_e45_4cell(t,vpri,vlv,iL,iSec, ...
    iPriDc,iSecDc,ILoad,cPri,cLvPerModule,mode,virtualState, ...
    initialControllerState,commandReplay)
%ISOP_DAB_CONTROLLER_V003_E45_4CELL Shared switched modulation bench.

%#codegen
% cPri/cLv/virtualState remain explicit bench ports. Modes 0/1 replay the
% recorded production S6/E4 commands. Mode 2 realizes the same S6 phi plan
% through the shared E5 joint EPS selector at each module boundary.

persistent replayPhi replayDelta replayCycleLast replayInitialized ...
    e5Phi e5Delta e5CycleLast e5Pprimary e5Psecondary ...
    e5SubstitutionTotal e5UnresolvedTotal e5CandidateTotal ...
    e5PeakPrimary e5PeakSecondary e5PlanSeen e5CycleSubstitution ...
    e5CycleUnresolved e5CycleCandidates e5Initialized

warmupTime = initialControllerState(52);
sourceTime = initialControllerState(51);
controllerTime = sourceTime-warmupTime+t;
carrierOffsets = initialControllerState(61:64);
phiQuantum = 2.0*pi/50.0;

if round(mode) < 2
    replaySample = floor(controllerTime/1.0e-6+0.25);
    if isempty(replayInitialized)
        replayPhi = commandReplay(1:4);
        replayDelta = commandReplay(5:8);
        replayCycleLast = zeros(1,4);
        for module = 1:4
            replayCycleLast(module) = floor((replaySample+ ...
                round(carrierOffsets(module)))/50.0);
        end
        replayInitialized = 1.0;
    end
    for module = 1:4
        replayCycle = floor((replaySample+ ...
            round(carrierOffsets(module)))/50.0);
        if replayCycle > replayCycleLast(module)
            replayPhi(module) = commandReplay(module);
            replayDelta(module) = commandReplay(4+module);
            replayCycleLast(module) = replayCycle;
        end
    end
    phiReplay = replayPhi;
    deltaReplay = replayDelta;
    [g1,g2,g3,g4] = v003_dab_eps_gates_n_codegen( ...
        controllerTime,4,20.0e3,phiReplay,deltaReplay,0.0, ...
        1.0e-6,50.0,carrierOffsets);
    DBG = zeros(36,1);
    DBG(1) = sum(commandReplay(9:12));
    DBG(2) = DBG(1);
    DBG(3) = sum(vpri.*iPriDc);
    DBG(4) = mean(vlv)*sum(iSecDc);
    DBG(5) = commandReplay(15)*4.0/24.0;
    DBG(10) = commandReplay(13);
    DBG(11) = commandReplay(14);
    DBG(14) = floor(controllerTime/50.0e-6+0.25)*50.0e-6;
    DBG(20) = mode;
    for module = 1:4
        DBG(20+module) = phiReplay(module);
        DBG(24+module) = deltaReplay(module);
        DBG(28+module) = phiReplay(module);
        DBG(32+module) = deltaReplay(module);
    end
    return;
end

phiPlanLevel = round(commandReplay(1:4)/phiQuantum);
vLvElectrical = mean(vlv);
sampleIndex = floor(controllerTime/1.0e-6+0.25);
if isempty(e5Initialized)
    e5Phi = phiPlanLevel;
    e5Delta = zeros(1,4);
    e5CycleLast = zeros(1,4);
    e5Pprimary = zeros(1,4);
    e5Psecondary = zeros(1,4);
    e5PlanSeen = phiPlanLevel;
    e5CycleSubstitution = zeros(1,4);
    e5CycleUnresolved = zeros(1,4);
    e5CycleCandidates = zeros(1,4);
    for module = 1:4
        e5CycleLast(module) = floor((sampleIndex+ ...
            round(carrierOffsets(module)))/50.0);
    end
    e5SubstitutionTotal = 0.0;
    e5UnresolvedTotal = 0.0;
    e5CandidateTotal = 0.0;
    e5PeakPrimary = 0.0;
    e5PeakSecondary = 0.0;
    e5Initialized = 1.0;
end

for module = 1:4
    localSlot = sampleIndex+round(carrierOffsets(module));
    cycleNow = floor(localSlot/50.0);
    atBoundary = mod(localSlot,50.0) == 0.0;
    planRefresh = atBoundary && cycleNow == e5CycleLast(module) && ...
        phiPlanLevel(module) ~= e5PlanSeen(module);
    if cycleNow > e5CycleLast(module) || planRefresh
        [phiSelected,deltaSelected,peakPrimarySelected, ...
            peakSecondarySelected,pPrimarySelected,pSecondarySelected, ...
            basePeakPrimaryDummy,basePeakSecondaryDummy, ...
            basePrimaryPowerDummy,baseSecondaryPowerDummy, ...
            feasibleCountDummy,substitution,unresolved,candidateCount, ...
            powerErrorDummy] = v003_dab_e5_select_one_codegen( ...
            controllerTime,module,iL(module),iSec(module),vpri(module), ...
            vLvElectrical,e5Phi(module),e5Delta(module), ...
            phiPlanLevel(module),7.0,carrierOffsets, ...
            1.20*sqrt(2.0)*140.0e3/833.0, ...
            1.20*sqrt(2.0)*140.0e3/800.0);
        e5Phi(module) = phiSelected;
        e5Delta(module) = deltaSelected;
        e5Pprimary(module) = pPrimarySelected;
        e5Psecondary(module) = pSecondarySelected;
        e5PeakPrimary = peakPrimarySelected;
        e5PeakSecondary = peakSecondarySelected;
        if planRefresh
            e5SubstitutionTotal = e5SubstitutionTotal- ...
                e5CycleSubstitution(module);
            e5UnresolvedTotal = e5UnresolvedTotal- ...
                e5CycleUnresolved(module);
            e5CandidateTotal = e5CandidateTotal- ...
                e5CycleCandidates(module);
        end
        e5SubstitutionTotal = e5SubstitutionTotal+substitution;
        e5UnresolvedTotal = e5UnresolvedTotal+unresolved;
        e5CandidateTotal = e5CandidateTotal+candidateCount;
        e5CycleSubstitution(module) = substitution;
        e5CycleUnresolved(module) = unresolved;
        e5CycleCandidates(module) = candidateCount;
        e5PlanSeen(module) = phiPlanLevel(module);
        e5CycleLast(module) = cycleNow;
    end
end

phiGate = e5Phi*phiQuantum;
deltaGate = e5Delta;
pPrimary = e5Pprimary;
pSecondary = e5Psecondary;
substitutionTotal = e5SubstitutionTotal;
unresolvedTotal = e5UnresolvedTotal;
peakPrimary = e5PeakPrimary;
peakSecondary = e5PeakSecondary;
candidateTotal = e5CandidateTotal;
[g1,g2,g3,g4] = v003_dab_eps_gates_n_codegen( ...
    controllerTime,4,20.0e3,phiGate,deltaGate,0.0, ...
    1.0e-6,50.0,carrierOffsets);
DBG = zeros(36,1);
DBG(1) = sum(pPrimary);
DBG(2) = sum(pSecondary);
DBG(3) = sum(vpri.*iPriDc);
DBG(4) = mean(vlv)*sum(iSecDc);
DBG(5) = commandReplay(15)*4.0/24.0;
DBG(10) = substitutionTotal;
DBG(11) = unresolvedTotal;
DBG(12) = peakPrimary;
DBG(13) = peakSecondary;
DBG(14) = floor(controllerTime/50.0e-6+0.25)*50.0e-6;
DBG(17) = candidateTotal;
DBG(20) = mode;
for module = 1:4
    DBG(20+module) = phiGate(module);
    DBG(24+module) = deltaGate(module);
    DBG(28+module) = phiGate(module);
    DBG(32+module) = deltaGate(module);
end
end
