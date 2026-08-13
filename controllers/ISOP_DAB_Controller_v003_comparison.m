% ISOP_DAB_CONTROLLER_V003_COMPARISON Standalone fair-comparison controller.
% The LVdc FCS-MPC, candidate set, current constraints and gate generation
% are identical in every mode. Only the module-balancing objective changes.

function [g1,g2,g3,g4,pTotal,pModel,phiMin,phiMaxNow, ...
    phiSatRatio,pCmdSatRatio,enabled,vPredBest,costBest,phiHoldDbg, ...
    tControlLastDbg,lvFilterState,lvFilterTime,pMeasuredDbg, ...
    pMeasuredSecDbg,modelErrorDbg,phiLatchFraction] = ...
    ISOP_DAB_Controller_v003_comparison(t,vpri,vlv,iL,iSec,iPriDc,iSecDc, ...
    ILoad,tCarrierStart,tPowerStart, ...
    tRamp,fs,Lsigma,nps,VlvRef,PmaxTotal,Kbal,pBalLim,phiLim, ...
    phaseSign,secondaryShift,phiBias,wV,wP,wPhi, ...
    primaryCapEstimate,lvCapEstimate,Ts,powerStep,balanceMode, ...
    primaryPeakLimit,secondaryPeakLimit)
% Cycle-synchronous DAB FCS-MPC with measured bridge-power correction.
persistent phiNext phiActive carrierCycleLast carrierGateEnabled ...
    pMeasuredPriFilt pMeasuredSecFilt pPriAccum pSecAccum ...
    pPriRawLast pSecRawLast tCycleStart powerCycleLast ...
    tControlLast tPowerLast initialized
N = numel(vpri);
cPri = max(abs(real(primaryCapEstimate)),1.0e-9);
mode = round(limit_scalar(real(balanceMode),0.0,3.0));
primaryPeak = max(abs(real(primaryPeakLimit)),1.0);
secondaryPeak = max(abs(real(secondaryPeakLimit)),1.0);
gateTimeStep = powerStep;
samplesPerPeriod = max(round(1.0/(fs*gateTimeStep)),4.0);
if isempty(initialized)
    phiNext = zeros(1,24);
    phiActive = zeros(1,24);
    carrierCycleLast = zeros(1,24);
    carrierGateEnabled = zeros(1,24);
    pMeasuredPriFilt = 0.0;
    pMeasuredSecFilt = 0.0;
    pPriAccum = 0.0;
    pSecAccum = 0.0;
    pPriRawLast = 0.0;
    pSecRawLast = 0.0;
    tCycleStart = t;
    powerCycleLast = floor(floor(t/gateTimeStep+0.25)/samplesPerPeriod);
    tControlLast = t-Ts;
    tPowerLast = t;
    initialized = 1.0;
elseif t < 1.0e-12 || t < tPowerLast
    phiNext = zeros(1,24);
    phiActive = zeros(1,24);
    carrierCycleLast = zeros(1,24);
    carrierGateEnabled = zeros(1,24);
    pMeasuredPriFilt = 0.0;
    pMeasuredSecFilt = 0.0;
    pPriAccum = 0.0;
    pSecAccum = 0.0;
    pPriRawLast = 0.0;
    pSecRawLast = 0.0;
    tCycleStart = t;
    powerCycleLast = floor(floor(t/gateTimeStep+0.25)/samplesPerPeriod);
    tControlLast = t-Ts;
    tPowerLast = t;
end

g1 = zeros(1,N); g2 = zeros(1,N);
g3 = zeros(1,N); g4 = zeros(1,N);
pTotal = 0.0; pModel = 0.0;
phiMin = 0.0; phiMaxNow = 0.0;
phiSatRatio = 0.0; pCmdSatRatio = 0.0; enabled = 0.0;
vPredBest = VlvRef; costBest = 0.0;
phiHoldDbg = phiActive;
tControlLastDbg = tControlLast;
lvFilterState = mean_abs(vlv,VlvRef);
lvFilterTime = t;
pMeasuredDbg = pMeasuredPriFilt;
pMeasuredSecDbg = pMeasuredSecFilt;
modelErrorDbg = 0.0;
phiLatchFraction = 0.0;

