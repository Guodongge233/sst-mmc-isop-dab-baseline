function cfg = v003_repaired_cases(caseId)
%V003_REPAIRED_CASES Continuous-from-zero repaired production cases.

if nargin < 1 || strlength(string(caseId)) == 0
    caseId = 'W0_ac_truth_smoke';
end
caseId = char(string(caseId));

cfg = struct();
cfg.id = caseId;
cfg.label = caseId;
cfg.stopTime_s = 0.020;
cfg.previewEnable = 0.0;
cfg.forceRun = true;
cfg.parameterOverrides = struct();
cfg.actual = zero_load_trace();
cfg.forecast = cfg.actual;

switch caseId
    case 'W0_ac_truth_smoke'
        cfg.label = 'W0 repaired AC truth smoke';
    case 'W2_startup_200us'
        cfg.label = 'W2 high-resolution startup 200 us';
        cfg.stopTime_s = 200e-6;
    case 'W2_startup_close_12ms'
        cfg.label = 'W2 synchronized AC close through 12 ms';
        cfg.stopTime_s = 0.012;
    case 'W2_startup_ramp_35ms'
        cfg.label = 'W2 complete MMC current-reference ramp';
        cfg.stopTime_s = 0.035;
    case 'W3_joint_no_load_35ms'
        cfg.label = 'W3 joint alpha-beta MPC no-load mapping case';
        cfg.stopTime_s = 0.035;
    case 'W3_joint_no_load_50ms'
        cfg.label = 'W3 joint alpha-beta MPC settled no-load case';
        cfg.stopTime_s = 0.050;
    case 'W4_power_ledger_no_load_50ms'
        cfg.label = 'W4 full-chain physical power ledger, DAB/load off';
        cfg.stopTime_s = 0.050;
    case 'W5_M0_dab_load_off_50ms'
        cfg.label = 'W5 M0 physical energy and circulating-current repair';
        cfg.stopTime_s = 0.050;
    case 'W5_M0_dab_load_off_50ms_r5'
        cfg.label = 'W5 M0 accepted bounded common-energy current case';
        cfg.stopTime_s = 0.050;
    case 'M0_dab_load_off'
        cfg.label = 'M0 DAB and load off';
        cfg.stopTime_s = 0.120;
    case 'M3_0p3MW'
        cfg.label = 'M3 0.3 MW continuous small-load case';
        cfg.stopTime_s = 0.320;
        cfg.actual = constant_power_trace(0.3e6,0.22,0.05);
        cfg.forecast = cfg.actual;
    otherwise
        error('V003:RepairedCases:Unknown','Unknown repaired case %s.',caseId);
end
end

function trace = zero_load_trace()
trace = struct('P0_W',0.0,'P1_W',0.0,'start_s',1.0, ...
    'ramp_s',0.10,'stepTime_s',2.0,'stepWidth_s',0.0, ...
    'stepPower_W',0.0,'Pmax_W',2.4e6);
end

function trace = constant_power_trace(power_W,start_s,ramp_s)
trace = struct('P0_W',0.0,'P1_W',power_W,'start_s',start_s, ...
    'ramp_s',ramp_s,'stepTime_s',2.0,'stepWidth_s',0.0, ...
    'stepPower_W',0.0,'Pmax_W',2.4e6);
end
