# ac2be24 Golden Baseline And Minimal Repair

## Decision

Commit `ac2be24a702b2f11906d4f240b7c40b89233ae2d` is the golden
feasibility baseline for the no-dedicated-MVDC-capacitor SST. It is a
physically feasible near-pass, not a failed architecture.

The only current blocker is the engineering acceptance threshold
`raw arm current <= 1200 A`. The measured peak is `1222.8599 A` at
`0.298905 s`, a `1.905%` near-miss. No other controller path may be
changed until a local candidate proves a net improvement against this
baseline.

## Frozen Evidence

| Item | Frozen value |
| --- | ---: |
| Golden model SHA-256 | `d9abcd6c3cdc48efaab9f08ce92176e40b387f36da4de79d4162721ad73a571b` |
| Executed embedded chart SHA-256 | `c73ba767245b8195a19fe15ab942644749bc5e54420b88337c574e603c0c9a8a` |
| Run mode | continuous `0–0.9 s`, no operating point |
| Dedicated MVDC capacitance | `0 F` |
| LVdc | `797.917–802.124 V` |
| LVdc Vpp / RMS error | `4.207 V / 0.479 V` |
| MVDC | `19.618–20.510 kV` |
| Vpri | `768.37–886.89 V` |
| FBSM | `997.24–1161.44 V` |
| Raw arm peak | `1222.86 A @ 0.298905 s` |
| Estimated loss | `104.61 kW` |
| Final total-energy slope | `-20.443 kW` |

The model committed at `ac2be24` has the same SHA-256 as the E1 run
manifest. The `.m` controller committed beside it does not. The source that
actually executed survived in the model's Stateflow chart and has now been
extracted to `controllers/SST_Controller_v003_E1_stable_embedded.m`; its
SHA-256 exactly equals the E1 chart hash.

The E1 manifest records initializer SHA-256
`03de0a39ecc98f0de7648833ab274eed8a7c2cde9e891fb0856e66476d33ab2f`.
That exact byte snapshot is not present in Git history. This limitation is
recorded rather than hidden. The E1 manifest retains the actual case
configuration and overrides used by the run.

## Peak Event

At the nearest retained full-system sample:

| Quantity | Value |
| --- | ---: |
| Load power | `300.017 kW` |
| Grid input power | `846.977 kW` |
| Task reserve | `5.550 kJ` |
| Reserve allocated to FBSM | `5.182 kJ` (`93.4%`) |
| Reserve allocated to Vpri | `0.368 kJ` (`6.6%`) |
| `iBP / iBL` | `1182.93 / 1137.18 A` |
| B-phase common component | `1160.05 A` |
| B-phase differential component | `-45.75 A` |

The event is therefore common-arm dominated. However, the measured
common-current reference at the event is only about `20.13 A`, including a
total-energy correction saturated at `+5 A`. The reserve does not directly
command `1.16 kA`. The remaining amplification is in the discrete inserted
arm-voltage execution and must be quantified before a dynamic run.

Saved-trace replay identifies the largest preceding FBSM-target discontinuity
at `0.282163 s`: the target changes from `-0.933 kJ` to `+1.159 kJ`, an
equivalent one-millisecond slope of `2.166 MW`. The raw peak follows
`16.742 ms` later. At the peak, the physical net MMC charging power is only
`445.4 kW` (`7.43 A` per phase at the measured MVDC voltage), while the
retained arm-voltage mismatch is `1.971 kV`. This closes the chain as:

```text
reserve allocation discontinuity
    -> FBSM energy target / MMC power trajectory
    -> delayed discrete arm-voltage execution
    -> isolated B-phase common-arm peak
```

It does not support the stronger and incorrect claim that the reserve manager
directly requests a kiloampere common current.

## Regression Chronology

| Case | Raw arm peak | Higher-priority regression |
| --- | ---: | --- |
| E1 / `ac2be24` | `1222.86 A` | none; near-pass only |
| E3 | `887.57 A` | FBSM `920.63–1243.91 V` |
| E6 | lower current was not meaningful | LVdc `43.56–1159.91 V`, Vpri up to `9023.8 V` |
| E29 | `468.46 A` | DAB module 2 Vpri collapsed; AL17 undervoltage |

These later control laws are not a valid parent for production repair.
Their analysis and logging tools remain useful.

## Frozen Paths

The following E1 function bodies are immutable during the first repair:

