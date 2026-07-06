function [PWMAP1,PWMAP2,PWMAP3,PWMAP4,PWMAL1,PWMAL2,PWMAL3,PWMAL4,PWMBP1,PWMBP2,PWMBP3,PWMBP4,PWMBL1,PWMBL2,PWMBL3,PWMBL4,DABPWM1,DABPWM2,DABPWM3,DABPWM4,PWMCP1,PWMCP2,PWMCP3,PWMCP4,PWMCL1,PWMCL2,PWMCL3,PWMCL4,DBG] = f(t,iAP,iAL,iBP,iBL,iCP,iCL,VaP,VaL,VbP,VbL,VcP,VcL,Vpri,Vdc,ILoad,Vabc,Iabc,VdcL,IdcL, V001_DabRampTime, V001_MmcPmax, V001_MmcLoadFf, V001_KphaseEnergy, V001_KulEnergy2w, V001_KulDc, V001_ICircRefMax, V001_KarmBal, V001_fsDab, V001_KpLv, V001_KiLv, V001_DAB_PHASE_SIGN, V001_DAB_SECONDARY_SHIFT, V001_DAB_PHI_BIAS, V001_MmcInnerMode, V001_MpcLeqScale, V001_MpcCandidateStepPu, V001_DabControlMode, V001_TimeOffset, V001_LvdcFastDampingEnable, V001_KlvFastDamping, V001_LvdcFastDampingLimitPu, V001_Circ100HzOptimizationEnable, FF_EnableMmcLongPreview, FF_EnableDabShortPreview, FF_LongPreviewHorizon, FF_ShortPreviewDelay, FF_MmcPreviewGain, FF_MmcPreviewPowerLimitPu, FF_DabShortPreviewGain, FF_DabShortPreviewLimitPu, FF_TaskP0, FF_TaskP1, FF_TaskStart, FF_TaskRamp, FF_TaskStepTime, FF_TaskStepWidth, FF_TaskStepPower, FF_VoltageMpcWeightV, FF_VoltageMpcWeightP, FF_VoltageMpcWeightPhi, FF_VoltageMpcStep, FF_LvCapEstimate)
% v001 startup controller for full three-phase FBSM-MMC with staged ISOP-DAB.
% Stage 1 intent:
%   - Keep all 24 DAB modules gated off.
%   - Use a conservative 50 Hz grid-following MMC NLM controller.
%   - Make every controller port dimension explicit before higher-level control work.

Nmmc = 22;
Ndab = 24;

VdcRef = 20000.0;
VhalfRef = 0.5*VdcRef;
VcapNom = 1097.0; % actual FBSM capacitor initial voltage V0 in this model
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
KmmcLoadFf = V001_MmcLoadFf;
KpVdc = 1200.0;
KiVdc = 15000.0;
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
PdabMaxTotal = 2.6e6;
KpLv = V001_KpLv;
KiLv = V001_KiLv;
LvdcFastDampingEnable = V001_LvdcFastDampingEnable;
KlvFastDamping = V001_KlvFastDamping;
LvdcFastDampingLimit = abs(V001_LvdcFastDampingLimitPu)*PdabMaxTotal;
KpriBal = 0.0;
PpriBalLimit = 0.45*(PloadNom/double(Ndab));
phiMax = 0.30*pi;
DAB_PHASE_SIGN = V001_DAB_PHASE_SIGN;
DAB_SECONDARY_SHIFT = V001_DAB_SECONDARY_SHIFT;
DAB_PHI_BIAS = V001_DAB_PHI_BIAS;
DabControlMode = V001_DabControlMode; % 0: accepted SPS, 1: phi-candidate MPC

