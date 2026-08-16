function [eReserve,eReqUp,eReqDown,dEMvdc,dEFbsm,dEVpri,pReserveRate, ...
    infeasible,slackEnergy,curtailPower,costBest,sequenceIndex, ...
    forecastNow,forecastEnd,headroomUp,headroomDown] = ...
    v003_task_energy_trajectory_core(t,previewEnable,predTime,predPower, ...
    predSigma,predN,predValid,predTimestamp,taskCancel,taskCancelTime, ...
    pLoadMeasured,pGridMeasured,pDabMeasured,wMvdc,wFbsm,wVpri, ...
    vdc,vcapAll,vpri,Cmvdc,Csm,Cpri,VcapNom,VpriNom,PgridLimit)
%#codegen
% Task-oriented robust energy trajectory governor for the MMC only.
% The plant follows the finite-candidate executable trajectory eHold, not
% the discontinuous terminal command eCommandHold.

persistent eHold eCommandHold pRateHold pDeliveredHold tControlLast initialized ...
    eReqUpHold eReqDownHold dEMvdcHold dEFbsmHold dEVpriHold ...
    infeasibleHold slackHold curtailHold costHold sequenceHold ...
    forecastNowHold forecastEndHold headroomUpHold headroomDownHold

supervisoryTs = 1.0e-3;
blockTime = 6.0e-3;
blockCount = 4;
pathTau = 5.252e-3;
pathGain = 0.999241090919755;
rhoReserve = 0.70;
kSigma = 1.645;
pRateStep = 75.0e3;
pRateLimit = 1.20e6;
pDabLimit = 2.80e6;
vdcMin = 19.0e3;
vdcMax = 21.0e3;
vcapMin = 0.90*VcapNom;
vcapMax = 1.10*VcapNom;
vpriMin = 0.70*VpriNom;
vpriMax = 1.30*VpriNom;

if isempty(initialized)
    eHold = 0.0;
    eCommandHold = 0.0;
    pRateHold = 0.0;
    pDeliveredHold = 0.0;
    tControlLast = t-supervisoryTs;
    eReqUpHold = 0.0;
    eReqDownHold = 0.0;
    dEMvdcHold = 0.0;
    dEFbsmHold = 0.0;
    dEVpriHold = 0.0;
    infeasibleHold = 0.0;
    slackHold = 0.0;
    curtailHold = 0.0;
    costHold = 0.0;
    sequenceHold = 41.0;
    forecastNowHold = pLoadMeasured;
    forecastEndHold = pLoadMeasured;
    headroomUpHold = 0.0;
    headroomDownHold = 0.0;
    initialized = 1.0;
elseif t < 1.0e-12 || t < tControlLast
    eHold = 0.0;
    eCommandHold = 0.0;
    pRateHold = 0.0;
    pDeliveredHold = 0.0;
    tControlLast = t-supervisoryTs;
    eReqUpHold = 0.0;
    eReqDownHold = 0.0;
    dEMvdcHold = 0.0;
    dEFbsmHold = 0.0;
    dEVpriHold = 0.0;
    infeasibleHold = 0.0;
    slackHold = 0.0;
    curtailHold = 0.0;
    costHold = 0.0;
    sequenceHold = 41.0;
    forecastNowHold = pLoadMeasured;
    forecastEndHold = pLoadMeasured;
    headroomUpHold = 0.0;
    headroomDownHold = 0.0;
end

if previewEnable < 0.5
    eHold = 0.0;
    eCommandHold = 0.0;
    pRateHold = 0.0;
    pDeliveredHold = 0.0;
    eReqUpHold = 0.0;
    eReqDownHold = 0.0;
    dEMvdcHold = 0.0;
    dEFbsmHold = 0.0;
    dEVpriHold = 0.0;
    infeasibleHold = 0.0;
    slackHold = 0.0;
    curtailHold = 0.0;
    costHold = 0.0;
    sequenceHold = 41.0;
    forecastNowHold = pLoadMeasured;
    forecastEndHold = pLoadMeasured;
    tControlLast = t;
