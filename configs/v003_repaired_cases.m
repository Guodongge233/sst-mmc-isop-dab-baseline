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
cfg.powerguiSolver = 'Tustin/Backward Euler (TBE)';
cfg.powerguiSampleTime_s = 1.0e-6;
cfg.parameterOverrides = struct();
cfg.constraintOverrides = struct();
cfg.modelName = '';
cfg.taskMetricsEnable = false;
cfg.taskEvaluationStart_s = 0.0;
cfg.finalEnergyWindow_s = 0.10;
cfg.qualityEvaluationWindow_s = zeros(1,0);
cfg.actual = zero_load_trace();
cfg.forecast = cfg.actual;

switch caseId
    case 'W0_ac_truth_smoke'
        cfg.label = 'W0 repaired AC truth smoke';
    case 'W2_startup_200us'
        cfg.label = 'W2 high-resolution startup 200 us';
        cfg.stopTime_s = 200e-6;
    case 'W2_startup_200us_tustin_prime_r1'
        cfg.label = 'W2 Tustin matched-gate prime at t=0';
        cfg.stopTime_s = 200e-6;
        cfg.powerguiSolver = 'Tustin';
        cfg.powerguiSampleTime_s = 2.0e-6;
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
    case 'W6_M1_phi0_100ms'
        cfg.label = 'W6 M1 interleaved DAB gates at zero phase shift';
        cfg.stopTime_s = 0.100;
    case 'W6_M1_phi0_100ms_r2'
        cfg.label = 'W6 M1 early no-load damping after four phi-zero cycles';
        cfg.stopTime_s = 0.100;
    case 'W6_M1_quantized_82ms_r3'
        cfg.label = 'W6 M1 quantized-edge minimum reproducer';
        cfg.stopTime_s = 0.082;
    case 'W6_M1_power_observer_82ms_r4'
        cfg.label = 'W6 M1 duplicate-timestamp power observer repair';
        cfg.stopTime_s = 0.082;
    case 'W6_M1_current_aware_82ms_r5'
        cfg.label = 'W6 M1 current-aware single-module phase action';
        cfg.stopTime_s = 0.082;
    case 'W6_M1_secondary_truth_82ms_r6'
        cfg.label = 'W6 M1 independent secondary-current power truth';
        cfg.stopTime_s = 0.082;
    case 'W6_M1_bridge_truth_82ms_r7'
        cfg.label = 'W6 M1 physical bridge-voltage and winding-current truth';
        cfg.stopTime_s = 0.082;
    case 'W6_M1_dual_current_82ms_r8'
        cfg.label = 'W6 M1 primary-secondary current-aware phase action';
        cfg.stopTime_s = 0.082;
    case 'W6_M1_forward_sign_82ms_r9'
        cfg.label = 'W6 M1 physically identified forward phase sign';
        cfg.stopTime_s = 0.082;
    case 'W6_M1_integer_carrier_82ms_r10'
        cfg.label = 'W6 M1 zero-volt-second integer carrier';
        cfg.stopTime_s = 0.082;
    case 'W6_M1_integer_carrier_imag_82ms_r11'
        cfg.label = 'W6 M1 integer carrier with measured excitation current';
        cfg.stopTime_s = 0.082;
    case 'W6_M1_dc_power_truth_82ms_r12'
        cfg.label = 'W6 M1 direct primary and secondary DC terminal power truth';
        cfg.stopTime_s = 0.082;
    case 'W6_M1_lv_cap_kcl_82ms_r13'
        cfg.label = 'W6 M1 independent LV capacitor-current KCL truth';
        cfg.stopTime_s = 0.082;
    case 'W6_M1_multimeter_semantics_82ms_r14'
        cfg.label = 'W6 M1 corrected SPS Multimeter measurement semantics';
        cfg.stopTime_s = 0.082;
    case 'W6_M1_voltage_aware_100ms_r15'
        cfg.label = 'W6 M1 voltage-aware phase-invariant DAB candidate repair';
        cfg.stopTime_s = 0.100;
    case 'W6_M1_tustin_100ms_r16'
        cfg.label = 'W6 M1 Tustin numerical-loss diagnosis';
        cfg.stopTime_s = 0.100;
        cfg.powerguiSolver = 'Tustin';
        cfg.powerguiSampleTime_s = 2.0e-6;
    case 'W6_M2_no_load_260ms'
        cfg.label = 'W6 M2 DAB no-load LV regulation';
        cfg.stopTime_s = 0.260;
    case 'W6_M3_0p3MW_320ms'
        cfg.label = 'W6 M3 0.3 MW DAB physical-control gate';
        cfg.stopTime_s = 0.320;
        cfg.actual = constant_power_trace(0.3e6,0.22,0.05);
        cfg.forecast = cfg.actual;
    case 'W6_M3_0p3MW_320ms_r2'
        cfg.label = 'W6 M3 voltage-aware 0.3 MW physical-control gate';
        cfg.stopTime_s = 0.320;
        cfg.powerguiSampleTime_s = 2.0e-6;
        cfg.actual = constant_power_trace(0.3e6,0.22,0.05);
        cfg.forecast = cfg.actual;
    case 'W6_M3_0p3MW_numerical_120ms_r3'
        cfg.label = 'W6 M3 TBE numerical-loss and observer diagnosis';
        cfg.stopTime_s = 0.120;
        cfg.powerguiSampleTime_s = 2.0e-6;
        cfg.actual = constant_power_trace(0.3e6,0.085,0.015);
        cfg.forecast = cfg.actual;
    case 'W6_M3_0p3MW_numerical_120ms_r4'
        cfg.label = 'W6 M3 module-event TBE loss correction validation';
        cfg.stopTime_s = 0.120;
        cfg.powerguiSampleTime_s = 2.0e-6;
        cfg.actual = constant_power_trace(0.3e6,0.085,0.015);
        cfg.forecast = cfg.actual;
    case 'W6_M3_0p3MW_1us_120ms_r5'
        cfg.label = 'W6 M3 1 us gate-resolution validation';
        cfg.stopTime_s = 0.120;
        cfg.powerguiSampleTime_s = 1.0e-6;
        cfg.actual = constant_power_trace(0.3e6,0.085,0.015);
        cfg.forecast = cfg.actual;
    case 'W6_M3_0p3MW_320ms_1us_r6'
        cfg.label = 'W6 M3 formal 1 us continuous physical-control gate';
        cfg.stopTime_s = 0.320;
        cfg.powerguiSampleTime_s = 1.0e-6;
        cfg.actual = constant_power_trace(0.3e6,0.22,0.05);
        cfg.forecast = cfg.actual;
    case 'R0_repaired_no_preview'
        cfg.label = 'W7 strong repaired no-preview baseline';
        cfg.stopTime_s = 0.900;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = true;
        cfg.taskEvaluationStart_s = 0.220;
        cfg.finalEnergyWindow_s = 0.100;
        cfg.qualityEvaluationWindow_s = [0.560 0.660];
        cfg.actual = full_task_trace();
        cfg.forecast = cfg.actual;
    case 'R5_robust_task_energy_full'
        cfg.label = 'W11 robust MMC task-energy preview, production plant';
        cfg.stopTime_s = 0.900;
        cfg.previewEnable = 1.0;
        cfg.taskMetricsEnable = true;
        cfg.taskEvaluationStart_s = 0.220;
        cfg.finalEnergyWindow_s = 0.100;
        cfg.qualityEvaluationWindow_s = [0.560 0.660];
        cfg.actual = full_task_trace();
        cfg.forecast = cfg.actual;
        cfg.forecast.sigmaFraction = 0.05;
        cfg.forecast.predValid = 1.0;
        cfg.forecast.predTimestamp_s = 0.0;
    case 'R0_same_controller_no_preview_full'
        cfg.label = 'W11 no-preview, same production controller and plant';
        cfg.stopTime_s = 0.900;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = true;
        cfg.taskEvaluationStart_s = 0.220;
        cfg.finalEnergyWindow_s = 0.100;
        cfg.qualityEvaluationWindow_s = [0.560 0.660];
        cfg.actual = full_task_trace();
        cfg.forecast = cfg.actual;
        cfg.forecast.sigmaFraction = 0.05;
        cfg.forecast.predValid = 1.0;
        cfg.forecast.predTimestamp_s = 0.0;
    case 'E1_no_mvdc_cap_preview_full'
        cfg.label = 'Production preview case without dedicated MVDC capacitor';
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 0.900;
        cfg.previewEnable = 1.0;
        cfg.taskMetricsEnable = true;
        cfg.taskEvaluationStart_s = 0.220;
        cfg.finalEnergyWindow_s = 0.100;
        cfg.actual = full_task_trace();
        cfg.forecast = cfg.actual;
        cfg.forecast.sigmaFraction = 0.05;
        cfg.forecast.predValid = 1.0;
        cfg.forecast.predTimestamp_s = 0.0;
    case 'E7_no_mvdc_repaired_baseline_full_720uF'
        cfg.label = ['Final no-MVDC baseline validation after C1 terminal ' ...
            'restoring-action repair'];
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 0.900;
        cfg.previewEnable = 1.0;
        cfg.taskMetricsEnable = true;
        cfg.taskEvaluationStart_s = 0.220;
        cfg.finalEnergyWindow_s = 0.100;
        cfg.actual = full_task_trace();
        cfg.forecast = cfg.actual;
        cfg.forecast.sigmaFraction = 0.05;
        cfg.forecast.predValid = 1.0;
        cfg.forecast.predTimestamp_s = 0.0;
        cfg.C2_F = 720.0e-6;
    case 'E8_no_mvdc_arm_energy_guard_full_720uF'
        cfg.label = ['No-MVDC full validation with final insertion-layer ' ...
            'arm-energy constraint'];
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 0.900;
        cfg.previewEnable = 1.0;
        cfg.taskMetricsEnable = true;
        cfg.taskEvaluationStart_s = 0.220;
        cfg.finalEnergyWindow_s = 0.100;
        cfg.actual = full_task_trace();
        cfg.forecast = cfg.actual;
        cfg.forecast.sigmaFraction = 0.05;
        cfg.forecast.predValid = 1.0;
        cfg.forecast.predTimestamp_s = 0.0;
        cfg.C2_F = 720.0e-6;
    case 'E5_no_mvdc_static_repair_compile_smoke_250us'
        cfg.label = 'No-MVDC static-repair compile smoke only';
        cfg.stopTime_s = 250e-6;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = false;
    case 'E9_bounded_state_compile_smoke_250us'
        cfg.label = ['Compile-only smoke for bounded MMC insertion and ' ...
            'measured-state DAB current prediction'];
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 250e-6;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = false;
    case 'E10_no_mvdc_bounded_state_full_720uF'
        cfg.label = ['Single full-task validation after bounded MMC ' ...
            'insertion and measured-state DAB current repair'];
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 0.900;
        cfg.previewEnable = 1.0;
        cfg.taskMetricsEnable = true;
        cfg.taskEvaluationStart_s = 0.220;
        cfg.finalEnergyWindow_s = 0.100;
        cfg.actual = full_task_trace();
        cfg.forecast = cfg.actual;
        cfg.forecast.sigmaFraction = 0.05;
        cfg.forecast.predValid = 1.0;
        cfg.forecast.predTimestamp_s = 0.0;
        cfg.C2_F = 720.0e-6;
    case 'E11_no_mvdc_bounded_swap_startup_12ms'
        cfg.label = ['Necessary startup gate for bounded one-pair FBSM ' ...
            'balancing swaps'];
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 0.012;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = false;
        cfg.C2_F = 720.0e-6;
    case 'E12_no_mvdc_predicted_sorting_startup_12ms'
        cfg.label = ['Startup gate after one-step arm-current prediction ' ...
            'for bounded FBSM sorting'];
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 0.012;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = false;
        cfg.C2_F = 720.0e-6;
    case 'E13_no_mvdc_interval_charge_sorting_startup_12ms'
        cfg.label = ['Startup gate after execution-interval mean-current ' ...
            'prediction for bounded FBSM sorting'];
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 0.012;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = false;
        cfg.C2_F = 720.0e-6;
    case 'E14_no_mvdc_nlm_compile_smoke_250us'
        cfg.label = 'Compile smoke for joint-MPC NLM actuator and sorting dwell';
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 250e-6;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = false;
        cfg.C2_F = 720.0e-6;
    case 'E15_no_mvdc_nlm_startup_12ms'
        cfg.label = 'Startup gate for joint-MPC NLM actuator and sorting dwell';
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 0.012;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = false;
        cfg.C2_F = 720.0e-6;
    case 'E16_no_mvdc_nlm_dab_load_off_0p12s'
        cfg.label = 'No-load 0.12 s FBSM stability gate after NLM repair';
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 0.120;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = false;
        cfg.C2_F = 720.0e-6;
    case 'E17_no_mvdc_boundary_cache_compile_smoke_250us'
        cfg.label = 'Compile smoke for 10 us cached-boundary FCS repair';
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 250e-6;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = false;
        cfg.C2_F = 720.0e-6;
    case 'E18_no_mvdc_boundary_cache_startup_12ms'
        cfg.label = 'Startup gate for 10 us cached-boundary FCS repair';
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 0.012;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = false;
        cfg.C2_F = 720.0e-6;
    case 'E19_no_mvdc_boundary_pair_startup_12ms'
        cfg.label = 'Startup gate for two-sample boundary-pair FCS repair';
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 0.012;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = false;
        cfg.C2_F = 720.0e-6;
    case 'E20_no_mvdc_fair_boundary_startup_12ms'
        cfg.label = 'Startup gate for fair two-sample boundary FCS repair';
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 0.012;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = false;
        cfg.C2_F = 720.0e-6;
    case 'E21_no_mvdc_fair_boundary_no_load_0p12s'
        cfg.label = 'No-load stability gate for fair boundary FCS repair';
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 0.120;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = false;
        cfg.C2_F = 720.0e-6;
    case 'E22_no_mvdc_energy_observer_compile_250us'
        cfg.label = 'Compile gate for anti-aliased arm-energy state';
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 250.0e-6;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = false;
        cfg.C2_F = 720.0e-6;
    case 'E23_no_mvdc_mmc_energy_observer_50ms'
        cfg.label = 'MMC-only gate for anti-aliased arm-energy state';
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 0.050;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = false;
        cfg.C2_F = 720.0e-6;
    case 'E24_no_mvdc_observer_strict_fair_50ms'
        cfg.label = 'MMC-only observer gate with strict transition fairness';
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 0.050;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = false;
        cfg.C2_F = 720.0e-6;
    case 'E25_no_mvdc_delay_comp_50ms'
        cfg.label = 'MMC-only queued-gate delay compensation gate';
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 0.050;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = false;
        cfg.C2_F = 720.0e-6;
    case 'E26_no_mvdc_delay_comp_no_load_0p12s'
        cfg.label = 'No-MVDC queued-gate compensation no-load endurance gate';
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 0.120;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = false;
        cfg.C2_F = 720.0e-6;
    case 'E27_no_mvdc_energy_path_repair_no_load_0p12s'
        cfg.label = 'No-MVDC physical energy-path repair endurance gate';
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 0.120;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = false;
        cfg.C2_F = 720.0e-6;
    case 'E28_no_mvdc_energy_path_repair_0p3MW_0p12s'
        cfg.label = 'No-MVDC physical energy-path 0.3 MW load gate';
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 0.120;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = false;
        cfg.C2_F = 720.0e-6;
        cfg.actual = constant_power_trace(0.3e6,0.085,0.015);
        cfg.forecast = cfg.actual;
    case 'E29_no_mvdc_repaired_no_preview_full_720uF'
        cfg.label = ['Frozen no-MVDC no-preview full-task baseline with ' ...
            'load-rise, full-load, load-fall, and recovery windows'];
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 0.900;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = true;
        cfg.taskEvaluationStart_s = 0.220;
        cfg.finalEnergyWindow_s = 0.100;
        cfg.qualityEvaluationWindow_s = [0.560 0.660];
        cfg.actual = full_task_recovery_trace();
        cfg.forecast = cfg.actual;
        cfg.forecast.sigmaFraction = 0.05;
        cfg.forecast.predValid = 1.0;
        cfg.forecast.predTimestamp_s = 0.0;
        cfg.C2_F = 720.0e-6;
    case 'E30_no_mvdc_repaired_preview_full_720uF'
        cfg.label = ['No-MVDC task-preview full-task case paired exactly ' ...
            'with the frozen E29 baseline'];
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 0.900;
        cfg.previewEnable = 1.0;
        cfg.taskMetricsEnable = true;
        cfg.taskEvaluationStart_s = 0.220;
        cfg.finalEnergyWindow_s = 0.100;
        cfg.qualityEvaluationWindow_s = [0.560 0.660];
        cfg.actual = full_task_recovery_trace();
        cfg.forecast = cfg.actual;
        cfg.forecast.sigmaFraction = 0.05;
        cfg.forecast.predValid = 1.0;
        cfg.forecast.predTimestamp_s = 0.0;
        cfg.C2_F = 720.0e-6;
    case 'E31_no_mvdc_structural_repair_0p42s'
        cfg.label = ['Targeted no-preview gate through the original ' ...
            '0.409--0.411 s DAB module-collapse interval'];
        cfg.modelName = ...
            'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
        cfg.stopTime_s = 0.420;
        cfg.previewEnable = 0.0;
        cfg.taskMetricsEnable = false;
        cfg.taskEvaluationStart_s = 0.220;
        cfg.qualityEvaluationWindow_s = [0.320 0.370];
        cfg.actual = full_task_recovery_trace();
        cfg.forecast = cfg.actual;
        cfg.C2_F = 720.0e-6;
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
    'stepPower_W',0.0,'Pmax_W',2.4e6, ...
    'profileEnable',false,'breakCount',0.0, ...
    'breakTime_s',zeros(1,4),'breakRamp_s',1e-3*ones(1,4), ...
    'breakPower_W',zeros(1,4));