pwmZero22 = zeros(1,Nmmc);
DABPWM1 = zeros(1,Ndab);
DABPWM2 = zeros(1,Ndab);
DABPWM3 = zeros(1,Ndab);
DABPWM4 = zeros(1,Ndab);
DBG = zeros(80,1);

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
vdcCapA = 0.5*(sum_abs(vaP) + sum_abs(vaL));
vdcCapB = 0.5*(sum_abs(vbP) + sum_abs(vbL));
vdcCapC = 0.5*(sum_abs(vcP) + sum_abs(vcL));
vdcCapEst = max((vdcCapA + vdcCapB + vdcCapC)/3.0, 1000.0);
vdcEst = max(sum_abs(vpri), 1000.0);
vdcCtrlMeas = max(vdcEst + KFbsmEnergyToVdc*(vcapAvg - VcapNom), 1000.0);

theta = Wgrid*tAbs;
[ea,eb,ec] = grid_abc(theta,VacPk);
vabcMeas = vec_fixed(Vabc,3,0.0);
iabcMeas = vec_fixed(Iabc,3,0.0);
pDabPhysicalRaw = dot_vec(VdcL,IdcL,Ndab);
vdcLMean = mean_abs(VdcL,0.0);
idcLMean = mean_abs(IdcL,0.0);
if max_abs(vabcMeas) > 100.0
    ea = vabcMeas(1);
    eb = vabcMeas(2);
    ec = vabcMeas(3);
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

pGridVdcCtrl = vdc_power_command(tAbs,VdcRef,vdcCtrlMeas,KpVdc,KiVdc,Pmax,TsCtrl);
pLoadMeasured = max(real(ILoad),0.0)*mean_abs(vlv,800.0);
pTaskNow = ff_task_power(tAbs,FF_TaskP0,FF_TaskP1,FF_TaskStart,FF_TaskRamp,FF_TaskStepTime,FF_TaskStepWidth,FF_TaskStepPower);
pTaskLong = ff_task_power(tAbs + FF_LongPreviewHorizon,FF_TaskP0,FF_TaskP1,FF_TaskStart,FF_TaskRamp,FF_TaskStepTime,FF_TaskStepWidth,FF_TaskStepPower);
pTaskShort = ff_task_power(tAbs + FF_ShortPreviewDelay,FF_TaskP0,FF_TaskP1,FF_TaskStart,FF_TaskRamp,FF_TaskStepTime,FF_TaskStepWidth,FF_TaskStepPower);
pMmcPreview = FF_EnableMmcLongPreview*FF_MmcPreviewGain*(pTaskLong - pTaskNow);
pMmcPreview = limit_scalar(pMmcPreview,-abs(FF_MmcPreviewPowerLimitPu)*Pmax,abs(FF_MmcPreviewPowerLimitPu)*Pmax);
pGridLoadFf = KmmcLoadFf*pLoadMeasured;
pGridToMmc = limit_scalar(pGridVdcCtrl + pGridLoadFf + pMmcPreview, -Pmax, Pmax);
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
[vCircA,vCircB,vCircC] = circ_pr_2w(tAbs,theta,iCircA,iCircB,iCircC,iCircRefA,iCircRefB,iCircRefC,Kcirc,KcircR2,VhalfRef);

vUlA = upper_lower_dc_bias(vAPavg,vALavg,KulEnergyDc,VhalfRef);
vUlB = upper_lower_dc_bias(vBPavg,vBLavg,KulEnergyDc,VhalfRef);
vUlC = upper_lower_dc_bias(vCPavg,vCLavg,KulEnergyDc,VhalfRef);

vBalAP = arm_mean_bias(vaP,iAP,VcapNom,KarmBal,VhalfRef);
vBalAL = arm_mean_bias(vaL,iAL,VcapNom,KarmBal,VhalfRef);
vBalBP = arm_mean_bias(vbP,iBP,VcapNom,KarmBal,VhalfRef);
vBalBL = arm_mean_bias(vbL,iBL,VcapNom,KarmBal,VhalfRef);
vBalCP = arm_mean_bias(vcP,iCP,VcapNom,KarmBal,VhalfRef);
vBalCL = arm_mean_bias(vcL,iCL,VcapNom,KarmBal,VhalfRef);