vp = vec_fixed(vpri,N,833.0);
vLvRaw = mean_abs(vlv,VlvRef);
iLv = vec_fixed(iL,N,0.0);
iSecLv = vec_fixed(iSec,N,0.0);
iPriDcLv = vec_fixed(iPriDc,N,0.0);
iSecDcLv = vec_fixed(iSecDc,N,0.0);
[vLv,lvFilterState,lvFilterTime] = lvdc_control_voltage(t,vLvRaw);
pLoad = max(real(ILoad),0.0)*max(vLv,10.0);

if t < tCarrierStart
    for j = 1:N
        carrierCycleLast(j) = dab_carrier_cycle_index( ...
            t,j,N,gateTimeStep,samplesPerPeriod);
        carrierGateEnabled(j) = 0.0;
    end
    phiNext = zeros(1,24);
    phiActive = zeros(1,24);
    pMeasuredPriFilt = 0.0;
    pMeasuredSecFilt = 0.0;
    pPriAccum = 0.0;
    pSecAccum = 0.0;
    pPriRawLast = 0.0;
    pSecRawLast = 0.0;
    tCycleStart = t;
    powerCycleLast = floor(floor(t/gateTimeStep+0.25)/samplesPerPeriod);
    tControlLast = t-Ts;
    tPowerLast = t;
    return;
end

pwmStage = smooth01((t-tPowerStart)/max(tRamp,1.0e-6));
phiQuantum = 2.0*pi*fs*gateTimeStep;
maxLevelPhysical = max(floor(abs(phiLim)/phiQuantum+1.0e-9),1.0);
phiStageLim = 0.0;

pActiveModelBefore = 0.0;
for j = 1:N
    pActiveModelBefore = pActiveModelBefore+ ...
        dab_power_sps(phiActive(j),vp(j),vLv,nps,Lsigma,fs);
end
modelBiasPrimary = limit_scalar(pMeasuredPriFilt-pActiveModelBefore, ...
    -0.25*PmaxTotal,0.25*PmaxTotal);
modelBiasSecondary = limit_scalar(pMeasuredSecFilt-pActiveModelBefore, ...
    -0.25*PmaxTotal,0.25*PmaxTotal);
measuredLoss = limit_scalar(pMeasuredPriFilt-pMeasuredSecFilt, ...
    0.0,0.10*PmaxTotal);

if pwmStage <= 0.0
    phiNext = zeros(1,24);
    tControlLast = t;
