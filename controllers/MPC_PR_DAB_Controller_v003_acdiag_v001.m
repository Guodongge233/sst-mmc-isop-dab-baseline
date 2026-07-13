function [PWMAP1,PWMAP2,PWMAP3,PWMAP4,PWMAL1,PWMAL2,PWMAL3,PWMAL4,PWMBP1,PWMBP2,PWMBP3,PWMBP4,PWMBL1,PWMBL2,PWMBL3,PWMBL4,DABPWM1,DABPWM2,DABPWM3,DABPWM4,PWMCP1,PWMCP2,PWMCP3,PWMCP4,PWMCL1,PWMCL2,PWMCL3,PWMCL4,DBG] = f(t,iAP,iAL,iBP,iBL,iCP,iCL,VaP,VaL,VbP,VbL,VcP,VcL,Vpri,Vdc,ILoad,Vabc,Iabc,VdcL,IdcL, V001_DabRampTime, V001_MmcPmax, V001_KphaseEnergy, V001_KulEnergy2w, V001_KulDc, V001_ICircRefMax, V001_KarmBal, V001_fsDab, V001_DAB_PHASE_SIGN, V001_DAB_SECONDARY_SHIFT, V001_DAB_PHI_BIAS, V001_MmcInnerMode, V001_MpcLeqScale, V001_MpcCandidateStepPu, V001_TimeOffset, V001_Circ100HzOptimizationEnable, FF_EnableMmcLongPreview, FF_LongPreviewHorizon, FF_TaskP0, FF_TaskP1, FF_TaskStart, FF_TaskRamp, FF_TaskStepTime, FF_TaskStepWidth, FF_TaskStepPower, FF_VoltageMpcWeightV, FF_VoltageMpcWeightP, FF_VoltageMpcWeightPhi, FF_VoltageMpcStep, FF_LvCapEstimate, FF_MvdcBufferCap, FF_MmcPowerPathGain, FF_MmcExecutionHorizon, V003_AcVoltageMode)
% Diagnostic copy of the frozen all-predictive controller.
% V003_AcVoltageMode: 0 legacy Vll-as-phase, 1 analytical phase,
% 2 Vll-to-virtual-phase repair, 3 direct phase-to-ground measurement.
% Active-power regulation contains no PI path. The MMC uses a task-aware
% finite-candidate energy MPC, while the DAB directly selects phase shift
% from predicted LVdc energy. The 2*w circulating-current PR is retained.
% Stage 1 intent:
%   - Keep all 24 DAB modules gated off.
%   - Use a conservative 50 Hz grid-following MMC NLM controller.
%   - Make every controller port dimension explicit before higher-level control work.

Nmmc = 22;
Ndab = 24;

VdcRefBase = 20000.0;
VdcRef = VdcRefBase;
VhalfRef = 0.5*VdcRefBase;
VcapNom = 1097.0; % actual FBSM capacitor initial voltage V0 in this model
Csm = 1.8e-3;
VllRms = 10000.0;
VacPk = sqrt(2.0)*(VllRms/sqrt(3.0));
Fgrid = 50.0;
Wgrid = 2.0*pi*Fgrid;

TsCtrl = 50e-6;
LacEst = 10.0e-3;
RacEst = 0.25;
MmcInnerMode = V001_MmcInnerMode; % 0: validated startup deadbeat, 1: stage3 robust predictive candidate
MpcLeqScale = V001_MpcLeqScale;
MpcCandidateStepPu = V001_MpcCandidateStepPu;
tAbs = t + V001_TimeOffset;
Imax = 420.0;
Pmax = V001_MmcPmax;
PgridCurrentMax = 1.5*VacPk*Imax;
PgridLimit = min(Pmax,PgridCurrentMax);
Kcirc = 1.2;
KcircR2 = 120.0;
KphaseEnergy = V001_KphaseEnergy;
KulEnergy2w = V001_KulEnergy2w;
Circ100HzOptimizationEnable = V001_Circ100HzOptimizationEnable;
if Circ100HzOptimizationEnable >= 0.5
    KulEnergy2w = 0.0;
end
KulEnergyDc = V001_KulDc;
ICircRefMax = V001_ICircRefMax;
KarmBal = V001_KarmBal;
KFbsmEnergyToVdc = 14.0;

DabStartTime = 0.20;
DabRampTime = V001_DabRampTime;
fsDab = V001_fsDab;
LdabEq = 13.22e-6;
nPriSec = 25.0/24.0;
VlvRef = 800.0;
PloadNom = 2.4e6;
PdabMaxTotal = 2.8e6;
KpriBal = 0.0;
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
DBG = zeros(183,1);

vaP = vec_fixed(VaP,Nmmc,VcapNom);
vaL = vec_fixed(VaL,Nmmc,VcapNom);
vbP = vec_fixed(VbP,Nmmc,VcapNom);
vbL = vec_fixed(VbL,Nmmc,VcapNom);
vcP = vec_fixed(VcP,Nmmc,VcapNom);
vcL = vec_fixed(VcL,Nmmc,VcapNom);
vpri = vec_fixed(Vpri,Ndab,833.0);
vlv = vec_fixed(Vdc,Ndab,800.0);