- DAB fast LV-voltage FCS and Vpri balancing;
- FBSM module ordering/sorting;
- phase arm-pair actuator unless reserve-slew evidence is rejected and a
  separate local common-voltage candidate is opened;
- joint alpha-beta AC current MPC;
- startup topology and switching map.

Function hashes are emitted by
`results/repaired_v003/ac2_golden_freeze/ac2_golden_freeze_audit.json`.

## Current Hypothesis And Rollback

The first candidate may only govern the FBSM reserve-energy trajectory and
its consistent charging-power command. It targets the measured positive
reserve accumulation before `0.298905 s`. It intentionally leaves DAB,
Vpri balancing, module sorting, AC current MPC, and startup unchanged.

The offline one-sided charge-slew sweep selects `250 kW` as the single short
run candidate. At the old peak time it retains `63.0%` of the FBSM reserve
target (`3.265 kJ`) while removing `1.918 kJ` and capping the associated
steady charging-current consequence to `4.17 A` per phase. This is a
directional counterfactual, not a claimed dynamic peak prediction.

The candidate is discarded before a plant run if saved-trace replay cannot
show the correct direction with useful margin. It is reverted after a short
run for any P0/P1 regression, any new module collapse/saturation, or a peak
that is not safely below the threshold. A full `0–0.9 s` run is authorized
only after offline and short-window evidence targets `1150–1180 A` rather
than a marginal `1199.9 A`.

## Candidate S1 Static Qualification

Candidate `S1_ac2_fbsm_slew_250kW_0p32s` contains one production-control
mechanism: a `250 kW` one-sided positive slew limit on the FBSM share of the
preview reserve, with the matching positive MMC preview-power rate capped by
the same limit. Negative reserve release remains unchanged.

The candidate uses the exact E1 embedded load and controller interfaces,
retains `DBG[256]`, forces the nonexistent MVDC-capacitor estimate to `0 F`,
and keeps `C1 = C2 = 720 uF/module`. The actual and forecast task traces are
identical to E1; the short run ends at `0.32 s`, after the original
`0.298905 s` event and the `0.300–0.310 s` load rise.

Static qualification produced:

| Check | Result |
| --- | ---: |
| Isolated unit tests | `7/7 pass` |
| Zero-time model compile | `pass` |
| Dynamic plant execution during audit | `no` |
| Candidate model SHA-256 | `ce0040d4e97bc1886e2721618670a98eee9b75b51e68c11a7991581a412a57d1` |
| Candidate controller/chart SHA-256 | `3c5893ab150aef69f22b2a5698ffe0a96e701a447d96d1338a8b9d27fe987b98` |
| Offline direction check | `pass` |
| Offline dynamic-peak claim | `none` |

The only authorized next plant run is this one continuous `0–0.32 s`
candidate. It must include the complete raw-current record from `t=0` and is
discarded if the peak exceeds `1180 A` or any previously healthy LVdc, MVDC,
Vpri, FBSM, DAB, or AC-current path regresses.

## Candidate S1 Short-Run Result

The single continuous `0–0.32 s` switching run completed in `16133 s`. No
operating point was used and no raw-current samples were ignored.

| Quantity | `ac2be24` golden | S1 candidate |
| --- | ---: | ---: |
| Raw arm-current peak | `1222.86 A` | `327.41 A` |
| Peak time | `0.298905 s` | `0.300960 s` |
| Peak reduction | - | `73.23%` |
| Worst 20 ms phase-RMS mismatch, `0.24–0.32 s` | `10.50%` | `8.34%` |
| Worst 20 ms negative-sequence ratio | `6.39%` | `4.79%` |
| Minimum transient PF | `0.9744` | `0.9813` |
| Worst current tracking RMS | `0.893 A` | `0.692 A` |

S1 physical ranges over the short task window were:

| Path | S1 result |
| --- | ---: |
| LVdc | `798.36–802.01 V` |
| MVDC | `20.065–20.426 kV` |
| FBSM | `1071.6–1115.0 V` |
| Vpri | `797.6–890.6 V` |
| DAB phase saturation | `0%` |
| DAB power-command saturation | `0%` |
| DAB control health | `pass` |

The inherited full-case metric reports `AC truth assertion` because it uses
only `0.30–0.32 s`, which contains the nonstationary `0.3 -> 1.2 MW` load
ramp, as a steady-state PF/sequence window. It also reports final-energy
drift on this deliberately truncated transient. Neither flag is used to
promote S1. A fair four-window replay from the already saved golden and S1
data shows that the worst current-quality values all improve, while the
independent physical power bound and sensor-agreement checks pass.

