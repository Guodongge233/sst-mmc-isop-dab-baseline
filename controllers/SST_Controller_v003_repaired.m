function [PWMAP1,PWMAP2,PWMAP3,PWMAP4,PWMAL1,PWMAL2,PWMAL3,PWMAL4,PWMBP1,PWMBP2,PWMBP3,PWMBP4,PWMBL1,PWMBL2,PWMBL3,PWMBL4,DABPWM1,DABPWM2,DABPWM3,DABPWM4,PWMCP1,PWMCP2,PWMCP3,PWMCP4,PWMCL1,PWMCL2,PWMCL3,PWMCL4,ACBreakerCmd,DBG] = f(t,iAP,iAL,iBP,iBL,iCP,iCL,VaP,VaL,VbP,VbL,VcP,VcL,Vpri,Vdc,ILoad,Vabc,Iabc,VdcL,IdcL,IdcSec,VbridgePri,VbridgeSec,ImagDab,IpriDcDab,IsecDcDab, V001_DabRampTime, V001_MmcPmax, V001_ICircRefMax, V001_KarmBal, V001_fsDab, V001_DAB_PHASE_SIGN, V001_DAB_SECONDARY_SHIFT, V001_DAB_PHI_BIAS, V001_MmcInnerMode, V001_MpcLeqScale, V001_MpcCandidateStepPu, V001_TimeOffset, V001_Circ100HzOptimizationEnable, V003_TaskPreviewEnable, FF_LongPreviewHorizon, FF_PredTime, FF_PredPower, FF_PredSigma, FF_PredN, FF_PredValid, FF_PredTimestamp, FF_TaskCancel, FF_TaskCancelTime, FF_VoltageMpcWeightV, FF_VoltageMpcWeightP, FF_VoltageMpcWeightPhi, FF_LvCapEstimate, FF_MmcPowerPathGain, FF_MmcExecutionHorizon, V003_StartupParamCheck_s, V003_StartupPrime_s, V003_StartupArmMatch_s, V003_StartupCloseEarliest_s, V003_StartupCurrentRamp_s, V003_StartupArmSlew_Vps, V003_StartupIrefSlew_Aps, V003_StartupCircSlew_Aps, V003_StartupMatchThreshold_V, V003_PowerStep_s)
%#codegen
% Production controller for the repaired full MMC-ISOP-DAB model.
% Vabc is fixed to [Vab,Vbc,Vca] and is reconstructed to virtual phase
% voltages before current-reference generation or AC power calculation.
% Active-power regulation contains no PI path. The MMC uses a task-aware
% finite-candidate energy MPC, while the DAB directly selects phase shift
% from predicted LVdc energy. Circulating current is also regulated by a
% finite-candidate predictive controller.

Nmmc = 22;
Ndab = 24;

VdcRefBase = 20000.0;
VhalfNominal = 0.5*VdcRefBase;
VcapNom = 1097.0; % actual FBSM capacitor initial voltage V0 in this model
Csm = 1.8e-3;
Cpri = 720e-6;
ClvEq = max(abs(real(FF_LvCapEstimate)),1.0e-6);
LarmSelf = 5.0e-3;
LarmMutual = 4.998e-3;
LcircVoltage = LarmSelf-LarmMutual;
LcircCommonDrive = 2.0*LcircVoltage;
LacSeries = 3.3e-3;
RacSeries = 1.0;
LacDifferential = 0.5*(LarmSelf+LarmMutual);
LacEst = LacSeries+LacDifferential;
RacEst = RacSeries;
LdabExternal = 2.5e-6;
LdabPrimaryLeakage = 5.3e-6;
LdabSecondaryLeakage = 5.0e-6;
LdabMagnetizing = 0.50e-3;
RdabPrimary = 5.0e-3;
RdabSecondary = 4.8e-3;
RdabSwitchOn = 1.0e-3;
VllRms = 10000.0;
VacPk = sqrt(2.0)*(VllRms/sqrt(3.0));
Fgrid = 50.0;
Wgrid = 2.0*pi*Fgrid;

TsCtrl = 50e-6;
MmcInnerMode = V001_MmcInnerMode; % 0: validated startup deadbeat, 1: stage3 robust predictive candidate
MpcLeqScale = V001_MpcLeqScale;
MpcCandidateStepPu = V001_MpcCandidateStepPu;
tAbs = t + V001_TimeOffset;
Imax = 420.0;
Pmax = V001_MmcPmax;
PgridCurrentMax = 1.5*VacPk*Imax;
PgridLimit = min(Pmax,PgridCurrentMax);
Circ100HzOptimizationEnable = V001_Circ100HzOptimizationEnable;
ICircRefMax = V001_ICircRefMax;
KarmBal = V001_KarmBal;
powerStep = limit_scalar(V003_PowerStep_s,0.25e-6,2.0e-6);
startupParamCheck = max(V003_StartupParamCheck_s,powerStep);
startupPrimeEnd = max(V003_StartupPrime_s,startupParamCheck + powerStep);
startupArmMatch = max(V003_StartupArmMatch_s,powerStep);
startupCloseEarliest = max(V003_StartupCloseEarliest_s, ...
    startupPrimeEnd + startupArmMatch);
startupCurrentRamp = max(V003_StartupCurrentRamp_s,TsCtrl);
startupArmSlew = max(V003_StartupArmSlew_Vps,1.0e5);
startupIrefSlew = max(V003_StartupIrefSlew_Aps,100.0);
startupCircSlew = max(V003_StartupCircSlew_Aps,100.0);
startupMatchThreshold = limit_scalar(V003_StartupMatchThreshold_V, ...
    0.25*VcapNom,2.0*VcapNom);

DabCarrierStartTime = 0.08;
fsDab = V001_fsDab;
DabStartTime = DabCarrierStartTime+4.0/fsDab;
DabRampTime = V001_DabRampTime;
LdabEq = 13.225347e-6;
nPriSec = 25.0/24.0;
VlvRef = 800.0;
PloadNom = 2.4e6;
PdabMaxTotal = 2.8e6;
KpriBal = 50.0;
PpriBalLimit = 0.45*(PloadNom/double(Ndab));
phiMax = 0.30*pi;
DAB_PHASE_SIGN = V001_DAB_PHASE_SIGN;
DAB_SECONDARY_SHIFT = V001_DAB_SECONDARY_SHIFT;
DAB_PHI_BIAS = V001_DAB_PHI_BIAS;

pwmZero22 = zeros(1,Nmmc);
DABPWM1 = zeros(1,Ndab);
DABPWM2 = zeros(1,Ndab);
DABPWM3 = zeros(1,Ndab);
DABPWM4 = zeros(1,Ndab);
ACBreakerCmd = 0.0;
DBG = zeros(271,1);

vaP = vec_fixed(VaP,Nmmc,VcapNom);
vaL = vec_fixed(VaL,Nmmc,VcapNom);
vbP = vec_fixed(VbP,Nmmc,VcapNom);
vbL = vec_fixed(VbL,Nmmc,VcapNom);
vcP = vec_fixed(VcP,Nmmc,VcapNom);
vcL = vec_fixed(VcL,Nmmc,VcapNom);
vpri = vec_fixed(Vpri,Ndab,833.0);
vlv = vec_fixed(Vdc,Ndab,800.0);
iDabPrimary = vec_fixed(IdcL,Ndab,0.0);
iDabSecondary = vec_fixed(IdcSec,Ndab,0.0);
vDabBridgePrimary = vec_fixed(VbridgePri,Ndab,0.0);
vDabBridgeSecondary = vec_fixed(VbridgeSec,Ndab,0.0);
iDabMagnetizing = vec_fixed(ImagDab,Ndab,0.0);
iDabPrimaryDc = vec_fixed(IpriDcDab,Ndab,0.0);
iDabSecondaryDc = vec_fixed(IsecDcDab,Ndab,0.0);

vcapAll = [vaP vaL vbP vbL vcP vcL];
vcapAvg = mean_abs(vcapAll,VcapNom);
wAP = 0.5*Csm*sum_square_vec(vaP,Nmmc);
wAL = 0.5*Csm*sum_square_vec(vaL,Nmmc);
wBP = 0.5*Csm*sum_square_vec(vbP,Nmmc);
wBL = 0.5*Csm*sum_square_vec(vbL,Nmmc);
wCP = 0.5*Csm*sum_square_vec(vcP,Nmmc);
wCL = 0.5*Csm*sum_square_vec(vcL,Nmmc);
wPhaseA = wAP+wAL;
wPhaseB = wBP+wBL;
wPhaseC = wCP+wCL;
wFbsm = wPhaseA+wPhaseB+wPhaseC;
wUlA = wAP-wAL;
wUlB = wBP-wBL;
wUlC = wCP-wCL;
vdcCapA = 0.5*(sum_abs(vaP) + sum_abs(vaL));
vdcCapB = 0.5*(sum_abs(vbP) + sum_abs(vbL));
vdcCapC = 0.5*(sum_abs(vcP) + sum_abs(vcL));
vdcCapEst = max((vdcCapA + vdcCapB + vdcCapC)/3.0, 1000.0);
vdcEst = max(sum_abs(vpri), 1000.0);
% C1 is the physical series DC terminal after the dedicated 4 mF branch is
% removed. Its measured voltage remains in the plant equations, but the arm
% common-mode command must retain the 20 kV terminal setpoint. Centering the
% arm sum on the instantaneous C1 voltage makes Vdc-vU-vL approximately zero
% and removes the restoring action that keeps the series stack near 20 kV.
VhalfCommand = VhalfNominal;
iMmcDcUpper = -(real(iAP)+real(iBP)+real(iCP));
iMmcDcLower = -(real(iAL)+real(iBL)+real(iCL));
iMmcDcPhysical = 0.5*(iMmcDcUpper+iMmcDcLower);
pMmcDcPhysical = vdcEst*iMmcDcPhysical;
wVpri = 0.5*Cpri*sum_square_vec(vpri,Ndab);
wLv = 0.5*ClvEq*mean_abs(vlv,800.0)^2;
% The upper/lower windings share a tightly coupled reactor and are connected
% with opposite magnetic polarity. Its stored energy is therefore
% 0.5*L*(iu^2+il^2)-M*iu*il, not six independent 5 mH energies.
wArmL = coupled_arm_energy(real(iAP),real(iAL),LarmSelf,LarmMutual)+ ...
    coupled_arm_energy(real(iBP),real(iBL),LarmSelf,LarmMutual)+ ...
    coupled_arm_energy(real(iCP),real(iCL),LarmSelf,LarmMutual);
wDabL = 0.5*(LdabExternal+LdabPrimaryLeakage)* ...
    sum_square_vec(iDabPrimary,Ndab)+ ...
    0.5*LdabSecondaryLeakage*sum_square_vec(iDabSecondary,Ndab)+ ...
    0.5*LdabMagnetizing*sum_square_vec(iDabMagnetizing,Ndab);
wStoredTotal = wFbsm+wVpri+wLv+wArmL+wDabL;

theta = Wgrid*tAbs;
vabcMeas = vec_fixed(Vabc,3,0.0);
iabcMeas = vec_fixed(Iabc,3,0.0);
iDabMagnetizingRms = sqrt(sum_square_vec(iDabMagnetizing,Ndab)/ ...
    double(Ndab));

vRaw1 = vabcMeas(1);
vRaw2 = vabcMeas(2);
vRaw3 = vabcMeas(3);
[ea,eb,ec,vllClosure] = ...
    vll_to_virtual_phase(vRaw1,vRaw2,vRaw3);

% The recorded permutation/sign audit establishes the unique mapping
% Iabc = [iAL-iAP, iBL-iBP, iCL-iCP]. Keep Iabc as the sole control source;
% the arm-derived values remain independent diagnostics.
iArmDerivedA = real(iAL) - real(iAP);
iArmDerivedB = real(iBL) - real(iBP);
iArmDerivedC = real(iCL) - real(iCP);
iA = iabcMeas(1);
iB = iabcMeas(2);
iC = iabcMeas(3);
iZero = (iA + iB + iC)/3.0;
iA = iA - iZero;
iB = iB - iZero;
iC = iC - iZero;

pGridTrue = ea*iA + eb*iB + ec*iC;
[pGridClarke,qGridTrue] = instantaneous_pq_abc(ea,eb,ec,iA,iB,iC);
[vllRmsEst,vphaseRmsEst,ilineRmsEst,pfEst,acFilterTime,acFilterState] = ...
    ac_truth_filter(tAbs,ea,eb,ec,iA,iB,iC,pGridTrue,qGridTrue);

