function cfg = v003_ac2_energy_trajectory_plant()
%V003_AC2_ENERGY_TRAJECTORY_PLANT Golden plant with the MPC route repair.

cfg = v003_ac2_minimal_plant();
cfg.modelName = ...
    'TFFMMC_fullMMC_ISOPDAB_v003_ac2_energy_trajectory_no_mvdc';
cfg.modelFile = fullfile(cfg.repoRoot,'models',[cfg.modelName '.slx']);
cfg.controllerFile = fullfile(cfg.repoRoot,'controllers', ...
    'SST_Controller_v003_ac2_energy_trajectory.m');
end