[sAP,nAP] = arm_nlm_states(VhalfRef - vAcmd + vCircA + vUlA + vBalAP, vaP, iAP, Nmmc, VcapNom);
[sAL,nAL] = arm_nlm_states(VhalfRef + vAcmd + vCircA - vUlA + vBalAL, vaL, iAL, Nmmc, VcapNom);
[sBP,nBP] = arm_nlm_states(VhalfRef - vBcmd + vCircB + vUlB + vBalBP, vbP, iBP, Nmmc, VcapNom);
[sBL,nBL] = arm_nlm_states(VhalfRef + vBcmd + vCircB - vUlB + vBalBL, vbL, iBL, Nmmc, VcapNom);
[sCP,nCP] = arm_nlm_states(VhalfRef - vCcmd + vCircC + vUlC + vBalCP, vcP, iCP, Nmmc, VcapNom);
[sCL,nCL] = arm_nlm_states(VhalfRef + vCcmd + vCircC - vUlC + vBalCL, vcL, iCL, Nmmc, VcapNom);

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
dabModeMarker = 0.0;
if DabControlMode >= 0.5
    [DABPWM1,DABPWM2,DABPWM3,DABPWM4,pDabTotalRef,pDabModel,phiMin,phiMaxNow,phiSatRatio,pCmdSatRatio,dabEnabled,pLvFastDamp,lvFastSat,pDabVoltagePred,pDabCostMean,pDabShortPreview,pDabBaseLoad] = ...
        dab_stage3_voltage_mpc(tAbs,vpri,vlv,ILoad,DabStartTime,DabRampTime,fsDab,LdabEq,nPriSec,VlvRef,PdabMaxTotal,KpriBal,PpriBalLimit,phiMax,DAB_PHASE_SIGN,DAB_SECONDARY_SHIFT,DAB_PHI_BIAS, ...
        FF_EnableDabShortPreview,FF_ShortPreviewDelay,FF_DabShortPreviewGain,FF_DabShortPreviewLimitPu,FF_TaskP0,FF_TaskP1,FF_TaskStart,FF_TaskRamp,FF_TaskStepTime,FF_TaskStepWidth,FF_TaskStepPower, ...
        FF_VoltageMpcWeightV,FF_VoltageMpcWeightP,FF_VoltageMpcWeightPhi,FF_VoltageMpcStep,FF_LvCapEstimate,TsCtrl);
    dabModeMarker = 3.0;
else
    [DABPWM1,DABPWM2,DABPWM3,DABPWM4,pDabTotalRef,pDabModel,phiMin,phiMaxNow,phiSatRatio,pCmdSatRatio,dabEnabled,pLvFastDamp,lvFastSat] = ...
        dab_stage2_sps(tAbs,vpri,vlv,ILoad,DabStartTime,DabRampTime,fsDab,LdabEq,nPriSec,VlvRef,PdabMaxTotal,KpLv,KiLv,KpriBal,PpriBalLimit,phiMax,DAB_PHASE_SIGN,DAB_SECONDARY_SHIFT,DAB_PHI_BIAS,LvdcFastDampingEnable,KlvFastDamping,LvdcFastDampingLimit);
    dabModeMarker = 2.0;
end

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
DBG(20) = 1.0; % v001 controller marker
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
DBG(45) = pLvFastDamp;
DBG(46) = lvFastSat;
DBG(47) = LvdcFastDampingEnable;
DBG(48) = Circ100HzOptimizationEnable;
DBG(49) = KulEnergy2w;
DBG(50) = KlvFastDamping;
DBG(51) = FF_EnableMmcLongPreview;
DBG(52) = FF_EnableDabShortPreview;
DBG(53) = pTaskNow;
DBG(54) = pTaskLong;
DBG(55) = pTaskShort;
DBG(56) = pMmcPreview;
DBG(57) = VdcRef;
DBG(58) = pDabShortPreview;
DBG(59) = pDabVoltagePred;
DBG(60) = pDabCostMean;
DBG(61) = pDabBaseLoad;
DBG(62) = VlvRef - mean_abs(vlv,VlvRef);
DBG(63) = dabModeMarker;
end

