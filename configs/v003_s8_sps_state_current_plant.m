function cfg = v003_s8_sps_state_current_plant()
%V003_S8_SPS_STATE_CURRENT_PLANT Isolated boundary-normalized DAB candidate.

cfg = v003_ac2_energy_trajectory_plant();
cfg.modelName = 'TFFMMC_v003_s8_sps_state_current_no_mvdc';
cfg.modelFile = fullfile(cfg.repoRoot,'models',[cfg.modelName '.slx']);
cfg.controllerFile = fullfile(cfg.repoRoot,'controllers', ...
    'SST_Controller_v003_s8_sps_state_current.m');
end