vcapAll = [vaP vaL vbP vbL vcP vcL];
vcapAvg = mean_abs(vcapAll,VcapNom);
eFbsmDeviation = capacitor_energy_deviation(vcapAll,VcapNom,Csm);
vdcCapA = 0.5*(sum_abs(vaP) + sum_abs(vaL));
vdcCapB = 0.5*(sum_abs(vbP) + sum_abs(vbL));
vdcCapC = 0.5*(sum_abs(vcP) + sum_abs(vcL));
vdcCapEst = max((vdcCapA + vdcCapB + vdcCapC)/3.0, 1000.0);
vdcEst = max(sum_abs(vpri), 1000.0);
vdcCtrlMeas = max(vdcEst + KFbsmEnergyToVdc*(vcapAvg - VcapNom), 1000.0);

theta = Wgrid*tAbs;
[eaAnalytical,ebAnalytical,ecAnalytical] = grid_abc(theta,VacPk);
vabcMeas = vec_fixed(Vabc,3,0.0);
iabcMeas = vec_fixed(Iabc,3,0.0);
pDabPhysicalRaw = dot_vec(VdcL,IdcL,Ndab);
vdcLMean = mean_abs(VdcL,0.0);
idcLMean = mean_abs(IdcL,0.0);

vRaw1 = vabcMeas(1);
vRaw2 = vabcMeas(2);
vRaw3 = vabcMeas(3);
eaLegacy = eaAnalytical;
ebLegacy = ebAnalytical;
ecLegacy = ecAnalytical;
if max_abs(vabcMeas) > 100.0
    eaLegacy = vRaw1;
    ebLegacy = vRaw2;
    ecLegacy = vRaw3;
    ez = (eaLegacy + ebLegacy + ecLegacy)/3.0;
    eaLegacy = eaLegacy - ez;
    ebLegacy = ebLegacy - ez;
    ecLegacy = ecLegacy - ez;
end

[eaVll,ebVll,ecVll,vllClosure] = ...
    vll_to_virtual_phase(vRaw1,vRaw2,vRaw3);
acVoltageMode = limit_scalar(round(V003_AcVoltageMode),0.0,3.0);
if acVoltageMode < 0.5
    ea = eaLegacy;
    eb = ebLegacy;
    ec = ecLegacy;
elseif acVoltageMode < 1.5
    ea = eaAnalytical;
    eb = ebAnalytical;
    ec = ecAnalytical;
elseif acVoltageMode < 2.5
    ea = eaVll;
    eb = ebVll;
    ec = ecVll;
else
    ea = vRaw1;
    eb = vRaw2;
    ec = vRaw3;
    ez = (ea + eb + ec)/3.0;
    ea = ea - ez;
    eb = eb - ez;
    ec = ec - ez;
end

% Use grid-to-MMC current as the control-positive direction. The root Iabc
% measurement follows this convention; if it is unavailable, the arm-current
% difference is the opposite sign for this model.
if max_abs(iabcMeas) > 1.0
    iA = iabcMeas(1);
    iB = iabcMeas(2);
    iC = iabcMeas(3);
else
    iA = real(iAL) - real(iAP);
    iB = real(iBL) - real(iBP);
    iC = real(iCL) - real(iCP);
end
iZero = (iA + iB + iC)/3.0;
iA = iA - iZero;
iB = iB - iZero;
iC = iC - iZero;

pGridPseudoRaw = eaLegacy*iA + ebLegacy*iB + ecLegacy*iC;
pGridTrue = ea*iA + eb*iB + ec*iC;
[pGridClarke,qGridTrue] = instantaneous_pq_abc(ea,eb,ec,iA,iB,iC);
[vllRmsEst,vphaseRmsEst,ilineRmsEst,pfEst,acFilterTime,acFilterState] = ...
    ac_truth_filter(tAbs,ea,eb,ec,iA,iB,iC,pGridTrue,qGridTrue);

pLoadMeasured = max(real(ILoad),0.0)*mean_abs(vlv,800.0);
pTaskNow = ff_task_power(tAbs,FF_TaskP0,FF_TaskP1,FF_TaskStart,FF_TaskRamp,FF_TaskStepTime,FF_TaskStepWidth,FF_TaskStepPower);
pTaskLong = ff_task_power(tAbs + FF_LongPreviewHorizon,FF_TaskP0,FF_TaskP1,FF_TaskStart,FF_TaskRamp,FF_TaskStepTime,FF_TaskStepWidth,FF_TaskStepPower);
pTaskShort = pTaskNow;
pTaskDeltaLong = pTaskLong - pTaskNow;
pTaskEnergyMmc = future_task_energy_delta(tAbs,FF_LongPreviewHorizon,pTaskNow,FF_TaskP0,FF_TaskP1,FF_TaskStart,FF_TaskRamp,FF_TaskStepTime,FF_TaskStepWidth,FF_TaskStepPower);
pTaskDeltaMmc = max(pTaskDeltaLong,0.0);
previewGate = FF_EnableMmcLongPreview*smooth01( ...
    (tAbs - (FF_TaskStart - FF_LongPreviewHorizon))/5.0e-3);
eMmcPreviewTarget = FF_EnableMmcLongPreview*previewGate* ...
    limit_scalar(max(pTaskEnergyMmc,0.0),0.0,60.0e3);
cMvdc = max(abs(FF_MvdcBufferCap),1.0e-6);
vdcRefTaskShift = sqrt(max(VdcRefBase*VdcRefBase + ...
    2.0*eMmcPreviewTarget/cMvdc,0.0)) - VdcRefBase;