pLoadMeasured = max(real(ILoad),0.0)*mean_abs(vlv,800.0);
pDabVoltagePred = VlvRef;
pDabCostMean = 0.0;
pDabShortPreview = 0.0;
pDabBaseLoad = pLoadMeasured;
[DABPWM1,DABPWM2,DABPWM3,DABPWM4,pDabTotalRef,pDabModel,phiMin,phiMaxNow,phiSatRatio,pCmdSatRatio,dabEnabled,pDabVoltagePred,pDabCostMean, ...
    phiHoldDbg,dabControlTime,lvFilterState,lvFilterTime, ...
    pDabMeasuredFilt,pDabSecondaryMeasuredFilt,pDabModelError, ...
    phiLatchFraction,dabCandidateCurrentPeak, ...
    dabCandidateCurrentViolation] = ...
    dab_lv_voltage_fcs_mpc(tAbs,vpri,vlv,iDabPrimary,iDabSecondary, ...
    iDabPrimaryDc,iDabSecondaryDc,ILoad, ...
    DabCarrierStartTime,DabStartTime,DabRampTime, ...
    fsDab,LdabEq,nPriSec,VlvRef,PdabMaxTotal,KpriBal,PpriBalLimit,phiMax, ...
    DAB_PHASE_SIGN,DAB_SECONDARY_SHIFT,DAB_PHI_BIAS,FF_VoltageMpcWeightV, ...
    FF_VoltageMpcWeightP,FF_VoltageMpcWeightPhi, ...
    Cpri,FF_LvCapEstimate,TsCtrl,powerStep);
[pDabBridgePrimaryDiagnostic,pDabBridgeSecondaryDiagnostic, ...
    pDabInductorPortRaw, ...
    pDabCopperLossRaw] = ...
    dab_bridge_power_truth(vDabBridgePrimary,vDabBridgeSecondary, ...
    VdcL,iDabPrimary,iDabSecondary,nPriSec, ...
    RdabPrimary,RdabSecondary,RdabSwitchOn,Ndab);
[pDabPrimaryRaw,pDabSecondaryRaw] = dab_dc_terminal_power( ...
    vpri,vlv,iDabPrimaryDc,iDabSecondaryDc,Ndab);
pDabInductorStoredRaw = magnetic_energy_rate(tAbs,wDabL);
pDabBridgeResidualRaw = pDabPrimaryRaw-pDabSecondaryRaw- ...
    pDabInductorStoredRaw-pDabCopperLossRaw;
dabModeMarker = 5.0;

% Only reconstructed phase voltages enter power feedback and current reference.
pGridMeasuredRaw = pGridTrue;
wFbsmRef = double(6*Nmmc)*0.5*Csm*VcapNom*VcapNom;
wVpriRef = double(Ndab)*0.5*Cpri* ...
    (VdcRefBase/double(Ndab))^2;
[eMmcPreviewTarget,eTaskReqUp,eTaskReqDown,dETaskFbsm,dETaskVpri, ...
    pMmcPreview,taskManagerInfeasible,taskManagerSlack, ...
    taskCurtailPower,~,taskSequenceIndex,pTaskNow, ...
    pTaskLong,taskHeadroomUp,taskHeadroomDown] = ...
    v003_no_mvdc_task_energy_manager_core(tAbs,V003_TaskPreviewEnable, ...
    FF_PredTime,FF_PredPower,FF_PredSigma,FF_PredN,FF_PredValid, ...
    FF_PredTimestamp,FF_TaskCancel,FF_TaskCancelTime,pLoadMeasured, ...
    pGridMeasuredRaw,pDabPrimaryRaw,wFbsm,wVpri,vcapAll,vpri, ...
    Csm,Cpri,VcapNom,VdcRefBase/double(Ndab), ...
    FF_LongPreviewHorizon,FF_MmcExecutionHorizon, ...
    FF_MmcPowerPathGain,PgridLimit);
wFbsmTarget = wFbsmRef+dETaskFbsm;
wVpriTarget = wVpriRef+dETaskVpri;
wMmcBuffer = wFbsm+wVpri+wArmL;
% The arm inductors are part of the measured balance, but their instantaneous
% magnetic energy is not a capacitor reserve target. Carrying the measured
% value on both sides prevents normal AC/circulating current from appearing
% as a fictitious capacitor-energy error.
wMmcTarget = wFbsmTarget+wVpriTarget+wArmL;
[pGridToMmc,pGridPredicted,eMmcPredicted,pGridMpcCost, ...
    pHoldDbg,pGridFiltDbg,mmcControlTime,mmcFilterTime, ...
    pDabPrimaryFilt,pTotalLossEstimate] = ...
    mmc_physical_energy_fcs_mpc(tAbs,pGridMeasuredRaw,pDabPrimaryRaw,wMmcBuffer, ...
    wMmcTarget,pMmcPreview,PgridLimit,TsCtrl);
pGridEnergyCtrl = pGridToMmc;
modulationRamp = smooth01((tAbs-startupPrimeEnd)/startupArmMatch);
currentRamp = smooth01((tAbs-startupCloseEarliest)/startupCurrentRamp);
[iArefRaw,iBrefRaw,iCrefRaw] = current_ref_pq_abc( ...
    ea,eb,ec,currentRamp*pGridToMmc,0.0,Imax);
[iAref,iBref,iCref,currentRefLimited] = ...
    slew_current_reference_dq(tAbs,theta,iArefRaw,iBrefRaw,iCrefRaw, ...
    startupIrefSlew);

[vAcmd,vBcmd,vCcmd,currentMpcCost,currentNegSeqA, ...
    currentVoltageMargin,currentControlTime,currentCandidateIndex, ...
    currentNegD,currentNegQ] = ...
    joint_alpha_beta_current_mpc(tAbs,theta,ea,eb,ec,iA,iB,iC, ...
    iAref,iBref,iCref,LacEst,RacEst,TsCtrl,VhalfCommand, ...
    MmcInnerMode,MpcLeqScale,MpcCandidateStepPu);
vAcmd = modulationRamp*vAcmd;
vBcmd = modulationRamp*vBcmd;
vCcmd = modulationRamp*vCcmd;
[iNegAlpha,iNegBeta] = negative_sequence_to_stationary( ...
    theta,currentNegD,currentNegQ);
[iNegA,iNegB,iNegC] = alpha_beta_to_abc(iNegAlpha,iNegBeta);
negativeSequenceCompensation = 0.50*smooth01((tAbs-30.0e-3)/5.0e-3);
iModRefA = iAref-negativeSequenceCompensation*iNegA;
iModRefB = iBref-negativeSequenceCompensation*iNegB;
iModRefC = iCref-negativeSequenceCompensation*iNegC;

iCircA = 0.5*(real(iAP) + real(iAL));
iCircB = 0.5*(real(iBP) + real(iBL));
iCircC = 0.5*(real(iCP) + real(iCL));
[iCircEnergyA,iCircEnergyB,iCircEnergyC,circEnergyFilterTime,~] = ...
    v003_causal_moving_average3(tAbs,iCircA,iCircB,iCircC, ...
    powerStep,1.0e-3);

iZCommonFF = -pDabPrimaryFilt/max(3.0*vdcEst,1.0);
[iZTotalEnergy,pMmcLossEstimate,iZEnergyCost] = ...
    common_energy_current_mpc(tAbs,wFbsm+wArmL,wFbsmTarget+wArmL, ...
    pGridMeasuredRaw,pMmcDcPhysical,pTotalLossEstimate,vdcEst,iZCommonFF, ...
    TsCtrl,ICircRefMax);
commonCircTarget = iZCommonFF+iZTotalEnergy;
[iZDistributionA,iZDistributionB,iZDistributionC, ...
    armEnergyHardViolation,armEnergyControlTime] = ...
    joint_absolute_arm_energy_mpc(tAbs,wPhaseA,wPhaseB,wPhaseC, ...
    wUlA,wUlB,wUlC,ea,eb,ec,iA,iB,iC, ...
    iCircEnergyA,iCircEnergyB,iCircEnergyC, ...
    vdcEst,VcapNom,Csm,Nmmc,ICircRefMax, ...
    Circ100HzOptimizationEnable);
[iCircRefA,iCircRefB,iCircRefC,circRefLimited] = ...
    startup_slew_absolute_circulating_reference(tAbs,commonCircTarget, ...
    iZDistributionA,iZDistributionB,iZDistributionC,startupCircSlew, ...
    V003_StartupCloseEarliest_s+V003_StartupCurrentRamp_s,ICircRefMax);
iZDistributionAmplitude = sqrt((2.0/3.0)*(iZDistributionA^2+ ...
    iZDistributionB^2+iZDistributionC^2));
% This voltage reference belongs to the real C1 terminal, not to the removed
% dedicated MVDC capacitor or its former energy-allocation channel.
[vCircA,vCircB,vCircC,~,~, ...
    circMpcCost,circVoltageMargin] = ...
    joint_predictive_circulating_voltage(tAbs,iCircA,iCircB,iCircC, ...
    iCircRefA,iCircRefB,iCircRefC,LcircVoltage,0.0,50.0e-6,VhalfCommand);
circFilterTime = circEnergyFilterTime;
circFilterState = [iCircEnergyA,iCircEnergyB,iCircEnergyC, ...
    iCircRefA,iCircRefB,iCircRefC];

vUlA = 0.0;
vUlB = 0.0;
vUlC = 0.0;

vBalAP = arm_mean_bias(vaP,iAP,VcapNom,KarmBal,VhalfCommand);
vBalAL = arm_mean_bias(vaL,iAL,VcapNom,KarmBal,VhalfCommand);
vBalBP = arm_mean_bias(vbP,iBP,VcapNom,KarmBal,VhalfCommand);
vBalBL = arm_mean_bias(vbL,iBL,VcapNom,KarmBal,VhalfCommand);
vBalCP = arm_mean_bias(vcP,iCP,VcapNom,KarmBal,VhalfCommand);
vBalCL = arm_mean_bias(vcL,iCL,VcapNom,KarmBal,VhalfCommand);

vArmRefAP = VhalfCommand - vAcmd + vCircA + vUlA + vBalAP;
vArmRefAL = VhalfCommand + vAcmd + vCircA - vUlA + vBalAL;
vArmRefBP = VhalfCommand - vBcmd + vCircB + vUlB + vBalBP;
vArmRefBL = VhalfCommand + vBcmd + vCircB - vUlB + vBalBL;
vArmRefCP = VhalfCommand - vCcmd + vCircC + vUlC + vBalCP;
vArmRefCL = VhalfCommand + vCcmd + vCircC - vUlC + vBalCL;
[vArmRefAP,vArmRefAL,vArmRefBP,vArmRefBL,vArmRefCP,vArmRefCL, ...
    armRefLimited] = arm_reference_slew6(tAbs,vArmRefAP,vArmRefAL, ...
    vArmRefBP,vArmRefBL,vArmRefCP,vArmRefCL,startupArmSlew,VhalfCommand);
[sAP,nAP,sAL,nAL,nLimA,armCurrentViolationA, ...
    armCandidatePeakA,armCandidateEnergyViolationA, ...
    armStateHammingA,armInsertedStepA] = phase_arm_pair_fcs( ...
    tAbs,1,vArmRefAP,vArmRefAL,vaP,vaL,iAP,iAL,Nmmc,VcapNom, ...
    vdcEst,powerStep,ea,iA,iModRefA,iCircRefA,LacEst,RacEst, ...
    LcircCommonDrive);
[sBP,nBP,sBL,nBL,nLimB,armCurrentViolationB, ...
    armCandidatePeakB,armCandidateEnergyViolationB, ...
    armStateHammingB,armInsertedStepB] = phase_arm_pair_fcs( ...
    tAbs,2,vArmRefBP,vArmRefBL,vbP,vbL,iBP,iBL,Nmmc,VcapNom, ...
    vdcEst,powerStep,eb,iB,iModRefB,iCircRefB,LacEst,RacEst, ...
    LcircCommonDrive);
[sCP,nCP,sCL,nCL,nLimC,armCurrentViolationC, ...
    armCandidatePeakC,armCandidateEnergyViolationC, ...
    armStateHammingC,armInsertedStepC] = phase_arm_pair_fcs( ...
    tAbs,3,vArmRefCP,vArmRefCL,vcP,vcL,iCP,iCL,Nmmc,VcapNom, ...
    vdcEst,powerStep,ec,iC,iModRefC,iCircRefC,LacEst,RacEst, ...
    LcircCommonDrive);

vInsertedAP = dot_vec(sAP,vaP,Nmmc);
vInsertedAL = dot_vec(sAL,vaL,Nmmc);
vInsertedBP = dot_vec(sBP,vbP,Nmmc);
vInsertedBL = dot_vec(sBL,vbL,Nmmc);
vInsertedCP = dot_vec(sCP,vcP,Nmmc);
vInsertedCL = dot_vec(sCL,vcL,Nmmc);
vConverterA = 0.5*(vInsertedAL-vInsertedAP);
vConverterB = 0.5*(vInsertedBL-vInsertedBP);
vConverterC = 0.5*(vInsertedCL-vInsertedCP);
armVoltageMismatch = max([abs(vConverterA-ea), ...
    abs(vConverterB-eb),abs(vConverterC-ec)]);
startupCapsOkay = double(min_abs(vcapAll) >= 0.85*VcapNom && ...
    max_abs(vcapAll) <= 1.15*VcapNom);
[ACBreakerCmd,startupState,startupPhaseSync,startupCloseTime] = ...
    startup_breaker_supervisor(tAbs,theta,armVoltageMismatch, ...
    startupCapsOkay,startupParamCheck,startupPrimeEnd, ...
    startupCloseEarliest,startupCurrentRamp,startupMatchThreshold);
insertionLimited = max([nLimA,nLimB,nLimC]);
startupCurrentLimitFlag = max([currentRefLimited,circRefLimited, ...
    armRefLimited,insertionLimited]);

