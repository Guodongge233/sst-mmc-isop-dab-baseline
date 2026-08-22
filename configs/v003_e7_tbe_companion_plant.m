function cfg = v003_e7_tbe_companion_plant()
%V003_E7_TBE_COMPANION_PLANT Isolated topology-change TBE realization.

cfg = v003_ac2_energy_trajectory_plant();
cfg.modelName = ...
    'TFFMMC_fullMMC_ISOPDAB_v003_e7_tbe_comp_no_mvdc';
cfg.modelFile = fullfile(cfg.repoRoot,'models',[cfg.modelName '.slx']);
cfg.controllerFile = fullfile(cfg.repoRoot,'controllers', ...
    'SST_Controller_v003_e7_tbe_companion_eps.m');
cfg.dbgSize = 286;
end