else
    levelLimit = 1.0+floor((maxLevelPhysical-1.0)*pwmStage);
    levelLimit = limit_scalar(levelLimit,1.0,maxLevelPhysical);
    phiStageLim = levelLimit*phiQuantum;
    levelCurrent = zeros(1,24);
    for j = 1:N
        levelCurrent(j) = round(phiNext(j)/phiQuantum);
    end
    pCommandNow = 0.0;
    for j = 1:N
        pCommandNow = pCommandNow+ ...
            dab_power_sps(phiNext(j),vp(j),vLv,nps,Lsigma,fs);
    end
    [costBest,vPredBest] = dab_lv_energy_candidate_cost( ...
        pCommandNow+modelBiasSecondary,pCommandNow+modelBiasPrimary, ...
        pMeasuredSecFilt,pLoad,measuredLoss,vLv,VlvRef,0.0, ...
        PmaxTotal,lvCapEstimate,Ts,wV,wP,wPhi);
    if t+1.0e-12 >= tControlLast+0.99*Ts
        wPriAvg = 0.0;
        for j = 1:N
            wPriAvg = wPriAvg+0.5*cPri*vp(j)*vp(j);
        end
        wPriAvg = wPriAvg/double(N);
        pBalRaw = zeros(1,24);
        vPriAvg = mean_abs(vp,833.0);
        for j = 1:N
            wPri = 0.5*cPri*vp(j)*vp(j);
            if mode == 2.0
                % Conventional voltage-deviation power redistribution. Its
                % small-signal gain exactly matches the proposed energy
                % controller at the current mean operating voltage.
                pBalRaw(j) = Kbal*cPri*vPriAvg*(vp(j)-vPriAvg);
            else
                pBalRaw(j) = Kbal*(wPri-wPriAvg);
            end
        end
        if mode == 2.0 || mode == 3.0
            pBal = project_zero_sum_box(pBalRaw,pBalLim,N);
        else
            pBal = zeros(1,24);
        end

        levelStep = 1.0;
        phiBest = phiNext;
        costBest = 1.0e30;
        for action = 0:(2*N)
            levelCand = levelCurrent;
            changedModule = 0.0;
            candidateValid = 1.0;
            if action > 0
                changedModule = ceil(double(action)/2.0);
                if mod(action,2) == 1
                    deltaLevel = levelStep;
                else
                    deltaLevel = -levelStep;
                end
                levelCand(changedModule) = ...
                    levelCand(changedModule)+deltaLevel;
                if levelCand(changedModule) < 0.0 || ...
                        levelCand(changedModule) > levelLimit || ...
                        abs(levelCand(changedModule)- ...
                        levelCurrent(changedModule)) > 1.0
                    candidateValid = 0.0;
                end
            end
            if candidateValid > 0.5
                phiCand = zeros(1,24);
                pCandModule = zeros(1,24);
                pCand = 0.0;
                for j = 1:N
                    phiCand(j) = levelCand(j)*phiQuantum;
                    pCandModule(j) = dab_power_sps(phiCand(j), ...
                        vp(j),vLv,nps,Lsigma,fs);
                    pCand = pCand+pCandModule(j);
                end
                pPredPrimary = pCand+modelBiasPrimary;
                pPredSecondary = pCand+modelBiasSecondary;
                moveMetric = sum(abs(levelCand-levelCurrent));
                [costCand,vPredCand] = dab_lv_energy_candidate_cost( ...
                    pPredSecondary,pPredPrimary,pMeasuredSecFilt,pLoad, ...
                    measuredLoss,vLv,VlvRef,moveMetric,PmaxTotal, ...
                    lvCapEstimate,Ts,wV,wP,wPhi);
                wPriPred = zeros(1,24);
                pInputModule = zeros(1,24);
                vpriSum = max(sum_abs(vp),100.0);
                iSeriesPred = pCand/vpriSum;
                for j = 1:N
                    pInputModule(j) = vp(j)*iSeriesPred;
                    wPriPred(j) = 0.5*cPri*vp(j)*vp(j)+ ...
                        Ts*(pInputModule(j)-pCandModule(j));
                end
                energySpreadCost = std_fixed(wPriPred)/ ...
                    max(0.02*wPriAvg,1.0e-9);
                vPriPred = zeros(1,24);
                for j = 1:N
                    vPriPred(j) = sqrt(max(2.0*wPriPred(j)/cPri,0.0));
                end
                voltageSpreadCost = std_fixed(vPriPred)/ ...
                    max(0.02*mean_abs(vPriPred,833.0),1.0e-6);
                balanceScale = max(abs(dab_power_sps(phiQuantum, ...
                    mean_abs(vp,833.0),vLv,nps,Lsigma,fs)), ...
                    max(0.01*PmaxTotal/double(N),1.0e-6));
                balanceCost = 0.0;
                equalPowerCost = 0.0;
                pModuleMean = sum(pCandModule)/double(N);
                for j = 1:N
                    balanceError = (pCandModule(j)- ...
                        pInputModule(j)-pBal(j))/balanceScale;
                    balanceCost = balanceCost+balanceError*balanceError;
                    equalPowerError = ...
                        (pCandModule(j)-pModuleMean)/balanceScale;
                    equalPowerCost = equalPowerCost+ ...
                        equalPowerError*equalPowerError;
                end
                balanceCost = balanceCost/double(N);
                equalPowerCost = equalPowerCost/double(N);

                balanceAugment = 0.0;
                if mode == 1.0
                    balanceAugment = 0.60*equalPowerCost;
                elseif mode == 2.0
                    balanceAugment = ...
                        0.10*voltageSpreadCost*voltageSpreadCost+ ...
                        0.50*balanceCost;
                elseif mode == 3.0
                    balanceAugment = ...
                        0.10*energySpreadCost*energySpreadCost+ ...
                        0.50*balanceCost;
                end

                currentCenterCost = 0.0;
                currentPeakOver = 0.0;
                secondaryCurrentCenterCost = 0.0;
                secondaryCurrentPeakOver = 0.0;
                for j = 1:N
                    predictedPeak = dab_sps_current_peak(phiCand(j), ...
                        vp(j),vLv,nps,Lsigma,fs);
                    if levelCand(j) > 0.5
                        edgeStepPeak = (abs(vp(j))+abs(nps*vLv))* ...
                            gateTimeStep/max(Lsigma,1.0e-9);
                        predictedPeak = max(predictedPeak,edgeStepPeak);
                    end
                    predictedSecondaryPeak = nps*predictedPeak;
                    currentCenterCost = currentCenterCost+ ...
                        (predictedPeak/primaryPeak)^2/double(N);
                    secondaryCurrentCenterCost = ...
                        secondaryCurrentCenterCost+ ...
                        (predictedSecondaryPeak/secondaryPeak)^2/double(N);
                    currentPeakOver = max(currentPeakOver, ...
                        max((predictedPeak-primaryPeak)/ ...
                        (0.10*primaryPeak),0.0));
                    secondaryCurrentPeakOver = max( ...
                        secondaryCurrentPeakOver,max( ...
                        (predictedSecondaryPeak-secondaryPeak)/ ...
                        (0.10*secondaryPeak),0.0));
                end
                costCand = costCand+balanceAugment+ ...
                    0.02*(currentCenterCost+ ...
                    secondaryCurrentCenterCost)+ ...
                    80.0*(currentPeakOver*currentPeakOver+ ...
                    secondaryCurrentPeakOver*secondaryCurrentPeakOver);
                if costCand < costBest
                    costBest = costCand;
                    vPredBest = vPredCand;
                    phiBest = phiCand;
                end
            end
        end
        phiNext = phiBest;
        tControlLast = t;
    end
