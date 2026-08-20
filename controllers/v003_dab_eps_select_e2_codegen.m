function [phiBestLevel,deltaBestLevel,iPeakPrimaryBest, ...
    iPeakSecondaryBest,pPrimaryBest,pSecondaryBest,feasibleBest, ...
    currentViolationBest,recoveryResidualBest,costBest,vPredBest] = ...
    v003_dab_eps_select_e2_codegen(t,moduleIndex,iPrimaryMeasured, ...
    iSecondaryMeasured,vPrimary,vLvElectrical,vLvControl, ...
    phiActiveLevel,deltaActiveLevel, ...
    phiPlanLevel,deltaPlanLevel,pPrimaryPlan,pSecondaryPlan, ...
    iPeakPrimaryPlan,iPeakSecondaryPlan,pBal,levelLimit,phaseSign, ...
    secondaryShift,phiBias,fs,pMeasuredSecondary,pLoad,measuredLoss, ...
    VlvRef,PmaxTotal,lvCapEstimate,Ts,wV,wP,wPhi,biasPrimary, ...
    biasSecondary,balanceScale)
%V003_DAB_EPS_SELECT_E2_CODEGEN Reference-preserving EPS realization.
% The outer SPS FCS remains the energy/power planner. This inner search uses
% u=(phi,delta) only to realize that fixed module trajectory with lower
% current. If a held prefix already exceeds a current limit, candidate
% ranking uses only controllable future current, terminal contraction, and
% the same fixed power trajectory; it never treats another module's held
% current as a property of this module's candidate.

%#codegen
N = 24;
sampleCount = 50.0;
dt = 1.0e-6;
phiQuantum = 2.0*pi*fs*dt;
secondaryOffset = round(secondaryShift*sampleCount);
phiActiveGate = phiBias+phaseSign*phiActiveLevel*phiQuantum;
phiActiveElectrical = round(phiActiveGate/phiQuantum)-secondaryOffset;
primaryLimit = 1.20*sqrt(2.0)*140.0e3/833.0;
secondaryLimit = 1.20*sqrt(2.0)*140.0e3/800.0;
modulePowerScale = max(abs(PmaxTotal)/double(N),1.0);

phiBestLevel = 0.0;
deltaBestLevel = 0.0;
iPeakPrimaryBest = 0.0;
iPeakSecondaryBest = 0.0;
pPrimaryBest = 0.0;
pSecondaryBest = 0.0;
feasibleBest = 0.0;
currentViolationBest = 0.0;
recoveryResidualBest = 0.0;
costBest = 0.0;
vPredBest = VlvRef;
bestInitialized = 0.0;

[boundaryPrimary,boundarySecondaryRef,prefixPeakPrimary, ...
    prefixPeakSecondary] = v003_dab_eps_to_boundary_codegen( ...
    t,moduleIndex,iPrimaryMeasured,iSecondaryMeasured, ...
    vPrimary(moduleIndex),vLvElectrical,phiActiveElectrical, ...
    deltaActiveLevel);

wPriAvg = 0.0;
for j = 1:N
    wPriAvg = wPriAvg+0.5*720e-6*vPrimary(j)*vPrimary(j);
end
wPriAvg = wPriAvg/double(N);
% The EPS realization reference is the outer SPS action evaluated from the
% same measured state and module boundary. deltaPlanLevel is the pending EPS
% waveform state, so it must not feed back into the SPS power reference.
phiReferenceGate = phiBias+ ...
    phaseSign*phiPlanLevel(moduleIndex)*phiQuantum;
phiReferenceElectrical = round(phiReferenceGate/phiQuantum)- ...
    secondaryOffset;
[~,~,planPrimaryTarget,planSecondaryTarget] = ...
    v003_dab_eps_cycle_e2_codegen(boundaryPrimary, ...
    boundarySecondaryRef,prefixPeakPrimary,prefixPeakSecondary, ...
    vPrimary(moduleIndex),vLvElectrical,phiReferenceElectrical,0.0);

