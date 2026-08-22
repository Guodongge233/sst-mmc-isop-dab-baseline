function cfg = v003_e6_tbe_eps_plant()
%V003_E6_TBE_EPS_PLANT Isolated Tustin-edge EPS realization.

cfg = v003_ac2_energy_trajectory_plant();
cfg.modelName = ...
    'TFFMMC_fullMMC_ISOPDAB_v003_e6_tbe_eps_no_mvdc';
cfg.modelFile = fullfile(cfg.repoRoot,'models',[cfg.modelName '.slx']);
cfg.controllerFile = fullfile(cfg.repoRoot,'controllers', ...
    'SST_Controller_v003_e6_tbe_eps.m');
cfg.dbgSize = 286;
end