end

latchCount = 0.0;
for j = 1:N
    cycleNow = dab_carrier_cycle_index( ...
        t,j,N,gateTimeStep,samplesPerPeriod);
    if cycleNow > carrierCycleLast(j)
        phiActive(j) = phiNext(j);
        carrierCycleLast(j) = cycleNow;
        carrierGateEnabled(j) = 1.0;
        latchCount = latchCount+1.0;
    end
end
phiLatchFraction = latchCount/double(N);

phiGate = zeros(1,24);
phiSatCount = 0.0;
for j = 1:N
    phiGate(j) = phiBias+phaseSign*phiActive(j);
    if phiStageLim > 1.0e-9 && abs(phiNext(j)) > 0.98*phiStageLim
        phiSatCount = phiSatCount+1.0;
    end
    pTotal = pTotal+dab_power_sps(phiNext(j),vp(j),vLv,nps,Lsigma,fs);
    pModel = pModel+dab_power_sps(phiActive(j),vp(j),vLv,nps,Lsigma,fs);
end
[g1,g2,g3,g4] = dab_sps_gates( ...
    t,N,fs,phiGate,secondaryShift,gateTimeStep,samplesPerPeriod);
for j = 1:N
    if carrierGateEnabled(j) < 0.5
        g1(j) = 0.0; g2(j) = 0.0;
        g3(j) = 0.0; g4(j) = 0.0;
    end
end

pMeasuredPriRaw = 0.0;
pMeasuredSecRaw = 0.0;
for j = 1:N
    pMeasuredPriRaw = pMeasuredPriRaw+vp(j)*iPriDcLv(j);
    pMeasuredSecRaw = pMeasuredSecRaw+vLvRaw*iSecDcLv(j);
end
dtPower = t-tPowerLast;
if dtPower > 0.0 && dtPower < 5.0e-3
    pPriAccum = pPriAccum+pPriRawLast*dtPower;
    pSecAccum = pSecAccum+pSecRawLast*dtPower;
elseif dtPower >= 5.0e-3
    pPriAccum = 0.0;
    pSecAccum = 0.0;
    tCycleStart = t;
end
% Simulink may evaluate this chart repeatedly at one physical timestamp.
% Repeated algebraic evaluations update the held sample but add no energy.
pPriRawLast = pMeasuredPriRaw;
pSecRawLast = pMeasuredSecRaw;
powerCycleNow = floor(floor(t/gateTimeStep+0.25)/samplesPerPeriod);
if powerCycleNow > powerCycleLast
    cycleDuration = t-tCycleStart;
    if cycleDuration > 0.50/max(fs,1.0)
        pMeasuredPriFilt = pPriAccum/cycleDuration;
        pMeasuredSecFilt = pSecAccum/cycleDuration;
    end
    pPriAccum = 0.0;
    pSecAccum = 0.0;
    tCycleStart = t;
    powerCycleLast = powerCycleNow;
end
if t >= tPowerLast
    tPowerLast = t;
