function cfg = v003_isolated_dab_plant()
%V003_ISOLATED_DAB_PLANT Physical constants for the isolated ISOP-DAB.

root = fileparts(fileparts(mfilename('fullpath')));
cfg.repoRoot = root;
cfg.sourceModelName = 'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
cfg.sourceModelFile = fullfile(root,'models',[cfg.sourceModelName '.slx']);
cfg.modelName = 'ISOP_DAB_24cell_v003_isolated';
cfg.modelFile = fullfile(root,'models',[cfg.modelName '.slx']);
cfg.controllerFile = fullfile(root,'controllers', ...
    'ISOP_DAB_Controller_v003_standalone.m');
cfg.mvdcReferenceFile = fullfile(root,'loads', ...
    'MVDC_Ripple_Reference_v003.mat');

cfg.N = 24;
cfg.P_rated_W = 2.4e6;
cfg.Vmvdc_nom_V = 20.0e3;
cfg.Vpri_nom_V = cfg.Vmvdc_nom_V/cfg.N;
cfg.Vlv_ref_V = 800.0;
cfg.Cpri_per_module_F = 720e-6;
cfg.Clv_nominal_per_module_F = 720e-6;
cfg.Clv_low_per_module_F = 420e-6;
cfg.fs_Hz = 20.0e3;
cfg.Ts_control_s = 50e-6;
cfg.Ts_power_s = 1e-6;
cfg.Lexternal_H = 2.5e-6;
cfg.Lprimary_leakage_H = 5.3e-6;
cfg.Lsecondary_leakage_H = 5.0e-6;
cfg.Lsigma_H = 13.225347e-6;
cfg.turns_ratio = 25.0/24.0;
cfg.stopTime_s = 0.18;
end
