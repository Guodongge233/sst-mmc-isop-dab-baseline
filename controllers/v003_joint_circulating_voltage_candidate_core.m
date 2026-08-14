function [vBest,costBest,voltageMargin] = ...
    v003_joint_circulating_voltage_candidate_core( ...
    currents,references,vPrevious,Lz,Rz,TsPlant,Vhalf,Vdc)
%V003_JOINT_CIRCULATING_VOLTAGE_CANDIDATE_CORE Physical common-mode MPC.
% With vU = Vhalf-vAc+vCirc and vL = Vhalf+vAc+vCirc,
% (Lself-M)*diCirc/dt = 0.5*(Vdc-2*Vhalf)-vCirc-R*iCirc.
%#codegen

vLimit = 0.08*max(real(Vhalf),100.0);
vStep = 0.015*max(real(Vhalf),100.0);
maxSlew = 0.02*max(real(Vhalf),100.0);
sampleTime = max(real(TsPlant),1.0e-9);
inductance = max(real(Lz),1.0e-9);
commonOffset = 0.5*(real(Vdc)-2.0*real(Vhalf));

vBase = zeros(1,3);
for phase = 1:3
    vBase(phase) = commonOffset-real(Rz)*real(currents(phase))- ...
        inductance*(real(references(phase))-real(currents(phase)))/ ...
        sampleTime;
end

vBest = real(vPrevious);
costBest = 1.0e30;
currentScale = max(sqrt(mean(real(references).*real(references))),40.0);
for q = -3:3
    vCandidate = zeros(1,3);
    for phase = 1:3
        target = limit_local(vBase(phase)+double(q)*vStep, ...
            -vLimit,vLimit);
        vCandidate(phase) = real(vPrevious(phase))+limit_local( ...
            target-real(vPrevious(phase)),-maxSlew,maxSlew);
    end
    worstTracking = 0.0;
    phaseSpreadCost = 0.0;
    for model = 1:3
        if model == 1
            lTest = 0.70*inductance;
        elseif model == 2
            lTest = inductance;
        else
            lTest = 1.30*inductance;
        end
        iPredicted = zeros(1,3);
        for phase = 1:3
            iPredicted(phase) = real(currents(phase))+ ...
                sampleTime/max(lTest,1.0e-9)*(commonOffset- ...
                vCandidate(phase)-real(Rz)*real(currents(phase)));
        end
        tracking = sum((iPredicted-real(references)).^2)/ ...
            (3.0*currentScale^2);
        phaseSpread = sum((iPredicted-mean(iPredicted)).^2)/ ...
            (3.0*currentScale^2);
        worstTracking = max(worstTracking,tracking);
        phaseSpreadCost = max(phaseSpreadCost,phaseSpread);
    end
    movement = sum((vCandidate-real(vPrevious)).^2)/(3.0*vLimit^2);
    margin = max(1.0-max(abs(vCandidate))/max(vLimit,1.0),0.0);
    candidateCost = worstTracking+0.10*phaseSpreadCost+ ...
        0.01*movement+1.0e-4/((margin+0.05)^2);
    if candidateCost < costBest
        costBest = candidateCost;
        vBest = vCandidate;
    end
end
voltageMargin = max(1.0-max(abs(vBest))/max(vLimit,1.0),0.0);
end

function value = limit_local(value,lower,upper)
value = min(max(real(value),real(lower)),real(upper));
end