vdcRefTaskShift = limit_scalar(vdcRefTaskShift,0.0,400.0);
VdcRefTask = limit_scalar(VdcRefBase + vdcRefTaskShift,19780.0,20400.0);
% Only the reconstructed phase voltages enter power feedback and current reference.
pGridMeasuredRaw = pGridTrue;
[pGridToMmc,pGridPredicted,eMmcPredicted,pGridMpcCost, ...
    pHoldDbg,pGridFiltDbg,mmcControlTime,mmcFilterTime] = ...
    mmc_task_energy_fcs_mpc(tAbs,vdcEst,pGridMeasuredRaw,pLoadMeasured, ...
    eFbsmDeviation,eMmcPreviewTarget,cMvdc,VdcRefBase,PgridLimit,TsCtrl, ...
    FF_MmcExecutionHorizon,FF_MmcPowerPathGain);
pMmcPreview = FF_EnableMmcLongPreview*limit_scalar( ...
    eMmcPreviewTarget/max(FF_LongPreviewHorizon,1.0e-3),0.0,PgridLimit);
pGridVdcCtrl = pGridToMmc;
[iAref,iBref,iCref] = current_ref_abc(ea,eb,ec,pGridToMmc,Imax);

[vAcmd,vBcmd,vCcmd] = current_loop_voltage_stage3(ea,eb,ec,iA,iB,iC,iAref,iBref,iCref,LacEst,RacEst,TsCtrl,VhalfRef, ...
    MmcInnerMode,MpcLeqScale,MpcCandidateStepPu);

iCircA = 0.5*(real(iAP) + real(iAL));
iCircB = 0.5*(real(iBP) + real(iBL));
iCircC = 0.5*(real(iCP) + real(iCL));

vAPavg = mean_abs(vaP,VcapNom); vALavg = mean_abs(vaL,VcapNom);
vBPavg = mean_abs(vbP,VcapNom); vBLavg = mean_abs(vbL,VcapNom);
vCPavg = mean_abs(vcP,VcapNom); vCLavg = mean_abs(vcL,VcapNom);
vPhA = 0.5*(vAPavg + vALavg);
vPhB = 0.5*(vBPavg + vBLavg);
vPhC = 0.5*(vCPavg + vCLavg);
ePhA = VcapNom - vPhA;
ePhB = VcapNom - vPhB;
ePhC = VcapNom - vPhC;
ePh0 = (ePhA + ePhB + ePhC)/3.0;

thA = theta;
thB = theta - 2.0*pi/3.0;
thC = theta + 2.0*pi/3.0;
iCircRefA = limit_scalar(KphaseEnergy*(ePhA - ePh0) + KulEnergy2w*(vAPavg - vALavg)*sin(2.0*thA), -ICircRefMax, ICircRefMax);
iCircRefB = limit_scalar(KphaseEnergy*(ePhB - ePh0) + KulEnergy2w*(vBPavg - vBLavg)*sin(2.0*thB), -ICircRefMax, ICircRefMax);
iCircRefC = limit_scalar(KphaseEnergy*(ePhC - ePh0) + KulEnergy2w*(vCPavg - vCLavg)*sin(2.0*thC), -ICircRefMax, ICircRefMax);
[vCircA,vCircB,vCircC,circFilterTime,circFilterState] = circ_pr_2w( ...
    tAbs,theta,iCircA,iCircB,iCircC,iCircRefA,iCircRefB,iCircRefC, ...
    Kcirc,KcircR2,VhalfRef);

vUlA = upper_lower_dc_bias(vAPavg,vALavg,KulEnergyDc,VhalfRef);
vUlB = upper_lower_dc_bias(vBPavg,vBLavg,KulEnergyDc,VhalfRef);
vUlC = upper_lower_dc_bias(vCPavg,vCLavg,KulEnergyDc,VhalfRef);

vBalAP = arm_mean_bias(vaP,iAP,VcapNom,KarmBal,VhalfRef);
vBalAL = arm_mean_bias(vaL,iAL,VcapNom,KarmBal,VhalfRef);
vBalBP = arm_mean_bias(vbP,iBP,VcapNom,KarmBal,VhalfRef);
vBalBL = arm_mean_bias(vbL,iBL,VcapNom,KarmBal,VhalfRef);
vBalCP = arm_mean_bias(vcP,iCP,VcapNom,KarmBal,VhalfRef);
vBalCL = arm_mean_bias(vcL,iCL,VcapNom,KarmBal,VhalfRef);

vArmRefAP = VhalfRef - vAcmd + vCircA + vUlA + vBalAP;
vArmRefAL = VhalfRef + vAcmd + vCircA - vUlA + vBalAL;
vArmRefBP = VhalfRef - vBcmd + vCircB + vUlB + vBalBP;
vArmRefBL = VhalfRef + vBcmd + vCircB - vUlB + vBalBL;
vArmRefCP = VhalfRef - vCcmd + vCircC + vUlC + vBalCP;
vArmRefCL = VhalfRef + vCcmd + vCircC - vUlC + vBalCL;
[sAP,nAP] = arm_nlm_states(vArmRefAP,vaP,iAP,Nmmc,VcapNom);
[sAL,nAL] = arm_nlm_states(vArmRefAL,vaL,iAL,Nmmc,VcapNom);
[sBP,nBP] = arm_nlm_states(vArmRefBP,vbP,iBP,Nmmc,VcapNom);
[sBL,nBL] = arm_nlm_states(vArmRefBL,vbL,iBL,Nmmc,VcapNom);
[sCP,nCP] = arm_nlm_states(vArmRefCP,vcP,iCP,Nmmc,VcapNom);
[sCL,nCL] = arm_nlm_states(vArmRefCL,vcL,iCL,Nmmc,VcapNom);