function y = dot_vec(a,b,n)
av = vec_fixed(a,n,0.0);
bv = vec_fixed(b,n,0.0);
y = 0.0;
for k = 1:n
    y = y + av(k)*bv(k);
end
end

function [g1,g2,g3,g4,pTotal,pModel,phiMin,phiMaxNow,phiSatRatio,pCmdSatRatio,enabled,pFast,pFastSat] = dab_stage2_sps(t,vpri,vlv,ILoad,tStart,tRamp,fs,Lsigma,nps,VlvRef,PmaxTotal,Kp,Ki,Kbal,pBalLim,phiLim,phaseSign,secondaryShift,phiBias,fastEnable,Kfast,fastLimit)
N = numel(vpri);
g1 = zeros(1,N); g2 = zeros(1,N); g3 = zeros(1,N); g4 = zeros(1,N);
pTotal = 0.0; pModel = 0.0; phiMin = 0.0; phiMaxNow = 0.0;
phiSatRatio = 0.0; pCmdSatRatio = 0.0; enabled = 0.0; pFast = 0.0; pFastSat = 0.0;
pwmStage = smooth01((t - tStart)/tRamp);
if pwmStage <= 0.0
    dab_lv_integrator(t,0.0,Ki,PmaxTotal,true);
    return;
end
enabled = 1.0;
vLv = mean_abs(vlv,VlvRef);
pLoad = max(real(ILoad),0.0)*max(vLv,10.0);
err = VlvRef - vLv;
pInt = dab_lv_integrator(t,err,Ki,0.35*PmaxTotal,false);
[pFast,pFastSat] = lvdc_fast_damping(t,err,fastEnable,Kfast,fastLimit);
pRaw = pLoad + Kp*err + pInt + pFast;
pLim = PmaxTotal*pwmStage;
pTotal = limit_scalar(pRaw,-0.5*pLim,pLim);

vp = vec_fixed(vpri,N,833.0);
vAvg = mean_abs(vp,833.0);
pBal = zeros(1,N);
for j = 1:N
    pBal(j) = Kbal*(abs(vp(j)) - vAvg);
end
pBal = pBal - mean(pBal);
for j = 1:N
    pBal(j) = limit_scalar(pBal(j),-pBalLim,pBalLim);
end
pBal = pBal - mean(pBal);

phi = zeros(1,N);
pSatCount = 0.0;
phiSatCount = 0.0;
for j = 1:N
    pCmd = pTotal/double(N) + pBal(j);
    pPhys = dab_power_limit_sps(vp(j),vLv,nps,Lsigma,fs,phiLim);
    pCmdSat = limit_scalar(pCmd,-0.25*pPhys,pPhys);
    if abs(pCmdSat - pCmd) > 1.0
        pSatCount = pSatCount + 1.0;
    end
    phiCmd = dab_phi_from_power_sps(pCmdSat,vp(j),vLv,nps,Lsigma,fs,phiLim);
    phi(j) = phiBias + phaseSign*phiCmd;
    if abs(phi(j)) > 0.98*abs(phiLim)
        phiSatCount = phiSatCount + 1.0;
    end
    pModel = pModel + dab_power_sps(phiCmd,vp(j),vLv,nps,Lsigma,fs);
end
phiMin = min(phi);
phiMaxNow = max(phi);
phiSatRatio = phiSatCount/double(N);
pCmdSatRatio = pSatCount/double(N);
[g1,g2,g3,g4] = dab_sps_gates(t,N,fs,phi,secondaryShift);
end