end

function trace = constant_power_trace(power_W,start_s,ramp_s)
trace = struct('P0_W',0.0,'P1_W',power_W,'start_s',start_s, ...
    'ramp_s',ramp_s,'stepTime_s',2.0,'stepWidth_s',0.0, ...
    'stepPower_W',0.0,'Pmax_W',2.4e6, ...
    'profileEnable',false,'breakCount',0.0, ...
    'breakTime_s',zeros(1,4),'breakRamp_s',1e-3*ones(1,4), ...
    'breakPower_W',zeros(1,4));
end

function trace = full_task_trace()
trace = zero_load_trace();
trace.Pmax_W = 2.4e6;
trace.profileEnable = true;
trace.breakCount = 4.0;
trace.breakTime_s = [0.210 0.300 0.380 0.680];
trace.breakRamp_s = [0.010 0.010 0.100 0.040];
trace.breakPower_W = [0.30e6 1.20e6 2.40e6 1.60e6];
end

function trace = full_task_recovery_trace()
trace = zero_load_trace();
trace.Pmax_W = 2.4e6;
trace.profileEnable = true;
trace.breakCount = 4.0;
trace.breakTime_s = [0.210 0.300 0.380 0.680];
trace.breakRamp_s = [0.010 0.010 0.100 0.100];
trace.breakPower_W = [0.30e6 1.20e6 2.40e6 0.0];
end
