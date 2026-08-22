function [g1,g2,g3,g4,DBG] = ...
    ISOP_DAB_Controller_v003_solver_openloop_4cell( ...
    t,vpri,vlv,iL,iSec,iPriDc,iSecDc,ILoad,cPri,cLvPerModule, ...
    mode,virtualState,initialControllerState,commandReplay)
%ISOP_DAB_CONTROLLER_V003_SOLVER_OPENLOOP_4CELL Fixed E6 command replay.

%#codegen
% The enclosing MATLAB Function block has a fixed 1 us sample time. The
% controller therefore updates commands, latches, and gates only on the
% same integer 1 us grid for every electrical solver configuration.

persistent phiActive deltaActive phiNext deltaNext carrierCycleLast ...
    controlCycleLast initialized

sourceStart = initialControllerState(51);
controllerTime = sourceStart+t;
carrierOffsets = initialControllerState(61:64);
phiQuantum = 2.0*pi/50.0;
[controlCycle,carrierCycle,stepsToBoundary] = ...
    v003_dab_schedule_indices_codegen(controllerTime,4,carrierOffsets);

if isempty(initialized)
    phiActive = initialControllerState(53:56)*phiQuantum;
    deltaActive = initialControllerState(57:60);
    phiNext = phiActive;
    deltaNext = deltaActive;
    carrierCycleLast = carrierCycle;
    controlCycleLast = controlCycle-1.0;
    initialized = 1.0;
end

controlUpdate = controlCycle > controlCycleLast;
if controlUpdate
    phiNext = commandReplay(1:4);
    deltaNext = commandReplay(5:8);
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
DBG(1) = sum(vpri.*iPriDc);
DBG(2) = mean(vlv)*sum(iSecDc);
DBG(3) = commandReplay(15)*4.0/24.0;
DBG(4) = controllerTime;
DBG(5) = controlUpdate;
DBG(6) = latchCount;
DBG(7) = mode;
for module = 1:4
    DBG(8+module) = phiActive(module);
    DBG(12+module) = deltaActive(module);
    DBG(16+module) = phiNext(module);
    DBG(20+module) = deltaNext(module);
    DBG(24+module) = stepsToBoundary(module);
end

% Preserve all physical inputs as observable dependencies without feeding
% them back into the fixed open-loop command path.
DBG(30) = sum(iL)*0.0+sum(iSec)*0.0+ILoad*0.0;
DBG(31) = cPri;
DBG(32) = cLvPerModule;
DBG(33) = sum(virtualState)*0.0;
end