if startupState < 0.5
    sAP = zeros(1,Nmmc); sAL = zeros(1,Nmmc);
    sBP = zeros(1,Nmmc); sBL = zeros(1,Nmmc);
    sCP = zeros(1,Nmmc); sCL = zeros(1,Nmmc);
    nAP = int32(0); nAL = int32(0);
    nBP = int32(0); nBL = int32(0);
    nCP = int32(0); nCL = int32(0);
    vInsertedAP = 0.0; vInsertedAL = 0.0;
    vInsertedBP = 0.0; vInsertedBL = 0.0;
    vInsertedCP = 0.0; vInsertedCL = 0.0;
end

[PWMAP1,PWMAP2,PWMAP3,PWMAP4] = fbsm_gates(sAP);
[PWMAL1,PWMAL2,PWMAL3,PWMAL4] = fbsm_gates(sAL);
[PWMBP1,PWMBP2,PWMBP3,PWMBP4] = fbsm_gates(sBP);
[PWMBL1,PWMBL2,PWMBL3,PWMBL4] = fbsm_gates(sBL);
[PWMCP1,PWMCP2,PWMCP3,PWMCP4] = fbsm_gates(sCP);
[PWMCL1,PWMCL2,PWMCL3,PWMCL4] = fbsm_gates(sCL);
if startupState < 0.5
    PWMAP1 = pwmZero22; PWMAP2 = pwmZero22;
    PWMAP3 = pwmZero22; PWMAP4 = pwmZero22;
    PWMAL1 = pwmZero22; PWMAL2 = pwmZero22;
    PWMAL3 = pwmZero22; PWMAL4 = pwmZero22;
    PWMBP1 = pwmZero22; PWMBP2 = pwmZero22;
    PWMBP3 = pwmZero22; PWMBP4 = pwmZero22;
    PWMBL1 = pwmZero22; PWMBL2 = pwmZero22;
    PWMBL3 = pwmZero22; PWMBL4 = pwmZero22;
    PWMCP1 = pwmZero22; PWMCP2 = pwmZero22;
    PWMCP3 = pwmZero22; PWMCP4 = pwmZero22;
    PWMCL1 = pwmZero22; PWMCL2 = pwmZero22;
    PWMCL3 = pwmZero22; PWMCL4 = pwmZero22;
end

% Defensive fallback: if any upstream measurement is unusable, keep MMC bypassed
% and DAB off instead of emitting variable-size or NaN gate vectors.
if ~(isfinite(vdcEst) && isfinite(vcapAvg))
    ACBreakerCmd = 0.0;
    PWMAP1 = ones(1,Nmmc); PWMAP2 = ones(1,Nmmc); PWMAP3 = pwmZero22; PWMAP4 = pwmZero22;
    PWMAL1 = ones(1,Nmmc); PWMAL2 = ones(1,Nmmc); PWMAL3 = pwmZero22; PWMAL4 = pwmZero22;
    PWMBP1 = ones(1,Nmmc); PWMBP2 = ones(1,Nmmc); PWMBP3 = pwmZero22; PWMBP4 = pwmZero22;
    PWMBL1 = ones(1,Nmmc); PWMBL2 = ones(1,Nmmc); PWMBL3 = pwmZero22; PWMBL4 = pwmZero22;
    PWMCP1 = ones(1,Nmmc); PWMCP2 = ones(1,Nmmc); PWMCP3 = pwmZero22; PWMCP4 = pwmZero22;
    PWMCL1 = ones(1,Nmmc); PWMCL2 = ones(1,Nmmc); PWMCL3 = pwmZero22; PWMCL4 = pwmZero22;
end

DBG(1)  = vdcEst;
DBG(2)  = vcapAvg;
DBG(3)  = pGridToMmc;
DBG(4)  = iAref;
DBG(5)  = iBref;
DBG(6)  = iCref;
DBG(7)  = iA;
DBG(8)  = iB;
DBG(9)  = iC;
DBG(10) = max_abs(vcapAll);
DBG(11) = min_abs(vcapAll);
DBG(12) = std_fixed(vcapAll);
DBG(13) = mean_abs(vpri,VhalfNominal/double(Ndab));
DBG(14) = mean_abs(vlv,800.0);
DBG(15) = real(ILoad);
DBG(16) = vdcCapEst;
DBG(17) = vdcEst;
DBG(18) = max([abs(iCircA),abs(iCircB),abs(iCircC)]);
DBG(19) = max([abs(iCircRefA),abs(iCircRefB),abs(iCircRefC)]);
DBG(20) = 2.0; % v002 all-MPC controller marker
DBG(21) = iabcMeas(1);
DBG(22) = iabcMeas(2);
DBG(23) = iabcMeas(3);
DBG(24) = vAcmd;
DBG(25) = vBcmd;
DBG(26) = vCcmd;
DBG(27) = ea;
DBG(28) = eb;
DBG(29) = ec;
DBG(30) = pGridToMmc;
DBG(31) = pDabTotalRef;
DBG(32) = max(real(ILoad),0.0)*mean_abs(vlv,VlvRef);
DBG(33) = mean_abs(vlv,VlvRef);
DBG(34) = phiMaxNow;
DBG(35) = phiMin;
DBG(36) = phiSatRatio;
DBG(37) = pCmdSatRatio;
DBG(38) = std_fixed(vpri);
DBG(39) = dabEnabled;
DBG(40) = pDabModel;
DBG(41) = pDabPrimaryRaw;
DBG(42) = pDabSecondaryRaw;
DBG(43) = pDabBridgePrimaryDiagnostic;
DBG(44) = pDabBridgeSecondaryDiagnostic;
DBG(45) = pDabMeasuredFilt;
DBG(46) = pDabModelError;
DBG(47) = phiLatchFraction;
DBG(48) = pDabSecondaryMeasuredFilt;
DBG(49) = iZDistributionAmplitude;
DBG(50) = armEnergyHardViolation;
DBG(51) = V003_TaskPreviewEnable;
DBG(52) = 9.0; % robust multi-buffer task-energy manager marker
DBG(53) = pTaskNow;
DBG(54) = pTaskLong;
DBG(55) = eTaskReqUp;
DBG(56) = eTaskReqDown;
DBG(57) = eMmcPreviewTarget;
DBG(58) = pDabShortPreview;
DBG(59) = pDabVoltagePred;
DBG(60) = pDabCostMean;
DBG(61) = pDabBaseLoad;
DBG(62) = VlvRef - mean_abs(vlv,VlvRef);
DBG(63) = dabModeMarker;
DBG(64) = 0.0; % removed dedicated-MVDC-capacitor allocation channel
DBG(65) = dETaskFbsm;
DBG(66) = taskHeadroomUp;
DBG(67) = taskHeadroomDown;
DBG(68) = taskManagerSlack;
DBG(69) = pGridEnergyCtrl;
DBG(70) = pGridPredicted;
DBG(71) = taskManagerInfeasible + ...
    2.0*double(taskCurtailPower > 1.0) + 0.001*taskSequenceIndex;
DBG(72) = pGridMeasuredRaw;
DBG(73) = iCircA;
DBG(74) = iCircB;
DBG(75) = iCircC;
DBG(76) = wMmcTarget-eMmcPredicted;
DBG(77) = vCircA;
DBG(78) = vCircB;
DBG(79) = vCircC;
DBG(80) = double(nAP + nAL);
DBG(81) = vRaw1;
DBG(82) = vRaw2;
DBG(83) = vRaw3;
DBG(84) = ea;
DBG(85) = eb;
DBG(86) = ec;
DBG(87) = 0.0; % retired legacy Vll-as-phase pseudo-power channel
DBG(88) = pGridTrue;
DBG(89) = qGridTrue;
DBG(90) = pGridClarke;
DBG(91) = vllRmsEst;
DBG(92) = vphaseRmsEst;
DBG(93) = ilineRmsEst;
DBG(94) = pfEst;
DBG(95) = vllClosure;
DBG(96) = 2.0; % fixed Vll-to-virtual-phase production path
DBG(97) = double(nAP);
DBG(98) = double(nAL);
DBG(99) = double(nBP);
DBG(100) = double(nBL);
DBG(101) = double(nCP);
DBG(102) = double(nCL);
DBG(103) = vArmRefAP;
DBG(104) = vArmRefAL;
DBG(105) = vArmRefBP;
DBG(106) = vArmRefBL;
DBG(107) = vArmRefCP;
DBG(108) = vArmRefCL;
DBG(109) = pHoldDbg;
DBG(110) = pGridFiltDbg;
DBG(111) = mmcControlTime;
DBG(112) = mmcFilterTime;
for k = 1:24
    DBG(112+k) = phiHoldDbg(k);
end
DBG(137) = dabControlTime;
DBG(138) = lvFilterState;
DBG(139) = lvFilterTime;
DBG(140) = circFilterTime;
DBG(141) = acFilterTime;
DBG(142) = pack_binary_vector(PWMAP1,22);
DBG(143) = pack_binary_vector(PWMAP2,22);
DBG(144) = pack_binary_vector(PWMAP3,22);
DBG(145) = pack_binary_vector(PWMAP4,22);
DBG(146) = pack_binary_vector(PWMAL1,22);
DBG(147) = pack_binary_vector(PWMAL2,22);
DBG(148) = pack_binary_vector(PWMAL3,22);
DBG(149) = pack_binary_vector(PWMAL4,22);
DBG(150) = pack_binary_vector(PWMBP1,22);
DBG(151) = pack_binary_vector(PWMBP2,22);
DBG(152) = pack_binary_vector(PWMBP3,22);
DBG(153) = pack_binary_vector(PWMBP4,22);
DBG(154) = pack_binary_vector(PWMBL1,22);
DBG(155) = pack_binary_vector(PWMBL2,22);
DBG(156) = pack_binary_vector(PWMBL3,22);
DBG(157) = pack_binary_vector(PWMBL4,22);
DBG(158) = pack_binary_vector(PWMCP1,22);
DBG(159) = pack_binary_vector(PWMCP2,22);
DBG(160) = pack_binary_vector(PWMCP3,22);
DBG(161) = pack_binary_vector(PWMCP4,22);
DBG(162) = pack_binary_vector(PWMCL1,22);
DBG(163) = pack_binary_vector(PWMCL2,22);
DBG(164) = pack_binary_vector(PWMCL3,22);
DBG(165) = pack_binary_vector(PWMCL4,22);
DBG(166) = pack_binary_vector(DABPWM1,24);
DBG(167) = pack_binary_vector(DABPWM2,24);
DBG(168) = pack_binary_vector(DABPWM3,24);
DBG(169) = pack_binary_vector(DABPWM4,24);
DBG(170) = pGridTrue - pGridClarke;
DBG(171) = ea + eb + ec;
DBG(172) = iA + iB + iC;
for k = 1:6
    DBG(172+k) = circFilterState(k);
end
for k = 1:5
    DBG(178+k) = acFilterState(k);
end
DBG(184) = startupState;
DBG(185) = ACBreakerCmd;
DBG(186) = modulationRamp;
DBG(187) = currentRamp;
DBG(188) = armVoltageMismatch;
DBG(189) = startupPhaseSync;
DBG(190) = startupCapsOkay;
DBG(191) = startupCurrentLimitFlag;
DBG(192) = startupCloseTime;
DBG(193) = vInsertedAP;
DBG(194) = vInsertedAL;
DBG(195) = vInsertedBP;
DBG(196) = vInsertedBL;
DBG(197) = vInsertedCP;
DBG(198) = vInsertedCL;
DBG(199) = currentMpcCost;
DBG(200) = currentNegSeqA;
DBG(201) = currentVoltageMargin;
DBG(202) = currentControlTime;
DBG(203) = currentCandidateIndex;
DBG(204) = iA-iArmDerivedA;
DBG(205) = iB-iArmDerivedB;
DBG(206) = iC-iArmDerivedC;
DBG(207) = 3.0; % audited identity mapping and joint alpha-beta MPC
DBG(208) = armEnergyControlTime;
DBG(209) = currentNegD;
DBG(210) = currentNegQ;
DBG(211) = negativeSequenceCompensation;
DBG(212) = wAP;
DBG(213) = wAL;
DBG(214) = wBP;
DBG(215) = wBL;
DBG(216) = wCP;
DBG(217) = wCL;
DBG(218) = wPhaseA;
DBG(219) = wPhaseB;
DBG(220) = wPhaseC;
DBG(221) = wFbsm;
DBG(222) = wUlA;
DBG(223) = wUlB;
DBG(224) = wUlC;
DBG(225) = 0.0; % no dedicated MVDC capacitor in the production plant
DBG(226) = wVpri;
DBG(227) = wLv;
DBG(228) = wArmL;
DBG(229) = wDabL;
DBG(230) = wStoredTotal;
DBG(231) = iMmcDcPhysical;
DBG(232) = pMmcDcPhysical;
DBG(233) = pDabPrimaryRaw;
DBG(234) = pDabSecondaryRaw;
DBG(235) = pDabInductorPortRaw;
DBG(236) = pLoadMeasured;
DBG(237) = pDabInductorStoredRaw;
DBG(238) = pDabCopperLossRaw;
DBG(239) = pDabBridgeResidualRaw;
DBG(240) = iDabMagnetizingRms;
DBG(241) = iMmcDcUpper;
DBG(242) = iMmcDcLower;
DBG(243) = vdcEst;
DBG(244) = max([wPhaseA,wPhaseB,wPhaseC])- ...
    min([wPhaseA,wPhaseB,wPhaseC]);
