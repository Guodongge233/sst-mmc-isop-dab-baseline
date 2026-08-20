function cfg = v003_e3_eps_plant()
%V003_E3_EPS_PLANT Isolated full-plan constrained EPS candidate.

cfg = v003_ac2_energy_trajectory_plant();
cfg.modelName = 'TFFMMC_v003_e3_eps_full_plan_no_mvdc';
cfg.modelFile = fullfile(cfg.repoRoot,'models',[cfg.modelName '.slx']);
cfg.controllerFile = fullfile(cfg.repoRoot,'controllers', ...
    'SST_Controller_v003_e3_eps_full_plan.m');
cfg.dbgSize = 290;
end