S1 therefore passes the short-run funnel. Its only unresolved question is
long-horizon FBSM energy recovery. One unchanged continuous `0–0.9 s` run is
authorized to answer that question; no parameter search or additional
controller modification is authorized before it finishes.

## Candidate F1 Full-Run Result

The unchanged `250 kW` candidate completed one continuous `0–0.9 s` run in
`45830 s`. It remains physically healthy, but its raw arm-current peak is
`1209.06 A @ 0.304589 s`. This is a `1.13%` improvement from `ac2be24`, but
still a `0.76%` miss against the frozen `1200 A` acceptance threshold.
Candidate F1 is therefore rejected as the production parent; no repair is
stacked on top of it.

| Quantity | `ac2be24` | F1 `250 kW` |
| --- | ---: | ---: |
| Raw arm peak | `1222.86 A` | `1209.06 A` |
| LVdc | `797.917–802.124 V` | `798.104–801.872 V` |
| MVDC | `19.618–20.510 kV` | `19.667–20.418 kV` |
| FBSM | `997.24–1161.44 V` | `1001.14–1131.60 V` |
| Vpri | `768.37–886.89 V` | `784.72–885.01 V` |
| Final total-energy slope | `-20.443 kW` | `-16.929 kW` |
| Estimated loss | `104.61 kW` | `107.78 kW` |

All voltage, DAB, AC truth, steady three-phase-current, saturation, power
ledger, and energy-drift checks pass in F1. The sole rejection reason is the
raw-current threshold.

Exact raw-checkpoint extraction identifies the new event as `iCP` dominated:

```text
iCP / iCL                 = 1209.06 / 1184.17 A
C-phase common component = 1196.62 A
C-phase differential     = -24.90 A
FBSM reserve target      = 4.623 kJ
positive target rate     = exactly 250.0 kW (limiter active)
```

The event is still a common-arm reserve-charging event, so there is no
evidence to modify DAB FCS, Vpri balancing, FBSM sorting, AC current MPC, or
startup. The next independent candidate remains in the same one-parameter
family and is rebuilt from the golden controller.

The earlier `0–0.32 s` run used the same analytic trace but not the same
discrete forecast vector: the legacy runner generated its base prediction
knots from `linspace(0, StopTime, 72)`. This explains why its `327 A` event
did not reproduce in F1. All subsequent short runs must carry an explicit
forecast vector generated for the full `0.9 s` horizon, byte-for-byte equal
to the full-run input; `StopTime` may no longer alter the prediction data.

## Independent Candidate B

Candidate B was rebuilt by restoring the golden controller and golden model,
then applying only the same positive FBSM reserve-charge governor with a
`200 kW` limit. It is not based on the rejected F1 control state. The diff
against the extracted golden controller is limited to the nonexistent MVDC
energy constant and this one governor call/parameter; all protected DAB,
sorting, AC-current, circulating-current, and startup function hashes match.

F1 raw-checkpoint extraction shows that the `1209.06 A` event is isolated:
the next independent raw peak, at least `2 ms` away, is only `569.33 A`.
Offline application of the `200 kW` limit to F1's already limited target
reduces the FBSM reserve target at the event by another `1.072 kJ`, from
`4.623 kJ` to `3.551 kJ`. This establishes direction but does not claim a
dynamic-current prediction.

The exact F1 full-horizon prediction was exported as `112` explicit samples.
The human-readable CSV and exact binary fixtures are both retained:

```text
CSV SHA-256    = 2d7d6c64c5215be4766ab88d8631d089e31d5ca31751ea8ed2151708d8214bc3
MAT SHA-256    = dedfef26974203fb6e506ba719b4dd214c23e995d9c1a141d380918c83d09a3b
time range     = 0–0.9 s
```

S2 had already executed from the CSV before the binary fixture was added.
CSV decimal round-trip therefore means its runtime vector is not bit-exact
to F1. The maximum differences are only `4.7184e-16 s`, `4.6566e-9 W`, and
`2.7649e-10 W` in time, power, and sigma. Exhaustive replay over every `1 us`
query point through `0.341 s` gives identical lookup intervals and a maximum
interpolated-power difference of `1.4668e-8 W`. Repeating a `4.4 h` switching
run for this numerical roundoff is not justified. The F2 full run instead
loads the MAT fixture, which is bit-exact to F1's runtime arrays.

