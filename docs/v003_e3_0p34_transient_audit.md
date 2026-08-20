# V003 E3 0.34 s Endpoint-Transient Audit

## Scope

This is an offline audit of the saved continuous E3, S6, and E2 traces. It
does not run a switching simulation and does not change any controller,
model, case configuration, threshold, or runner rule.

The literal E3 runner result remains `FAIL`: its last 20 ms violates the
steady-window AC-balance and energy-slope limits. The evidence below shows
that this is an endpoint-classification issue, not evidence of a new E3 DAB
failure or an uncommanded MMC/FBSM drift.

## Sources

- E3 result: `results/repaired_v003/E3_ac2_eps_full_plan_0p34s_520uF_fixed_forecast`
- S6 result: `results/repaired_v003/S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast`
- E2 result: `results/repaired_v003/E2_ac2_eps_recovery_0p52s_520uF_fixed_forecast`
- E3 controller: `controllers/SST_Controller_v003_e3_eps_full_plan.m`
- Task-energy governor: `controllers/v003_task_energy_trajectory_core.m`
- Metrics runner: `scripts/run_v003_ac2_minimal_case.m`
- Reproducible offline audit: `scripts/audit_v003_e3_0p34_transient.m`

The audit reads the saved MAT files only. `pMmcPreview` is reconstructed from
the logged task sequence and controller update time using the executable
governor law

```text
pRate(k+1) = sat(pRate(k) + 75 kW*s1, +/-1.2 MW), s1 in {-1,0,+1}.
```

## Control Semantics

The task-energy governor is MMC-only. It samples four 6 ms forecast blocks at
preview offsets of 3, 9, 15, and 21 ms. It returns the executable reserve
state `eHold`, its rate `pMmcPreview`, and allocations to MVDC, FBSM, and Vpri.
Because the dedicated MVDC capacitor is absent, its allocation is zero.

The E3 controller applies the trajectory through

```text
wFbsmTarget = wFbsmRef + dETaskFbsm
wMmcTarget  = wFbsmTarget + wMvdcTarget + wVpriTarget
wPred       = wNow + H*(pGridCandidate - pDab - pLoss)
```

and its MMC candidate cost includes both the target error
`(wPred-wMmcTarget)` and the rate consistency term
`pGridCandidate-pDab-pLoss-pMmcPreview`. Therefore a negative instantaneous
`pMmcPreview` does not erase energy requested earlier: if actual stored energy
is still below the preview-created target, the MMC MPC continues catch-up
charging while that target is being unwound.

Task preview is not injected into the DAB path. The saved E3 analysis reports
`DAB_task_preview_abs_max_W = 0`.

## Load And Forecast Timing

The configured load profile around the audited interval is:

| Interval (s) | Load command | Meaning |
|---|---:|---|
| 0.210-0.220 | 0 to 0.300 MW | Smooth ramp |
| 0.220-0.300 | 0.300 MW | Plateau |
| 0.300-0.310 | 0.300 to 1.200 MW | Smooth ramp |
| 0.310-0.380 | 1.200 MW | Plateau |

Thus `0.320-0.340 s` is one complete 50 Hz cycle taken 10 to 30 ms after the
1.2 MW plateau begins. The load itself is no longer ramping, but the preview
energy target, stored-energy error, and MMC grid-power command are still
moving substantially.

Selected saved-trace samples are:

| t (s) | Load profile (MW) | Forecast now/end (MW) | pMmcPreview (MW) | FBSM target/actual reserve (kJ) | Pgrid cmd/actual (MW) | Pdab pri/sec (MW) | Loss (kW) |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 0.2800 | 0.300 | 0.300 / 0.310 | 0.000 | -0.775 / +0.456 | 0.375 / 0.374 | 0.392 / 0.403 | 77.963 |
| 0.2900 | 0.300 | 0.300 / 1.200 | +0.225 | -0.013 / +0.301 | 0.375 / 0.376 | 0.435 / 0.354 | 78.291 |
| 0.3000 | 0.300 | 0.497 / 1.200 | +0.225 | +2.043 / +0.172 | 0.375 / 0.375 | 0.263 / 0.188 | 86.602 |
| 0.3100 | 1.200 | 1.200 / 1.200 | +0.075 | +3.721 / -2.032 | 0.675 / 0.653 | 1.142 / 1.043 | 104.898 |
| 0.3198 | 1.200 | 1.200 / 1.200 | -0.225 | +4.067 / -5.468 | 1.300 / 1.252 | 1.318 / 1.230 | 90.063 |
| 0.3400 | 1.200 | 1.200 / 1.200 | -0.150 | -0.799 / +0.072 | 1.650 / 1.653 | 1.313 / 0.877 | 88.542 |

