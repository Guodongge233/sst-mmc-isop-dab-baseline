function cfg = v003_ac2_minimal_cases(caseId)
%V003_AC2_MINIMAL_CASES Isolated one-candidate validation cases.

cfg = base_case();
switch char(string(caseId))
    case 'S2_ac2_fbsm_slew_200kW_0p32s_fixed_forecast'
        cfg.id = char(string(caseId));
        cfg.label = ['ac2 200 kW FBSM reserve slew, fixed-forecast ' ...
            'continuous short validation'];
        cfg.stopTime_s = 0.32;
        cfg.shortArmTarget_A = 1180.0;
        cfg.finalEnergyWindow_s = 0.02;
    case 'F2_ac2_fbsm_slew_200kW_full_720uF_fixed_forecast'
        cfg.id = char(string(caseId));
        cfg.label = ['ac2 200 kW FBSM reserve slew, fixed-forecast ' ...
            'continuous full validation'];
        cfg.stopTime_s = 0.90;
        cfg.shortArmTarget_A = 1200.0;
        cfg.finalEnergyWindow_s = 0.10;
    otherwise
        error('V003:Ac2Minimal:UnknownCase', ...
            'Unknown isolated ac2 case: %s',char(string(caseId)));
end
end

function cfg = base_case()
trace = full_task_trace();
repoRoot = fileparts(fileparts(mfilename('fullpath')));
fixtureFile = fullfile(repoRoot,'configs', ...
    'v003_ac2_full_horizon_forecast.csv');
fixtureManifestFile = fullfile(repoRoot,'configs', ...
    'v003_ac2_full_horizon_forecast_manifest.json');
fixture = readtable(fixtureFile);
fixtureManifest = jsondecode(fileread(fixtureManifestFile));
assert(strcmp(v003_sha256_file(fixtureFile), ...
    fixtureManifest.fixture_sha256), ...
    'V003:Ac2Minimal:ForecastFixtureHash', ...
    'Full-horizon forecast fixture hash mismatch.');
forecast = trace;
forecast.predTime_s = reshape(fixture.time_s,1,[]);
forecast.predPower_W = reshape(fixture.power_W,1,[]);
forecast.predSigma_W = reshape(fixture.sigma_W,1,[]);
forecast.predValid = fixtureManifest.pred_valid;
forecast.predTimestamp_s = fixtureManifest.pred_timestamp_s;

cfg = struct();
cfg.id = '';
cfg.label = '';
cfg.stopTime_s = 0.32;
cfg.previewEnable = 1.0;
cfg.powerguiSolver = 'Tustin/Backward Euler (TBE)';
cfg.powerguiSampleTime_s = 1.0e-6;
cfg.parameterOverrides = struct('FF_MvdcBufferCap',0.0);
cfg.taskMetricsEnable = true;
cfg.taskEvaluationStart_s = 0.22;
cfg.finalEnergyWindow_s = 0.02;
cfg.shortArmTarget_A = 1180.0;
cfg.C2_F = 720.0e-6;
cfg.forecastFixtureFile = strrep(fixtureFile,'\','/');
cfg.forecastFixtureSha256 = fixtureManifest.fixture_sha256;
cfg.actual = trace;
cfg.forecast = forecast;
end

function trace = full_task_trace()
trace = struct();
trace.P0_W = 0.0;
trace.P1_W = 0.0;
trace.start_s = 1.0;
trace.ramp_s = 0.10;
trace.stepTime_s = 2.0;
trace.stepWidth_s = 0.0;
trace.stepPower_W = 0.0;
trace.Pmax_W = 2.40e6;
trace.profileEnable = true;
trace.breakCount = 4.0;
trace.breakTime_s = [0.210 0.300 0.380 0.680];
trace.breakRamp_s = [0.010 0.010 0.100 0.040];
trace.breakPower_W = [0.30e6 1.20e6 2.40e6 1.60e6];
end
