function result = test_v003_forecast_separation()
%TEST_V003_FORECAST_SEPARATION Ensure actual load does not consume forecast.
plant = v003_plant_config();
loadText = fileread(plant.loadFile);
controllerText = fileread(plant.controllerFile);
assert(~contains(loadText,'FF_Task'), ...
    'Physical load chart still consumes forecast parameters.');
assert(contains(loadText,'V003_Actual'), ...
    'Physical load chart does not consume actual-trace parameters.');
assert(contains(controllerText,'FF_Task'), ...
    'Frozen preview controller lost its forecast interface.');

b0 = B0_no_preview_mpc();
b3 = B3_v002_task_energy_preview();
assert(b0.previewEnable == 0 && b3.previewEnable == 1);
assert(strcmp(b0.controllerVariant,b3.controllerVariant));
assert(isequal(b0.allowedMethodDifferences,b3.allowedMethodDifferences));
assert(isequal(b0.allowedMethodDifferences,{'previewEnable'}));
result = struct('pass',true,'methodVariable','previewEnable');
end
