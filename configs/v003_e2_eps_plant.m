function cfg = v003_e2_eps_plant()
%V003_E2_EPS_PLANT Isolated reference-preserving EPS candidate.

cfg = v003_ac2_energy_trajectory_plant();
cfg.modelName = 'TFFMMC_v003_e2_eps_recovery_no_mvdc';
cfg.modelFile = fullfile(cfg.repoRoot,'models',[cfg.modelName '.slx']);
cfg.controllerFile = fullfile(cfg.repoRoot,'controllers', ...
    'SST_Controller_v003_e2_eps_recovery.m');
cfg.dbgSize = 286;
end
