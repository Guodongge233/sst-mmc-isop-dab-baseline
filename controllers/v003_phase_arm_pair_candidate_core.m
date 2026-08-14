function [nUpperBest,nLowerBest,safetyViolationBest,rawPeakBest, ...
    armEnergyViolationBest] = ...
    v003_phase_arm_pair_candidate_core( ...
    nUpperPrevious,nLowerPrevious,mUpper,mLower,prefixUpper,prefixLower, ...
    wUpperNow,wLowerNow,wUlScale,iUpper,iLower,N,Vdc,TsPlant,ePhase, ...
    iLine,iLineRef,iCircRef,Lline,Rline,Vfallback,phasePriority, ...
    vDiffTarget,iCirc,LcircCommonDrive)
%#codegen
% Constraint-first arm-pair candidate selection with a robust current guard.

pairFloor = int32(floor(mUpper+mLower));
pairCeil = int32(ceil(mUpper+mLower));
upperCenter = int32(round(mUpper));
armCurrentHardLimit = 1200.0;
% One module changes the 4 uH common-mode current by roughly 250 A in one
% 1 us plant step. Preserve that physical margin below the 1.2 kA gate.
armCurrentGuard = 0.80*armCurrentHardLimit;
leakagePhysical = max(real(LcircCommonDrive),1.0e-9);

bestCost = 1.0e30;
safetyViolationBest = 1.0e30;
rawPeakBest = 1.0e30;
recoveryPeakBest = 1.0e30;
armEnergyViolationBest = 1.0e30;
nUpperBest = nUpperPrevious;
nLowerBest = nLowerPrevious;
rawCurrentNow = max(abs(real(iUpper)),abs(real(iLower)));
expandedSafetySet = rawCurrentNow >= 0.75*armCurrentGuard;
armNominal = double(N)*0.5*1.8e-3*Vfallback*Vfallback;
armEnergyLow = 0.90^2*armNominal;
armEnergyHigh = 1.10^2*armNominal;

for pairOffset = -1:2
    nPair = pairFloor+int32(pairOffset);
    inNominalSet = nPair >= pairFloor && nPair <= pairCeil;
    inExpandedSet = nPair >= pairFloor-1 && nPair <= pairCeil+1;
    if inNominalSet || (expandedSafetySet && inExpandedSet)
        % Continue with every executable upper/lower split for this pair.
    else
        continue;
    end
    for upperOffset = -2:2
        nU = int32(min(max(double(upperCenter)+double(upperOffset), ...
            0.0),double(N)));
        nL = nPair-nU;
        insertionStepOkay = abs(double(nU-nUpperPrevious)) <= 1.0 && ...
            abs(double(nL-nLowerPrevious)) <= 1.0;
        if nL >= 0 && nL <= N && insertionStepOkay
            vU = prefixUpper(double(nU)+1);
            vL = prefixLower(double(nL)+1);
            commonDrive = Vdc-vU-vL;
            vConverter = 0.5*(vL-vU);
            iLinePred = real(iLine)+TsPlant/max(Lline,1.0e-6)* ...
                (ePhase-vConverter-Rline*real(iLine));

            robustRawPeak = rawCurrentNow;
            futureRawPeak = 0.0;
            for model = 1:3
                if model == 1
                    leakage = leakagePhysical;
                elseif model == 2
                    leakage = 1.5*leakagePhysical;
                else
                    leakage = 2.0*leakagePhysical;
                end
                iCircRobust = iCirc+TsPlant/max(leakage,1.0e-9)* ...
                    commonDrive;
                iUpperPred = iCircRobust-0.5*iLinePred;
                iLowerPred = iCircRobust+0.5*iLinePred;
                futureRawPeak = max(futureRawPeak, ...
                    max(abs(iUpperPred),abs(iLowerPred)));
                robustRawPeak = max(robustRawPeak, ...
                    max(abs(iUpperPred),abs(iLowerPred)));
            end
            safetyViolation = max(robustRawPeak-armCurrentGuard,0.0);
            if expandedSafetySet
                recoveryPeak = futureRawPeak;
            else
                recoveryPeak = 0.0;
            end

            iCircPred = iCirc+TsPlant/leakagePhysical*commonDrive;
            lineErrorScale = max(1.0,0.02*abs(real(iLineRef)))/ ...
                sqrt(phasePriority);
            lineTrackingCost = ((iLinePred-real(iLineRef))/ ...
                lineErrorScale)^2;
            diffError = (0.5*(vL-vU)-vDiffTarget)/max(Vfallback,50.0);
            targetError = (double(nU)-mUpper)^2+ ...
                (double(nL)-mLower)^2;
            energyHorizon = max(TsPlant,1.0e-9);
            wUpperPred = wUpperNow+energyHorizon*vU*real(iUpper);
            wLowerPred = wLowerNow+energyHorizon*vL*real(iLower);
            armEnergyViolation = max([armEnergyLow-wUpperPred, ...
                armEnergyLow-wLowerPred,wUpperPred-armEnergyHigh, ...
                wLowerPred-armEnergyHigh,0.0]);
            ulEnergyCost = ((wUpperPred-wLowerPred)/wUlScale)^2;
            circTrackingCost = ((iCircPred-real(iCircRef))/40.0)^2;
            cost = lineTrackingCost+circTrackingCost+ ...
                0.30*ulEnergyCost+0.05*diffError^2+0.002*targetError;

            if safetyViolation < safetyViolationBest-1.0e-9 || ...
                    (abs(safetyViolation-safetyViolationBest) <= 1.0e-9 && ...
                    (recoveryPeak < recoveryPeakBest-1.0e-9 || ...
                    (abs(recoveryPeak-recoveryPeakBest) <= 1.0e-9 && ...
                    (armEnergyViolation < armEnergyViolationBest-1.0e-9 || ...
                    (abs(armEnergyViolation-armEnergyViolationBest) <= 1.0e-9 && ...
                    cost < bestCost)))))
                safetyViolationBest = safetyViolation;
                rawPeakBest = robustRawPeak;
                recoveryPeakBest = recoveryPeak;
                armEnergyViolationBest = armEnergyViolation;
                bestCost = cost;
                nUpperBest = nU;
                nLowerBest = nL;
            end
        end
    end
end
end