DBG(245) = max([abs(wUlA),abs(wUlB),abs(wUlC)]);
DBG(246) = wFbsmRef;
DBG(247) = wMmcBuffer;
DBG(248) = wMmcTarget;
DBG(249) = pTotalLossEstimate;
DBG(250) = iZCommonFF;
DBG(251) = iZTotalEnergy;
DBG(252) = max([abs(iZDistributionA),abs(iZDistributionB), ...
    abs(iZDistributionC)]);
DBG(253) = circMpcCost;
DBG(254) = circVoltageMargin;
DBG(255) = pMmcLossEstimate;
DBG(256) = 7.0; % direct absolute six-arm energy FCS marker
DBG(257) = iCircRefA;
DBG(258) = iCircRefB;
DBG(259) = iCircRefC;
DBG(260) = iZDistributionA;
DBG(261) = iZDistributionB;
DBG(262) = iZDistributionC;
DBG(263) = max([armCurrentViolationA,armCurrentViolationB, ...
    armCurrentViolationC]);
DBG(264) = max([armCandidatePeakA,armCandidatePeakB, ...
    armCandidatePeakC]);
DBG(265) = max([armCandidateEnergyViolationA, ...
    armCandidateEnergyViolationB,armCandidateEnergyViolationC]);
DBG(266) = max([armStateHammingA,armStateHammingB,armStateHammingC]);
DBG(267) = max([armInsertedStepA,armInsertedStepB,armInsertedStepC]);
DBG(268) = max(abs([real(iAP),real(iAL),real(iBP),real(iBL), ...
    real(iCP),real(iCL)]));
DBG(269) = pMmcPreview;
DBG(270) = dabCandidateCurrentPeak;
DBG(271) = dabCandidateCurrentViolation;
end

function y = dot_vec(a,b,n)
av = vec_fixed(a,n,0.0);
bv = vec_fixed(b,n,0.0);
y = 0.0;
for k = 1:n
    y = y + av(k)*bv(k);
end
end

function y = sum_square_vec(x,n)
xv = vec_fixed(x,n,0.0);
y = 0.0;
for k = 1:n
    y = y+xv(k)*xv(k);
end
end

function energy = coupled_arm_energy(iUpper,iLower,Lself,Lmutual)
energy = 0.5*Lself*(iUpper*iUpper+iLower*iLower)- ...
    Lmutual*iUpper*iLower;
end

function [pPri,pSec,pInductorPort,pCopper] = ...
    dab_bridge_power_truth(vBridgePri,vBridgeSec,vL,iPri,iSec, ...
    nps,rPri,rSec,rSwitch,n)
% Physical bridge-terminal voltage and winding-current measurements avoid
% one-step gate/plant timing ambiguity in instantaneous power products.
vPriVec = vec_fixed(vBridgePri,n,0.0);
vSecVec = vec_fixed(vBridgeSec,n,0.0);
vInd = vec_fixed(vL,n,0.0);
iPriVec = vec_fixed(iPri,n,0.0);
iSecVec = vec_fixed(iSec,n,0.0);
pPri = 0.0;
pSec = 0.0;
pInductorPort = 0.0;
pCopper = 0.0;
for k = 1:n
    pPri = pPri+vPriVec(k)*iPriVec(k);
    pSec = pSec+vSecVec(k)*iSecVec(k);
    pInductorPort = pInductorPort+vInd(k)*iPriVec(k);
    pCopper = pCopper+(rPri+2.0*rSwitch)*iPriVec(k)*iPriVec(k)+ ...
        (rSec+2.0*rSwitch)*iSecVec(k)*iSecVec(k);
end
end

function [pPri,pSec] = dab_dc_terminal_power(vpri,vlv,iPriDc,iSecDc,n)
vp = vec_fixed(vpri,n,0.0);
vs = vec_fixed(vlv,n,0.0);
ip = vec_fixed(iPriDc,n,0.0);
is = vec_fixed(iSecDc,n,0.0);
pPri = dot_vec(vp,ip,n);
pSec = dot_vec(vs,is,n);
end

function rate = magnetic_energy_rate(t,energy)
persistent energyLast timeLast rateHold
if isempty(energyLast)
    energyLast = energy;
end
if isempty(timeLast)
    timeLast = t;
end
if isempty(rateHold)
    rateHold = 0.0;
end
if t <= 1.0e-12 || t < timeLast
    energyLast = energy;
    timeLast = t;
    rateHold = 0.0;
else
    dt = t-timeLast;
    if dt > 0.0 && dt < 5.0e-3
        rateHold = (energy-energyLast)/dt;
        energyLast = energy;
        timeLast = t;
    elseif dt >= 5.0e-3
        energyLast = energy;
        timeLast = t;
        rateHold = 0.0;
    end
end
rate = rateHold;
end

function [g1,g2,g3,g4,pTotal,pModel,phiMin,phiMaxNow, ...
    phiSatRatio,pCmdSatRatio,enabled,vPredBest,costBest,phiHoldDbg, ...
    tControlLastDbg,lvFilterState,lvFilterTime,pMeasuredDbg, ...
    pMeasuredSecDbg,modelErrorDbg,phiLatchFraction, ...
    candidateCurrentPeakDbg,candidateCurrentViolationDbg] = ...
    dab_lv_voltage_fcs_mpc(t,vpri,vlv,iL,iSec,iPriDc,iSecDc, ...
    ILoad,tCarrierStart,tPowerStart, ...
    tRamp,fs,Lsigma,nps,VlvRef,PmaxTotal,Kbal,pBalLim,phiLim, ...
    phaseSign,secondaryShift,phiBias,wV,wP,wPhi, ...
    primaryCapEstimate,lvCapEstimate,Ts,powerStep)
% Cycle-synchronous DAB FCS-MPC with measured bridge-power correction.
persistent phiNext phiActive carrierCycleLast carrierGateEnabled ...
    pMeasuredPriFilt pMeasuredSecFilt pPriAccum pSecAccum ...
    pPriRawLast pSecRawLast tCycleStart powerCycleLast ...
    tControlLast tPowerLast candidateCurrentPeakHold ...
    candidateCurrentViolationHold initialized
N = numel(vpri);
cPri = max(abs(real(primaryCapEstimate)),1.0e-9);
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
    candidateCurrentPeakHold = 0.0;
    candidateCurrentViolationHold = 0.0;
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
    candidateCurrentPeakHold = 0.0;
    candidateCurrentViolationHold = 0.0;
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
candidateCurrentPeakDbg = candidateCurrentPeakHold;
candidateCurrentViolationDbg = candidateCurrentViolationHold;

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
    candidateCurrentPeakHold = 0.0;
    candidateCurrentViolationHold = 0.0;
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
    candidateCurrentPeakHold = 0.0;
    candidateCurrentViolationHold = 0.0;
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
        for j = 1:N
            wPri = 0.5*cPri*vp(j)*vp(j);
            pBalRaw(j) = Kbal*(wPri-wPriAvg);
        end
        pBal = project_zero_sum_box(pBalRaw,pBalLim,N);

        primaryPeakByStep = zeros(24,3);
        secondaryPeakByStep = zeros(24,3);
        primaryRecoveryByStep = zeros(24,3);
        secondaryRecoveryByStep = zeros(24,3);
        sampleIndexNow = floor(t/gateTimeStep+0.25);
        secondaryOffsetSamples = round(secondaryShift*samplesPerPeriod);
        for j = 1:N
            carrierOffset = round((double(j)-1.0)* ...
                samplesPerPeriod/double(N));
            carrierSlotNow = sampleIndexNow+carrierOffset;
            for stepIndex = 1:3
                levelOffset = double(stepIndex)-2.0;
                levelTest = limit_scalar(levelCurrent(j)+levelOffset, ...
                    0.0,levelLimit);
                phiTest = levelTest*phiQuantum;
                phiActiveGate = phiBias+phaseSign*phiActive(j);
                phiTestGate = phiBias+phaseSign*phiTest;
                [primaryPeakByStep(j,stepIndex), ...
                    secondaryPeakByStep(j,stepIndex),~,~, ...
                    primaryRecoveryByStep(j,stepIndex), ...
                    secondaryRecoveryByStep(j,stepIndex)] = ...
                    v003_dab_state_current_peak_core( ...
                    iLv(j),iSecLv(j),vp(j),vLv,phiActiveGate, ...
                    phiTestGate,nps,Lsigma,fs,carrierSlotNow, ...
                    samplesPerPeriod,gateTimeStep, ...
                    secondaryOffsetSamples);
            end
        end

        levelStep = 1.0;
        phiBest = phiNext;
        costBest = 1.0e30;
        bestCurrentHard = 1.0e30;
        bestCurrentRecovery = 1.0e30;
        bestCurrentPeak = 1.0e30;
        for action = 0:(2*N)
            levelCand = levelCurrent;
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
                vpriCost = std_fixed(wPriPred)/ ...
                    max(0.02*wPriAvg,1.0);
                balanceScale = max(abs(dab_power_sps(phiQuantum, ...
                    mean_abs(vp,833.0),vLv,nps,Lsigma,fs)),1.0e3);
                balanceCost = 0.0;
                for j = 1:N
                    balanceError = (pCandModule(j)- ...
                        pInputModule(j)-pBal(j))/balanceScale;
                    balanceCost = balanceCost+balanceError*balanceError;
                end
                balanceCost = balanceCost/double(N);

                currentCenterCost = 0.0;
                secondaryCurrentCenterCost = 0.0;
                primaryPeakMax = 0.0;
                secondaryPeakMax = 0.0;
                primaryRecoveryMax = 0.0;
                secondaryRecoveryMax = 0.0;
                for j = 1:N
                    stepIndex = round(levelCand(j)- ...
                        levelCurrent(j))+2;
                    stepIndex = int32(limit_scalar(stepIndex,1.0,3.0));
                    predictedPeak = primaryPeakByStep(j,stepIndex);
                    predictedSecondaryPeak = ...
                        secondaryPeakByStep(j,stepIndex);
                    currentCenterCost = currentCenterCost+ ...
                        (predictedPeak/285.0)^2/double(N);
                    secondaryCurrentCenterCost = ...
                        secondaryCurrentCenterCost+ ...
                        (predictedSecondaryPeak/297.0)^2/double(N);
                    primaryPeakMax = max(primaryPeakMax,predictedPeak);
                    secondaryPeakMax = max(secondaryPeakMax, ...
                        predictedSecondaryPeak);
                    primaryRecoveryMax = max(primaryRecoveryMax, ...
                        primaryRecoveryByStep(j,stepIndex));
                    secondaryRecoveryMax = max(secondaryRecoveryMax, ...
                        secondaryRecoveryByStep(j,stepIndex));
                end
                currentHard = max([primaryPeakMax-285.0, ...
                    secondaryPeakMax-297.0,0.0]);
                if currentHard > 0.0
                    currentRecovery = max(primaryRecoveryMax, ...
                        secondaryRecoveryMax);
                else
                    currentRecovery = 0.0;
                end
                costCand = costCand+0.10*vpriCost*vpriCost+ ...
                    0.50*balanceCost+0.02*(currentCenterCost+ ...
                    secondaryCurrentCenterCost);
                if currentHard < bestCurrentHard-1.0e-9 || ...
                        (abs(currentHard-bestCurrentHard) <= 1.0e-9 && ...
                        (currentRecovery < bestCurrentRecovery-1.0e-9 || ...
                        (abs(currentRecovery-bestCurrentRecovery) <= 1.0e-9 && ...
                        costCand < costBest)))
                    bestCurrentHard = currentHard;
                    bestCurrentRecovery = currentRecovery;
                    bestCurrentPeak = max(primaryPeakMax,secondaryPeakMax);
                    costBest = costCand;
                    vPredBest = vPredCand;
                    phiBest = phiCand;
                end
            end
        end
        phiNext = phiBest;
        candidateCurrentPeakHold = bestCurrentPeak;
        candidateCurrentViolationHold = bestCurrentHard;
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
candidateCurrentPeakDbg = candidateCurrentPeakHold;
candidateCurrentViolationDbg = candidateCurrentViolationHold;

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

function y = smooth01(x)
if x <= 0.0
    y = 0.0;
elseif x >= 1.0
    y = 1.0;
else
    y = x*x*(3.0 - 2.0*x);
end
end

function [pBest,pGridPred,wPredBest,costBest,pHoldDbg,pGridFiltDbg, ...
    tControlLastDbg,tFilterLastDbg,pDabFiltDbg,pLossDbg] = ...
    mmc_physical_energy_fcs_mpc(t,pGridMeasured, ...
    pDabMeasured,wNow,wTarget,pReserveRate,Pmax,Ts)
% Five-step finite-candidate supervisor using the measured energy balance.
persistent pHold pGridFilt pDabFilt pLossFilt wLossPrevious ...
    tLossLast tControlLast tFilterLast initialized
supervisoryTs = 1.0e-3;
predictionHorizon = 5.0*supervisoryTs;
if isempty(initialized)
    pHold = 0.0;
    pGridFilt = pGridMeasured;
    pDabFilt = pDabMeasured;
    pLossFilt = 0.0;
    wLossPrevious = wNow;
    tLossLast = t;
    tControlLast = t-supervisoryTs;
    tFilterLast = t;
    initialized = 1.0;
