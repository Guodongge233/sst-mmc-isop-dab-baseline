function cfg = v003_ac2_minimal_cases(caseId)
%V003_AC2_MINIMAL_CASES Isolated one-candidate validation cases.

cfg = base_case();
switch char(string(caseId))
    case 'S1_ac2_fbsm_slew_250kW_0p32s'
        cfg.id = char(string(caseId));
        cfg.label = 'ac2 FBSM reserve slew, continuous short validation';
        cfg.stopTime_s = 0.32;
        cfg.shortArmTarget_A = 1180.0;
        cfg.finalEnergyWindow_s = 0.02;
    case 'F1_ac2_fbsm_slew_250kW_full_720uF'
        cfg.id = char(string(caseId));
        cfg.label = 'ac2 FBSM reserve slew, continuous full validation';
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
forecast = trace;
forecast.sigmaFraction = 0.05;
forecast.predValid = 1.0;
forecast.predTimestamp_s = 0.0;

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