Static qualification is `7/7` tests plus a passed zero-time compile. The
candidate controller/chart SHA-256 is
`747e9a04a3d32ece555e996a4c064b6b270b52df03875bbf0f6fea2339c8d767`;
the candidate model SHA-256 is
`20a3e4454a941b77bc1797b632c3a72ca7c0150d3119191f0ccd49dcf53b2db4`.

## Candidate S2 Short-Run Result

The independent `200 kW` candidate completed one continuous `0–0.32 s`
switching run in `15837 s`, with raw current retained from `t=0`. The isolated
reserve-charging peak around `0.30 s` is absent; the run-wide maximum is the
bounded startup event `316.63 A @ 0.054946 s`.

| Quantity | `ac2be24` golden | S2 `200 kW` |
| --- | ---: | ---: |
| Raw arm-current peak | `1222.86 A` | `316.63 A` |
| LVdc | `797.917–802.124 V` | `798.413–801.456 V` |
| MVDC | `19.618–20.510 kV` | `20.071–20.361 kV` |
| FBSM | `997.24–1161.44 V` | `1067.35–1109.12 V` |
| Vpri | `768.37–886.89 V` | `791.57–884.72 V` |
| Worst 20 ms phase-RMS mismatch | `10.50%` | `9.93%` |
| Worst 20 ms negative sequence | `6.39%` | `5.60%` |
| Minimum transient PF | `0.9744` | `0.9751` |
| Worst current tracking RMS | `0.893 A` | `0.797 A` |

All short-window P0/P1 paths, independent AC power checks, DAB health, and
the fair four-window AC non-regression checks pass. No production controller
path other than the one-sided FBSM reserve-charge limit changed. Stage B is
therefore complete and exactly one `F2` continuous `0–0.9 s` validation is
authorized with the bit-exact MAT forecast fixture. No parameter search or
additional control modification is authorized before F2 completes.

## Candidate F2 Full-Run Result

F2 completed one continuous `0–0.9 s` switching run in `46171 s`. It met the
raw-current objective, but it is rejected under the non-regression contract:

| Quantity | `ac2be24` golden | F2 `200 kW` |
| --- | ---: | ---: |
| Raw arm-current peak | `1222.86 A` | `1186.93 A @ 0.613741 s` |
| Original `0.28–0.32 s` peak | `1182.93 A` | `313.03 A` |
| LVdc | `797.917–802.124 V` | `798.223–801.649 V` |
| MVDC | `19.618–20.510 kV` | `19.526–20.562 kV` |
| FBSM | `997.24–1161.44 V` | `881.18–1262.58 V` |
| Vpri | `768.37–886.89 V` | `785.35–884.72 V` |
| DAB primary raw peak | `279.36 A` | `285.685 A` |
| DAB primary peak limit | `285.220 A` | `285.220 A` |

The current objective is a real improvement, but the FBSM voltage excursion
is a P1 regression and the DAB peak exceeds its derived module rating by
`0.465 A`. F2 is therefore not promoted and is not a parent for subsequent
production work.

### F2 Regression Cause

The candidate governor was intended to limit only positive FBSM reserve
charging, but its implementation tested only `delta > 0`. When the FBSM
target was negative and moved upward toward zero, the same test incorrectly
limited that recovery to `+200 kW`. The negative target therefore remained
artificially depressed and directly entered both `wFbsmTarget` and the MMC
energy/current MPC paths.

Exact checkpoint extraction and saved-trace replay show:

```text
first FBSM low violation   = 0.517395 s
first FBSM high violation  = 0.530863 s
late raw-arm peak          = 0.613741 s
DAB primary-current peak   = 0.642969 s
FBSM minimum / maximum     = 0.659369 / 0.660602 s
```

Every late regression event lies within `2 ms` of an exact `+200 kW`
rate-limited update while the target is negative. Across `0.45–0.70 s`, this
misclassified negative-recovery limiter is active for `0.160172 s`. The
original `0.28–0.32 s` positive-reserve event is outside this condition.

At the exact F2 current peak, `iBP = -1186.93 A` and `iBL = -1010.73 A`;
the B-phase common component is `-1098.83 A`, while the differential
component is `176.20 A`. The event therefore remains common-energy dominated,
but it is a new late event produced in the wrongly held negative-target
region, not the original positive reserve-charge event.

