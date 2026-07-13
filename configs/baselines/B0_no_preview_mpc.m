function cfg = B0_no_preview_mpc()
%B0_NO_PREVIEW_MPC Frozen v002 all-MPC controller with preview disabled.
cfg = struct();
cfg.id = 'B0_no_preview_mpc';
cfg.label = 'B0 no-preview all-MPC';
cfg.previewEnable = 0.0;
cfg.controllerVariant = 'v002_frozen';
cfg.allowedMethodDifferences = {'previewEnable'};
cfg.forceRun = true;
end
