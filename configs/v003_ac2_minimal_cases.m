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
    case 'S4_ac2_energy_trajectory_0p32s_fixed_forecast'
        cfg.id = char(string(caseId));
        cfg.label = ['ac2 existing MPC energy-trajectory route, ' ...
            'fixed-forecast continuous short validation'];
        cfg.stopTime_s = 0.32;
        cfg.shortArmTarget_A = 1180.0;
        cfg.finalEnergyWindow_s = 0.02;
        cfg.candidateVariant = 'energy_trajectory';
    case 'F4_ac2_energy_trajectory_full_720uF_fixed_forecast'
        cfg.id = char(string(caseId));
        cfg.label = ['ac2 existing MPC energy-trajectory route, ' ...
            'fixed-forecast continuous full validation'];
        cfg.stopTime_s = 0.90;
        cfg.shortArmTarget_A = 1200.0;
        cfg.finalEnergyWindow_s = 0.10;
        cfg.candidateVariant = 'energy_trajectory';
    case 'S5_ac2_energy_trajectory_0p52s_620uF_fixed_forecast'
        cfg.id = char(string(caseId));
        cfg.label = ['ac2 existing MPC energy-trajectory route, 620 uF ' ...
            'LVdc capacitance, fixed-forecast continuous validation'];
        cfg.stopTime_s = 0.52;
        cfg.shortArmTarget_A = 1200.0;
        cfg.finalEnergyWindow_s = 0.02;
        cfg.C2_F = 620.0e-6;
        cfg.candidateVariant = 'energy_trajectory';
    case 'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast'
        cfg.id = char(string(caseId));
        cfg.label = ['ac2 existing MPC energy-trajectory route, 520 uF ' ...
            'LVdc capacitance, fixed-forecast continuous validation'];
        cfg.stopTime_s = 0.52;
        cfg.shortArmTarget_A = 1200.0;
        cfg.finalEnergyWindow_s = 0.02;
        cfg.C2_F = 520.0e-6;
        cfg.candidateVariant = 'energy_trajectory';
    case 'F5_ac2_energy_trajectory_full_620uF_fixed_forecast'
        cfg.id = char(string(caseId));
        cfg.label = ['ac2 existing MPC energy-trajectory route, 620 uF ' ...
            'LVdc capacitance, fixed-forecast continuous full validation'];
        cfg.stopTime_s = 0.90;
        cfg.shortArmTarget_A = 1200.0;
        cfg.finalEnergyWindow_s = 0.10;
        cfg.C2_F = 620.0e-6;
        cfg.candidateVariant = 'energy_trajectory';
    case 'E1_ac2_eps_0p52s_520uF_fixed_forecast'
        cfg.id = char(string(caseId));
        cfg.label = ['ac2 isolated symmetric primary-bridge EPS ' ...
            'candidate, 520 uF LVdc capacitance'];
        cfg.stopTime_s = 0.52;
        cfg.shortArmTarget_A = 1200.0;
        cfg.finalEnergyWindow_s = 0.02;
        cfg.C2_F = 520.0e-6;
        cfg.candidateVariant = 'e1_eps';
    case 'E2_ac2_eps_recovery_0p52s_520uF_fixed_forecast'
        cfg.id = char(string(caseId));
        cfg.label = ['ac2 isolated reference-preserving EPS ' ...
            'candidate, 520 uF LVdc capacitance'];
        cfg.stopTime_s = 0.52;
        cfg.shortArmTarget_A = 1200.0;
        cfg.finalEnergyWindow_s = 0.02;
        cfg.C2_F = 520.0e-6;
        cfg.candidateVariant = 'e2_eps_recovery';
    case 'E3_ac2_eps_full_plan_0p52s_520uF_fixed_forecast'
        cfg.id = char(string(caseId));
        cfg.label = ['ac2 isolated full-plan constrained EPS ' ...
            'candidate, 520 uF LVdc capacitance'];
        cfg.stopTime_s = 0.52;
        cfg.shortArmTarget_A = 1200.0;
        cfg.finalEnergyWindow_s = 0.02;
        cfg.C2_F = 520.0e-6;
        cfg.candidateVariant = 'e3_eps_full_plan';
    case 'E4_ac2_eps_allocator_0p52s_520uF_fixed_forecast'
        cfg.id = char(string(caseId));
        cfg.label = ['ac2 isolated fixed-phi constraint-preserving EPS ' ...
            'allocator, 520 uF LVdc capacitance'];
        cfg.stopTime_s = 0.52;
        cfg.shortArmTarget_A = 1200.0;
        cfg.finalEnergyWindow_s = 0.02;
        cfg.C2_F = 520.0e-6;
        cfg.candidateVariant = 'e4_eps_allocator';
    case 'E5_ac2_power_consistent_eps_0p52s_520uF_fixed_forecast'
        cfg.id = char(string(caseId));
        cfg.label = ['ac2 isolated power-consistent symmetric EPS ' ...
            'realization, 520 uF LVdc capacitance'];
        cfg.stopTime_s = 0.52;
        cfg.shortArmTarget_A = 1200.0;
        cfg.finalEnergyWindow_s = 0.02;
        cfg.C2_F = 520.0e-6;
        cfg.candidateVariant = 'e5_power_consistent_eps';
    case 'E6_ac2_tbe_eps_0p52s_520uF_fixed_forecast'
        cfg.id = char(string(caseId));
        cfg.label = ['ac2 isolated Tustin-edge symmetric EPS ' ...
            'realization, 520 uF LVdc capacitance'];
        cfg.stopTime_s = 0.52;
        cfg.shortArmTarget_A = 1200.0;
        cfg.finalEnergyWindow_s = 0.02;
        cfg.C2_F = 520.0e-6;
        cfg.candidateVariant = 'e6_tbe_eps';
    case 'E7_ac2_tbe_companion_0p52s_520uF_fixed_forecast'
        cfg.id = char(string(caseId));
        cfg.label = ['ac2 isolated topology-change TBE companion EPS ' ...
            'realization, 520 uF LVdc capacitance'];
        cfg.stopTime_s = 0.52;
        cfg.shortArmTarget_A = 1200.0;
        cfg.finalEnergyWindow_s = 0.02;
        cfg.C2_F = 520.0e-6;
        cfg.candidateVariant = 'e7_tbe_companion';
    otherwise
        error('V003:Ac2Minimal:UnknownCase', ...
            'Unknown isolated ac2 case: %s',char(string(caseId)));
end
end

function cfg = base_case()
trace = full_task_trace();
repoRoot = fileparts(fileparts(mfilename('fullpath')));
fixtureFile = fullfile(repoRoot,'configs', ...
    'v003_ac2_full_horizon_forecast.mat');
fixtureManifestFile = fullfile(repoRoot,'configs', ...
    'v003_ac2_full_horizon_forecast_manifest.json');
fixture = load(fixtureFile);
fixtureManifest = jsondecode(fileread(fixtureManifestFile));
assert(strcmp(v003_sha256_file(fixtureFile), ...
    fixtureManifest.binary_fixture_sha256), ...
    'V003:Ac2Minimal:ForecastFixtureHash', ...
    'Full-horizon forecast fixture hash mismatch.');
forecast = trace;
forecast.predTime_s = fixture.predTime_s;
forecast.predPower_W = fixture.predPower_W;
forecast.predSigma_W = fixture.predSigma_W;
forecast.predValid = fixture.predValid;
forecast.predTimestamp_s = fixture.predTimestamp_s;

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
cfg.candidateVariant = 'legacy_delta';
cfg.forecastFixtureFile = strrep(fixtureFile,'\','/');
cfg.forecastFixtureSha256 = fixtureManifest.binary_fixture_sha256;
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
