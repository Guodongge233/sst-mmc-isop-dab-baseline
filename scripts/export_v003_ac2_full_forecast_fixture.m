function manifest = export_v003_ac2_full_forecast_fixture()
%EXPORT_V003_AC2_FULL_FORECAST_FIXTURE Freeze the executed F1 prediction.

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
caseId = 'F1_ac2_fbsm_slew_250kW_full_720uF';
checkpointFile = fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '_raw_checkpoint.mat']);
saved = load(checkpointFile,'values');
values = saved.values;
n = round(values.FF_PredN);
assert(n >= 2 && n <= 128,'V003:Ac2Forecast:Count', ...
    'F1 forecast sample count is invalid.');
time = reshape(values.FF_PredTime(1:n),[],1);
power = reshape(values.FF_PredPower(1:n),[],1);
sigma = reshape(values.FF_PredSigma(1:n),[],1);
assert(all(diff(time) > 0.0),'V003:Ac2Forecast:Order', ...
    'F1 forecast time must be strictly increasing.');

fixtureFile = fullfile(repoRoot,'configs', ...
    'v003_ac2_full_horizon_forecast.csv');
writetable(table(time,power,sigma,'VariableNames', ...
    {'time_s','power_W','sigma_W'}),fixtureFile);
binaryFixtureFile = fullfile(repoRoot,'configs', ...
    'v003_ac2_full_horizon_forecast.mat');
predTime_s = reshape(values.FF_PredTime(1:n),1,[]);
predPower_W = reshape(values.FF_PredPower(1:n),1,[]);
predSigma_W = reshape(values.FF_PredSigma(1:n),1,[]);
predN = n;
predValid = values.FF_PredValid;
predTimestamp_s = values.FF_PredTimestamp;
taskCancel = values.FF_TaskCancel;
taskCancelTime_s = values.FF_TaskCancelTime;
save(binaryFixtureFile,'predTime_s','predPower_W','predSigma_W', ...
    'predN','predValid','predTimestamp_s','taskCancel', ...
    'taskCancelTime_s','-v7');

manifest = struct();
manifest.schema = 'v003_ac2_full_horizon_forecast_fixture_v1';
manifest.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
manifest.source_case = caseId;
manifest.source_checkpoint = strrep(checkpointFile,'\','/');
manifest.sample_count = n;
manifest.first_time_s = time(1);
manifest.last_time_s = time(end);
manifest.csv_fixture_sha256 = v003_sha256_file(fixtureFile);
manifest.binary_fixture_sha256 = v003_sha256_file(binaryFixtureFile);
manifest.pred_valid = values.FF_PredValid;
manifest.pred_timestamp_s = values.FF_PredTimestamp;
manifest.task_cancel = values.FF_TaskCancel;
manifest.task_cancel_time_s = values.FF_TaskCancelTime;
manifest.dynamic_simulation_run = false;

manifestFile = fullfile(repoRoot,'configs', ...
    'v003_ac2_full_horizon_forecast_manifest.json');
fid = fopen(manifestFile,'w');
assert(fid >= 0,'V003:Ac2Forecast:ManifestOpen', ...
    'Cannot open forecast manifest.');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(manifest,'PrettyPrint',true));
clear cleanup
disp(manifest);
end
