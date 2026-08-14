function [pBest,wPredBest,costBest] = v003_mmc_energy_candidate_core( ...
    pPrevious,pDab,pLoss,pReserveRate,wNow,wTarget,Pmax,H,dP,selectEnable)
%V003_MMC_ENERGY_CANDIDATE_CORE Select the physical AC-power candidate.
% Analytic disturbance and energy-closure candidates prevent a quantization
% dead zone when the required no-load power is below the lattice step.
%#codegen

pLimit = max(real(Pmax),1.0);
pMinimum = -0.10*pLimit;
pMaximum = pLimit;
horizon = max(real(H),1.0e-6);
step = max(real(dP),1.0);

pBest = limit_local(real(pPrevious),pMinimum,pMaximum);
[costBest,wPredBest] = candidate_cost(pBest,pPrevious,pDab,pLoss, ...
    pReserveRate,wNow,wTarget,pLimit,horizon);
if selectEnable < 0.5
    return;
end

for q = -8:8
    pCandidate = limit_local(pPrevious+double(q)*step, ...
        pMinimum,pMaximum);
    [costCandidate,wPredCandidate] = candidate_cost( ...
        pCandidate,pPrevious,pDab,pLoss,pReserveRate,wNow,wTarget, ...
        pLimit,horizon);
    if costCandidate < costBest
        pBest = pCandidate;
        wPredBest = wPredCandidate;
        costBest = costCandidate;
    end
end

pDisturbance = pDab+pLoss+pReserveRate;
pEnergyClosure = pDab+pLoss+(wTarget-wNow)/horizon;
analyticCandidates = [pDisturbance,pEnergyClosure, ...
    0.5*(pDisturbance+pEnergyClosure)];
for k = 1:3
    pCandidate = limit_local(analyticCandidates(k),pMinimum,pMaximum);
    [costCandidate,wPredCandidate] = candidate_cost( ...
        pCandidate,pPrevious,pDab,pLoss,pReserveRate,wNow,wTarget, ...
        pLimit,horizon);
    if costCandidate < costBest
        pBest = pCandidate;
        wPredBest = wPredCandidate;
        costBest = costCandidate;
    end
end
end

function [cost,wPred] = candidate_cost( ...
    pCandidate,pPrevious,pDab,pLoss,pReserveRate,wNow,wTarget,Pmax,H)
wPred = wNow+H*(pCandidate-pDab-pLoss);
energyError = (wPred-wTarget)/25.0e3;
powerBalance = (pCandidate-pDab-pLoss-pReserveRate)/max(Pmax,1.0);
% Movement is normalized by the physical actuator range. The former
% 8*dP normalization made an 8--11 kW loss-balancing command more expensive
% than allowing roughly 2 kJ of buffer depletion.
movement = (pCandidate-pPrevious)/max(Pmax,1.0);
cost = energyError*energyError+0.10*powerBalance*powerBalance+ ...
    0.05*movement*movement;
end

function value = limit_local(value,lower,upper)
value = min(max(real(value),real(lower)),real(upper));
end
