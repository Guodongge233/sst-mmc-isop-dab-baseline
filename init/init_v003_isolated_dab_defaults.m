function cfg = init_v003_isolated_dab_defaults()
%INIT_V003_ISOLATED_DAB_DEFAULTS Initialize the standalone switching model.

plant = v003_isolated_dab_plant();
cfg = struct();

% Exact mask variables used inside the copied production DAB subsystem.
cfg.L1 = plant.Lexternal_H;
cfg.TPn = 140e3;
cfg.Tf = plant.fs_Hz;
cfg.TV1 = 833;
cfg.TR1 = 5e-3;
cfg.TL1 = plant.Lprimary_leakage_H;
cfg.TV2 = 800;
cfg.TR2 = 4.8e-3;
cfg.TL2 = plant.Lsecondary_leakage_H;
cfg.TMR = 1e9;
cfg.TML = 0.5e-3;
cfg.C1 = plant.Cpri_per_module_F;
cfg.V1 = plant.Vlv_ref_V;
cfg.C2 = plant.Clv_nominal_per_module_F;
cfg.V2 = plant.Vpri_nom_V;

% Same physical CPL implementation, with a compact validation mission.
cfg.V001_TimeOffset = 0.0;
cfg.V003_ActualProfileEnable = 1.0;
cfg.V003_ActualBreakCount = 4.0;
cfg.V003_ActualBreakTime = [0.020 0.055 0.105 0.145];
cfg.V003_ActualBreakRamp = [0.015 0.020 0.020 0.015];
cfg.V003_ActualBreakPower = [0.30e6 2.40e6 0.30e6 0.0];
cfg.V003_ActualP0 = 0.0;
cfg.V003_ActualP1 = 2.40e6;
cfg.V003_ActualStart = 0.020;
cfg.V003_ActualRamp = 0.055;
cfg.V003_ActualStepTime = 1.0e9;
cfg.V003_ActualStepWidth = 0.0;
cfg.V003_ActualStepPower = 0.0;
cfg.V003_ActualPmax = plant.P_rated_W;

cfg.ISODAB_BalanceMode = 3.0;
cfg.ISODAB_Cpri_F = cfg.C1;
cfg.ISODAB_ClvPerModule_F = cfg.C2;

if exist(plant.mvdcReferenceFile,'file') ~= 2
    extract_v003_mvdc_reference();
end
reference = load(plant.mvdcReferenceFile,'mvdcReference');
cfg.ISODAB_MVDC_SOURCE = timeseries( ...
    reference.mvdcReference.voltage_V, ...
    reference.mvdcReference.time_s);

names = fieldnames(cfg);
for k = 1:numel(names)
    assignin('base',names{k},cfg.(names{k}));
end
end