At `0.3198 s`, the FBSM reserve error is still `+9.535 kJ`, despite the
trajectory rate already turning negative. By `0.3400 s`, the target has
crossed below zero and the error is `-0.871 kJ`. The final 20 ms therefore
cuts directly through catch-up and reversal of the commanded trajectory.

## Final-Window Power Closure

For the exact `0.320-0.340 s` window:

| Quantity | Mean or slope |
|---|---:|
| Pgrid command | 1.616682 MW |
| Pgrid actual | 1.623025 MW |
| Pload | 1.199932 MW |
| Pdab primary input | 1.231027 MW |
| Pdab secondary output | 1.180603 MW |
| Estimated SST loss | 81.481 kW |
| `Pgrid-(Pload+loss)` | +341.611 kW |
| `dW_FBSM/dt` | +310.412 kW |
| `dW_total/dt` | +323.247 kW |
| Power-surplus minus total-energy slope | +18.365 kW |

The energy slope accounts for 94.624% of the measured grid surplus; the
remaining residual is 5.376% of that surplus. FBSM energy is 96.030% of the
total stored-energy slope. The saved whole-energy decomposition also gives
approximately `+11.025 kW` in Vpri and `+1.822 kW` in arm inductors, with
negligible LVdc and DAB-inductor slopes.

This is positive, commanded storage charging. It is not an FBSM drift with no
corresponding power command: the grid command rises from 1.300 to 1.650 MW
over this same 20 ms while the load remains near 1.200 MW.

The 10/20/40 ms trailing windows ending at `0.340 s` show why a single endpoint
number is insufficient:

| Window | dW_FBSM/dt (kW) | dW_total/dt (kW) | Grid surplus (kW) | RMS mismatch | Negative sequence | PF |
|---:|---:|---:|---:|---:|---:|---:|
| 10 ms | +379.595 | +396.734 | +439.565 | 1.011% | 0.557% | 0.999825 |
| 20 ms | +310.412 | +323.247 | +341.611 | 3.316% | 2.185% | 0.996479 |
| 40 ms | -42.871 | -42.032 | +37.454 | 6.024% | 4.681% | 0.916998 |

The 40 ms window also contains the 0.300-0.310 MW-scale load ramp, so its
phasor/PF values are deliberately retained as transient diagnostics rather
than interpreted as stationary power quality.

## Historical Comparison

The same `0.320-0.340 s` calculations are:

| Case | dW_FBSM/dt (kW) | dW_total/dt (kW) | Grid surplus (kW) | RMS mismatch | Negative sequence | PF |
|---|---:|---:|---:|---:|---:|---:|
| E3 | +310.412 | +323.247 | +341.611 | 3.316% | 2.185% | 0.996479 |
| S6 | +310.097 | +322.779 | +341.820 | 3.414% | 2.257% | 0.996351 |
| E2 | +309.073 | +322.030 | +339.806 | 2.947% | 2.018% | 0.996515 |

The common magnitude and sign across all three controllers show that the
final-window energy result is not introduced by E3 recovery. E3 and E2 also
have identical FBSM and total-energy slopes over `0.300-0.3198 s`, before the
first E3 recovery decision.

Historical traces continue beyond the E3 truncation. Their energy trajectory
reverses rather than drifting monotonically:

| Case/window | dW_FBSM/dt (kW) | dW_total/dt (kW) |
|---|---:|---:|
| S6 0.340-0.360 | +91.007 | +75.980 |
| S6 0.360-0.380 | -231.294 | -242.753 |
| E2 0.340-0.360 | +108.106 | +101.909 |
| E2 0.360-0.380 | -247.415 | -256.700 |