end

enabled = mean(carrierGateEnabled);
phiMin = min(phiGate);
phiMaxNow = max(phiGate);
phiSatRatio = phiSatCount/double(N);
phiHoldDbg = phiActive;
tControlLastDbg = tControlLast;
pMeasuredDbg = pMeasuredPriFilt;
pMeasuredSecDbg = pMeasuredSecFilt;
modelErrorDbg = pMeasuredPriFilt-pModel;
if abs(pTotal) > PmaxTotal+1.0
    pCmdSatRatio = 1.0;
end
end

function y = project_zero_sum_box(x,limit,N)
% Exact Euclidean projection onto sum(y)=0 and abs(y_j)<=limit.
bound = max(abs(real(limit)),0.0);
y = zeros(1,24);
if bound <= 0.0
    return;
end
lambdaLo = -bound;
lambdaHi = bound;
for j = 1:N
    lambdaLo = min(lambdaLo,x(j)-bound);
    lambdaHi = max(lambdaHi,x(j)+bound);
end
for iteration = 1:50
    lambda = 0.5*(lambdaLo+lambdaHi);
    sumY = 0.0;
    for j = 1:N
        sumY = sumY+limit_scalar(x(j)-lambda,-bound,bound);
    end
    if sumY > 0.0
        lambdaLo = lambda;
    else
        lambdaHi = lambda;
    end
end
lambda = 0.5*(lambdaLo+lambdaHi);
for j = 1:N
    y(j) = limit_scalar(x(j)-lambda,-bound,bound);
end
residual = sum(y);
for j = 1:N
    if abs(residual) <= 1.0e-9
        break;
    end
    roomLo = y(j)+bound;
    roomHi = bound-y(j);
    correction = limit_scalar(residual,-roomHi,roomLo);
    y(j) = y(j)-correction;
    residual = residual-correction;
end
end

function [cost,vPred] = dab_lv_energy_candidate_cost( ...
    pPredSecondary,pPredPrimary,pDelayed,pLoad,pLoss,Vlv,VlvRef,move, ...
    PmaxTotal,lvCapEstimate,Ts,wV,wP,wPhi)
ceq = max(abs(lvCapEstimate),1.0e-6);
eNow = 0.5*ceq*max(abs(Vlv),10.0)^2;
predictionStepsAfterDelay = 3.0;
ePred = max(eNow+Ts*(pDelayed-pLoad)+ ...
    predictionStepsAfterDelay*Ts*(pPredSecondary-pLoad),0.0);
vPred = sqrt(2.0*ePred/ceq);
vErr = (vPred - VlvRef)/max(0.005*abs(VlvRef),1.0);
pMismatchOut = (pPredSecondary-pLoad)/max(abs(PmaxTotal),1.0);
pMismatchIn = (pPredPrimary-pLoad-pLoss)/max(abs(PmaxTotal),1.0);
phiMove = move;
pOver = max((max(abs(pPredPrimary),abs(pPredSecondary))-PmaxTotal)/ ...
    max(abs(PmaxTotal),1.0),0.0);
cost = max(wV,0.0)*vErr*vErr+max(wP,0.0)*0.5* ...
    (pMismatchOut*pMismatchOut+pMismatchIn*pMismatchIn)+ ...
    max(wPhi,0.0)*phiMove*phiMove + 100.0*pOver*pOver;
end

function [y,xState,tState] = lvdc_control_voltage(t,x)
persistent xFilt tLast
if isempty(xFilt) || t < 1.0e-12
    xFilt = x;
    tLast = t;
end
dt = t - tLast;
if dt > 0.0 && dt < 5.0e-3
    alpha = limit_scalar(dt/(1.00e-3 + dt),0.0,1.0);
    xFilt = xFilt + alpha*(x - xFilt);
    tLast = t;
elseif dt >= 5.0e-3
    xFilt = x;
    tLast = t;
end
y = xFilt;
xState = xFilt;
tState = tLast;
end

function [g1,g2,g3,g4] = dab_sps_gates( ...
    t,N,fs,phi,secondaryShift,gateTimeStep,samplesPerPeriod)
