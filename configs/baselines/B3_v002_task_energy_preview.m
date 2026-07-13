function cfg = B3_v002_task_energy_preview()
%B3_V002_TASK_ENERGY_PREVIEW Frozen v002 task-energy preview controller.
cfg = struct();
cfg.id = 'B3_v002_task_energy_preview';
cfg.label = 'B3 v002 task-energy preview';
cfg.previewEnable = 1.0;
cfg.controllerVariant = 'v002_frozen';
cfg.allowedMethodDifferences = {'previewEnable'};
cfg.forceRun = true;
end