function [g1,g2,g3,g4,pTotal,pModel,phiMin,phiMaxNow,phiSatRatio,pCmdSatRatio,enabled,pFast,pFastSat,vPredMean,costMean,pShortPreview,pLoadBase] = dab_stage3_voltage_mpc(t,vpri,vlv,ILoad,tStart,tRamp,fs,Lsigma,nps,VlvRef,PmaxTotal,Kbal,pBalLim,phiLim,phaseSign,secondaryShift,phiBias,shortPreviewEnable,shortDelay,shortGain,shortLimitPu,taskP0,taskP1,taskStart,taskRamp,taskStepTime,taskStepWidth,taskStepPower,wV,wP,wPhi,dphiBase,lvCapEstimate,Ts)
N = numel(vpri);
g1 = zeros(1,N); g2 = zeros(1,N); g3 = zeros(1,N); g4 = zeros(1,N);
pTotal = 0.0; pModel = 0.0; phiMin = 0.0; phiMaxNow = 0.0;
phiSatRatio = 0.0; pCmdSatRatio = 0.0; enabled = 0.0;
pFast = 0.0; pFastSat = 0.0; vPredMean = VlvRef; costMean = 0.0;
pShortPreview = 0.0; pLoadBase = 0.0;
pwmStage = smooth01((t - tStart)/max(tRamp,1.0e-6));
if pwmStage <= 0.0
    return;
end
enabled = 1.0;
vLv = mean_abs(vlv,VlvRef);
pLoadBase = max(real(ILoad),0.0)*max(vLv,10.0);
pTaskNowLocal = ff_task_power(t,taskP0,taskP1,taskStart,taskRamp,taskStepTime,taskStepWidth,taskStepPower);
pTaskSoonLocal = ff_task_power(t + shortDelay,taskP0,taskP1,taskStart,taskRamp,taskStepTime,taskStepWidth,taskStepPower);
if shortPreviewEnable >= 0.5
    pShortPreview = shortGain*(pTaskSoonLocal - pTaskNowLocal);
    pShortPreview = limit_scalar(pShortPreview,-abs(shortLimitPu)*PmaxTotal,abs(shortLimitPu)*PmaxTotal);
end
pVoltageAssist = limit_scalar(18000.0*(VlvRef - vLv),-0.35*PmaxTotal,0.35*PmaxTotal);
pLim = PmaxTotal*pwmStage;
pBaseTotal = limit_scalar(pLoadBase + pShortPreview + pVoltageAssist,-0.5*pLim,pLim);
pTotal = pBaseTotal;

vp = vec_fixed(vpri,N,833.0);
vAvg = mean_abs(vp,833.0);
pBal = zeros(1,N);
for j = 1:N
    pBal(j) = Kbal*(abs(vp(j)) - vAvg);
end
pBal = pBal - mean(pBal);
for j = 1:N
    pBal(j) = limit_scalar(pBal(j),-pBalLim,pBalLim);
end
pBal = pBal - mean(pBal);

phi = zeros(1,N);
pSatCount = 0.0;
phiSatCount = 0.0;
vPredAcc = 0.0;
costAcc = 0.0;
pBaseModule = pBaseTotal/double(N);
for j = 1:N
    pCmd = pBaseModule + pBal(j);
    pPhys = dab_power_limit_sps(vp(j),vLv,nps,Lsigma,fs,phiLim);
    pCmdSat = limit_scalar(pCmd,-0.25*pPhys,pPhys);
    if abs(pCmdSat - pCmd) > 1.0
        pSatCount = pSatCount + 1.0;
    end
    phiCenter = dab_phi_from_power_sps(pCmdSat,vp(j),vLv,nps,Lsigma,fs,phiLim);
    pOtherTotal = pBaseTotal - pCmdSat;
    [phiCmd,pPred,vPred,costBest] = dab_select_phi_voltage_mpc(phiCenter,pCmdSat,pBaseModule,pOtherTotal,pLoadBase,vp(j),vAvg,vLv,VlvRef,nps,Lsigma,fs,phiLim,wV,wP,wPhi,dphiBase,lvCapEstimate,Ts);
    phi(j) = phiBias + phaseSign*phiCmd;
    if abs(phi(j)) > 0.98*abs(phiLim)
        phiSatCount = phiSatCount + 1.0;
    end
    pModel = pModel + pPred;
    vPredAcc = vPredAcc + vPred;
    costAcc = costAcc + costBest;