g1 = zeros(1,N); g2 = zeros(1,N); g3 = zeros(1,N); g4 = zeros(1,N);
sampleIndex = floor(t/gateTimeStep+0.25);
phiQuantum = 2.0*pi*fs*gateTimeStep;
secondaryOffset = round(secondaryShift*samplesPerPeriod);
for j = 1:N
    carrierOffset = round((double(j)-1.0)*samplesPerPeriod/double(N));
    primarySlot = sampleIndex+carrierOffset;
    shiftSamples = round(phi(j)/phiQuantum)-secondaryOffset;
    secondarySlot = primarySlot-shiftSamples;
    primaryState = dab_balanced_bridge_state(primarySlot,samplesPerPeriod);
    secondaryState = dab_balanced_bridge_state(secondarySlot,samplesPerPeriod);
    if primaryState > 0.0
        g1(j) = 1.0;
        g2(j) = 0.0;
    else
        g1(j) = 0.0;
        g2(j) = 1.0;
    end
    if secondaryState > 0.0
        g3(j) = 1.0;
        g4(j) = 0.0;
    else
        g3(j) = 0.0;
        g4(j) = 1.0;
    end
end
end

function cycleIndex = dab_carrier_cycle_index( ...
    t,moduleIndex,moduleCount,gateTimeStep,samplesPerPeriod)
sampleIndex = floor(t/gateTimeStep+0.25);
carrierOffset = round((double(moduleIndex)-1.0)* ...
    samplesPerPeriod/double(moduleCount));
cycleIndex = floor((sampleIndex+carrierOffset)/samplesPerPeriod);
end

function state = dab_balanced_bridge_state(sampleIndex,samplesPerPeriod)
superPeriod = 2.0*samplesPerPeriod;
slot = sampleIndex-superPeriod*floor(sampleIndex/superPeriod);
firstHighEnd = ceil(0.5*samplesPerPeriod);
firstCycleEnd = samplesPerPeriod;
secondHighEnd = samplesPerPeriod+floor(0.5*samplesPerPeriod);
if slot < firstHighEnd || ...
        (slot >= firstCycleEnd && slot < secondHighEnd)
    state = 1.0;
else
    state = -1.0;
end
end

function p = dab_power_sps(phi,Vpri,Vlv,nps,Lsigma,fs)
Vp = max(abs(Vpri),10.0);
Vs = max(abs(nps*Vlv),10.0);
A = Vp*Vs/(2.0*fs*Lsigma);
d = min(abs(phi)/pi,0.499);
p = sign(phi)*A*d*(1.0-d);
end

function peak = dab_sps_current_peak(phi,Vpri,Vlv,nps,Lsigma,fs)
% Phase-invariant SPS steady-state leakage-current extrema. This avoids
% biasing interleaved modules by the current sample seen at one global tick.
vp = max(abs(Vpri),10.0);
vs = max(abs(nps*Vlv),10.0);
delta = min(abs(phi),0.499*pi);
omegaL = max(2.0*pi*fs*Lsigma,1.0e-9);
halfCycleDelta = (vp*pi+vs*(2.0*delta-pi))/omegaL;
iAtPrimaryEdge = -0.5*halfCycleDelta;
iAtShiftedEdge = iAtPrimaryEdge+(vp+vs)*delta/omegaL;
peak = max(abs(iAtPrimaryEdge),abs(iAtShiftedEdge));
end

function y = smooth01(x)
if x <= 0.0
    y = 0.0;
elseif x >= 1.0
    y = 1.0;
else
    y = x*x*(3.0 - 2.0*x);
end
end

function y = vec_fixed(x,N,fallback)
y = fallback*ones(1,N);
m = min(numel(x),N);
for k = 1:m
    val = real(x(k));
    if isfinite(val)
        y(k) = val;
    end
end
end

function y = sum_abs(x)
y = 0.0;
for k = 1:numel(x)
    y = y + abs(real(x(k)));
end
end

function y = mean_abs(x,fallback)
if numel(x) == 0
    y = fallback;
else
    y = sum_abs(x)/double(numel(x));
end
end

function y = std_fixed(x)
n = numel(x);
if n <= 1
    y = 0.0;
    return;
end
mu = 0.0;
for k = 1:n
    mu = mu + real(x(k));
end
mu = mu/double(n);
acc = 0.0;
for k = 1:n
    d = real(x(k)) - mu;
    acc = acc + d*d;
end
y = sqrt(acc/double(n-1));
end

function y = limit_scalar(x,lo,hi)
y = min(max(x,lo),hi);
end
