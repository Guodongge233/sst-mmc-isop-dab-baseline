function init_v002_all_mpc_defaults(loadMode)
%INIT_V002_ALL_MPC_DEFAULTS Defaults for the integrator-free MPC controller.
% loadMode: 'off' keeps CPL disabled; 'full' enables 2.4 MW CPL ramp.
if nargin < 1
    loadMode = 'full';
end

assignin('base','V001_DabRampTime',0.05);
assignin('base','V001_MmcPmax',8.0e6);
assignin('base','V001_KphaseEnergy',2.0);
assignin('base','V001_KulEnergy2w',-0.22);
assignin('base','V001_KulDc',15.0);
assignin('base','V001_ICircRefMax',320.0);
assignin('base','V001_KarmBal',0.0);
assignin('base','V001_fsDab',1.5e3);
assignin('base','V001_Circ100HzOptimizationEnable',1.0);
assignin('base','V001_DAB_PHASE_SIGN',1.0);
assignin('base','V001_DAB_SECONDARY_SHIFT',0.0);
assignin('base','V001_DAB_PHI_BIAS',0.0);

assignin('base','V001_MmcInnerMode',1.0);
assignin('base','V001_MpcLeqScale',1.0);
assignin('base','V001_MpcCandidateStepPu',0.20);
assignin('base','V001_TimeOffset',0.0);

assignin('base','FF_EnableMmcLongPreview',0.0);
assignin('base','FF_LongPreviewHorizon',0.12);
assignin('base','FF_TaskP0',0.0);
assignin('base','FF_TaskP1',1.60e6);
assignin('base','FF_TaskStart',0.25);
assignin('base','FF_TaskRamp',0.10);
assignin('base','FF_TaskStepTime',0.30);
assignin('base','FF_TaskStepWidth',0.20);
assignin('base','FF_TaskStepPower',0.80e6);
assignin('base','FF_VoltageMpcWeightV',1.0);
assignin('base','FF_VoltageMpcWeightP',2.0);
assignin('base','FF_VoltageMpcWeightPhi',0.10);
assignin('base','FF_VoltageMpcStep',0.00020);
assignin('base','FF_LvCapEstimate',720e-6*24);
assignin('base','FF_MvdcBufferCap',4.0e-3);
assignin('base','FF_MmcPowerPathGain',0.72);
assignin('base','FF_MmcExecutionHorizon',0.04);

assignin('base','V001_PloadBase',2.4e6);
if strcmpi(loadMode,'off')
    assignin('base','V001_LoadStart',1.0e9);
else
    assignin('base','V001_LoadStart',0.25);
end
assignin('base','V001_LoadRamp',0.10);
end
