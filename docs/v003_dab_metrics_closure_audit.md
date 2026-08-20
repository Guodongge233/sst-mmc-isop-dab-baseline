# v003 DAB loaded-closure metrics audit

## Scope

This is a metrics-only correction. It changes no controller, model, EPS
candidate, weight, gate waveform, plant capacitance, or case configuration.
No switching simulation was run. Evidence was recomputed from existing
checkpoint-derived cycle power ledgers.

## Three-state result

Loaded DAB closure now reports:

- `applicable=true|false`;
- `status=pass|fail|not_applicable`;
- legacy Boolean `dab_bridge_power_pass`, which is `false` for N/A so N/A is
  not represented as a physical pass;
- `dab_bridge_power_required_pass`, used only by overall aggregation, which
  is true for N/A and otherwise equals the physical closure result.

A closure window is applicable only when task metrics are enabled, the case
extends beyond `taskEvaluationStart_s`, and complete contiguous 20 kHz DAB
cycles cover the evaluation window. Thus a 0-0.12 s startup case with task
evaluation starting at 0.22 s is `not_applicable`, not failed.

## Integral definition

For complete DAB cycles inside the loaded window:

```text
Eerr_raw = integral(Ppri - Psec - Pcu) dt - delta(Wmag)
Eerr     = integral(Ppri - Psec - Pcu - Pnum) dt - delta(Wmag)
Ethrough = integral(0.5 * (abs(Ppri) + abs(Psec))) dt
ratio    = abs(Eerr) / Ethrough
```

The pass limit remains `ratio < 0.05`; it was not relaxed.

`Pnum` is positive numerical dissipation from module-local Tustin/Backward
Euler state updates:

```text
0.5*(Lext+Lp)*(delta Ipri)^2
+ 0.5*Ls*(delta Isec)^2
+ 0.5*Lm*(delta Imag)^2
```

Only module-local bridge-transition events are included in the selected
correction. The all-step and global-event estimates remain diagnostics. A
positive `Pnum` is a loss and is subtracted from primary input. The original
raw RMS/ratio and the earlier module-event-corrected RMS/ratio remain present
as all-window diagnostics.

Loaded-window power fields have direct terminal semantics:

```text
P_DAB_input  = mean(Ppri)
P_DAB_actual = mean(Psec)
```

They are `NaN` when closure is not applicable. Separate all-window diagnostic
means remain populated from recorded cycles; no zero is hand-filled.

## Existing-case recomputation

### E2 startup, 0-0.12 s

`E2_ac2_eps_recovery_0p12s_520uF_fixed_forecast` ends before the 0.22 s task
window. Reanalysis reused its raw checkpoint and produced:

- loaded closure: `applicable=false`, `status=not_applicable`;
- `P_DAB_input=NaN`, `P_DAB_actual=NaN`;
- retained raw diagnostic: `30.336035938 kW`, `63.200074872%`;
- retained TBE-corrected diagnostic: `6.511427715 kW`, `13.565474406%`;
- all-window diagnostic means: input `10.442132735 kW`, output
  `0.512182794 kW`;
- `dab_bridge_power_pass=false`, but aggregation-only
  `dab_bridge_power_required_pass=true`;
- `dab_control_pass=true`, `minimal_candidate_short_pass=true`, and
  top-level `pass=true`.

The earlier generated result already had top-level `pass=true`, but it
incorrectly reported `dab_control_pass=false` and
`minimal_candidate_short_pass=false` solely because the non-applicable
loaded closure was treated as a failed physical check.

### F5 loaded task, 0.22-0.90 s

`F5_ac2_energy_trajectory_full_620uF_fixed_forecast` was recomputed from its
saved complete-cycle ledger. The 0.68 s window contains 13,600 complete DAB
cycles:

| Metric | Value |
|---|---:|
| `P_DAB_input` | 1,723,947.653149 W |
| `P_DAB_actual` | 1,673,535.383668 W |
| `Eerr_raw` | 31,788.170354 J |
| `Pnum` energy | 37,430.068765 J |
| `delta(Wmag)` | 0.852923 J |
| corrected `Eerr` | -5,641.898411 J |
| `Ethrough` | 1,155,144.232518 J |
| raw closure ratio | 2.751878896% |
| corrected closure ratio | 0.488415061% |
| status | `pass` |

This validates applicability, complete-cycle integration, terminal power
semantics, and the unchanged 5% criterion on an existing loaded case.

## Whole-SST copper accounting

`P_loss_total_est_W` is estimated across the MMC input-to-DAB-primary
boundary. It does not include loss downstream inside the DAB. The whole-SST
audit therefore uses exactly:

```text
pNet = Pac - Pload - P_loss_total_est - P_DAB_copper - Pnum
```

`P_DAB_copper_W` is deducted once. `P_loss_mmc_est_W` remains diagnostic and
is not separately deducted. A synthetic exact-energy test detects either a
missing or duplicate copper deduction.

## Evidence

- `results/repaired_v003/metrics_only_dab_closure_audit/v003_dab_loaded_closure_audit.csv`
- `results/repaired_v003/metrics_only_dab_closure_audit/v003_dab_loaded_closure_audit.json`
- `tests/test_v003_dab_metrics_applicability.m`
- `tests/test_v003_repaired_w4.m`