elseif t < 1.0e-12 || t < tFilterLast
    pHold = 0.0;
    pGridFilt = pGridMeasured;
    pDabFilt = pDabMeasured;
    pLossFilt = 0.0;
    wLossPrevious = wNow;
    tLossLast = t;
    tControlLast = t-supervisoryTs;
    tFilterLast = t;
end

dt = t-tFilterLast;
if dt > 0.0 && dt < 5.0e-3
    alphaPower = limit_scalar(dt/(1.0e-3+dt),0.0,1.0);
    pGridFilt = pGridFilt+alphaPower*(pGridMeasured-pGridFilt);
    pDabFilt = pDabFilt+alphaPower*(pDabMeasured-pDabFilt);
    tFilterLast = t;
elseif dt >= 5.0e-3
    pGridFilt = pGridMeasured;
    pDabFilt = pDabMeasured;
    tFilterLast = t;
end
if t+1.0e-12 >= tLossLast+0.99*supervisoryTs
    dtLoss = t-tLossLast;
    dWMeasured = (wNow-wLossPrevious)/max(dtLoss,1.0e-9);
    pLossSample = limit_scalar(pGridFilt-pDabFilt-dWMeasured, ...
        -0.50*Pmax,0.50*Pmax);
    alphaLoss = limit_scalar(dtLoss/(10.0e-3+dtLoss),0.0,1.0);
    pLossFilt = limit_scalar(pLossFilt+alphaLoss* ...
        (pLossSample-pLossFilt),0.0,0.50*Pmax);
    wLossPrevious = wNow;
    tLossLast = t;
end

dP = max(0.003125*Pmax,25.0e3);
pBest = pHold;
[costBest,wPredBest] = physical_energy_candidate_cost( ...
    pBest,pHold,pDabFilt,pLossFilt,pReserveRate,wNow,wTarget, ...
    Pmax,predictionHorizon,dP);
if t+1.0e-12 >= tControlLast+0.99*supervisoryTs
    for q = -8:8
        pCand = limit_scalar(pHold+double(q)*dP,-0.10*Pmax,Pmax);
        [costCand,wPredCand] = physical_energy_candidate_cost( ...
            pCand,pHold,pDabFilt,pLossFilt,pReserveRate,wNow,wTarget, ...
            Pmax,predictionHorizon,dP);
        if costCand < costBest
            costBest = costCand;
            pBest = pCand;
            wPredBest = wPredCand;
        end
    end
    pHold = pBest;
    tControlLast = t;
else
    pBest = pHold;
end

pGridPred = pBest;
pHoldDbg = pHold;
pGridFiltDbg = pGridFilt;
tControlLastDbg = tControlLast;
tFilterLastDbg = tFilterLast;
pDabFiltDbg = pDabFilt;
pLossDbg = pLossFilt;
end

function [cost,wPred] = physical_energy_candidate_cost( ...
    pCand,pPrevious,pDab,pLoss,pReserveRate,wNow,wTarget,Pmax,H,dP)
wPred = wNow+H*(pCand-pDab-pLoss);
energyError = (wPred-wTarget)/25.0e3;
powerBalance = (pCand-pDab-pLoss-pReserveRate)/max(Pmax,1.0);
movement = (pCand-pPrevious)/max(8.0*dP,1.0);
cost = energyError*energyError+0.10*powerBalance*powerBalance+ ...
    0.05*movement*movement;
end

function [iEnergy,pLossDbg,costBest] = common_energy_current_mpc( ...
    t,wNow,wTarget,pGrid,pMmcDc,pLossKnown,Vdc,iFeedforward,Ts,iLimit)
% Finite candidates distribute measured MMC input power between FBSM and DC.
persistent iEnergyHold tLast tControlLast ...
    costHold initialized
if isempty(initialized)
    iEnergyHold = 0.0;
    tLast = t;
    tControlLast = t-1.0e-3;
    costHold = 0.0;
    initialized = 1.0;
elseif t < 1.0e-12 || t < tLast
    iEnergyHold = 0.0;
    tLast = t;
    tControlLast = t-1.0e-3;
    costHold = 0.0;
end
dt = t-tLast;
if ~(dt > 0.0 && dt < 5.0e-3)
    dt = Ts;
end
tLast = t;
pLossUse = limit_scalar(pLossKnown,0.0,1.0e6);

horizon = 2.0e-3;
    dI = 0.5;
iEnergy = iEnergyHold;
costBest = costHold;
if t+1.0e-12 >= tControlLast+0.99e-3
    costBest = 1.0e30;
    for q = -6:6
        iEnergyCand = limit_scalar(iEnergyHold+double(q)*dI,-5.0,5.0);
        iTarget = iFeedforward+iEnergyCand;
        pMmcPred = -3.0*Vdc*iTarget;
        wPred = wNow+horizon*(pGrid-pMmcPred-pLossUse);
        energyError = (wPred-wTarget)/5.0e3;
        move = (iEnergyCand-iEnergyHold)/(6.0*dI);
        candidateCost = energyError*energyError+0.02*move*move;
        if candidateCost < costBest
            costBest = candidateCost;
            iEnergy = iEnergyCand;
        end
    end
    iEnergyHold = iEnergy;
    costHold = costBest;
    tControlLast = t;
end
pLossDbg = pLossUse;
end

function [ea,eb,ec] = grid_abc(theta,pk)
ea = pk*sin(theta);
eb = pk*sin(theta - 2.0*pi/3.0);
ec = pk*sin(theta + 2.0*pi/3.0);
end

function [va,vb,vc,closure] = vll_to_virtual_phase(vab,vbc,vca)
closure = (vab + vbc + vca)/3.0;
vab = vab - closure;
vbc = vbc - closure;
vca = vca - closure;
va = (vab - vca)/3.0;
vb = (vbc - vab)/3.0;
vc = (vca - vbc)/3.0;
z = (va + vb + vc)/3.0;
va = va - z;
vb = vb - z;
vc = vc - z;
end

function [p,q] = instantaneous_pq_abc(va,vb,vc,ia,ib,ic)
twoThird = 2.0/3.0;
rootThreeOverTwo = sqrt(3.0)/2.0;
vAlpha = twoThird*(va - 0.5*vb - 0.5*vc);
vBeta = twoThird*rootThreeOverTwo*(vb - vc);
iAlpha = twoThird*(ia - 0.5*ib - 0.5*ic);
iBeta = twoThird*rootThreeOverTwo*(ib - ic);
p = 1.5*(vAlpha*iAlpha + vBeta*iBeta);
q = 1.5*(vBeta*iAlpha - vAlpha*iBeta);
end

function [vllRms,vphaseRms,ilineRms,pf,tState,stateDbg] = ac_truth_filter(t,va,vb,vc,ia,ib,ic,p,q)
persistent vllSqFilt vphaseSqFilt ilineSqFilt pFilt qFilt tLast
vab = va - vb;
vbc = vb - vc;
vca = vc - va;
vllSq = (vab*vab + vbc*vbc + vca*vca)/3.0;
vphaseSq = (va*va + vb*vb + vc*vc)/3.0;
ilineSq = (ia*ia + ib*ib + ic*ic)/3.0;
if isempty(tLast)
    vllSqFilt = vllSq;
    vphaseSqFilt = vphaseSq;
    ilineSqFilt = ilineSq;
    pFilt = p;
    qFilt = q;
    tLast = t;
elseif t < 1.0e-12 || t < tLast
    vllSqFilt = vllSq;
    vphaseSqFilt = vphaseSq;
    ilineSqFilt = ilineSq;
    pFilt = p;
    qFilt = q;
    tLast = t;
end
dt = t - tLast;
if dt > 0.0 && dt < 5.0e-3
    alpha = limit_scalar(dt/(20.0e-3 + dt),0.0,1.0);
    vllSqFilt = vllSqFilt + alpha*(vllSq - vllSqFilt);
    vphaseSqFilt = vphaseSqFilt + alpha*(vphaseSq - vphaseSqFilt);
    ilineSqFilt = ilineSqFilt + alpha*(ilineSq - ilineSqFilt);
    pFilt = pFilt + alpha*(p - pFilt);
    qFilt = qFilt + alpha*(q - qFilt);
    tLast = t;
elseif dt >= 5.0e-3
    vllSqFilt = vllSq;
    vphaseSqFilt = vphaseSq;
    ilineSqFilt = ilineSq;
    pFilt = p;
    qFilt = q;
    tLast = t;
end
vllRms = sqrt(max(vllSqFilt,0.0));
vphaseRms = sqrt(max(vphaseSqFilt,0.0));
ilineRms = sqrt(max(ilineSqFilt,0.0));
pf = pFilt/max(sqrt(pFilt*pFilt + qFilt*qFilt),1.0);
tState = tLast;
stateDbg = [vllSqFilt vphaseSqFilt ilineSqFilt pFilt qFilt];
end

function packed = pack_binary_vector(x,n)
packed = 0.0;
bitWeight = 1.0;
for k = 1:n
    if real(x(k)) >= 0.5
        packed = packed + bitWeight;
    end
    bitWeight = 2.0*bitWeight;
end
end

function [ia,ib,ic] = current_ref_pq_abc(ea,eb,ec,pref,qref,imax)
[eAlpha,eBeta] = abc_to_alpha_beta(ea,eb,ec);
den = eAlpha*eAlpha + eBeta*eBeta;
if den < 10.0
    iAlpha = 0.0;
    iBeta = 0.0;
else
    scale = (2.0/3.0)/den;
    iAlpha = scale*(eAlpha*pref + eBeta*qref);
    iBeta = scale*(eBeta*pref - eAlpha*qref);
end
[ia,ib,ic] = alpha_beta_to_abc(iAlpha,iBeta);
peak = max([abs(ia),abs(ib),abs(ic)]);
if peak > max(imax,1.0)
    scale = max(imax,1.0)/peak;
    ia = scale*ia;
    ib = scale*ib;
    ic = scale*ic;
end
end

function [va,vb,vc] = current_loop_voltage(ea,eb,ec,ia,ib,ic,iaRef,ibRef,icRef,L,R,Ts,vlim)
va = ea - R*ia - L*(iaRef - ia)/Ts;
vb = eb - R*ib - L*(ibRef - ib)/Ts;
vc = ec - R*ic - L*(icRef - ic)/Ts;
z = (va + vb + vc)/3.0;
va = limit_scalar(va - z, -0.92*vlim, 0.92*vlim);
vb = limit_scalar(vb - z, -0.92*vlim, 0.92*vlim);
vc = limit_scalar(vc - z, -0.92*vlim, 0.92*vlim);
end

function [va,vb,vc,costBest,negativeSequenceA,voltageMargin, ...
    tControlLast,candidateIndex,negativeSequenceD,negativeSequenceQ] = ...
    joint_alpha_beta_current_mpc( ...
    t,theta,ea,eb,ec,ia,ib,ic,iaRef,ibRef,icRef,L,R,Ts,vlim, ...
    mode,Lscale,stepPu)
% Joint vector MPC for L di/dt = e-v-Ri. Every candidate is evaluated as
% one alpha-beta vector over the complete three-phase system.
persistent vAlphaHold vBetaHold tLast negD negQ negDBuffer negQBuffer ...
    negBufferIndex negBufferCount negDSum negQSum negDWindow negQWindow ...
    iAlphaObsSum iBetaObsSum obsCount obsLastTime ...
    costHold candidateHold initialized
[eAlpha,eBeta] = abc_to_alpha_beta(ea,eb,ec);
[iAlpha,iBeta] = abc_to_alpha_beta(ia,ib,ic);
[iRefAlpha,iRefBeta] = abc_to_alpha_beta(iaRef,ibRef,icRef);
Luse = limit_scalar(L*Lscale,0.5*L,2.5*L);
TsUse = max(Ts,1.0e-6);
vMax = 0.92*max(vlim,100.0);
vBaseAlpha = eAlpha - R*iAlpha - ...
    Luse*(iRefAlpha-iAlpha)/TsUse;
vBaseBeta = eBeta - R*iBeta - ...
    Luse*(iRefBeta-iBeta)/TsUse;
[vBaseAlpha,vBaseBeta] = vector_limit( ...
    vBaseAlpha,vBaseBeta,vMax);

if isempty(initialized)
    vAlphaHold = vBaseAlpha;
    vBetaHold = vBaseBeta;
    tLast = t-TsUse;
    negD = 0.0;
    negQ = 0.0;
    negDBuffer = zeros(1,400);
    negQBuffer = zeros(1,400);
    negBufferIndex = int32(1);
    negBufferCount = int32(0);
    negDSum = 0.0;
    negQSum = 0.0;
    negDWindow = 0.0;
    negQWindow = 0.0;
    iAlphaObsSum = 0.0;
    iBetaObsSum = 0.0;
    obsCount = 0.0;
    obsLastTime = t-1.0;
    costHold = 0.0;
    candidateHold = 0.0;
    initialized = 1.0;