[PWMAP1,PWMAP2,PWMAP3,PWMAP4] = fbsm_gates(sAP);
[PWMAL1,PWMAL2,PWMAL3,PWMAL4] = fbsm_gates(sAL);
[PWMBP1,PWMBP2,PWMBP3,PWMBP4] = fbsm_gates(sBP);
[PWMBL1,PWMBL2,PWMBL3,PWMBL4] = fbsm_gates(sBL);
[PWMCP1,PWMCP2,PWMCP3,PWMCP4] = fbsm_gates(sCP);
[PWMCL1,PWMCL2,PWMCL3,PWMCL4] = fbsm_gates(sCL);

pLvFastDamp = 0.0;
lvFastSat = 0.0;
pDabVoltagePred = VlvRef;
pDabCostMean = 0.0;
pDabShortPreview = 0.0;
pDabBaseLoad = pLoadMeasured;
[DABPWM1,DABPWM2,DABPWM3,DABPWM4,pDabTotalRef,pDabModel,phiMin,phiMaxNow,phiSatRatio,pCmdSatRatio,dabEnabled,pDabVoltagePred,pDabCostMean, ...
    phiHoldDbg,dabControlTime,lvFilterState,lvFilterTime] = ...
    dab_lv_voltage_fcs_mpc(tAbs,vpri,vlv,ILoad,DabStartTime,DabRampTime, ...
    fsDab,LdabEq,nPriSec,VlvRef,PdabMaxTotal,KpriBal,PpriBalLimit,phiMax, ...
    DAB_PHASE_SIGN,DAB_SECONDARY_SHIFT,DAB_PHI_BIAS,FF_VoltageMpcWeightV, ...
    FF_VoltageMpcWeightP,FF_VoltageMpcWeightPhi,FF_VoltageMpcStep, ...
    FF_LvCapEstimate,TsCtrl);
dabModeMarker = 5.0;

% Defensive fallback: if any upstream measurement is unusable, keep MMC bypassed
% and DAB off instead of emitting variable-size or NaN gate vectors.
if ~(isfinite(vdcEst) && isfinite(vcapAvg))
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
DBG(13) = mean_abs(vpri,VhalfRef/double(Ndab));
DBG(14) = mean_abs(vlv,800.0);
DBG(15) = real(ILoad);
DBG(16) = vdcCapEst;
DBG(17) = vdcCtrlMeas;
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
DBG(41) = pDabPhysicalRaw;
DBG(42) = -pDabPhysicalRaw;
DBG(43) = vdcLMean;
DBG(44) = idcLMean;
DBG(45) = 0.0; % no LVdc PI/fast-damping power path
DBG(46) = 0.0;
DBG(47) = 0.0;
DBG(48) = Circ100HzOptimizationEnable;
DBG(49) = KulEnergy2w;
DBG(50) = FF_MmcExecutionHorizon;
DBG(51) = FF_EnableMmcLongPreview;
DBG(52) = 0.0; % task prediction is applied only to the MMC
DBG(53) = pTaskNow;
DBG(54) = pTaskLong;
DBG(55) = pTaskShort;
DBG(56) = pMmcPreview;
DBG(57) = VdcRefTask;
DBG(58) = pDabShortPreview;
DBG(59) = pDabVoltagePred;
DBG(60) = pDabCostMean;
DBG(61) = pDabBaseLoad;
DBG(62) = VlvRef - mean_abs(vlv,VlvRef);
DBG(63) = dabModeMarker;
DBG(64) = FF_MmcPowerPathGain;
DBG(65) = pTaskDeltaMmc;
DBG(66) = pGridMpcCost;
DBG(67) = pTaskEnergyMmc;
DBG(68) = vdcRefTaskShift;
DBG(69) = pGridVdcCtrl;
DBG(70) = pGridPredicted;
DBG(71) = FF_MvdcBufferCap;
DBG(72) = pGridMeasuredRaw;
DBG(73) = iCircA;
DBG(74) = iCircB;
DBG(75) = iCircC;
DBG(76) = eMmcPreviewTarget - eMmcPredicted;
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
DBG(87) = pGridPseudoRaw;
DBG(88) = pGridTrue;
DBG(89) = qGridTrue;
DBG(90) = pGridClarke;
DBG(91) = vllRmsEst;
DBG(92) = vphaseRmsEst;
DBG(93) = ilineRmsEst;
DBG(94) = pfEst;
DBG(95) = vllClosure;
DBG(96) = acVoltageMode;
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
end

function y = dot_vec(a,b,n)
av = vec_fixed(a,n,0.0);
bv = vec_fixed(b,n,0.0);
y = 0.0;
for k = 1:n
    y = y + av(k)*bv(k);
end
end

