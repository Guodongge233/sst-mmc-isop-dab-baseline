# SST MMC ISOP-DAB Baseline

This repository contains the initial no-feedforward MATLAB/Simulink baseline for a three-phase full-bridge submodule MMC plus 24-module ISOP-DAB solid-state transformer.

## Scope

- AC input target: 10 kV MVac, three phase.
- MMC DC bus target: 20 kV.
- ISOP-DAB module count: 24.
- LVdc target: 800 V.
- Nominal load target: 2.4 MW.
- Main branch intent: baseline without AI-task prediction, without predictive feedforward, without DAB feedforward, and with MMC load feedforward disabled by default.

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

## Branch Policy

- `main`: no-feedforward baseline.
- `ForwardFeedback`: voltage-oriented DAB MPC and predictive/feedforward control work.

Do not add simulation caches, large `.mat` files, generated plots, or failed model backups to version control.
