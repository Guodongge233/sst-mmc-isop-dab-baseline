function info = compile_v003_ac2_fbsm_slew_candidate()
%COMPILE_V003_AC2_FBSM_SLEW_CANDIDATE Run a zero-time compile smoke.

plant = v003_ac2_minimal_plant();
sync = sync_v003_ac2_minimal_readonly();
values = init_v003_ac2_golden_defaults();
values.V003_TaskPreviewEnable = 1.0;
values.FF_MvdcBufferCap = 0.0;
values.FF_LvCapEstimate = plant.Clv_eq_F;

in = Simulink.SimulationInput(plant.modelName);
names = fieldnames(values);
for k = 1:numel(names)
    in = in.setVariable(names{k},values.(names{k}));
end
in = in.setModelParameter('StartTime','0','StopTime','0', ...
    'SimulationMode','normal','ReturnWorkspaceOutputs','on', ...
    'LoadInitialState','off','SaveFinalState','off');
started = tic;
out = sim(in); %#ok<NASGU>

info = struct();
info.pass = true;
info.elapsed_s = toc(started);
info.model_sha256 = sync.model_sha256;
info.controller_sha256 = sync.controller_file_sha256;
info.chart_text_sha256 = sync.chart_text_sha256;
info.stop_time_s = 0.0;
info.dynamic_plant_run = false;
end