function [g1,g2,g3,g4,pTotal,pModel,phiMin,phiMaxNow,phiSatRatio,pCmdSatRatio,enabled,vPredBest,costBest,phiHoldDbg,tControlLastDbg,lvFilterState,lvFilterTime] = dab_lv_voltage_fcs_mpc(t,vpri,vlv,ILoad,tStart,tRamp,fs,Lsigma,nps,VlvRef,PmaxTotal,Kbal,pBalLim,phiLim,phaseSign,secondaryShift,phiBias,wV,wP,wPhi,dphiBase,lvCapEstimate,Ts)
% Direct finite-control-set MPC. Measured load is a disturbance in the
% capacitor-energy prediction; it is not added to a PI power command.
persistent phiHold tControlLast
N = numel(vpri);
if isempty(phiHold)
    phiHold = zeros(1,24);
    tControlLast = t - Ts;
elseif t < 1.0e-12 || t < tControlLast
    phiHold = zeros(1,24);
    tControlLast = t - Ts;
end
g1 = zeros(1,N); g2 = zeros(1,N); g3 = zeros(1,N); g4 = zeros(1,N);
pTotal = 0.0; pModel = 0.0; phiMin = 0.0; phiMaxNow = 0.0;
phiSatRatio = 0.0; pCmdSatRatio = 0.0; enabled = 0.0;
vPredBest = VlvRef; costBest = 0.0;
phiHoldDbg = phiHold;
tControlLastDbg = tControlLast;
lvFilterState = mean_abs(vlv,VlvRef);
lvFilterTime = t;

pwmStage = smooth01((t - tStart)/max(tRamp,1.0e-6));
if pwmStage <= 0.0
    phiHold = zeros(1,24);
    tControlLast = t;
    phiHoldDbg = phiHold;
    tControlLastDbg = tControlLast;
    return;
end
enabled = 1.0;
vp = vec_fixed(vpri,N,833.0);
vLvRaw = mean_abs(vlv,VlvRef);
[vLv,lvFilterState,lvFilterTime] = lvdc_control_voltage(t,vLvRaw);
pLoad = max(real(ILoad),0.0)*max(vLv,10.0);
phiStageLim = max(abs(phiLim)*pwmStage,0.0);
dphi = limit_scalar(abs(dphiBase),2.0e-4,1.0e-3);

if t + 1.0e-12 >= tControlLast + 0.99*Ts
    vAvg = mean_abs(vp,833.0);
    pBal = zeros(1,N);
    for j = 1:N
        pBal(j) = limit_scalar(Kbal*(abs(vp(j)) - vAvg),-pBalLim,pBalLim);
    end
    pBal = pBal - mean(pBal);

    phiBest = zeros(1,24);
    pBest = 0.0;
    [costBest,vPredBest] = dab_lv_energy_candidate_cost(0.0,pLoad,vLv,VlvRef,0.0,phiLim,PmaxTotal,lvCapEstimate,Ts,wV,wP,wPhi);
    firstCandidate = true;
    for q = -3:3
        phiCand = zeros(1,24);
        pCand = 0.0;
        for j = 1:N
            phiBal = dab_phi_from_power_sps(pBal(j),vp(j),vLv,nps,Lsigma,fs,phiLim);
            % Bidirectional candidates let the DAB return startup excess
            % energy to the MVDC side instead of waiting for passive decay.
            phiCand(j) = limit_scalar(phiHold(j) + double(q)*dphi + phiBal, ...
                -phiStageLim,phiStageLim);
            pCand = pCand + dab_power_sps(phiCand(j),vp(j),vLv,nps,Lsigma,fs);
        end
        [costCand,vPredCand] = dab_lv_energy_candidate_cost(pCand,pLoad,vLv,VlvRef,double(q)*dphi,phiLim,PmaxTotal,lvCapEstimate,Ts,wV,wP,wPhi);
        if firstCandidate || costCand < costBest
            firstCandidate = false;
            costBest = costCand;
            vPredBest = vPredCand;
            pBest = pCand;
            phiBest = phiCand;
        end
    end
    phiHold = phiBest;
    pModel = pBest;
    tControlLast = t;
else
    for j = 1:N
        pModel = pModel + dab_power_sps(phiHold(j),vp(j),vLv,nps,Lsigma,fs);
    end
    [costBest,vPredBest] = dab_lv_energy_candidate_cost(pModel,pLoad,vLv,VlvRef,0.0,phiLim,PmaxTotal,lvCapEstimate,Ts,wV,wP,wPhi);
end

phi = zeros(1,N);
phiSatCount = 0.0;
for j = 1:N
    phi(j) = phiBias + phaseSign*phiHold(j);
    if phiStageLim > 1.0e-9 && abs(phiHold(j)) > 0.98*phiStageLim
        phiSatCount = phiSatCount + 1.0;
    end
end
pTotal = pModel;
phiMin = min(phi);
phiMaxNow = max(phi);
phiSatRatio = phiSatCount/double(N);
phiHoldDbg = phiHold;
tControlLastDbg = tControlLast;
if pModel > PmaxTotal*pwmStage + 1.0
    pCmdSatRatio = 1.0;
end
[g1,g2,g3,g4] = dab_sps_gates(t,N,fs,phi,secondaryShift);
end

