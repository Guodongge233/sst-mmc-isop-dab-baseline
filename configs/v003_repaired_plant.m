function cfg = v003_repaired_plant()
%V003_REPAIRED_PLANT Repaired production plant and physical constants.

root = fileparts(fileparts(mfilename('fullpath')));
cfg.repoRoot = root;
cfg.modelName = 'TFFMMC_fullMMC_ISOPDAB_v003_repaired';
cfg.modelFile = fullfile(root,'models',[cfg.modelName '.slx']);
cfg.controllerFile = fullfile(root,'controllers','SST_Controller_v003_repaired.m');
cfg.initializerFile = fullfile(root,'init','init_v003_repaired_defaults.m');

cfg.Nmmc = 22;
cfg.Ndab = 24;
cfg.C0_F = 1.8e-3;
cfg.C1_F = 720e-6;
cfg.C2_F = 720e-6;
cfg.Clv_eq_F = cfg.Ndab*cfg.C2_F;
cfg.Cmvdc_F = 4.0e-3;
cfg.Vll_rms_V = 10.0e3;
cfg.Vlv_ref_V = 800.0;
cfg.Vcap_nom_V = 1097.0;
cfg.Vpri_nom_V = 20.0e3/cfg.Ndab;
cfg.Vdc_bus_ref_V = 20.0e3;
cfg.P_rated_W = 2.4e6;
cfg.Ts_ctrl_s = 50e-6;
cfg.powergui_Ts_s = 2e-6;
cfg.fs_DAB_Hz = 1.5e3;
cfg.L_DAB_H = 13.22e-6;
cfg.turns_ratio_pri_sec = 25.0/24.0;
cfg.phi_max_rad = 0.30*pi;
end
