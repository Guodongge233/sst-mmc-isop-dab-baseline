function cfg = v003_e4_eps_allocator_plant()
%V003_E4_EPS_ALLOCATOR_PLANT Isolated fixed-phi EPS allocator candidate.

cfg = v003_ac2_energy_trajectory_plant();
cfg.modelName = ...
    'TFFMMC_fullMMC_ISOPDAB_v003_ac2_e4_eps_no_mvdc';
cfg.modelFile = fullfile(cfg.repoRoot,'models',[cfg.modelName '.slx']);
cfg.controllerFile = fullfile(cfg.repoRoot,'controllers', ...
    'SST_Controller_v003_e4_eps_allocator.m');
cfg.dbgSize = 282;
end