end
phiMin = min(phi);
phiMaxNow = max(phi);
phiSatRatio = phiSatCount/double(N);
pCmdSatRatio = pSatCount/double(N);
vPredMean = vPredAcc/double(N);
costMean = costAcc/double(N);
[g1,g2,g3,g4] = dab_sps_gates(t,N,fs,phi,secondaryShift);
end

function [phiBest,pBest,vPredBest,costBest] = dab_select_phi_voltage_mpc(phiCenter,pModuleRef,pBaseModule,pOtherTotal,pLoadBase,Vpri,VpriAvg,Vlv,VlvRef,nps,Lsigma,fs,phiLim,wV,wP,wPhi,dphiBase,lvCapEstimate,Ts)
phiAbsLim = abs(phiLim);
dphi = abs(dphiBase);
if dphi < 0.002
    dphi = 0.002;
end
if dphi > 0.050
    dphi = 0.050;
end
phiScale = max(phiAbsLim,1.0e-6);
pScale = max(abs(pModuleRef),1.0e5);
vScale = max(abs(VpriAvg),100.0);
vPriErrPu = (abs(Vpri) - abs(VpriAvg))/vScale;
phiBest = limit_scalar(phiCenter,-phiAbsLim,phiAbsLim);
pBest = dab_power_sps(phiBest,Vpri,Vlv,nps,Lsigma,fs);
[costBest,vPredBest] = dab_voltage_candidate_cost(phiBest,pBest,pModuleRef,pBaseModule,pOtherTotal,pLoadBase,Vlv,VlvRef,pScale,vPriErrPu,phiScale,phiAbsLim,wV,wP,wPhi,lvCapEstimate,Ts);
for q = -4:4
    phiCand = limit_scalar(phiCenter + double(q)*dphi,-phiAbsLim,phiAbsLim);
    pPred = dab_power_sps(phiCand,Vpri,Vlv,nps,Lsigma,fs);
    [costCand,vPred] = dab_voltage_candidate_cost(phiCand,pPred,pModuleRef,pBaseModule,pOtherTotal,pLoadBase,Vlv,VlvRef,pScale,vPriErrPu,phiScale,phiAbsLim,wV,wP,wPhi,lvCapEstimate,Ts);
    if costCand < costBest
        costBest = costCand;
        phiBest = phiCand;
        pBest = pPred;
        vPredBest = vPred;
    end
end
end

function [cost,vPred] = dab_voltage_candidate_cost(phi,pPred,pModuleRef,pBaseModule,pOtherTotal,pLoadBase,Vlv,VlvRef,pScale,vPriErrPu,phiScale,phiAbsLim,wV,wP,wPhi,lvCapEstimate,Ts)
ceq = max(abs(lvCapEstimate),1.0e-6);
vUse = max(abs(Vlv),100.0);
pTotalPred = pOtherTotal + pPred;
vPred = Vlv + Ts*(pTotalPred - pLoadBase)/max(ceq*vUse,1.0);
vErrPu = (VlvRef - vPred)/max(abs(VlvRef),1.0);
pErrPu = (pPred - pModuleRef)/pScale;
pBalPu = (pPred - pBaseModule)/pScale;
phiPu = phi/phiScale;
balanceReward = 0.015*vPriErrPu*pBalPu;
satPenalty = 0.0;
if abs(phi) > 0.98*phiAbsLim
    satPenalty = 10.0;
end
cost = max(wV,0.0)*vErrPu*vErrPu + max(wP,0.0)*pErrPu*pErrPu + max(wPhi,0.0)*phiPu*phiPu - balanceReward + satPenalty;
end

