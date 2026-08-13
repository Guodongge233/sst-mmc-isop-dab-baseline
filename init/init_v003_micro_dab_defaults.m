function cfg = init_v003_micro_dab_defaults()
%INIT_V003_MICRO_DAB_DEFAULTS Initialize the 4-cell laboratory model.

plant = v003_micro_dab_plant();
cfg = struct();
cfg.L1 = plant.Lexternal_H;
cfg.TPn = 350.0;
cfg.Tf = plant.fs_Hz;
cfg.TV1 = plant.Vpri_nom_V;
cfg.TR1 = plant.Rprimary_Ohm;
cfg.TL1 = plant.Lprimary_leakage_H;
cfg.TV2 = plant.Vlv_ref_V;
cfg.TR2 = plant.Rsecondary_Ohm;
cfg.TL2 = plant.Lsecondary_leakage_H;
cfg.TMR = 1e7;
cfg.TML = 2.88e-3;
cfg.C1 = plant.Cpri_per_module_F;
cfg.V1 = plant.Vlv_ref_V;
cfg.C2 = plant.Clv_per_module_F;
cfg.V2 = plant.Vpri_nom_V;

cfg.V001_TimeOffset = 0.0;
cfg.V003_ActualProfileEnable = 1.0;
cfg.V003_ActualBreakCount = 4.0;
cfg.V003_ActualBreakTime = [0.020 0.055 0.105 0.145];
cfg.V003_ActualBreakRamp = [0.015 0.020 0.020 0.015];
cfg.V003_ActualBreakPower = [125.0 1000.0 125.0 0.0];
cfg.V003_ActualP0 = 0.0;
cfg.V003_ActualP1 = plant.P_rated_W;
cfg.V003_ActualStart = 0.020;
cfg.V003_ActualRamp = 0.055;
cfg.V003_ActualStepTime = 1.0e9;
cfg.V003_ActualStepWidth = 0.0;
cfg.V003_ActualStepPower = 0.0;
cfg.V003_ActualPmax = plant.P_rated_W;

cfg.MICRODAB_BalanceMode = 3.0;
cfg.MICRODAB_Cpri_F = cfg.C1;
cfg.MICRODAB_ClvPerModule_F = cfg.C2;

reference = load(plant.mvdcReferenceFile,'mvdcReference');
t = reference.mvdcReference.time_s;
vpu = reference.mvdcReference.voltage_V/20.0e3;
cfg.MICRODAB_MVDC_SOURCE = timeseries(plant.Vmvdc_nom_V*vpu,t);

names = fieldnames(cfg);
for k = 1:numel(names)
    assignin('base',names{k},cfg.(names{k}));
end
end
