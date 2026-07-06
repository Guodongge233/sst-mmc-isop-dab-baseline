# SST MMC ISOP-DAB Baseline

This repository contains the MATLAB/Simulink model and controller work for a three-phase full-bridge submodule MMC plus 24-module ISOP-DAB solid-state transformer. The `main` branch is the no-feedforward baseline. The `ForwardFeedback` branch adds voltage-oriented DAB MPC and predictive energy feedforward experiments.

## Scope

- AC input target: 10 kV MVac, three phase.
- MMC DC bus target: 20 kV.
- ISOP-DAB module count: 24.
- LVdc target: 800 V.
- Nominal load target: 2.4 MW.
- Main branch intent: baseline without AI-task prediction, without predictive feedforward, without DAB feedforward, and with MMC load feedforward disabled by default.
- ForwardFeedback branch intent: compare no task prediction, MMC long-horizon task prediction, and DAB short-preview voltage-MPC cases under the same 2.4 MW load trace.

The controller source still exposes `V001_MmcLoadFf` as a parameter hook, but `init/init_v001_stage3_candidate_defaults.m` sets it to `0.0` on this branch.

## Included Files

- `models/TFFMMC_fullMMC_ISOPDAB_v001.slx`
- `models/TFFMMC_fullMMC_ISOPDAB_v001_stage3_candidate.slx`
- `controllers/MPC_PR_DAB_Controller_v001.m`
- `controllers/MPC_PR_DAB_Controller_v001_stage3_candidate.m`
- `init/init_v001_stage3_candidate_defaults.m`
- `loads/CPL_Load_Current_Ref_v001_stage2.m`
- `scripts/run_v001_stage1_mmc_startup.m`
- `scripts/run_v001_stage2_isopdab_startup.m`
- `scripts/run_v001_stage3_candidate_revalidation.m`
- `scripts/run_v001_stage3_make_operating_point.m`
- `scripts/sync_v001_stage3_candidate_controller.m`
- `scripts/run_forwardfeedback_cases.m`
- `scripts/plot_forwardfeedback_results.m`

## MATLAB Setup

From the repository root:

```matlab
addpath(genpath(pwd));
cd models
```

Stage 1 MMC-only startup:

```matlab
cd ..
addpath(genpath(pwd));
results = run_v001_stage1_mmc_startup(0.2);
```

Stage 2 ISOP-DAB startup with load ramp:

```matlab
cd ..
addpath(genpath(pwd));
init_v001_stage3_candidate_defaults('full');
results = run_v001_stage2_isopdab_startup(0.45);
```

Stage 3 candidate revalidation:

```matlab
cd ..
addpath(genpath(pwd));
results = run_v001_stage3_candidate_revalidation('stage2', 0.45);
```

ForwardFeedback validation:

```matlab
cd ..
addpath(genpath(pwd));
results = run_forwardfeedback_cases("step3", 0.45, false, false);
plot_forwardfeedback_results
```

## ForwardFeedback Results

The committed high-fidelity validation uses the original `powergui` sample time of `2e-6` s and a 0.45 s run. The validation criterion used here is LVdc centered near 800 V with peak-to-peak ripple within the +/-2% voltage band width of 32 V.

| case | VdcBus mean (V) | VdcBus pp (V) | Vlv mean (V) | Vlv pp (V) | Pload (MW) | P_DAB model (MW) | phi range (rad) | pass |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| noff_voltage_mpc | 19953.718 | 833.678 | 800.074 | 10.644 | 2.399 | 2.398 | 0.01756 to 0.01912 | yes |
| ff_step2_mmc_task_preview | 19963.094 | 655.123 | 799.718 | 10.565 | 2.400 | 2.405 | 0.01744 to 0.01899 | yes |
| ff_step3_dab_short_preview | 19953.164 | 767.459 | 800.102 | 9.105 | 2.399 | 2.397 | 0.01764 to 0.01908 | yes |

Key result: MMC long-horizon task preview mainly reduces 20 kV bus ripple, from 833.7 V to 655.1 V in this run. DAB short preview gives the lowest LVdc ripple in this run, 9.1 V peak-to-peak, but it is kept as a short-time-scale actuator rather than the main long-horizon energy buffer.

Result artifacts:

- `results/forwardfeedback/forwardfeedback_summary.csv`
- `results/forwardfeedback/forwardfeedback_metric_summary.png`
- `results/forwardfeedback/task_load_trace.png`

## Branch Policy

- `main`: no-feedforward baseline.
- `ForwardFeedback`: voltage-oriented DAB MPC and predictive/feedforward control work.

Do not add simulation caches, large `.mat` files, or failed model backups to version control. The ForwardFeedback CSV and PNG result artifacts are intentionally versioned for review.