function [cost,vPred] = dab_lv_energy_candidate_cost(pPred,pLoad,Vlv,VlvRef,dphi,phiLim,PmaxTotal,lvCapEstimate,Ts,wV,wP,wPhi)
ceq = max(abs(lvCapEstimate),1.0e-6);
eNow = 0.5*ceq*max(abs(Vlv),10.0)^2;
predictionSteps = 1.0;
ePred = max(eNow + predictionSteps*Ts*(pPred - pLoad),0.0);
vPred = sqrt(2.0*ePred/ceq);
vErr = (vPred - VlvRef)/max(0.005*abs(VlvRef),1.0);
pMismatch = (pPred - pLoad)/max(abs(PmaxTotal),1.0);
phiMove = dphi/max(3.0e-3,1.0e-6);
pOver = max((pPred - PmaxTotal)/max(abs(PmaxTotal),1.0),0.0);
cost = max(wV,0.0)*vErr*vErr + max(wP,0.0)*pMismatch*pMismatch + ...
    max(wPhi,0.0)*phiMove*phiMove + 100.0*pOver*pOver;
end

function [y,xState,tState] = lvdc_control_voltage(t,x)
persistent xFilt tLast
if isempty(xFilt) || t < 1.0e-12
    xFilt = x;
    tLast = t;
end
dt = t - tLast;
if ~(dt > 0.0 && dt < 5.0e-3)
    dt = 50.0e-6;
end
alpha = limit_scalar(dt/(1.00e-3 + dt),0.0,1.0);
xFilt = xFilt + alpha*(x - xFilt);
y = xFilt;
tLast = t;
xState = xFilt;
tState = tLast;
end

function [g1,g2,g3,g4] = dab_sps_gates(t,N,fs,phi,secondaryShift)
g1 = zeros(1,N); g2 = zeros(1,N); g3 = zeros(1,N); g4 = zeros(1,N);
for j = 1:N
    x = t*fs + (double(j) - 1.0)/double(N);
    dphi = phi(j)/(2.0*pi);
    g1(j) = sq01(x);
    g2(j) = sq01(x - 0.5);
    g3(j) = sq01(x - dphi + secondaryShift);
    g4(j) = sq01(x - dphi - 0.5 + secondaryShift);
end
end

function y = sq01(x)
r = x - floor(x);
if r < 0.5
    y = 1.0;
else
    y = 0.0;
end
end

function pmax = dab_power_limit_sps(Vpri,Vlv,nps,Lsigma,fs,phiLim)
Vp = max(abs(Vpri),10.0);
Vs = max(abs(nps*Vlv),10.0);
A = Vp*Vs/(2.0*fs*Lsigma);
d = min(abs(phiLim)/pi,0.499);
pmax = A*d*(1.0-d);
end

function phi = dab_phi_from_power_sps(Pcmd,Vpri,Vlv,nps,Lsigma,fs,phiLim)
Vp = max(abs(Vpri),10.0);
Vs = max(abs(nps*Vlv),10.0);
A = Vp*Vs/(2.0*fs*Lsigma);
if A < 1.0
    phi = 0.0;
    return;
end
dmax = min(abs(phiLim)/pi,0.499);
pmax = A*dmax*(1.0-dmax);
p = limit_scalar(Pcmd,-pmax,pmax);
y = min(abs(p)/A,0.249999);
d = 0.5*(1.0 - sqrt(max(1.0 - 4.0*y,0.0)));
phi = sign(p)*pi*d;
phi = limit_scalar(phi,-abs(phiLim),abs(phiLim));
end

function p = dab_power_sps(phi,Vpri,Vlv,nps,Lsigma,fs)
Vp = max(abs(Vpri),10.0);
Vs = max(abs(nps*Vlv),10.0);
A = Vp*Vs/(2.0*fs*Lsigma);
d = min(abs(phi)/pi,0.499);
p = sign(phi)*A*d*(1.0-d);
end

function p = ff_task_power(t,p0,p1,tStart,tRamp,tStep,tWidth,pStep)
ramp = smooth01((t - tStart)/max(tRamp,1.0e-6));
p = p0 + (p1 - p0)*ramp;
stepEdge = 2.0e-3;
stepEnd = tStep + max(tWidth,0.0);
if t >= tStep && t <= stepEnd
    p = p + pStep*smooth01((t - tStep)/stepEdge);
elseif t > stepEnd && t < stepEnd + stepEdge
    p = p + pStep*(1.0 - smooth01((t - stepEnd)/stepEdge));
end
p = max(p,0.0);
end

function e = future_task_energy_delta(t,H,pNow,p0,p1,tStart,tRamp,tStep,tWidth,pStep)
Huse = limit_scalar(H,1.0e-3,0.50);
M = 12;
dt = Huse/double(M);
e = 0.0;
pPrev = max(ff_task_power(t,p0,p1,tStart,tRamp,tStep,tWidth,pStep) - pNow,0.0);
for k = 1:M
    pNext = max(ff_task_power(t + double(k)*dt,p0,p1,tStart,tRamp,tStep,tWidth,pStep) - pNow,0.0);
    e = e + 0.5*(pPrev + pNext)*dt;
    pPrev = pNext;
end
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

function [pBest,pGridEndBest,ePredBest,costBest,pHoldDbg,pGridFiltDbg,tControlLastDbg,tFilterLastDbg] = mmc_task_energy_fcs_mpc(t,Vdc,pGridMeasured,pLoadMeasured,eFbsmDeviation,eReserveRef,Cbuf,Vbase,Pmax,Ts,executionHorizon,powerPathGain)
% Supervisory finite-candidate MPC for combined MVDC and FBSM energy.
% The task preview enters only through eReserveRef; there is no voltage PI.
persistent pHold pGridFilt tControlLast tFilterLast
supervisoryTs = 1.0e-3;
if isempty(pHold)
    pHold = 0.0;
    pGridFilt = pGridMeasured;
    tControlLast = t - supervisoryTs;
    tFilterLast = t;
