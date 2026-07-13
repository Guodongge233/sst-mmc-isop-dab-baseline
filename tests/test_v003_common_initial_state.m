function result = test_v003_common_initial_state()
%TEST_V003_COMMON_INITIAL_STATE Verify both cases share one preview-off OP.
plant = v003_plant_config();
assert(exist(plant.commonOpFile,'file') == 2,'Common OP file is missing.');
assert(exist(plant.commonOpHashFile,'file') == 2,'Common OP hash is missing.');
expected = strtrim(fileread(plant.commonOpHashFile));
actual = v003_sha256_file(plant.commonOpFile);
assert(strcmp(actual,expected),'Common OP SHA256 mismatch.');

raw = load(plant.commonOpFile,'metadata','xFinal');
assert(raw.metadata.preview_enable == 0.0,'Preview was active in common OP.');
assert(raw.metadata.branch_time_s < raw.metadata.preview_start_s, ...
    'Common OP was captured after preview action began.');
assert(abs(raw.xFinal.snapshotTime-raw.metadata.branch_time_s) < 1e-12);

b0 = B0_no_preview_mpc();
b3 = B3_v002_task_energy_preview();
assert(strcmp(b0.controllerVariant,b3.controllerVariant));
assert(isequal(b0.allowedMethodDifferences,{'previewEnable'}));
assert(isequal(b3.allowedMethodDifferences,{'previewEnable'}));
result = struct('pass',true,'commonOpHash',actual, ...
    'branchTime_s',raw.metadata.branch_time_s, ...
    'previewStart_s',raw.metadata.preview_start_s, ...
    'startupRawArmPeak_A',raw.metadata.startup.raw_arm_current_peak_A);
end
