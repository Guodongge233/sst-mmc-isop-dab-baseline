# MMC-ISOP-DAB SST Predictive Control

MATLAB/Simulink switching model for a 10 kV three-phase FBSM-MMC, a 20 kV
MVDC link, and 24 ISOP-DAB modules supplying an 800 V, 2.4 MW load.

`main` is the frozen no-feedforward baseline. Development is on
`ForwardFeedback-v002-energy-mpc`; it is intentionally not merged into `main`.

## V002 Control

The active v002 controller contains no PI loop or accumulated PI power command.
The model synchronization script rejects the retired `KpLv/KiLv`, LV fast
damping, and old direct-prediction feedforward paths.

- Task trace: used only by the MMC energy planner; never sent to the DAB.
- MMC planner: 120 ms task-energy preview.
- MMC outer loop: finite-candidate MVDC + FBSM energy MPC, 40 ms execution
  horizon, measured command-to-grid gain `0.72`.
- MMC current loop: robust finite-candidate predictive voltage selection.
- Circulating current: retained 2*w PR controller; PR is not a PI loop.
- Submodules: FBSM NLM and sorting balance.
- DAB: bidirectional LV-voltage-oriented phi-candidate MPC with measured load as
  a real-time disturbance, no task prediction, and 24-carrier interleaving.
- Load: smooth 0 to 2.4 MW ramp; final sample is 2.396 MW.

Historical v001 files remain for baseline traceability and are not the active
v002 target controller.

## Capacitances

| Parameter | Physical location | Value |
| --- | --- | ---: |
| `C0` | each FBSM capacitor | 1.8 mF |
| `C1` | each DAB primary capacitor | 720 uF |
| `C2` | each DAB secondary/LV capacitor | 720 uF |
| `24*C2` | effective parallel LV capacitance | 17.28 mF |
| MVDC buffer | dedicated 20 kV bus capacitor | 4.0 mF |

The v002 sync script verifies these values before it saves the controller.

## Validated Result

The full switching run uses `powergui` sample time `2e-6 s`. The fair regulated
comparison uses the same v002 plant, controller, load trace, initial conditions,
and 0.25 to 0.35 s window. `FF_EnableMmcLongPreview` is the only changed control
input: `0` for noFF and `1` for MMC task-energy FF.

| Metric | same-plant noFF | v002 all-MPC + MMC preview |
| --- | ---: | ---: |
| LVdc peak-to-peak, 0.25-0.35 s | 13.791 V | 11.902 V |
| LVdc min / max, 0.25-0.35 s | 792.48 / 806.27 V | 793.63 / 805.53 V |
| MVDC peak-to-peak, 0.25-0.35 s | 185.79 V | 177.46 V |
| arm-current peak after resume boundary | 592.7 A | 775.9 A |
| FBSM min / max, final 20 ms | 792.4 / 968.3 V | 989.6 / 1175.9 V |
| Vpri min / max / std, final 20 ms | 768.6 / 896.6 / 14.2 V | 766.1 / 893.9 / 13.4 V |
| phi min / max | -0.00468 / 0.02032 rad | -0.00502 / 0.02078 rad |
| phi / power-command saturation | 0.093% / 1.67% | 0.102% / 1.10% |
| active PI paths | 0 | 0 |

The task-preview controller reduces regulated LVdc peak-to-peak ripple by 13.7%
and MVDC ripple by 4.5% relative to the same-plant noFF case. The larger
system-level benefit is energy availability: noFF depletes the final FBSM
capacitor range to 792.4-968.3 V, while FF retains 989.6-1175.9 V.

Known limitation: simultaneous DAB bridge switching at 0.20 s produces a
104.72 V peak-to-peak transient during roughly the first 10 ms. From 0.25 s
through the load ramp, LVdc remains inside the +/-2% requirement. FBSM voltage
also reaches 1219.0 V during precharge, slightly above the +10% limit of
1206.7 V, before settling to 989.6-1175.9 V in the final 20 ms. The failed
sequential-module startup experiment is archived as a result artifact but is
not present in the controller.

## Files

- `models/TFFMMC_fullMMC_ISOPDAB_v002_all_MPC.slx`
- `controllers/MPC_PR_DAB_Controller_v002_all_mpc.m`
- `init/init_v002_all_mpc_defaults.m`
- `scripts/sync_v002_all_mpc_controller.m`
- `scripts/run_v002_all_mpc_make_operating_point.m`
- `scripts/run_v002_all_mpc_ff.m`
- `scripts/build_v002_sameplant_comparison.m`
- `scripts/build_v002_final_comparison.m`
- `docs/port_dimension_audit_v002.md`
- `docs/v002_validation.md`

## Run

```matlab
addpath(genpath(pwd));
init_v002_all_mpc_defaults('full');
sync_v002_all_mpc_controller(true);

% Optional reusable 0.2 s operating point. MAT files are not versioned.
run_v002_all_mpc_make_operating_point(true,0.20);

% Full switching validation and plots.
[results,data] = run_v002_all_mpc_ff(true,0.35,true);
build_v002_sameplant_comparison;
```

Generated MAT files, logs, caches, and failed model backups are excluded from
version control. The final CSV and PNG review artifacts are intentionally
versioned.