for deltaLevel = 0:2:24
    for phiLevel = -7:7
        if abs(phiLevel) <= levelLimit
            phiGate = phiBias+phaseSign*double(phiLevel)*phiQuantum;
            phiElectrical = round(phiGate/phiQuantum)-secondaryOffset;
            [iPeakPrimary,iPeakSecondary,pPrimary,pSecondary, ...
                iFuturePeakPrimary,iFuturePeakSecondary, ...
                iTerminalPrimary,iTerminalSecondary] = ...
                v003_dab_eps_cycle_e2_codegen(boundaryPrimary, ...
                boundarySecondaryRef,prefixPeakPrimary, ...
                prefixPeakSecondary,vPrimary(moduleIndex),vLvElectrical, ...
                phiElectrical,double(deltaLevel));

            pPrimaryCandidate = pPrimaryPlan;
            pSecondaryCandidate = pSecondaryPlan;
            peakPrimaryCandidate = iPeakPrimaryPlan;
            peakSecondaryCandidate = iPeakSecondaryPlan;
            pPrimaryCandidate(moduleIndex) = pPrimary;
            pSecondaryCandidate(moduleIndex) = pSecondary;
            peakPrimaryCandidate(moduleIndex) = iPeakPrimary;
            peakSecondaryCandidate(moduleIndex) = iPeakSecondary;
            pPrimaryTotal = sum(pPrimaryCandidate);
            pSecondaryTotal = sum(pSecondaryCandidate);

            moveMetric = abs(double(phiLevel)-phiPlanLevel(moduleIndex))+ ...
                0.5*abs(double(deltaLevel)-deltaPlanLevel(moduleIndex));
            [candidateCost,vPred] = eps_lv_energy_cost( ...
                pSecondaryTotal+biasSecondary, ...
                pPrimaryTotal+biasPrimary,pMeasuredSecondary,pLoad, ...
                measuredLoss,vLvControl,VlvRef,moveMetric,PmaxTotal, ...
                lvCapEstimate,Ts,wV,wP,wPhi);

            vpriSum = max(sum_abs_codegen(vPrimary),100.0);
            iSeriesPred = pPrimaryTotal/vpriSum;
            wPriPred = zeros(1,N);
            pInputModule = zeros(1,N);
            balanceCost = 0.0;
            currentCenterPrimary = 0.0;
            currentCenterSecondary = 0.0;
            for j = 1:N
                pInputModule(j) = vPrimary(j)*iSeriesPred;
                wPriPred(j) = 0.5*720e-6*vPrimary(j)*vPrimary(j)+ ...
                    Ts*(pInputModule(j)-pPrimaryCandidate(j));
                balanceError = (pPrimaryCandidate(j)- ...
                    pInputModule(j)-pBal(j))/max(balanceScale,1.0);
                balanceCost = balanceCost+balanceError*balanceError;
                currentCenterPrimary = currentCenterPrimary+ ...
                    (peakPrimaryCandidate(j)/primaryLimit)^2/double(N);
                currentCenterSecondary = currentCenterSecondary+ ...
                    (peakSecondaryCandidate(j)/secondaryLimit)^2/double(N);
            end
            balanceCost = balanceCost/double(N);
            vpriCost = std_codegen(wPriPred)/max(0.02*wPriAvg,1.0);
            planPrimaryResidual = (pPrimary-planPrimaryTarget)/ ...
                modulePowerScale;
            planSecondaryResidual = (pSecondary-planSecondaryTarget)/ ...
                modulePowerScale;
            planResidual = sqrt(0.5*(planPrimaryResidual^2+ ...
                planSecondaryResidual^2));
            candidateCost = candidateCost+0.10*vpriCost*vpriCost+ ...
                0.50*balanceCost+0.02*(currentCenterPrimary+ ...
                currentCenterSecondary)+max(wP,0.0)*planResidual^2;

            primaryViolation = max(iPeakPrimary/primaryLimit-1.0,0.0);
            secondaryViolation = max( ...
                iPeakSecondary/secondaryLimit-1.0,0.0);
            currentViolation = sqrt(primaryViolation^2+ ...
                secondaryViolation^2);
            feasible = double(currentViolation <= 1.0e-12);
            futurePrimaryViolation = max( ...
                iFuturePeakPrimary/primaryLimit-1.0,0.0);
            futureSecondaryViolation = max( ...
                iFuturePeakSecondary/secondaryLimit-1.0,0.0);
            futureViolation = sqrt(futurePrimaryViolation^2+ ...
                futureSecondaryViolation^2);
            terminalNorm = sqrt(0.5*((iTerminalPrimary/primaryLimit)^2+ ...
                (iTerminalSecondary/secondaryLimit)^2));
            recoveryResidual = sqrt(futureViolation^2+terminalNorm^2+ ...
                max(wP,0.0)*planResidual^2);

            better = v003_dab_eps_candidate_better_e2(feasible, ...
                candidateCost,recoveryResidual,bestInitialized, ...
                feasibleBest,costBest,recoveryResidualBest);
            if better
                phiBestLevel = double(phiLevel);
                deltaBestLevel = double(deltaLevel);
                iPeakPrimaryBest = iPeakPrimary;
                iPeakSecondaryBest = iPeakSecondary;
                pPrimaryBest = pPrimary;
                pSecondaryBest = pSecondary;
                feasibleBest = feasible;
                currentViolationBest = currentViolation;
                recoveryResidualBest = recoveryResidual;
                costBest = candidateCost;
                vPredBest = vPred;
                bestInitialized = 1.0;
            end
        end
    end
end
end

function [cost,vPred] = eps_lv_energy_cost( ...
    pPredSecondary,pPredPrimary,pDelayed,pLoad,pLoss,vLvControl, ...
    VlvRef,move, ...
    PmaxTotal,lvCapEstimate,Ts,wV,wP,wPhi)
ceq = max(abs(lvCapEstimate),1.0e-6);
eNow = 0.5*ceq*max(abs(vLvControl),10.0)^2;
predictionStepsAfterDelay = 3.0;
ePred = max(eNow+Ts*(pDelayed-pLoad)+ ...
    predictionStepsAfterDelay*Ts*(pPredSecondary-pLoad),0.0);
vPred = sqrt(2.0*ePred/ceq);
vErr = (vPred-VlvRef)/max(0.005*abs(VlvRef),1.0);
pMismatchOut = (pPredSecondary-pLoad)/max(abs(PmaxTotal),1.0);
pMismatchIn = (pPredPrimary-pLoad-pLoss)/max(abs(PmaxTotal),1.0);
pOver = max((max(abs(pPredPrimary),abs(pPredSecondary))-PmaxTotal)/ ...
    max(abs(PmaxTotal),1.0),0.0);
cost = max(wV,0.0)*vErr*vErr+max(wP,0.0)*0.5* ...
    (pMismatchOut*pMismatchOut+pMismatchIn*pMismatchIn)+ ...
    max(wPhi,0.0)*move*move+100.0*pOver*pOver;
end

function value = sum_abs_codegen(x)
value = 0.0;
for k = 1:24
    value = value+abs(x(k));
end
end

function value = std_codegen(x)
average = sum(x)/24.0;
variance = 0.0;
for k = 1:24
    difference = x(k)-average;
    variance = variance+difference*difference;
end
value = sqrt(variance/24.0);
end