elseif t <= 1.0e-12 || t < tLast
    vAlphaHold = vBaseAlpha;
    vBetaHold = vBaseBeta;
    tLast = t-TsUse;
    negD = 0.0;
    negQ = 0.0;
    negDBuffer = zeros(1,400);
    negQBuffer = zeros(1,400);
    negBufferIndex = int32(1);
    negBufferCount = int32(0);
    negDSum = 0.0;
    negQSum = 0.0;
    negDWindow = 0.0;
    negQWindow = 0.0;
    iAlphaObsSum = 0.0;
    iBetaObsSum = 0.0;
    obsCount = 0.0;
    obsLastTime = t-1.0;
    costHold = 0.0;
    candidateHold = 0.0;
end

if t > obsLastTime+1.0e-12
    iAlphaObsSum = iAlphaObsSum+iAlpha;
    iBetaObsSum = iBetaObsSum+iBeta;
    obsCount = obsCount+1.0;
    obsLastTime = t;
end

costBest = costHold;
candidateIndex = candidateHold;
if mode < 0.5
    vAlphaHold = vBaseAlpha;
    vBetaHold = vBaseBeta;
    costHold = 0.0;
    candidateHold = 0.0;
    tLast = t;
elseif t+1.0e-12 >= tLast+0.99*TsUse
    filterAlpha = limit_scalar(TsUse/(10.0e-3+TsUse),0.0,1.0);
    iAlphaObserved = iAlphaObsSum/max(obsCount,1.0);
    iBetaObserved = iBetaObsSum/max(obsCount,1.0);
    negDSample = iAlphaObserved*cos(theta)-iBetaObserved*sin(theta);
    negQSample = iAlphaObserved*sin(theta)+iBetaObserved*cos(theta);
    iAlphaObsSum = 0.0;
    iBetaObsSum = 0.0;
    obsCount = 0.0;
    negD = negD+filterAlpha*(negDSample-negD);
    negQ = negQ+filterAlpha*(negQSample-negQ);

    bufferIndex = double(negBufferIndex);
    negDSum = negDSum-negDBuffer(bufferIndex)+negDSample;
    negQSum = negQSum-negQBuffer(bufferIndex)+negQSample;
    negDBuffer(bufferIndex) = negDSample;
    negQBuffer(bufferIndex) = negQSample;
    negBufferIndex = negBufferIndex+1;
    if negBufferIndex > 400
        negBufferIndex = int32(1);
    end
    negBufferCount = min(negBufferCount+1,int32(400));
    if negBufferCount >= 400
        negDWindow = negDSum/400.0;
        negQWindow = negQSum/400.0;
    end

    iControlAlpha = iRefAlpha;
    iControlBeta = iRefBeta;
    vBaseAlpha = eAlpha-R*iAlpha- ...
        Luse*(iControlAlpha-iAlpha)/TsUse;
    vBaseBeta = eBeta-R*iBeta- ...
        Luse*(iControlBeta-iBeta)/TsUse;
    [vBaseAlpha,vBaseBeta] = vector_limit( ...
        vBaseAlpha,vBaseBeta,vMax);

    step = limit_scalar(abs(stepPu)*vlim,0.02*vlim,0.30*vlim);
    currentScale = max(sqrt(iControlAlpha*iControlAlpha+ ...
        iControlBeta*iControlBeta),25.0);
    costBest = 1.0e30;
    vBestAlpha = vBaseAlpha;
    vBestBeta = vBaseBeta;
    bestIndex = 0.0;
    for q = 0:13
        if q == 0
            vCandAlpha = vBaseAlpha;
            vCandBeta = vBaseBeta;
        elseif q == 1
            vCandAlpha = vAlphaHold;
            vCandBeta = vBetaHold;
        else
            directionIndex = mod(q-2,6);
            angle = double(directionIndex)*pi/3.0;
            if q <= 7
                radius = 0.5*step;
            else
                radius = step;
            end
            vCandAlpha = vBaseAlpha+radius*cos(angle);
            vCandBeta = vBaseBeta+radius*sin(angle);
        end
        [vCandAlpha,vCandBeta] = vector_limit( ...
            vCandAlpha,vCandBeta,vMax);
        candidateCost = joint_current_candidate_cost( ...
            eAlpha,eBeta,iAlpha,iBeta,iControlAlpha,iControlBeta, ...
            vCandAlpha,vCandBeta,vAlphaHold,vBetaHold,Luse,R,TsUse, ...
            theta,negD,negQ,filterAlpha,currentScale,vMax);
        if candidateCost < costBest
            costBest = candidateCost;
            vBestAlpha = vCandAlpha;
            vBestBeta = vCandBeta;
            bestIndex = double(q);
        end
    end
    vAlphaHold = vBestAlpha;
    vBetaHold = vBestBeta;
    costHold = costBest;
    candidateHold = bestIndex;
    candidateIndex = candidateHold;
    tLast = t;
end

[va,vb,vc] = alpha_beta_to_abc(vAlphaHold,vBetaHold);
negativeSequenceA = sqrt(negDWindow*negDWindow+negQWindow*negQWindow);
negativeSequenceD = negDWindow;
negativeSequenceQ = negQWindow;
voltageMargin = max(1.0- ...
    sqrt(vAlphaHold*vAlphaHold+vBetaHold*vBetaHold)/vMax,0.0);
tControlLast = tLast;
end

function cost = joint_current_candidate_cost( ...
    eAlpha,eBeta,iAlpha,iBeta,iRefAlpha,iRefBeta, ...
    vAlpha,vBeta,vPreviousAlpha,vPreviousBeta,L,R,Ts,theta, ...
    negD,negQ,filterAlpha,currentScale,vMax)
worstCost = 0.0;
thetaNext = theta+2.0*pi*50.0*Ts;
for m = 1:3
    if m == 1
        Ltest = 0.7*L;
    elseif m == 2
        Ltest = L;
    else
        Ltest = 1.3*L;
    end
    iPredAlpha = iAlpha+Ts/max(Ltest,1.0e-6)* ...
        (eAlpha-vAlpha-R*iAlpha);
    iPredBeta = iBeta+Ts/max(Ltest,1.0e-6)* ...
        (eBeta-vBeta-R*iBeta);
    trackingCost = ((iPredAlpha-iRefAlpha)^2+ ...
        (iPredBeta-iRefBeta)^2)/(currentScale*currentScale);
    negDPredSample = iPredAlpha*cos(thetaNext)- ...
        iPredBeta*sin(thetaNext);
    negQPredSample = iPredAlpha*sin(thetaNext)+ ...
        iPredBeta*cos(thetaNext);
    negDPred = negD+filterAlpha*(negDPredSample-negD);
    negQPred = negQ+filterAlpha*(negQPredSample-negQ);
    negativeSequenceCost = (negDPred*negDPred+negQPred*negQPred)/ ...
        (currentScale*currentScale);
    worstCost = max(worstCost,trackingCost+0.08*negativeSequenceCost);
end
movementCost = ((vAlpha-vPreviousAlpha)^2+ ...
    (vBeta-vPreviousBeta)^2)/(vMax*vMax);
margin = max(1.0-sqrt(vAlpha*vAlpha+vBeta*vBeta)/vMax,0.0);
headroomCost = 1.0e-5/((margin+0.05)*(margin+0.05));
cost = worstCost+0.01*movementCost+headroomCost;
end

function [alpha,beta] = abc_to_alpha_beta(a,b,c)
alpha = (2.0/3.0)*(a-0.5*b-0.5*c);
beta = (2.0/3.0)*(sqrt(3.0)/2.0)*(b-c);
end

function [a,b,c] = alpha_beta_to_abc(alpha,beta)
a = alpha;
b = -0.5*alpha+(sqrt(3.0)/2.0)*beta;
c = -0.5*alpha-(sqrt(3.0)/2.0)*beta;
end

function [alpha,beta] = negative_sequence_to_stationary(theta,dNegative,qNegative)
alpha = dNegative*cos(theta)+qNegative*sin(theta);
beta = -dNegative*sin(theta)+qNegative*cos(theta);
end

function [alpha,beta] = vector_limit(alpha,beta,magnitudeLimit)
magnitude = sqrt(alpha*alpha+beta*beta);
if magnitude > magnitudeLimit
    scale = magnitudeLimit/max(magnitude,1.0);
    alpha = scale*alpha;
    beta = scale*beta;
end
end

function [a,b,c,limited] = slew_current_reference_dq( ...
    t,theta,aTarget,bTarget,cTarget,rate)
% Slew the current-vector magnitude in the synchronous frame. Applying an
% A/s limit independently in abc clips the derivative of a healthy 50 Hz
% sinusoid after startup and therefore destroys the requested active power.
persistent dHold qHold tLast
[alphaTarget,betaTarget] = abc_to_alpha_beta( ...
    aTarget,bTarget,cTarget);
s = sin(theta);
cTheta = cos(theta);
dTarget = s*alphaTarget-cTheta*betaTarget;
qTarget = cTheta*alphaTarget+s*betaTarget;
if isempty(tLast)
    dHold = 0.0;
    qHold = 0.0;
    tLast = t;
elseif t <= 1.0e-12 || t < tLast
    dHold = 0.0;
    qHold = 0.0;
    tLast = t;
end
dt = limit_scalar(t-tLast,0.0,1.0e-3);
maxStep = max(rate,0.0)*dt;
dStep = limit_scalar(dTarget-dHold,-maxStep,maxStep);
qStep = limit_scalar(qTarget-qHold,-maxStep,maxStep);
limited = double(abs(dTarget-dHold-dStep) > 1.0e-9 || ...
    abs(qTarget-qHold-qStep) > 1.0e-9);
dHold = dHold+dStep;
qHold = qHold+qStep;
tLast = t;
alpha = dHold*s+qHold*cTheta;
beta = -dHold*cTheta+qHold*s;
[a,b,c] = alpha_beta_to_abc(alpha,beta);
end

function [distributionA,distributionB,distributionC, ...
    hardViolation,tState] = joint_absolute_arm_energy_mpc( ...
    t,wPhaseA,wPhaseB,wPhaseC,wUlA,wUlB,wUlC, ...
    eA,eB,eC,iA,iB,iC,iCircA,iCircB,iCircC,Vdc, ...
    VcapNom,Csm,N,iLimit,enable)
% Select the executable absolute zero-sum circulating current. Each
% candidate predicts all six arm energies from the physical MMC equations.
% Hard arm-energy violation is minimized before spread and movement.
persistent distributionHold hardHold tLast initialized
if isempty(initialized)
    distributionHold = zeros(1,3);
    hardHold = 0.0;
    tLast = t-1.0e-3;
    initialized = 1.0;
elseif t <= 1.0e-12 || t < tLast
    distributionHold = zeros(1,3);
    hardHold = 0.0;
    tLast = t-1.0e-3;
end

distributionLimit = max(0.5*iLimit,1.0);
if enable < 0.5
    distributionHold = zeros(1,3);
    hardHold = 0.0;
end

wPhase = [wPhaseA,wPhaseB,wPhaseC];
wUl = [wUlA,wUlB,wUlC];
ePhase = [eA,eB,eC];
iLine = [iA,iB,iC];
iCirc = [iCircA,iCircB,iCircC];
commonCurrent = (iCircA+iCircB+iCircC)/3.0;
armNominal = double(N)*0.5*Csm*VcapNom*VcapNom;
hardLow = 0.90*0.90*armNominal;
hardHigh = 1.10*1.10*armNominal;
horizon = 2.0e-3;

if enable >= 0.5 && t+1.0e-12 >= tLast+0.99e-3
    bestHard = 1.0e30;
    bestSpread = 1.0e30;
    bestMove = 1.0e30;
    bestDistribution = distributionHold;
    candidateStep = distributionLimit/8.0;
    for qa = -8:8
        for qb = -8:8
            distribution = candidateStep*[double(qa),double(qb), ...
                -double(qa)-double(qb)];
            if max(abs(distribution)) <= distributionLimit+1.0e-9
                wPhasePred = zeros(1,3);
                wUlPred = zeros(1,3);
                for phase = 1:3
                    iCandidate = commonCurrent+distribution(phase);
                    wPhasePred(phase) = wPhase(phase)+horizon*( ...
                        ePhase(phase)*iLine(phase)+Vdc*iCandidate);
                    wUlPred(phase) = wUl(phase)+horizon*( ...
                        -2.0*ePhase(phase)*iCandidate- ...
                        0.5*Vdc*iLine(phase));
                end
                wArmPred = [0.5*(wPhasePred+wUlPred), ...
                    0.5*(wPhasePred-wUlPred)];
                candidateHard = max([max(hardLow-wArmPred), ...
                    max(wArmPred-hardHigh),0.0]);
                candidateSpread = max(wArmPred)-min(wArmPred);
                candidateMove = sum((distribution-distributionHold).^2);
                if candidateHard < bestHard-1.0e-9 || ...
                        (abs(candidateHard-bestHard) <= 1.0e-9 && ...
                        (candidateSpread < bestSpread-1.0e-9 || ...
                        (abs(candidateSpread-bestSpread) <= 1.0e-9 && ...
                        candidateMove < bestMove)))
                    bestHard = candidateHard;
                    bestSpread = candidateSpread;
                    bestMove = candidateMove;
                    bestDistribution = distribution;
                end
            end
        end
    end
    distributionHold = bestDistribution;
    hardHold = bestHard;
    tLast = t;
end
distributionA = distributionHold(1);
distributionB = distributionHold(2);
distributionC = distributionHold(3);
hardViolation = hardHold;
tState = tLast;
end