else
    if t+1.0e-12 >= tControlLast+0.99*supervisoryTs
        [mvdcUp,mvdcDown] = scalar_cap_headroom( ...
            vdc,Cmvdc,vdcMin,vdcMax);
        [fbsmUp,fbsmDown] = vector_cap_headroom( ...
            vcapAll,Csm,vcapMin,vcapMax,132);
        [vpriUp,vpriDown] = vector_cap_headroom( ...
            vpri,Cpri,vpriMin,vpriMax,24);
        usableUp = rhoReserve*(mvdcUp+fbsmUp+vpriUp);
        usableDown = rhoReserve*(mvdcDown+fbsmDown+vpriDown);
        headroomUpHold = usableUp;
        headroomDownHold = usableDown;

        forecastAvailable = predValid >= 0.5 && predN >= 2.0 && ...
            t+1.0e-12 >= predTimestamp;
        cancelActive = taskCancel >= 0.5 && ...
            t+1.0e-12 >= taskCancelTime;
        forecastNowLocal = pLoadMeasured;
        forecastEndLocal = pLoadMeasured;
        eUp = 0.0;
        eDown = 0.0;
        pSourceMeasured = pGridMeasured;
        if ~isfinite(pSourceMeasured)
            pSourceMeasured = pDabMeasured;
        end
        pSourcePred = min(max(pSourceMeasured,0.0),pDabLimit);
        wMvdcMeasured = 0.5*Cmvdc*vdc*vdc;
        wFbsmMeasured = 0.5*Csm*sum_square_fixed(vcapAll,132);
        wVpriMeasured = 0.5*Cpri*sum_square_fixed(vpri,24);
        measuredEnergyScale = max(wMvdc+wFbsm+wVpri,1.0);
        energyConsistency = (abs(wMvdc-wMvdcMeasured)+ ...
            abs(wFbsm-wFbsmMeasured)+abs(wVpri-wVpriMeasured))/ ...
            measuredEnergyScale;
        alphaBlock = 1.0-exp(-blockTime/pathTau);
        for block = 1:4
            queryTime = t+(double(block)-0.5)*blockTime;
            if forecastAvailable
                pMean = forecast_lookup_fixed(queryTime,predTime, ...
                    predPower,predN,pLoadMeasured);
                sigma = max(forecast_lookup_fixed(queryTime,predTime, ...
                    predSigma,predN,0.0),0.0);
            else
                pMean = pLoadMeasured;
                sigma = 0.0;
            end
            if cancelActive
                pMean = pLoadMeasured;
                sigma = 0.0;
            end
            if block == 1
                forecastNowLocal = pMean;
            end
            if block == blockCount
                forecastEndLocal = pMean;
            end
            pUpper = min(max(pMean+kSigma*sigma,0.0),pDabLimit);
            pLower = min(max(pMean-kSigma*sigma,0.0),pDabLimit);
            pSourceStart = pSourcePred;
            pSourceEnd = pSourceStart+alphaBlock*(pMean-pSourceStart);
            pSourceAverage = 0.5*(pSourceStart+pSourceEnd);
            eUp = eUp+blockTime*max(pUpper-pSourceAverage,0.0);
            eDown = eDown+blockTime*max(pSourceAverage-pLower,0.0);
            pSourcePred = pSourceEnd;
        end
        forecastNowHold = forecastNowLocal;
        forecastEndHold = forecastEndLocal;
        eReqUpHold = eUp;
        eReqDownHold = eDown;

        forecastDelta = forecastEndLocal-forecastNowLocal;
        sourceBias = 0.5*(forecastNowLocal+forecastEndLocal)- ...
            pGridMeasured;
        directionPower = sourceBias+0.25*forecastDelta;
        directionDeadband = 1.0e3;
        if cancelActive || directionPower < -directionDeadband
            rawTarget = -eDown;
            target = max(rawTarget,-usableDown);
        elseif directionPower > directionDeadband
            rawTarget = eUp;
            target = min(rawTarget,usableUp);
        else
            rawTarget = 0.0;
            target = 0.0;
        end
        capacitySlack = abs(rawTarget-target);
        eCommandHold = target;

        bestHard = inf;
        bestCostLocal = inf;
        bestSequence = 41.0;
        bestFirstRate = pRateHold;
        bestTerminalEnergy = eHold;
        sequence = 0.0;
        energyScale = max([abs(target),5.0e3]);
        for s1 = -1:1
            for s2 = -1:1
                for s3 = -1:1
                    for s4 = -1:1
                        sequence = sequence+1.0;
                        increments = [double(s1),double(s2), ...
                            double(s3),double(s4)];
                        rate = pRateHold;
                        delivered = pDeliveredHold;
                        ePred = eHold;
                        hard = 0.0;
                        movement = 0.0;
                        currentProxyCost = 0.0;
                        lossProxy = 0.0;
                        trajectoryCost = 0.0;
                        firstRate = rate;
                        for block = 1:4
                            previousRate = rate;
                            rate = min(max(rate+ ...
                                increments(block)*pRateStep, ...
                                -pRateLimit),pRateLimit);
                            if block == 1
                                firstRate = rate;
                            end
                            delivered = delivered+alphaBlock* ...
                                (pathGain*rate-delivered);
                            ePred = ePred+blockTime*delivered;
                            hard = hard+square_positive(ePred-usableUp)/ ...
                                max(usableUp,1.0)^2;
                            hard = hard+square_positive(-usableDown-ePred)/ ...
                                max(usableDown,1.0)^2;
                            pGridPred = pGridMeasured+rate;
                            hard = hard+square_positive(pGridPred-PgridLimit)/ ...
                                max(PgridLimit,1.0)^2;
                            hard = hard+square_positive(-pGridPred)/ ...
                                max(PgridLimit,1.0)^2;
                            currentProxy = abs(pGridPred)/(sqrt(3.0)*10.0e3);
                            hard = hard+square_positive(currentProxy-420.0)/ ...
                                (420.0^2);
                            currentProxyCost = currentProxyCost+ ...
                                (currentProxy/420.0)^2;
                            eReference = eHold+double(block)/ ...
                                double(blockCount)*(target-eHold);
                            trajectoryCost = trajectoryCost+ ...
                                ((ePred-eReference)/energyScale)^2;
                            movement = movement+ ...
                                ((rate-previousRate)/pRateStep)^2;
                            lossProxy = lossProxy+(abs(rate)/pRateLimit)^2;
                        end
                        terminalError = (ePred-target)/energyScale;
                        utilization = max(ePred,0.0)/max(usableUp,1.0)+ ...
                            max(-ePred,0.0)/max(usableDown,1.0);
                        cost = 1.0e6*hard+4.0*terminalError^2+ ...
                            2.0*trajectoryCost+ ...
                            0.005*movement+0.02*currentProxyCost+ ...
                            0.01*lossProxy+0.05*utilization^2+ ...
                            1.0e-4*energyConsistency^2;
                        if hard < bestHard-1.0e-15 || ...
                                (abs(hard-bestHard) <= 1.0e-15 && ...
                                cost < bestCostLocal)
                            bestHard = hard;
                            bestCostLocal = cost;
                            bestSequence = sequence;
                            bestFirstRate = firstRate;
                            bestTerminalEnergy = ePred;
                        end
                    end
                end
            end
        end

        alphaSupervisor = 1.0-exp(-supervisoryTs/pathTau);
        pDeliveredHold = pDeliveredHold+alphaSupervisor* ...
            (pathGain*bestFirstRate-pDeliveredHold);
        eHold = eHold+supervisoryTs*pDeliveredHold;
        eHold = min(max(eHold,-usableDown),usableUp);
        pRateHold = bestFirstRate;
        terminalSlack = max(abs(target-bestTerminalEnergy)-1.0e3,0.0);
        slackHold = capacitySlack+terminalSlack;
        infeasibleHold = double(bestHard > 1.0e-12 || ...
            capacitySlack > 1.0 || terminalSlack > 1.0);
        curtailHold = slackHold/(double(blockCount)*blockTime);
        costHold = bestCostLocal;
        sequenceHold = bestSequence;
        [dEMvdcHold,dEFbsmHold,dEVpriHold] = allocate_reserve( ...
            eHold,rhoReserve*mvdcUp,rhoReserve*mvdcDown, ...
            rhoReserve*fbsmUp,rhoReserve*fbsmDown, ...
            rhoReserve*vpriUp,rhoReserve*vpriDown);
        tControlLast = t;
    end
