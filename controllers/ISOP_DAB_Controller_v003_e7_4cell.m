function [g1,g2,g3,g4,DBG] = ...
    ISOP_DAB_Controller_v003_e7_4cell(t,vpri,vlv,iL,iSec, ...
    iPriDc,iSecDc,ILoad,cPri,cLvPerModule,mode,virtualState, ...
    initialControllerState,commandReplay)
%ISOP_DAB_CONTROLLER_V003_E7_4CELL Isolated TBE-companion switched bench.

%#codegen
% Modes 0/1 replay the future S6/E4 waveform command computed at the common
% 50 us FCS instant. Mode 2 applies the isolated E7 selector to the future S6
% SPS plan at that same instant. Every mode latches later at each module's
% own interleaved carrier boundary.

persistent phiActive deltaActive phiNext deltaNext carrierCycleLast ...
    controlCycleLast pPrimaryHold pSecondaryHold ...
    selectedPeakPrimary selectedPeakSecondary basePeakPrimary ...
    basePeakSecondary feasibleCountHold stepsHold planHold ...
    substitutionTotal unresolvedTotal candidateTotal initialized

warmupTime = initialControllerState(52);
sourceTime = initialControllerState(51);
controllerTime = sourceTime-warmupTime+t;
carrierOffsets = initialControllerState(61:64);
phiQuantum = 2.0*pi/50.0;
[controlCycle,carrierCycle,stepsToBoundary] = ...
    v003_dab_schedule_indices_codegen( ...
    controllerTime,4,carrierOffsets);

if isempty(initialized)
    phiActive = initialControllerState(53:56)*phiQuantum;
    deltaActive = initialControllerState(57:60);
    phiNext = phiActive;
    deltaNext = deltaActive;
    carrierCycleLast = carrierCycle;
    controlCycleLast = controlCycle-1.0;
    pPrimaryHold = zeros(1,4);
    pSecondaryHold = zeros(1,4);
    selectedPeakPrimary = zeros(1,4);
    selectedPeakSecondary = zeros(1,4);
    basePeakPrimary = zeros(1,4);
    basePeakSecondary = zeros(1,4);
    feasibleCountHold = zeros(1,4);
    stepsHold = stepsToBoundary(1:4);
    planHold = phiActive;
    substitutionTotal = 0.0;
    unresolvedTotal = 0.0;
    candidateTotal = 0.0;
    initialized = 1.0;
end