function [a,b,c,limited] = startup_slew_absolute_circulating_reference( ...
    t,commonTarget,distributionA,distributionB,distributionC, ...
    startupRate,startupRelease,iLimit)
% Limit the reference only while the AC current ramp is active. The arm
% energy MPC must retain its full post-startup correction bandwidth.
persistent referenceHold tLast initialized
if isempty(initialized)
    referenceHold = zeros(1,3);
    tLast = t;
    initialized = 1.0;
elseif t <= 1.0e-12 || t < tLast
    referenceHold = zeros(1,3);
    tLast = t;
end
target = commonTarget+[distributionA,distributionB,distributionC];
limited = 0.0;
if t < startupRelease
    dt = limit_scalar(t-tLast,0.0,1.0e-3);
    maxStep = max(startupRate,0.0)*dt;
    for phase = 1:3
        delta = target(phase)-referenceHold(phase);
        step = limit_scalar(delta,-maxStep,maxStep);
        if abs(delta-step) > 1.0e-9
            limited = 1.0;
        end
        referenceHold(phase) = referenceHold(phase)+step;
    end
else
    referenceHold = target;
end
tLast = t;
reference = referenceHold;
referencePeak = max(abs(reference));
if referencePeak > iLimit
    reference = reference*(iLimit/referencePeak);
    limited = 1.0;
end
a = reference(1);
b = reference(2);
c = reference(3);
end

function [a,b,c,d,e,f,limited] = arm_reference_slew6( ...
    t,aTarget,bTarget,cTarget,dTarget,eTarget,fTarget,rate,initialValue)
persistent xHold tLast initialized
if isempty(xHold)
    xHold = initialValue*ones(1,6);
    tLast = 0.0;
    initialized = 0.0;
end
if initialized < 0.5 || t <= 1.0e-12 || t < tLast
    xHold = initialValue*ones(1,6);
    tLast = t;
    initialized = 1.0;
end
dt = limit_scalar(t-tLast,0.0,1.0e-3);
maxStep = max(rate,0.0)*dt;
target = [aTarget bTarget cTarget dTarget eTarget fTarget];
limited = 0.0;
for k = 1:6
    delta = target(k)-xHold(k);
    step = limit_scalar(delta,-maxStep,maxStep);
    if abs(delta-step) > 1.0e-9
        limited = 1.0;
    end
    xHold(k) = xHold(k)+step;
end
tLast = t;
a = xHold(1); b = xHold(2); c = xHold(3);
d = xHold(4); e = xHold(5); f = xHold(6);
end

function [sUpper,nUpper,sLower,nLower,limited,currentSafetyViolation, ...
    robustRawPeak,armEnergyViolation,stateHammingMax, ...
    insertedVoltageStepMax] = phase_arm_pair_fcs( ...
    t,phaseIndex,vRefUpper,vRefLower,vcUpper,vcLower,iUpper,iLower, ...
    N,Vfallback,Vdc,TsPlant,ePhase,iLine,iLineRef,iCircRef,Lline,Rline, ...
    LcircCommonDrive)
persistent nUpperHold nLowerHold tLast lineSqFilt initialized ...
    currentSafetyHold robustRawPeakHold armEnergyViolationHold ...
    stateUpperHold stateLowerHold stateHammingHold ...
    insertedVoltageStepHold vInsertedUpperHold vInsertedLowerHold ...
    iUpperPrevious iLowerPrevious tStateUpperChange tStateLowerChange ...
    boundaryUpperModule boundaryLowerModule ...
    tBoundaryUpperRefresh tBoundaryLowerRefresh ...
    transitionUpperDebt transitionLowerDebt
if isempty(nUpperHold)
    nUpperHold = zeros(1,3,'int32');
    nLowerHold = zeros(1,3,'int32');
    tLast = zeros(1,3);
    lineSqFilt = zeros(1,3);
    initialized = zeros(1,3);
    currentSafetyHold = zeros(1,3);
    robustRawPeakHold = zeros(1,3);
    armEnergyViolationHold = zeros(1,3);
    stateUpperHold = zeros(3,22);
    stateLowerHold = zeros(3,22);
    stateHammingHold = zeros(1,3);
    insertedVoltageStepHold = zeros(1,3);
    vInsertedUpperHold = zeros(1,3);
    vInsertedLowerHold = zeros(1,3);
    iUpperPrevious = zeros(1,3);
    iLowerPrevious = zeros(1,3);
    tStateUpperChange = zeros(1,3);
    tStateLowerChange = zeros(1,3);
    boundaryUpperModule = zeros(3,22,'int32');
    boundaryLowerModule = zeros(3,22,'int32');
    tBoundaryUpperRefresh = zeros(1,3);
    tBoundaryLowerRefresh = zeros(1,3);
    transitionUpperDebt = zeros(3,22);
    transitionLowerDebt = zeros(3,22);
end
idx = int32(limit_scalar(round(phaseIndex),1.0,3.0));
vUpper = vec_fixed(vcUpper,N,Vfallback);
vLower = vec_fixed(vcLower,N,Vfallback);
vUpperMean = max(mean_abs(vUpper,Vfallback),50.0);
vLowerMean = max(mean_abs(vLower,Vfallback),50.0);
wUpperNow = 0.5*1.8e-3*sum_square_vec(vUpper,N);
wLowerNow = 0.5*1.8e-3*sum_square_vec(vLower,N);
wUlScale = max(0.02*(wUpperNow+wLowerNow),200.0);
mUpper = limit_scalar(vRefUpper/vUpperMean,0.0,double(N));
mLower = limit_scalar(vRefLower/vLowerMean,0.0,double(N));
limited = double(vRefUpper < 0.0 || vRefLower < 0.0 || ...
    vRefUpper > double(N)*vUpperMean || ...
    vRefLower > double(N)*vLowerMean);
if initialized(idx) < 0.5 || t <= 1.0e-12 || t < tLast(idx)
    nUpperHold(idx) = int32(round(mUpper));
    nLowerHold(idx) = int32(round(mLower));
    [orderUpperInitial,~] = arm_order_prefix(vUpper,iUpper,N);
    [orderLowerInitial,~] = arm_order_prefix(vLower,iLower,N);
    [stateUpperInitial,vInsertedUpperInitial] = arm_state_from_order( ...
        vUpper,orderUpperInitial,nUpperHold(idx),N);
    [stateLowerInitial,vInsertedLowerInitial] = arm_state_from_order( ...
        vLower,orderLowerInitial,nLowerHold(idx),N);
    stateUpperHold(idx,:) = stateUpperInitial;
    stateLowerHold(idx,:) = stateLowerInitial;
    vInsertedUpperHold(idx) = vInsertedUpperInitial;
    vInsertedLowerHold(idx) = vInsertedLowerInitial;
    tLast(idx) = t;
    lineSqFilt(idx) = real(iLine)*real(iLine);
    currentSafetyHold(idx) = 0.0;
    robustRawPeakHold(idx) = 0.0;
    armEnergyViolationHold(idx) = 0.0;
    stateHammingHold(idx) = 0.0;
    insertedVoltageStepHold(idx) = 0.0;
    iUpperPrevious(idx) = real(iUpper);
    iLowerPrevious(idx) = real(iLower);
    tStateUpperChange(idx) = t;
    tStateLowerChange(idx) = t;
    boundaryUpperModule(idx,:) = int32(0);
    boundaryLowerModule(idx,:) = int32(0);
    tBoundaryUpperRefresh(idx) = t;
    tBoundaryLowerRefresh(idx) = t;
    transitionUpperDebt(idx,:) = 0.0;
    transitionLowerDebt(idx,:) = 0.0;
    initialized(idx) = 1.0;
end

[iUpperBalance,iLowerBalance] = one_step_arm_current_prediction( ...
    iUpper,iLower,iUpperPrevious(idx),iLowerPrevious(idx));
sameCountSortingDwell = 50.0e-6;
% Two plant samples retain one rapid level reversal while preventing one
% boundary module from accumulating the identified transition charge loss.
boundaryRoleRefresh = 2.0e-6;
if t-tBoundaryUpperRefresh(idx) >= boundaryRoleRefresh-1.0e-12
    boundaryUpperModule(idx,:) = int32(0);
    tBoundaryUpperRefresh(idx) = t;
end
if t-tBoundaryLowerRefresh(idx) >= boundaryRoleRefresh-1.0e-12
    boundaryLowerModule(idx,:) = int32(0);
    tBoundaryLowerRefresh(idx) = t;
end
[stateUpperMinus,stateUpperSame,stateUpperPlus,prefixUpper,~] = ...
    v003_bounded_arm_state_candidates( ...
    vUpper,iUpperBalance,iUpper,stateUpperHold(idx,:),N);
[stateLowerMinus,stateLowerSame,stateLowerPlus,prefixLower,~] = ...
    v003_bounded_arm_state_candidates( ...
    vLower,iLowerBalance,iLower,stateLowerHold(idx,:),N);
% Keep count-changing transitions strictly fair. E23 showed that widening
% this band increased the worst 30--50 ms within-arm module spread from
% 14.14 V to 23.28 V even though short replays had looked favorable.
transitionDebtBand = 0.0;
[stateUpperMinus,stateUpperPlus,prefixUpper] = ...
    v003_transition_fair_candidates( ...
    vUpper,iUpperBalance,stateUpperHold(idx,:),stateUpperMinus, ...
    stateUpperPlus,prefixUpper,transitionUpperDebt(idx,:), ...
    transitionDebtBand,N);
[stateLowerMinus,stateLowerPlus,prefixLower] = ...
    v003_transition_fair_candidates( ...
    vLower,iLowerBalance,stateLowerHold(idx,:),stateLowerMinus, ...
    stateLowerPlus,prefixLower,transitionLowerDebt(idx,:), ...
    transitionDebtBand,N);
[stateUpperMinus,stateUpperPlus,prefixUpper,~,~] = ...
    v003_cached_boundary_candidates( ...
    vUpper,stateUpperHold(idx,:),stateUpperMinus,stateUpperPlus, ...
    prefixUpper,boundaryUpperModule(idx,:),N);
[stateLowerMinus,stateLowerPlus,prefixLower,~,~] = ...
    v003_cached_boundary_candidates( ...
    vLower,stateLowerHold(idx,:),stateLowerMinus,stateLowerPlus, ...
    prefixLower,boundaryLowerModule(idx,:),N);
if t-tStateUpperChange(idx) < sameCountSortingDwell-1.0e-12
    stateUpperSame = stateUpperHold(idx,:);
    prefixUpper(double(nUpperHold(idx))+1) = ...
        dot_vec(stateUpperHold(idx,:),vUpper,N);
end
if t-tStateLowerChange(idx) < sameCountSortingDwell-1.0e-12
    stateLowerSame = stateLowerHold(idx,:);
    prefixLower(double(nLowerHold(idx))+1) = ...
        dot_vec(stateLowerHold(idx,:),vLower,N);
end