S6 reaches `+4.443/+7.734 kW` FBSM/total slopes and `1.162%/0.657%`
RMS-mismatch/negative-sequence ratios in `0.440-0.460 s`. That interval also
contains the known S6 DAB current-screening event, so it is used here only to
establish the MMC/AC trajectory timing, not to qualify S6 as an all-constraint
solution.

## Three-Phase Current Semantics

For `0.320-0.340 s`, measured and reference values are:

| Metric | Measured current | Current reference |
|---|---:|---:|
| RMS A/B/C (A) | 94.632 / 92.165 / 95.283 | 94.031 / 91.793 / 94.849 |
| RMS mismatch | 3.3158% | 3.2658% |
| Negative-sequence ratio | 2.1845% | 2.1107% |

The measured current follows its nonstationary reference with `2.066 A` RMS
tracking error. The current amplitude changes appreciably within the one-cycle
window because the MMC power command rises by 350 kW. A stationary 50 Hz
phasor estimator therefore reports nearly the same apparent imbalance in the
reference itself. This is not evidence of a phase/sign/permutation defect.

The independent arm-current identity remains intact:

```text
Iabc = [iAL-iAP, iBL-iBP, iCL-iCP]
```

Its maximum residual is `1.587e-7 A`, and `max(abs(iA+iB+iC))` is
`2.842e-14 A` in the final cycle.

## Runner Semantics

The runner computes current balance over

```text
last min(20 ms, max(5 ms, 0.60*stopTime))
```

and task-energy drift over

```text
stopTime-finalEnergyWindow_s ... stopTime
```

without checking whether the power command or energy target is stationary.
For this case both become `0.320-0.340 s`. It is exactly one electrical cycle,
but it is not a steady operating cycle: the current-reference amplitude and
the commanded storage trajectory are changing within it.

No threshold or runner gate is changed in this audit. The semantic conclusion
is only that these literal failures cannot be used to reject the E3 DAB
mechanism at a deliberately truncated diagnostic endpoint.

## E3 DAB Result Preserved

The E3 result through `0.340 s` remains:

- full-plan violation at recovery: `0.300310094169898 -> 0`;
- first recovery decision: `0.319800 s`, module 14, 16 feasible candidates;
- primary DAB peak: `250.710370 A`;
- secondary DAB peak: `254.711105 A`;
- LVdc: `797.538664-803.838514 V`;
- Vpri: `795.189399-886.863506 V`;
- FBSM: `1045.127628-1125.853506 V`;
- no selected post-action violation and no DAB preview injection.

These are all hard-path passes in the available 0.34 s trace. This audit does
not claim that E3 has passed the later historical E2/S6 fault interval.

## Decision

The saved evidence supports an endpoint transient and commanded task-energy
action. It does not support changing MMC, task preview, or E3 before the next
dynamic validation.

The next economical E3 run should be continuous `0-0.47 s`, which covers the
historical E2 failure at approximately `0.4597 s`. That run is a DAB recovery
diagnostic, not a final steady-state verdict, because the 1.2-to-2.4 MW load
ramp continues until `0.480 s`. A later endpoint such as `0-0.52 s` is needed
to apply the existing final energy/AC gates to a post-ramp plateau.

## Generated Evidence

- `results/repaired_v003/E3_0p34_transient_audit/audit_summary.json`
- `results/repaired_v003/E3_0p34_transient_audit/load_segments_0p21_0p34.csv`
- `results/repaired_v003/E3_0p34_transient_audit/E3_task_power_energy_timeline.csv`
- `results/repaired_v003/E3_0p34_transient_audit/sliding_windows_0p26_0p34.csv`
- `results/repaired_v003/E3_0p34_transient_audit/complete_20ms_cycle_audit.csv`
- `results/repaired_v003/E3_0p34_transient_audit/E3_S6_E2_window_comparison.csv`
- `results/repaired_v003/E3_0p34_transient_audit/E3_task_energy_power_0p22_0p34.png`
- `results/repaired_v003/E3_0p34_transient_audit/E3_sliding_10_20_40ms_0p26_0p34.png`
- `results/repaired_v003/E3_0p34_transient_audit/E3_S6_E2_complete_cycle_comparison.png`
- `results/repaired_v003/E3_0p34_transient_audit/E3_phase_currents_and_references_0p30_0p34.png`