The next independent candidate must again be rebuilt from `ac2be24`. Its
single mechanism is a sign-domain correction: rate-limit accumulation only
while the requested FBSM reserve is positive; every negative target and its
recovery follow the raw task manager. DAB FCS, Vpri balancing, FBSM sorting,
AC-current MPC, circulating MPC, and startup remain unchanged.

## Symmetric Route Repair

The sign-domain candidate was rejected before dynamic validation because a
positive-only governor is not a general production control law. Its F3 run
was aborted immediately and commit 370222a reverted the candidate.

The golden task manager contains a simpler root cause. It computes a
bidirectional finite-candidate executable energy state, eHold, from the
selected reserve-power trajectory. It nevertheless sends the discontinuous
terminal command, eCommandHold, to FBSM/Vpri allocation and the MMC plant.
The planner therefore bypasses its own executable trajectory.

The new independent candidate changes only that route:

~~~matlab
[dEMvdc,dEFbsm,dEVpri] = allocate_reserve(eHold,...);
eReserve = eHold;
~~~

No limiter, new parameter, sign branch, MPC weight, or phase-specific logic
is added. The positive and negative directions use the same existing MPC
state equation. DAB FCS, Vpri balancing, FBSM sorting, AC-current MPC,
circulating-current MPC, startup, and the physical model remain golden.

Offline full-task average-energy replay gives FBSM
1082.89-1117.29 V, Vpri 816.75-862.80 V, and zero allocation error.
The candidate trajectory's largest 1 ms step is 279.24 J, compared with
9.515 kJ for the bypassed terminal command. This proves the data-path
correction and bidirectional bounded trajectory, but does not claim a plant
current reduction. One continuous 0-0.32 s switching validation is the next
and only authorized dynamic run.

## Symmetric Route Short-Run Result

S4 completed one continuous `0-0.32 s` switching run in `15911 s` using the
bit-exact full-horizon forecast fixture. The production change remains only
the route from `eCommandHold` to the existing bidirectional MPC executable
state `eHold`; there is no upper/lower-arm, phase, or sign-specific control
branch.

| Quantity | `ac2be24` golden | S4 symmetric route |
| --- | ---: | ---: |
| Raw arm-current peak | `1222.86 A` | `312.12 A @ 0.029545 s` |
| LVdc | `797.917-802.124 V` | `798.498-801.560 V` |
| MVDC | `19.618-20.510 kV` | `19.959-20.341 kV` |
| FBSM | `997.24-1161.44 V` | `1061.2-1104.6 V` |
| Vpri | `768.37-886.89 V` | `792.44-883.59 V` |
| DAB primary raw peak | `279.36 A` | `200.21 A` |
| DAB secondary raw peak | not retained | `204.79 A` |
| Phi / power-command saturation | `0 / 0` | `0 / 0` |

The raw one-cycle phasor calculation reports `18.53%` phase-RMS mismatch,
`10.78%` negative sequence, and `0.9264` PF in `0.30-0.32 s`. Those values
are retained, but the same calculation on the commanded current gives
`18.83%`, `10.82%`, and `0.9264`. During that single cycle the common
reference envelope rises continuously from `32.66 A` to `102.65 A`; a
steady-state one-cycle DFT therefore measures the non-periodic envelope as
apparent sequence/PF content.

Reference-aware checks separate this windowing effect from controller
execution:

```text
candidate current-tracking RMS                 = 0.858 A
golden current-tracking RMS                    = 0.893 A
candidate residual negative/reference positive = 0.3205%
golden residual negative/reference positive    = 0.7559%
candidate actual/reference phase-metric gap    = 0.31 percentage point
golden actual/reference phase-metric gap       = 1.20 percentage points
candidate actual/reference negative-metric gap = 0.19 percentage point
golden actual/reference negative-metric gap    = 0.75 percentage point
candidate zero-sequence ratio                  = 6.68e-17
```

Thus the unchanged AC MPC follows its nonstationary reference at least as
well as the golden controller. All short-window physical voltage paths,
power checks, DAB health, saturation checks, forecast identity, and raw
current retention pass. S4 authorizes exactly one continuous `0-0.9 s` F4
validation. Full-run validation remains necessary because the short run
cannot prove the later full-load, task-down, and recovery intervals.
