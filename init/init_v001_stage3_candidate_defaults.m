function init_v001_stage3_candidate_defaults(loadMode)
%INIT_V001_STAGE3_CANDIDATE_DEFAULTS Base workspace defaults for stage3 candidate.
% loadMode: 'off' keeps CPL disabled; 'full' enables 2.4 MW CPL ramp.
if nargin < 1
    loadMode = 'full';
end

assignin('base','V001_DabRampTime',0.01);
assignin('base','V001_MmcPmax',8.0e6);
% No-feedforward baseline: keep MMC load feedforward disabled on main.
assignin('base','V001_MmcLoadFf',0.0);
assignin('base','V001_KphaseEnergy',2.0);
assignin('base','V001_KulEnergy2w',-0.22);
assignin('base','V001_KulDc',15.0);
assignin('base','V001_ICircRefMax',320.0);
assignin('base','V001_KarmBal',5.0);
assignin('base','V001_fsDab',1.5e3);
assignin('base','V001_KpLv',12000.0);
assignin('base','V001_KiLv',20000.0);
assignin('base','V001_LvdcFastDampingEnable',1.0);
assignin('base','V001_KlvFastDamping',4000.0);
assignin('base','V001_LvdcFastDampingLimitPu',0.08);
assignin('base','V001_Circ100HzOptimizationEnable',1.0);
assignin('base','V001_DAB_PHASE_SIGN',1.0);
assignin('base','V001_DAB_SECONDARY_SHIFT',0.0);
assignin('base','V001_DAB_PHI_BIAS',0.0);

assignin('base','V001_MmcInnerMode',1.0);
assignin('base','V001_MpcLeqScale',1.0);
assignin('base','V001_MpcCandidateStepPu',0.20);
assignin('base','V001_DabControlMode',1.0);
assignin('base','V001_TimeOffset',0.0);

assignin('base','V001_PloadBase',2.4e6);
if strcmpi(loadMode,'off')
    assignin('base','V001_LoadStart',1.0e9);
else
    assignin('base','V001_LoadStart',0.25);
end
assignin('base','V001_LoadRamp',0.10);
end