controlUpdate = controlCycle > controlCycleLast;
if controlUpdate
    futurePhiReplay = commandReplay(1:4);
    futureDeltaReplay = commandReplay(5:8);
    futureSpsPlan = commandReplay(17:20);
    stepsHold = stepsToBoundary(1:4);
    if round(mode) < 2
        phiNext = futurePhiReplay;
        deltaNext = futureDeltaReplay;
        planHold = futurePhiReplay;
        for module = 1:4
            [boundaryPrimary,boundarySecondary,prefixPrimary, ...
                prefixSecondary] = v003_dab_eps_to_boundary_n_codegen( ...
                controllerTime,module,iL(module),iSec(module), ...
                vpri(module),mean(vlv),round(phiActive(module)/phiQuantum), ...
                deltaActive(module),carrierOffsets);
            [selectedPeakPrimary(module),selectedPeakSecondary(module), ...
                ~,~,~,~,terminalPrimary,terminalSecondary] = ...
                v003_dab_eps_cycle_e2_codegen(boundaryPrimary, ...
                boundarySecondary,prefixPrimary,prefixSecondary, ...
                vpri(module),mean(vlv),round(phiNext(module)/phiQuantum), ...
                deltaNext(module));
            basePeakPrimary(module) = selectedPeakPrimary(module);
            basePeakSecondary(module) = selectedPeakSecondary(module);
            [pPrimaryHold(module),pSecondaryHold(module)] = ...
                v003_dab_eps_periodic_power_e5_codegen(boundaryPrimary, ...
                boundarySecondary,terminalPrimary,terminalSecondary, ...
                vpri(module),mean(vlv),round(phiNext(module)/phiQuantum), ...
                deltaNext(module));
            feasibleCountHold(module) = double( ...
                selectedPeakPrimary(module) <= ...
                1.20*sqrt(2.0)*140.0e3/833.0 && ...
                selectedPeakSecondary(module) <= ...
                1.20*sqrt(2.0)*140.0e3/800.0);
        end
        substitutionTotal = substitutionTotal+commandReplay(13);
        unresolvedTotal = unresolvedTotal+commandReplay(14);
    else
        planHold = futureSpsPlan;
        for module = 1:4
            outputs = zeros(1,15);
            [outputs(1),outputs(2),outputs(3),outputs(4),outputs(5), ...
                outputs(6),outputs(7),outputs(8),outputs(9),outputs(10), ...
                outputs(11),outputs(12),outputs(13),outputs(14), ...
                outputs(15)] = v003_dab_e7_select_one_codegen( ...
                controllerTime,module,iL(module),iSec(module), ...
                vpri(module),mean(vlv),round(phiActive(module)/phiQuantum), ...
                deltaActive(module),round(futureSpsPlan(module)/phiQuantum), ...
                7.0,carrierOffsets,1.20*sqrt(2.0)*140.0e3/833.0, ...
                1.20*sqrt(2.0)*140.0e3/800.0);
            phiNext(module) = outputs(1)*phiQuantum;
            deltaNext(module) = outputs(2);
            selectedPeakPrimary(module) = outputs(3);
            selectedPeakSecondary(module) = outputs(4);
            pPrimaryHold(module) = outputs(5);
            pSecondaryHold(module) = outputs(6);
            basePeakPrimary(module) = outputs(7);
            basePeakSecondary(module) = outputs(8);
            feasibleCountHold(module) = outputs(11);
            substitutionTotal = substitutionTotal+outputs(12);
            unresolvedTotal = unresolvedTotal+outputs(13);
            candidateTotal = candidateTotal+outputs(14);
        end
    end
    controlCycleLast = controlCycle;
end

latchCount = 0.0;
for module = 1:4
    if carrierCycle(module) > carrierCycleLast(module)
        phiActive(module) = phiNext(module);
        deltaActive(module) = deltaNext(module);
        carrierCycleLast(module) = carrierCycle(module);
        latchCount = latchCount+1.0;
    end
end

[g1,g2,g3,g4] = v003_dab_eps_gates_n_codegen( ...
    controllerTime,4,20.0e3,phiActive,deltaActive,0.0, ...
    1.0e-6,50.0,carrierOffsets);
DBG = zeros(70,1);
DBG(1) = sum(pPrimaryHold);
DBG(2) = sum(pSecondaryHold);
DBG(3) = sum(vpri.*iPriDc);
DBG(4) = mean(vlv)*sum(iSecDc);
DBG(5) = commandReplay(15)*4.0/24.0;
DBG(10) = substitutionTotal;
DBG(11) = unresolvedTotal;
DBG(12) = max(selectedPeakPrimary);
DBG(13) = max(selectedPeakSecondary);
DBG(14) = double(controlCycle)*50.0e-6;
DBG(17) = candidateTotal;
DBG(18) = controlUpdate;
DBG(19) = latchCount;
DBG(20) = mode;
for module = 1:4
    DBG(20+module) = phiActive(module);
    DBG(24+module) = deltaActive(module);
    DBG(28+module) = phiNext(module);
    DBG(32+module) = deltaNext(module);
    DBG(36+module) = planHold(module);
    DBG(40+module) = stepsHold(module);
    DBG(44+module) = selectedPeakPrimary(module);
    DBG(48+module) = selectedPeakSecondary(module);
    DBG(52+module) = basePeakPrimary(module);
    DBG(56+module) = basePeakSecondary(module);
    DBG(60+module) = feasibleCountHold(module);
end
DBG(65) = mean(vlv);
DBG(66) = cPri;
DBG(67) = cLvPerModule;
DBG(68) = ILoad;
DBG(69) = virtualState(1)*0.0;
DBG(70) = controllerTime;
end