function [g1,g2,g3,g4,pTotal,pModel,phiMin,phiMaxNow,phiSatRatio,pCmdSatRatio,enabled,pFast,pFastSat] = dab_stage3_phi_mpc(t,vpri,vlv,ILoad,tStart,tRamp,fs,Lsigma,nps,VlvRef,PmaxTotal,Kp,Ki,Kbal,pBalLim,phiLim,phaseSign,secondaryShift,phiBias,fastEnable,Kfast,fastLimit)
N = numel(vpri);
g1 = zeros(1,N); g2 = zeros(1,N); g3 = zeros(1,N); g4 = zeros(1,N);
pTotal = 0.0; pModel = 0.0; phiMin = 0.0; phiMaxNow = 0.0;
phiSatRatio = 0.0; pCmdSatRatio = 0.0; enabled = 0.0; pFast = 0.0; pFastSat = 0.0;
pwmStage = smooth01((t - tStart)/tRamp);
if pwmStage <= 0.0
    dab_lv_integrator(t,0.0,Ki,PmaxTotal,true);
    return;
end
enabled = 1.0;
vLv = mean_abs(vlv,VlvRef);
pLoad = max(real(ILoad),0.0)*max(vLv,10.0);
err = VlvRef - vLv;
pInt = dab_lv_integrator(t,err,Ki,0.35*PmaxTotal,false);
[pFast,pFastSat] = lvdc_fast_damping(t,err,fastEnable,Kfast,fastLimit);
pRaw = pLoad + Kp*err + pInt + pFast;
pLim = PmaxTotal*pwmStage;
pTotal = limit_scalar(pRaw,-0.5*pLim,pLim);

vp = vec_fixed(vpri,N,833.0);
vAvg = mean_abs(vp,833.0);
pBal = zeros(1,N);
for j = 1:N
    pBal(j) = Kbal*(abs(vp(j)) - vAvg);
end
pBal = pBal - mean(pBal);
for j = 1:N
    pBal(j) = limit_scalar(pBal(j),-pBalLim,pBalLim);
end
pBal = pBal - mean(pBal);

phi = zeros(1,N);
pSatCount = 0.0;
phiSatCount = 0.0;
pBase = pTotal/double(N);
for j = 1:N
    pCmd = pBase + pBal(j);
    pPhys = dab_power_limit_sps(vp(j),vLv,nps,Lsigma,fs,phiLim);
    pCmdSat = limit_scalar(pCmd,-0.25*pPhys,pPhys);
    if abs(pCmdSat - pCmd) > 1.0
        pSatCount = pSatCount + 1.0;
    end
    phiSps = dab_phi_from_power_sps(pCmdSat,vp(j),vLv,nps,Lsigma,fs,phiLim);
    [phiCmd,pPred] = dab_select_phi_candidate_mpc(phiSps,pCmdSat,pBase,vp(j),vAvg,vLv,nps,Lsigma,fs,phiLim);
    phi(j) = phiBias + phaseSign*phiCmd;
    if abs(phi(j)) > 0.98*abs(phiLim)
        phiSatCount = phiSatCount + 1.0;
    end
    pModel = pModel + pPred;
end
phiMin = min(phi);
phiMaxNow = max(phi);
phiSatRatio = phiSatCount/double(N);
pCmdSatRatio = pSatCount/double(N);
[g1,g2,g3,g4] = dab_sps_gates(t,N,fs,phi,secondaryShift);
end

function [phiBest,pBest] = dab_select_phi_candidate_mpc(phiSps,pRef,pBase,Vpri,VpriAvg,Vlv,nps,Lsigma,fs,phiLim)
phiAbsLim = abs(phiLim);
dphi = min(0.020,0.025*phiAbsLim);
if dphi < 0.002
    dphi = 0.002;
end
pScale = max(max(abs(pRef),abs(pBase)),1.0e5);
vScale = max(abs(VpriAvg),100.0);
phiScale = max(phiAbsLim,1.0e-6);
vErrPu = (abs(Vpri) - abs(VpriAvg))/vScale;

