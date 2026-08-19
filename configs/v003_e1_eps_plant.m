function cfg = v003_e1_eps_plant()
%V003_E1_EPS_PLANT Isolated symmetric primary-bridge EPS candidate.

cfg = v003_ac2_energy_trajectory_plant();
cfg.modelName = 'TFFMMC_v003_e1_eps_no_mvdc';
cfg.modelFile = fullfile(cfg.repoRoot,'models',[cfg.modelName '.slx']);
cfg.controllerFile = fullfile(cfg.repoRoot,'controllers', ...
    'SST_Controller_v003_e1_eps.m');
cfg.dbgSize = 286;
end