elseif t < 1.0e-12 || t < tFilterLast
    pHold = 0.0;
    pGridFilt = pGridMeasured;
    tControlLast = t - supervisoryTs;
    tFilterLast = t;
end

dt = t - tFilterLast;
if ~(dt > 0.0 && dt < 5.0e-3)
    dt = Ts;
end
alpha = limit_scalar(dt/(5.0e-3 + dt),0.0,1.0);
pGridFilt = pGridFilt + alpha*(pGridMeasured - pGridFilt);
tFilterLast = t;

cUse = max(abs(Cbuf),1.0e-6);
hUse = limit_scalar(executionHorizon,5.0e-3,80.0e-3);
gPath = limit_scalar(powerPathGain,0.50,1.20);
eMvdcNow = 0.5*cUse*(Vdc*Vdc - Vbase*Vbase);
eTotalNow = eMvdcNow + eFbsmDeviation;
eTarget = limit_scalar(eReserveRef,0.0,60.0e3);
pLoad = limit_scalar(max(pLoadMeasured,0.0),0.0,Pmax);
tauGrid = 37.0e-3;
decay = exp(-hUse/tauGrid);
responseIntegral = tauGrid*(1.0 - decay);
dP = max(0.01*Pmax,50.0e3);

pBest = pHold;
[costBest,pGridEndBest,ePredBest] = mmc_energy_candidate_cost( ...
    pBest,pHold,pGridFilt,pLoad,eMvdcNow,eTotalNow,eTarget,cUse,Vbase,Pmax,hUse,dP, ...
    decay,responseIntegral,gPath);
if t + 1.0e-12 >= tControlLast + 0.99*supervisoryTs
    for q = -6:6
        pCand = limit_scalar(pHold + double(q)*dP,-0.25*Pmax,Pmax);
        [costCand,pGridEndCand,ePredCand] = mmc_energy_candidate_cost( ...
            pCand,pHold,pGridFilt,pLoad,eMvdcNow,eTotalNow,eTarget,cUse,Vbase,Pmax,hUse,dP, ...
            decay,responseIntegral,gPath);
        if costCand < costBest
            costBest = costCand;
            pBest = pCand;
            pGridEndBest = pGridEndCand;
            ePredBest = ePredCand;
        end
    end
    pHold = pBest;
    tControlLast = t;
else
    pBest = pHold;
    [costBest,pGridEndBest,ePredBest] = mmc_energy_candidate_cost( ...
        pBest,pHold,pGridFilt,pLoad,eMvdcNow,eTotalNow,eTarget,cUse,Vbase,Pmax,hUse,dP, ...
        decay,responseIntegral,gPath);
end

startupRamp = limit_scalar(t/0.010,0.0,1.0);
pBest = startupRamp*limit_scalar(pBest,-0.25*Pmax,Pmax);
pHoldDbg = pHold;
pGridFiltDbg = pGridFilt;
tControlLastDbg = tControlLast;
tFilterLastDbg = tFilterLast;
end

function [cost,pGridEnd,ePred] = mmc_energy_candidate_cost(pCand,pPrevious,pGridNow,pLoad,eMvdcNow,eTotalNow,eTarget,Cbuf,Vbase,Pmax,H,dP,decay,responseIntegral,powerPathGain)
pGridTarget = powerPathGain*pCand;
pGridEnd = pGridTarget + (pGridNow - pGridTarget)*decay;
eGrid = pGridTarget*H + (pGridNow - pGridTarget)*responseIntegral;
energyDelta = eGrid - pLoad*H;
ePred = eTotalNow + energyDelta;
eMvdcPred = eMvdcNow + 0.80*energyDelta;
vPred = sqrt(max(Vbase*Vbase + 2.0*eMvdcPred/Cbuf,0.0));
eErr = (ePred - eTarget)/40.0e3;
pTrack = (pGridEnd - pLoad)/max(Pmax,1.0);
pMove = (pCand - pPrevious)/max(6.0*dP,1.0);
vOver = max((vPred - 20800.0)/500.0,0.0);
vUnder = max((18800.0 - vPred)/500.0,0.0);
cost = eErr*eErr + 0.20*pTrack*pTrack + 0.25*pMove*pMove + ...
    25.0*(vOver*vOver + vUnder*vUnder);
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
if ~(dt > 0.0 && dt < 5.0e-3)
    dt = 50.0e-6;
end
alpha = limit_scalar(dt/(20.0e-3 + dt),0.0,1.0);
vllSqFilt = vllSqFilt + alpha*(vllSq - vllSqFilt);
vphaseSqFilt = vphaseSqFilt + alpha*(vphaseSq - vphaseSqFilt);
ilineSqFilt = ilineSqFilt + alpha*(ilineSq - ilineSqFilt);
pFilt = pFilt + alpha*(p - pFilt);
qFilt = qFilt + alpha*(q - qFilt);
vllRms = sqrt(max(vllSqFilt,0.0));
vphaseRms = sqrt(max(vphaseSqFilt,0.0));
ilineRms = sqrt(max(ilineSqFilt,0.0));
pf = pFilt/max(sqrt(pFilt*pFilt + qFilt*qFilt),1.0);
tLast = t;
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