if t-tLast(idx) >= max(TsPlant,1.0e-6)-1.0e-12
    rmsAlpha = limit_scalar(TsPlant/(20.0e-3+TsPlant),0.0,1.0);
    lineSqFilt(idx) = lineSqFilt(idx)+rmsAlpha* ...
        (real(iLine)*real(iLine)-lineSqFilt(idx));
    lineSqMean = max(mean(lineSqFilt),1.0e-4);
    phasePriority = limit_scalar(1.0+8.0* ...
        (lineSqFilt(idx)-lineSqMean)/lineSqMean,0.50,2.0);
    iCirc = 0.5*(real(iUpper)+real(iLower));
    vDiffTarget = 0.5*(vRefLower-vRefUpper);
    [nUpperBest,nLowerBest,currentSafetyBest, ...
        robustRawPeakBest,armEnergyViolationBest] = ...
        v003_phase_arm_pair_candidate_core( ...
        nUpperHold(idx),nLowerHold(idx),mUpper,mLower, ...
        prefixUpper,prefixLower,wUpperNow,wLowerNow,wUlScale, ...
        iUpper,iLower,N,Vdc,TsPlant,ePhase,iLine,iLineRef,iCircRef, ...
        Lline,Rline,Vfallback,phasePriority,vDiffTarget,iCirc, ...
        vInsertedUpperHold(idx),vInsertedLowerHold(idx), ...
        LcircCommonDrive);
    nUpperPrevious = nUpperHold(idx);
    nLowerPrevious = nLowerHold(idx);
    stateUpperPrevious = stateUpperHold(idx,:);
    stateLowerPrevious = stateLowerHold(idx,:);
    if nUpperBest < nUpperPrevious
        stateUpperNew = stateUpperMinus;
    elseif nUpperBest > nUpperPrevious
        stateUpperNew = stateUpperPlus;
    else
        stateUpperNew = stateUpperSame;
    end
    if nLowerBest < nLowerPrevious
        stateLowerNew = stateLowerMinus;
    elseif nLowerBest > nLowerPrevious
        stateLowerNew = stateLowerPlus;
    else
        stateLowerNew = stateLowerSame;
    end
    forceUpperChange = double(nUpperBest ~= nUpperPrevious);
    forceLowerChange = double(nLowerBest ~= nLowerPrevious);
    [stateUpperNew,tUpperChangeNew,~] = v003_arm_state_dwell( ...
        stateUpperPrevious,stateUpperNew,t,tStateUpperChange(idx), ...
        sameCountSortingDwell,forceUpperChange,N);
    [stateLowerNew,tLowerChangeNew,~] = v003_arm_state_dwell( ...
        stateLowerPrevious,stateLowerNew,t,tStateLowerChange(idx), ...
        sameCountSortingDwell,forceLowerChange,N);
    tStateUpperChange(idx) = tUpperChangeNew;
    tStateLowerChange(idx) = tLowerChangeNew;
    [boundaryUpperNew,upperBoundaryInvalidated] = ...
        v003_update_boundary_module_cache( ...
        boundaryUpperModule(idx,:),stateUpperPrevious,stateUpperNew,N);
    [boundaryLowerNew,lowerBoundaryInvalidated] = ...
        v003_update_boundary_module_cache( ...
        boundaryLowerModule(idx,:),stateLowerPrevious,stateLowerNew,N);
    boundaryUpperModule(idx,:) = boundaryUpperNew;
    boundaryLowerModule(idx,:) = boundaryLowerNew;
    transitionUpperDebt(idx,:) = transitionUpperDebt(idx,:)+ ...
        abs(stateUpperNew-stateUpperPrevious);
    transitionLowerDebt(idx,:) = transitionLowerDebt(idx,:)+ ...
        abs(stateLowerNew-stateLowerPrevious);
    transitionUpperDebt(idx,:) = transitionUpperDebt(idx,:)- ...
        min(transitionUpperDebt(idx,:));
    transitionLowerDebt(idx,:) = transitionLowerDebt(idx,:)- ...
        min(transitionLowerDebt(idx,:));
    if upperBoundaryInvalidated >= 0.5
        tBoundaryUpperRefresh(idx) = t;
    end
    if lowerBoundaryInvalidated >= 0.5
        tBoundaryLowerRefresh(idx) = t;
    end
    vInsertedUpperNew = dot_vec(stateUpperNew,vUpper,N);
    vInsertedLowerNew = dot_vec(stateLowerNew,vLower,N);
    stateHammingHold(idx) = max( ...
        sum(abs(stateUpperNew-stateUpperPrevious)), ...
        sum(abs(stateLowerNew-stateLowerPrevious)));
    insertedVoltageStepHold(idx) = max( ...
        abs(vInsertedUpperNew-vInsertedUpperHold(idx)), ...
        abs(vInsertedLowerNew-vInsertedLowerHold(idx)));
    stateUpperHold(idx,:) = stateUpperNew;
    stateLowerHold(idx,:) = stateLowerNew;
    vInsertedUpperHold(idx) = vInsertedUpperNew;
    vInsertedLowerHold(idx) = vInsertedLowerNew;
    nUpperHold(idx) = nUpperBest;
    nLowerHold(idx) = nLowerBest;
    currentSafetyHold(idx) = currentSafetyBest;
    robustRawPeakHold(idx) = robustRawPeakBest;
    armEnergyViolationHold(idx) = armEnergyViolationBest;
    iUpperPrevious(idx) = real(iUpper);
    iLowerPrevious(idx) = real(iLower);
    tLast(idx) = t;
end
nUpper = nUpperHold(idx);
nLower = nLowerHold(idx);
currentSafetyViolation = currentSafetyHold(idx);
robustRawPeak = robustRawPeakHold(idx);
armEnergyViolation = armEnergyViolationHold(idx);
stateHammingMax = stateHammingHold(idx);
insertedVoltageStepMax = insertedVoltageStepHold(idx);
sUpper = stateUpperHold(idx,:);
sLower = stateLowerHold(idx,:);
end

function [iUpperPredicted,iLowerPredicted] = ...
    one_step_arm_current_prediction( ...
    iUpper,iLower,iUpperPrevious,iLowerPrevious)
% Predict mean current over the gate-execution interval after the measured
% one-plant-step chart delay, using a first-order current trajectory.
iUpperPredicted = 2.5*real(iUpper)-1.5*real(iUpperPrevious);
iLowerPredicted = 2.5*real(iLower)-1.5*real(iLowerPrevious);
end

function [order,prefix] = arm_order_prefix(vc,iArm,N)
[~,idxAsc] = sort(vc,'ascend');
[~,idxDesc] = sort(vc,'descend');
if real(iArm) >= 0.0
    order = idxAsc;
else
    order = idxDesc;
end
prefix = zeros(1,N+1);
for k = 1:N
    prefix(k+1) = prefix(k)+vc(order(k));
end
end

function [s,vInserted] = arm_state_from_order(vc,order,n,N)
s = zeros(1,N);
vInserted = 0.0;
for k = 1:N
    if k <= double(n)
        s(order(k)) = 1.0;
        vInserted = vInserted+vc(order(k));
    end
end
end

function [s,n,limited] = arm_nlm_states_slew( ...
    t,armIndex,vArmRef,vc,iArm,N,Vfallback,TsUpdate,maxDelta)
persistent nHold tLast initialized
if isempty(nHold)
    nHold = zeros(1,6,'int32');
    tLast = zeros(1,6);
    initialized = zeros(1,6);
end
idx = int32(limit_scalar(round(armIndex),1.0,6.0));
vcUse = vec_fixed(vc,N,Vfallback);
vcAvg = mean_abs(vcUse,Vfallback);
nTarget = int32(round(limit_scalar( ...
    vArmRef/max(vcAvg,50.0),0.0,double(N))));
if initialized(idx) < 0.5 || t <= 1.0e-12 || t < tLast(idx)
    nHold(idx) = nTarget;
    tLast(idx) = t;
    initialized(idx) = 1.0;
elseif t-tLast(idx) >= max(TsUpdate,1.0e-6)-1.0e-12
    delta = double(nTarget-nHold(idx));
    step = int32(round(limit_scalar(delta,-maxDelta,maxDelta)));
    nHold(idx) = nHold(idx)+step;
    tLast(idx) = t;
end
n = nHold(idx);
limited = double(n ~= nTarget);
s = zeros(1,N);
if n <= 0
    return;
end
[~,idxAsc] = sort(vcUse,'ascend');
[~,idxDesc] = sort(vcUse,'descend');
if real(iArm) >= 0.0
    order = idxAsc;
else
    order = idxDesc;
end
for k = 1:N
    if k <= double(n)
        s(order(k)) = 1.0;
    end
end
end

function [cmd,state,phaseSync,closeTime] = startup_breaker_supervisor( ...
    t,theta,matchError,capsOkay,tParam,tPrime,tEarliest,tCurrentRamp,matchLimit)
persistent latched tClosed
if isempty(latched) || t <= 1.0e-12
    latched = 0.0;
    tClosed = -1.0;
end
phaseTolerance = 2.0*pi*50.0*75.0e-6;
phaseSync = double(abs(sin(theta)) <= sin(phaseTolerance));
if latched < 0.5 && t >= tEarliest && phaseSync >= 0.5 && ...
        capsOkay >= 0.5 && matchError <= matchLimit
    latched = 1.0;
    tClosed = t;
end
cmd = latched;
closeTime = tClosed;
if t < tParam
    state = 0.0; % S0 PARAM_CHECK
elseif t < tPrime
    state = 1.0; % S1 CONTROLLER_PRIME
elseif latched < 0.5
    state = 2.0; % S2 ARM_VOLTAGE_MATCH
elseif t-tClosed < 100.0e-6
    state = 3.0; % S3 AC_CONNECT
elseif t-tClosed < tCurrentRamp
    state = 4.0; % S4 MMC_CURRENT_RAMP
elseif t < 0.15
    state = 5.0; % S5 MMC_ENERGY_SETTLE
elseif t < 0.20
    state = 6.0; % S6 DAB_ZERO_TRANSFER
elseif t < 0.25
    state = 7.0; % S7 DAB_POWER_RAMP
elseif t < 0.30
    state = 8.0; % S8 LOAD_RAMP
else
    state = 9.0; % S9 NORMAL
end
end

function [s,n] = arm_nlm_states(vArmRef,vc,iArm,N,Vfallback)
vcUse = vec_fixed(vc,N,Vfallback);
vcAvg = mean_abs(vcUse,Vfallback);
n = int32(round(limit_scalar(vArmRef/max(vcAvg,50.0), 0.0, double(N))));
s = zeros(1,N);
if n <= 0
    return;
end
[~,idxAsc] = sort(vcUse,'ascend');
[~,idxDesc] = sort(vcUse,'descend');
if real(iArm) >= 0.0
    idx = idxAsc;
else
    idx = idxDesc;
end
for k = 1:N
    if k <= double(n)
        s(idx(k)) = 1.0;
    end
end
end

function v = arm_mean_bias(vc,iArm,Vnom,Kbal,Vhalf)
vavg = mean_abs(vc,Vnom);
if real(iArm) >= 0.0
    sgn = 1.0;
else
    sgn = -1.0;
end
v = limit_scalar(-Kbal*(Vnom - vavg)*sgn, -0.18*Vhalf, 0.18*Vhalf);
end

function v = upper_lower_dc_bias(vUpper,vLower,KulDc,Vhalf)
v = limit_scalar(KulDc*(vUpper - vLower), -0.25*Vhalf, 0.25*Vhalf);
end

function [vA,vB,vC,tState,stateDbg,costBest,voltageMargin] = ...
    joint_predictive_circulating_voltage( ...
    t,iA,iB,iC,iAref,iBref,iCref,Lz,Rz,TsPlant,Vhalf)
% Joint robust candidate selection for
% Lz*diZ/dt = -vCirc-Rz*iZ after arm-voltage decomposition.
persistent vHold tLast costHold initialized
currents = [iA iB iC];
references = [iAref iBref iCref];
vLimit = 0.08*Vhalf;
if isempty(initialized)
    vHold = zeros(1,3);
    tLast = t-TsPlant;
    costHold = 0.0;
    initialized = 1.0;
elseif t < 1.0e-12 || t < tLast
    vHold = zeros(1,3);
    tLast = t-TsPlant;
    costHold = 0.0;
end

costBest = costHold;
if t+1.0e-12 >= tLast+0.99*TsPlant
    vBase = zeros(1,3);
    for phase = 1:3
        vBase(phase) = -Rz*currents(phase)- ...
            Lz*(references(phase)-currents(phase))/max(TsPlant,1.0e-9);
    end
    step = 0.015*Vhalf;
    maxSlew = 0.02*Vhalf;
    costBest = 1.0e30;
    vBest = vHold;
    currentScale = max(sqrt(mean(references.*references)),40.0);
    for q = -3:3
        vCandidate = zeros(1,3);
        for phase = 1:3
            target = limit_scalar(vBase(phase)+double(q)*step, ...
                -vLimit,vLimit);
            vCandidate(phase) = vHold(phase)+limit_scalar( ...
                target-vHold(phase),-maxSlew,maxSlew);
        end
        worstTracking = 0.0;
        phaseSpreadCost = 0.0;
        for model = 1:3
            if model == 1
                lTest = 0.70*Lz;
            elseif model == 2
                lTest = Lz;
            else
                lTest = 1.30*Lz;
            end
            iPred = zeros(1,3);
            for phase = 1:3
                iPred(phase) = currents(phase)+TsPlant/max(lTest,1.0e-9)* ...
                    (-vCandidate(phase)-Rz*currents(phase));
            end
            tracking = sum((iPred-references).^2)/(3.0*currentScale^2);
            phaseSpread = sum((iPred-mean(iPred)).^2)/(3.0*currentScale^2);
            worstTracking = max(worstTracking,tracking);
            phaseSpreadCost = max(phaseSpreadCost,phaseSpread);
        end
        movement = sum((vCandidate-vHold).^2)/(3.0*vLimit^2);
        margin = max(1.0-max(abs(vCandidate))/max(vLimit,1.0),0.0);
        candidateCost = worstTracking+0.10*phaseSpreadCost+ ...
            0.01*movement+1.0e-4/((margin+0.05)^2);
        if candidateCost < costBest
            costBest = candidateCost;
            vBest = vCandidate;
        end
    end
    vHold = vBest;
    costHold = costBest;
    tLast = t;
end
vA = vHold(1);
vB = vHold(2);
vC = vHold(3);
voltageMargin = max(1.0-max(abs(vHold))/max(vLimit,1.0),0.0);
tState = tLast;
stateDbg = [vHold references];
end

function [g1,g2,g3,g4] = fbsm_gates(s)
g1 = double(s >= 0.0);
g2 = double(s <= 0.0);
g3 = double(s <  0.0);
g4 = double(s >  0.0);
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

function e = capacitor_energy_deviation(v,CvNom,C)
e = 0.0;
for k = 1:numel(v)
    vk = real(v(k));
    e = e + 0.5*C*(vk*vk - CvNom*CvNom);
end
end

function y = mean_abs(x,fallback)
if numel(x) == 0
    y = fallback;
else
    y = sum_abs(x)/double(numel(x));
end
end

function y = max_abs(x)
y = 0.0;
for k = 1:numel(x)
    y = max(y,abs(real(x(k))));
end
end

function y = min_abs(x)
if numel(x) == 0
    y = 0.0;
else
    y = abs(real(x(1)));
    for k = 2:numel(x)
        y = min(y,abs(real(x(k))));
    end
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
