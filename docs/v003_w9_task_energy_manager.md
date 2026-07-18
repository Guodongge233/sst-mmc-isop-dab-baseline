# V003 W9 Task-Energy Manager

## Scope

W9 implements the task-oriented robust energy reference governor without
changing the repaired no-preview plant or inner controllers. Prediction enters
the MMC energy hierarchy only. The voltage-oriented DAB finite-candidate MPC
uses real-time `Vlv`, `Vpri`, current, and load measurements and receives no
forecast term.

The two independent sources are:

- physical load truth in `Actual_Load_Trace_v003_phase01.m`;
- fixed-size forecast parameters `PredTime/PredPower/PredSigma[1x128]`,
  `PredN`, `PredValid`, `PredTimestamp`, and `TaskCancel`.

No-preview and preview use the same production controller. With
`V003_TaskPreviewEnable=0`, reserve energy, its three allocations, and the
reserve-rate action are exactly zero at every tested sample.

## Identified Basis

The W8 repaired full-switching identification supplies:

| Quantity | Value |
|---|---:|
| MMC energy-equivalent lead | 12.093 ms |
| MMC 2% settling time | 20.546 ms |
| MMC path gain | 0.999241 |
| DAB energy-equivalent lead | 0.790 ms |
| Supervisor sample | 1 ms |
| Candidate blocks | 4 x 6 ms |
| Execution horizon | 24 ms |

The unsupported v002 constants `37 ms`, `0.72`, `40 ms`, `120 ms`, and fixed
`60 kJ` are not used by the W9 manager.

## Controller

`v003_task_energy_manager_core.m` computes bidirectional robust task energy
using `kSigma=1.645`. At every 1 ms update it recomputes actual up/down
headroom from the measured 20 kV MVDC voltage, all 132 FBSM capacitor
voltages, and all 24 Vpri voltages. Only 70% of physical headroom is usable.

The manager enumerates 81 four-block sequences with increments
`{-75,0,+75} kW`. It predicts grid power, reserve delivery, buffer limits, an
arm-current proxy, movement, and loss. It returns safe saturation, slack,
infeasible status, and a scheduler curtailment request when the robust target
cannot be executed. The selected reserve-rate trajectory is passed to the MMC
physical-energy FCS-MPC, preventing the normal energy-balance term from
opposing planned charging. It is not `Ppred*Kff`.

The robust reserve reference and its predicted delivery state are deliberately
separate. `EreserveTask` is the command; full-switching measured MVDC/FBSM/Vpri
energy determines whether the plant actually establishes it on time.

Each 6 ms source-power block is integrated with its start/end average. This
avoids the former block-end rectangle assumption, which understated a 1.2 MW
step deficit by almost a factor of two. The resulting 5 ms perfect-preview
requirement (`6.355 kJ`) agrees with the W8 first-order estimate
`1.2 MW * 5.252 ms = 6.302 kJ`.

## Offline Audit

| Scenario | Ramp | Pre-event reserve | Peak reserve | Peak robust up-energy | Infeasible ratio |
|---|---:|---:|---:|---:|---:|
| no preview | 5 ms | 0 J | 0 J | 0 J | 0% |
| perfect preview | 5 ms | 6.355 kJ | 6.355 kJ | 6.355 kJ | 0% |
| preview, 10% sigma | 5 ms | 13.361 kJ | 14.071 kJ | 14.071 kJ | 4.564% |
| task cancellation | 5 ms | 4.494 kJ | 4.494 kJ | 4.494 kJ | 0.415% |
| forecast dropout | 5 ms | 4.494 kJ | 4.785 kJ | 4.785 kJ | 0.415% |
| perfect preview | 100 ms | 0.584 kJ | 2.415 kJ | 2.415 kJ | 0% |

All scenarios have allocation closure error `0 J`. Cancellation and dropout
return the reserve command to `0 J`; cancellation falls back to measured base
load instead of incorrectly assuming total load is zero. The 10% uncertainty
case correctly exposes a `4.838 kJ` maximum execution slack and curtailment
request rather than silently claiming feasibility.

The standard 100 ms ramp is not an energy-saving case. Its load energy is
identical with and without preview, and its robust dynamic reserve is only
2.415 kJ because the repaired MMC is much faster than the ramp. It remains a
non-degradation test. Any claimed advantage must come from a justified fast
task edge, an upstream slew constraint, reduced required storage, or increased
admissible task ramp, never from weakening no-preview.

## Runtime Evidence

The 250 us full-switching runtime coverage with an explicit 30 ms forecast
entered the nonzero preview path:

| Metric | Value |
|---|---:|
| reserve reference max | 757.331 J |
| robust up-energy max | 757.331 J |
| infeasible ratio | 0% |
| DAB preview input | exactly 0 W |
| raw six-arm current peak | 177.992 A |
| case pass | true |

This short run is code-path evidence only, not task-transient performance
evidence.

## Verification

Commands:

```matlab
summary = run_v003_w9_task_energy_audit();
out = runtests('tests');
assertSuccess(out);
```

Results:

- `57/57` repository tests pass;
- 250 us no-preview metric smoke passes with exact zero manager action;
- 250 us nonzero-preview runtime coverage passes;
- synchronized production model saves and compiles.

Artifacts:

- `results/repaired_v003/W9_task_energy_manager/W9_task_energy_summary.csv`
- `results/repaired_v003/W9_task_energy_manager/W9_task_energy_manager.png`
- `results/repaired_v003/W9_preview_nonzero_runtime_250us/`

## Open Work

W9 does not yet establish a paper-ready performance advantage. W10 must use a
W8-calibrated average model to freeze the fair comparison set, then W11 must
run selected continuous full-switching no-preview/preview cases and verify
actual buffer-energy acquisition, LVdc improvement, arm-current/loss costs,
forecast errors, and all hard constraints.
