function cfg = v003_repaired_plant()
%V003_REPAIRED_PLANT Repaired production plant and physical constants.

root = fileparts(fileparts(mfilename('fullpath')));
cfg.repoRoot = root;
cfg.modelName = 'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
cfg.modelFile = fullfile(root,'models',[cfg.modelName '.slx']);
cfg.controllerFile = fullfile(root,'controllers','SST_Controller_v003_repaired.m');
cfg.initializerFile = fullfile(root,'init','init_v003_repaired_defaults.m');
cfg.loadFile = fullfile(root,'loads','Actual_Load_Trace_v003_phase01.m');

cfg.Nmmc = 22;
cfg.Ndab = 24;
cfg.C0_F = 1.8e-3;
cfg.C1_F = 720e-6;
cfg.C2_F = 720e-6;
cfg.Clv_eq_F = cfg.Ndab*cfg.C2_F;
cfg.Larm_self_H = 5.0e-3;
cfg.Larm_mutual_H = 4.998e-3;
cfg.Lac_series_H = 3.3e-3;
cfg.Lac_differential_H = 0.5*(cfg.Larm_self_H+cfg.Larm_mutual_H);
cfg.Lac_equivalent_H = cfg.Lac_series_H+cfg.Lac_differential_H;
cfg.Rac_series_Ohm = 1.0;
cfg.Vll_rms_V = 10.0e3;
cfg.Vlv_ref_V = 800.0;
cfg.Vcap_nom_V = 1097.0;
cfg.Vpri_nom_V = 20.0e3/cfg.Ndab;
cfg.Vdc_bus_ref_V = 20.0e3;
cfg.P_rated_W = 2.4e6;
cfg.Ts_ctrl_s = 50e-6;
cfg.powergui_Ts_s = 1e-6;
cfg.fs_DAB_Hz = 20.0e3;
cfg.L_DAB_H = 13.225347e-6;
cfg.DAB_external_inductance_H = 2.5e-6;
cfg.DAB_primary_leakage_H = 5.3e-6;
cfg.DAB_secondary_leakage_H = 5.0e-6;
cfg.turns_ratio_pri_sec = 25.0/24.0;
cfg.phi_max_rad = 0.30*pi;
cfg.DAB_module_rated_VA = 140.0e3;
cfg.DAB_transformer_primary_V = 833.0;
cfg.DAB_transformer_secondary_V = 800.0;
cfg.DAB_magnetizing_H = 0.50e-3;
cfg.DAB_primary_resistance_Ohm = 5.0e-3;
cfg.DAB_secondary_resistance_Ohm = 4.8e-3;
cfg.DAB_switch_on_resistance_Ohm = 1.0e-3;
cfg.DAB_module_rms_current_limit_A = ...
    1.10*cfg.DAB_module_rated_VA/cfg.DAB_transformer_primary_V;
cfg.DAB_module_peak_current_limit_A = ...
    1.20*sqrt(2.0)*cfg.DAB_module_rated_VA/ ...
    cfg.DAB_transformer_primary_V;
cfg.DAB_secondary_rms_current_limit_A = ...
    1.10*cfg.DAB_module_rated_VA/cfg.DAB_transformer_secondary_V;
cfg.DAB_secondary_peak_current_limit_A = ...
    1.20*sqrt(2.0)*cfg.DAB_module_rated_VA/ ...
    cfg.DAB_transformer_secondary_V;
end