phiBest = limit_scalar(phiSps,-phiAbsLim,phiAbsLim);
pBest = dab_power_sps(phiBest,Vpri,Vlv,nps,Lsigma,fs);
bestCost = dab_phi_candidate_cost(phiBest,pBest,pRef,pBase,pScale,vErrPu,phiScale,phiAbsLim);
for q = -3:3
    phiCand = limit_scalar(phiSps + double(q)*dphi,-phiAbsLim,phiAbsLim);
    pPred = dab_power_sps(phiCand,Vpri,Vlv,nps,Lsigma,fs);
    candCost = dab_phi_candidate_cost(phiCand,pPred,pRef,pBase,pScale,vErrPu,phiScale,phiAbsLim);
    if candCost < bestCost
        bestCost = candCost;
        phiBest = phiCand;
        pBest = pPred;
    end
end
end

function cost = dab_phi_candidate_cost(phi,pPred,pRef,pBase,pScale,vErrPu,phiScale,phiAbsLim)
pErr = (pPred - pRef)/pScale;
pBalPu = (pPred - pBase)/pScale;
phiPu = phi/phiScale;
balanceReward = 0.02*vErrPu*pBalPu;
satPenalty = 0.0;
if abs(phi) > 0.98*phiAbsLim
    satPenalty = 10.0;
end
cost = pErr*pErr + 0.001*phiPu*phiPu - balanceReward + satPenalty;
end

function pInt = dab_lv_integrator(t,err,Ki,lim,reset)
persistent x tLast
if isempty(x) || reset || t < 1e-12
    x = 0.0;
    tLast = t;
end
dt = t - tLast;
if ~(dt > 0.0 && dt < 5e-3)
    dt = 50e-6;
end
x = limit_scalar(x + Ki*err*dt,-lim,lim);
pInt = x;
tLast = t;
end

function [pFast,sat] = lvdc_fast_damping(t,err,enable,Kfast,lim)
persistent errLp tLast
if isempty(errLp) || t < 1e-12
    errLp = err;
    tLast = t;
end
dt = t - tLast;
if ~(dt > 0.0 && dt < 5e-3)
    dt = 50e-6;
end
alpha = limit_scalar(dt/(2.0e-3 + dt),0.0,1.0);
if enable < 0.5
    errLp = err;
    pFast = 0.0;
    sat = 0.0;
    tLast = t;
    return;
end
errLp = errLp + alpha*(err - errLp);
pRaw = Kfast*(err - errLp);
pFast = limit_scalar(pRaw,-lim,lim);
if abs(pRaw - pFast) > 1.0
    sat = 1.0;
else
    sat = 0.0;
end
tLast = t;
end

function [g1,g2,g3,g4] = dab_sps_gates(t,N,fs,phi,secondaryShift)
g1 = zeros(1,N); g2 = zeros(1,N); g3 = zeros(1,N); g4 = zeros(1,N);
for j = 1:N
    x = t*fs;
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
if t >= tStep && t <= tStep + max(tWidth,0.0)
    p = p + pStep;
end
p = max(p,0.0);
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

function p = vdc_power_command(t,Vref,Vmeas,Kp,Ki,Pmax,Ts)
persistent eInt tLast
if isempty(eInt) || t < 1e-12
    eInt = 0.0;
    tLast = t;
end
dt = t - tLast;
if ~(dt > 0.0 && dt < 5.0e-3)
    dt = Ts;
end
err = Vref - Vmeas;
eInt = limit_scalar(eInt + err*dt, -Pmax/max(Ki,1.0), Pmax/max(Ki,1.0));
pRaw = Kp*err + Ki*eInt;
% Soft start avoids an instantaneous large active-current command while still
% feeding enough arm energy during the first grid half-cycle.
ramp = limit_scalar(t/0.010, 0.0, 1.0);
p = ramp*limit_scalar(pRaw, -Pmax, Pmax);
tLast = t;
end

function [ea,eb,ec] = grid_abc(theta,pk)
ea = pk*sin(theta);
eb = pk*sin(theta - 2.0*pi/3.0);
ec = pk*sin(theta + 2.0*pi/3.0);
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
v = limit_scalar(KulDc*(vUpper - vLower), -0.15*Vhalf, 0.15*Vhalf);
end

function [vA,vB,vC] = circ_pr_2w(t,theta,iA,iB,iC,iAref,iBref,iCref,Kp,Kr,Vhalf)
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