function [ia,ib,ic] = current_ref_abc(ea,eb,ec,pref,imax)
den = ea*ea + eb*eb + ec*ec;
if den < 10.0
    ia = 0.0; ib = 0.0; ic = 0.0;
else
    k = pref/den;
    ia = k*ea;
    ib = k*eb;
    ic = k*ec;
end
ia = limit_scalar(ia,-imax,imax);
ib = limit_scalar(ib,-imax,imax);
ic = limit_scalar(ic,-imax,imax);
z = (ia + ib + ic)/3.0;
ia = ia - z;
ib = ib - z;
ic = ic - z;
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

function [va,vb,vc] = current_loop_voltage_stage3(ea,eb,ec,ia,ib,ic,iaRef,ibRef,icRef,L,R,Ts,vlim,mode,Lscale,stepPu)
% Hybrid predictive frame from the robust DMPC paper:
% only the grid-current target is switched to predictive selection here;
% circulating-current PR and capacitor sorting remain unchanged.
if mode < 0.5
    [va,vb,vc] = current_loop_voltage(ea,eb,ec,ia,ib,ic,iaRef,ibRef,icRef,L,R,Ts,vlim);
    return;
end

Luse = limit_scalar(L*Lscale,0.5*L,2.5*L);
step = limit_scalar(stepPu*vlim,0.04*vlim,0.30*vlim);
[vBaseA,vBaseB,vBaseC] = current_loop_voltage(ea,eb,ec,ia,ib,ic,iaRef,ibRef,icRef,Luse,R,Ts,vlim);
va = robust_predictive_phase_voltage(ea,ia,iaRef,vBaseA,Luse,R,Ts,vlim,step);
vb = robust_predictive_phase_voltage(eb,ib,ibRef,vBaseB,Luse,R,Ts,vlim,step);
vc = robust_predictive_phase_voltage(ec,ic,icRef,vBaseC,Luse,R,Ts,vlim,step);
z = (va + vb + vc)/3.0;
va = limit_scalar(va - z, -0.92*vlim, 0.92*vlim);
vb = limit_scalar(vb - z, -0.92*vlim, 0.92*vlim);
vc = limit_scalar(vc - z, -0.92*vlim, 0.92*vlim);
end

function vBest = robust_predictive_phase_voltage(e,i,iRef,vBase,L,R,Ts,vlim,step)
vBest = limit_scalar(vBase,-0.92*vlim,0.92*vlim);
bestCost = robust_predictive_current_cost(e,i,iRef,vBest,L,R,Ts);
for q = -3:3
    vcand = limit_scalar(vBase + double(q)*step,-0.92*vlim,0.92*vlim);
    c = robust_predictive_current_cost(e,i,iRef,vcand,L,R,Ts);
    if c < bestCost
        bestCost = c;
        vBest = vcand;
    end
end
end

function c = robust_predictive_current_cost(e,i,iRef,v,L,R,Ts)
% AC-side model used by the validated controller:
%   L di/dt = e - v - R i.
% A minimax cost over nearby inductance values gives a small robustness
% margin before the virtual-flux inductance estimator is connected.
c = 0.0;
for m = 1:3
    if m == 1
        Ltest = 0.7*L;
    elseif m == 2
        Ltest = L;
    else
        Ltest = 1.3*L;
    end
    ip = i + (Ts/max(Ltest,1.0e-6))*(e - v - R*i);
    err = ip - iRef;
    c = max(c,err*err);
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

function [vA,vB,vC,tState,stateDbg] = circ_pr_2w(t,theta,iA,iB,iC,iAref,iBref,iCref,Kp,Kr,Vhalf)
persistent tLast xAc xAs xBc xBs xCc xCs
if isempty(tLast) || t < 1e-12
    tLast = t;
    xAc = 0.0; xAs = 0.0;
    xBc = 0.0; xBs = 0.0;
    xCc = 0.0; xCs = 0.0;
end
dt = t - tLast;
if ~(dt > 0.0 && dt < 5.0e-3)
    dt = 50e-6;
end
c2 = cos(2.0*theta);
s2 = sin(2.0*theta);
eA = iA - iAref;
eB = iB - iBref;
eC = iC - iCref;
xAc = limit_scalar(xAc + eA*c2*dt, -25.0, 25.0);
xAs = limit_scalar(xAs + eA*s2*dt, -25.0, 25.0);
xBc = limit_scalar(xBc + eB*c2*dt, -25.0, 25.0);
xBs = limit_scalar(xBs + eB*s2*dt, -25.0, 25.0);
xCc = limit_scalar(xCc + eC*c2*dt, -25.0, 25.0);
xCs = limit_scalar(xCs + eC*s2*dt, -25.0, 25.0);
vA = limit_scalar(Kp*eA + Kr*(xAc*c2 + xAs*s2), -0.35*Vhalf, 0.35*Vhalf);
vB = limit_scalar(Kp*eB + Kr*(xBc*c2 + xBs*s2), -0.35*Vhalf, 0.35*Vhalf);
vC = limit_scalar(Kp*eC + Kr*(xCc*c2 + xCs*s2), -0.35*Vhalf, 0.35*Vhalf);
tLast = t;
tState = tLast;
stateDbg = [xAc xAs xBc xBs xCc xCs];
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
