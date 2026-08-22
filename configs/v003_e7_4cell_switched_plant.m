function cfg = v003_e7_4cell_switched_plant()
%V003_E7_4CELL_SWITCHED_PLANT Isolated copy of the faithful E6 bench.

cfg = v003_e6_4cell_switched_plant();
cfg.parentModelFile = cfg.modelFile;
cfg.modelName = 'ISOP_DAB_4cell_v003_e7_tbe_comp_switched';
cfg.modelFile = fullfile(cfg.repoRoot,'models',[cfg.modelName '.slx']);
cfg.controllerFile = fullfile(cfg.repoRoot,'controllers', ...
    'ISOP_DAB_Controller_v003_e7_4cell.m');
end
