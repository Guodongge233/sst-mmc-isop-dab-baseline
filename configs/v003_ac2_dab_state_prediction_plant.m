function cfg = v003_ac2_dab_state_prediction_plant()
%V003_AC2_DAB_STATE_PREDICTION_PLANT Isolated measured-state DAB candidate.

cfg = v003_ac2_energy_trajectory_plant();
cfg.modelName = ...
    'TFFMMC_fullMMC_ISOPDAB_v003_ac2_dab_state_prediction_no_mvdc';
cfg.modelFile = fullfile(cfg.repoRoot,'models',[cfg.modelName '.slx']);
cfg.controllerFile = fullfile(cfg.repoRoot,'controllers', ...
    'SST_Controller_v003_ac2_dab_state_prediction.m');
end
