function cfg = v003_ac2_positive_slew_plant()
%V003_AC2_POSITIVE_SLEW_PLANT Golden plant with sign-corrected candidate C.

cfg = v003_ac2_minimal_plant();
cfg.modelName = ...
    'TFFMMC_fullMMC_ISOPDAB_v003_ac2_fbsm_positive_slew_no_mvdc';
cfg.modelFile = fullfile(cfg.repoRoot,'models',[cfg.modelName '.slx']);
cfg.controllerFile = fullfile(cfg.repoRoot,'controllers', ...
    'SST_Controller_v003_ac2_fbsm_positive_slew.m');
end