end

eReserve = eHold;
eReqUp = eReqUpHold;
eReqDown = eReqDownHold;
dEMvdc = dEMvdcHold;
dEFbsm = dEFbsmHold;
dEVpri = dEVpriHold;
pReserveRate = pRateHold;
infeasible = infeasibleHold;
slackEnergy = slackHold;
curtailPower = curtailHold;
costBest = costHold;
sequenceIndex = sequenceHold;
forecastNow = forecastNowHold;
forecastEnd = forecastEndHold;
headroomUp = headroomUpHold;
headroomDown = headroomDownHold;
end

function value = forecast_lookup_fixed(queryTime,time,power,n,fallback)
count = min(max(round(n),0),128);
if count < 1
    value = fallback;
    return;
end
if queryTime <= time(1)
    value = power(1);
    return;
end
for k = 2:128
    if k > count
        break;
    end
    if queryTime <= time(k)
        dt = max(time(k)-time(k-1),1.0e-9);
        blend = min(max((queryTime-time(k-1))/dt,0.0),1.0);
        value = power(k-1)+blend*(power(k)-power(k-1));
        return;
    end
end
value = power(count);
end

function [up,down] = scalar_cap_headroom(v,c,vMin,vMax)
vUse = min(max(abs(v),vMin),vMax);
up = max(0.5*c*(vMax*vMax-vUse*vUse),0.0);
down = max(0.5*c*(vUse*vUse-vMin*vMin),0.0);
end

function [up,down] = vector_cap_headroom(v,c,vMin,vMax,n)
up = 0.0;
down = 0.0;
for k = 1:n
    vUse = min(max(abs(v(k)),vMin),vMax);
    up = up+max(0.5*c*(vMax*vMax-vUse*vUse),0.0);
    down = down+max(0.5*c*(vUse*vUse-vMin*vMin),0.0);
end
end

function value = sum_square_fixed(v,n)
value = 0.0;
for k = 1:n
    value = value+v(k)*v(k);
end
end

function [dEMvdc,dEFbsm,dEVpri] = allocate_reserve( ...
    reserve,mvdcUp,mvdcDown,fbsmUp,fbsmDown,vpriUp,vpriDown)
if reserve >= 0.0
    capacities = [mvdcUp,0.65*fbsmUp,0.35*vpriUp];
else
    capacities = [mvdcDown,0.65*fbsmDown,0.35*vpriDown];
end
total = max(sum(capacities),1.0);
dEMvdc = reserve*capacities(1)/total;
dEFbsm = reserve*capacities(2)/total;
dEVpri = reserve-dEMvdc-dEFbsm;
end

function value = square_positive(value)
value = max(value,0.0);
value = value*value;
end
