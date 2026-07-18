function cfg = init_v003_repaired_defaults()
%INIT_V003_REPAIRED_DEFAULTS Repaired production controller defaults.

cfg = struct();
cfg.V001_DabRampTime = 0.005;
cfg.V001_MmcPmax = 8.0e6;
cfg.V001_KphaseEnergy = 2.0;
cfg.V001_KulEnergy2w = -0.22;
cfg.V001_KulDc = 15.0;
cfg.V001_ICircRefMax = 320.0;
cfg.V001_KarmBal = 0.0;
cfg.V001_fsDab = 20.0e3;
cfg.V001_Circ100HzOptimizationEnable = 1.0;
cfg.V001_DAB_PHASE_SIGN = 1.0;
cfg.V001_DAB_SECONDARY_SHIFT = 0.0;
cfg.V001_DAB_PHI_BIAS = 0.0;
cfg.V001_MmcInnerMode = 1.0;
cfg.V001_MpcLeqScale = 1.0;
cfg.V001_MpcCandidateStepPu = 0.20;
cfg.V001_TimeOffset = 0.0;

cfg.V003_StartupParamCheck_s = 2e-6;
cfg.V003_StartupPrime_s = 0.50e-3;
cfg.V003_StartupArmMatch_s = 3.0e-3;
cfg.V003_StartupCloseEarliest_s = 9.5e-3;
cfg.V003_StartupCurrentRamp_s = 20e-3;
cfg.V003_StartupArmSlew_Vps = 8.0e6;
cfg.V003_StartupIrefSlew_Aps = 20.0e3;
cfg.V003_StartupCircSlew_Aps = 12.0e3;
cfg.V003_StartupInsertionStep = 1.0;
cfg.V003_StartupMatchThreshold_V = 1.20e3;
cfg.V003_PowerStep_s = 1.0e-6;

cfg.V003_TaskPreviewEnable = 0.0;
% W8 full-switching identification: 12.093 ms energy lead and 20.546 ms
% settling. The planner may use 13-30 ms preview; 30 ms is the default.
cfg.FF_LongPreviewHorizon = 0.030;
cfg.FF_PredTime = zeros(1,128);
cfg.FF_PredPower = zeros(1,128);
cfg.FF_PredSigma = zeros(1,128);
cfg.FF_PredN = 0.0;
cfg.FF_PredValid = 0.0;
cfg.FF_PredTimestamp = 0.0;
cfg.FF_TaskCancel = 0.0;
cfg.FF_TaskCancelTime = 1.0e9;
cfg.FF_TaskP0 = 0.0;
cfg.FF_TaskP1 = 1.60e6;
cfg.FF_TaskStart = 0.25;
cfg.FF_TaskRamp = 0.10;
cfg.FF_TaskStepTime = 0.30;
cfg.FF_TaskStepWidth = 0.20;
cfg.FF_TaskStepPower = 0.80e6;
cfg.FF_VoltageMpcWeightV = 1.0;
cfg.FF_VoltageMpcWeightP = 2.0;
cfg.FF_VoltageMpcWeightPhi = 0.002;
cfg.FF_VoltageMpcStep = 0.00100;
cfg.FF_LvCapEstimate = 720e-6*24;
cfg.FF_MvdcBufferCap = 4.0e-3;
cfg.FF_MmcPowerPathGain = 0.999241090919755;
cfg.FF_MmcExecutionHorizon = 0.024;

% The physical load is independent of the forecast supplied to the MMC.
cfg.V003_ActualP0 = 0.0;
cfg.V003_ActualP1 = 1.60e6;
cfg.V003_ActualStart = 0.25;
cfg.V003_ActualRamp = 0.10;
cfg.V003_ActualStepTime = 0.30;
cfg.V003_ActualStepWidth = 0.20;
cfg.V003_ActualStepPower = 0.80e6;
cfg.V003_ActualPmax = 2.40e6;
cfg.V003_ActualProfileEnable = 0.0;
cfg.V003_ActualBreakCount = 0.0;
cfg.V003_ActualBreakTime = zeros(1,4);
cfg.V003_ActualBreakRamp = 1.0e-3*ones(1,4);
cfg.V003_ActualBreakPower = zeros(1,4);

names = fieldnames(cfg);
for k = 1:numel(names)
    assignin('base',names{k},cfg.(names{k}));
end
end
