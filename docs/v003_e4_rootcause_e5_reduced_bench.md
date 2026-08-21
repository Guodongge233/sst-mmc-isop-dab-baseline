# E4 Root Cause and Isolated E5 Reduced-Bench Evidence

## Scope

This package diagnoses the failed E4 full-SST run from saved data, builds a
four-module switched ISOP-DAB bench, and validates one isolated E5 algorithm
mechanism on that bench. No new full-SST switching simulation was run.

The S6 production controller and model remain unchanged. E5 is an isolated
candidate awaiting review; it is not claimed as a 24-module dynamic pass.

## E4 failure identity

- Source case: `E4_ac2_eps_allocator_0p52s_520uF_fixed_forecast`
- Source commit: `f16d425d6dff88fe8539039f05590e138b843461`
- Controller: `controllers/SST_Controller_v003_e4_eps_allocator.m`
- Model: `models/TFFMMC_fullMMC_ISOPDAB_v003_ac2_e4_eps_no_mvdc.slx`
- C1: 720 uF/module
- C2: 520 uF/module; equivalent LV capacitance 12.48 mF
- Dedicated 4 mF MVDC capacitor: absent
- DAB task preview: zero

The continuous 0--0.52 s run retained healthy LVdc, MVDC, Vpri, FBSM, AC and
power-ledger paths, but failed the DAB current limits:

| Quantity | Result | Limit |
|---|---:|---:|
| IdcL first exceed, module 14 | 291.313067 A at 0.455977 s | 285.219542 A |
| IdcL peak, module 14 | 404.121350 A at 0.481848 s | 285.219542 A |
| Isec peak, module 14 | 405.692446 A at 0.481838 s | 296.984848 A |
| E4 substitutions | 2020 module actions | diagnostic |
| E4 unresolved actions | 1553 module actions | diagnostic |
| Final delta | module 14 at level 2 | expected zero when no substitute is needed |

## Exact root cause

E4 changed the physical bridge waveform but not the outer power model.

The outer controller continued to use

```text
Pmodel = sum_j dab_power_sps(phi_j)
```

while the plant gates used

```text
vbridge_j = dab_eps_gates(phi_j, delta_j).
```

Thus, a newly selected `delta` changed primary and secondary power after the
outer SPS decision. The measured power bias could only correct the previous
waveform one cycle later. The next outer decision then changed `phi` to recover
the unmodelled power difference, while the fixed-phi allocator expanded
`delta` to limit the newly predicted current. This is the observed positive
feedback between the SPS phase planner and EPS allocator.

The saved trace establishes the sequence:

1. First recorded E4 substitution count: 0.313550 s.
2. First recorded empty feasible set: 0.415450 s.
3. First actual two-side current exceed: 0.455977 s.
4. Module 14 peak cycle: decision 0.481800 s, IdcL peak 0.481848 s.

Repeated MATLAB Function evaluations at one timestamp overwrite the first-call
candidate DBG values. Therefore the first two timestamps are exact recorded
event times, while their reconstructed candidate rows are explicitly
final-sample-conditioned one-step evidence, not bit-exact historical choices.

The candidate predictor also underpredicted the next actual peak, especially
when `delta` changed: mean primary error was -71.528 A for 1625 delta-only
transitions. This is a consequence of applying a fixed-phi replacement after
an SPS-only outer power decision; it is not candidate-generation failure.
Candidate generation remained complete. Empty feasible sets and later current
misses followed the initial model inconsistency.

The manifest description was separately corrected to describe E4 as a
symmetric fixed-phi EPS replacement. This metadata fix does not touch S6 or any
control equation.

## Four-module switched bench

The reduced model is `models/ISOP_DAB_4cell_v003_e45_switched.slx`. It contains
four physical DAB modules connected input-series/output-parallel, 32 switched
IGBT devices, module interleaving, and cycle-boundary command latching.

Physical parameters are unchanged per module:

| Parameter | Value |
|---|---:|
| C1 | 720 uF |
| C2 | 520 uF |
| Equivalent LV capacitance | 2.08 mF |
| Switching frequency | 20 kHz |
| Gate step | 1 us |
| Turns ratio | 25/24 |
| External inductance | 2.5 uH |
| Primary leakage | 5.3 uH |
| Secondary leakage | 5.0 uH |
| Magnetizing inductance | 0.5 mH |
| Primary/secondary winding resistance | 5.0/4.8 mOhm |
| Switch on-resistance | 1.0 mOhm |

Modules `[4, 6, 14, 17]` were selected automatically from the saved S6/E4
window so that the bench contains the S6 module-4 peak and E4 module-14 failure.
Total power and load are scaled by 4/24. The recorded MVDC/LV environment and
outer SPS command trajectory are replayed; the DAB bridges, capacitors,
transformers, currents and gate transitions remain switched physical states.

This bench validates modulation, current, power and capacitor consequences. It
does not independently validate the full MMC or the full-SST LVdc closed loop.

The same bench reproduced the regression:

| Case | IdcL peak | Isec peak | Delta max/final | Substitutions | Unresolved |
|---|---:|---:|---:|---:|---:|
| S6 SPS | 280.342890 A | 280.460074 A | 0 / 0 | 0 | 0 |
| E4 fixed-phi EPS | 390.953297 A | 428.801710 A | 8 / 6 | 1258 | 802 |

E4 therefore raised the reduced-bench primary peak by 39.455% and secondary
peak by 52.892%. The bench reproduces the sustained delta/unresolved growth and
current degradation; this is not a bench-created S6 failure.

## E5 mechanism

E5 keeps the S6 LVdc energy objective, Vpri zero-sum balancing, phi planner,
interleaving, latch timing and all weights. It separates the S6 SPS plan state
from the physical waveform that realizes that plan.

For each module, the approved coupled state is

```text
x = [IdcL, Isec/n].
```

The measured state is propagated through the held waveform to that module's
own next carrier boundary. For a candidate `u=(phi,delta)`, the same coupled
piecewise-RL model then predicts one complete 50 us cycle, both terminal
currents, both peaks, and primary/secondary cycle power.

If the original SPS waveform is current-feasible, E5 returns exactly
`(phiPlan,0)` and its gates are bit-equivalent to S6. If it is not feasible,
E5 enumerates the symmetric grid

```text
phi = -levelLimit : levelLimit
delta = 0 : 2 : 24
```

with at most 195 candidates. Among candidates feasible on both current sides,
selection is lexicographic:

```text
1. min hypot(Ppri-Ppri_SPS, Psec-Psec_SPS)
2. min max(Ipk_pri/Ilim_pri, Ipk_sec/Ilim_sec)
3. min phi movement
4. min delta movement
5. min delta.
```

This is one modulation-realization mechanism, not a second power planner. If no
candidate is feasible, E5 returns the original SPS waveform with `delta=0` and
records `unresolved`; it does not retain or expand a residual-minimizing delta.
This prevents the failed E4 delta accumulation without pretending an empty
feasible set has become safe.

At the S6 module-4 decision at 0.456700 s:

| Quantity | SPS plan | E5 waveform |
|---|---:|---:|
| phi level | 3 | 3 |
| delta level | 0 | 2 |
| predicted IdcL peak | 291.916721 A | 226.964565 A |
| predicted Isec peak | 286.133613 A | 220.969112 A |
| predicted primary power | 140.985524 kW | 138.819733 kW |
| predicted secondary power | 140.500785 kW | 138.347029 kW |

Seventeen of 195 candidates were feasible. The selected two-side power-error
norm was 3.054393 kW. Delta returned to zero on the next safe cycle.

## Reduced switched results

| Metric | S6 SPS | E4 failed allocator | E5 candidate |
|---|---:|---:|---:|
| IdcL peak | 280.342890 A | 390.953297 A | 275.235013 A |
| Isec peak | 280.460074 A | 428.801710 A | 282.407404 A |
| IdcL RMS max | 90.320137 A | 93.648111 A | 90.318175 A |
| Isec RMS max | 93.272444 A | 99.244949 A | 93.271436 A |
| LVdc min/max | 797.101498/804.964467 V | 796.917584/804.964467 V | 797.101498/804.964467 V |
| Vpri min/max | 769.287579/918.717607 V | 755.800662/918.717607 V | 769.287579/918.717607 V |
| Mean primary power | 259.644138 kW | 259.139629 kW | 259.643312 kW |
| Mean secondary power | 250.771251 kW | 250.603766 kW | 250.770669 kW |
| Delta max/final | 0/0 | 8/6 | 2/0 |
| Substitutions/unresolved | 0/0 | 1258/802 | 1/0 |

E5 lowered the primary peak by 5.107877 A (1.822%) relative to S6 without
reducing delivered power: mean primary/secondary changes were only
-0.825650/-0.581831 W. Its secondary peak was 1.947329 A above S6, but remained
14.577444 A below the established secondary limit.

Before the only E5 substitution at reduced-bench time 0.157744 s, S6 and E5
were exactly equal in the saved switched trace for LVdc, primary/secondary
power, Vpri minimum/maximum, primary/secondary current maxima, active phi and
active delta (maximum absolute difference 0). The delta-zero gate truth-table
test separately verifies all four PWM vectors are bit-equivalent to SPS.

![Four-module switched comparison](../results/repaired_v003/E45_4cell_switched/final_comparison/E45_S6_E4_E5_waveform_comparison.png)

## Computation

The safe route evaluates one boundary/cycle SPS prediction per module and does
not enumerate candidates. A single violating module adds 195 candidate cycles.
On the current desktop MATLAB interpreted reference:

- 24-module safe call: 0.217 ms;
- 24-module call with one violating module: 0.890 ms;
- relative cost: 4.10x;
- segment propagations: at most 2,376 safe and 12,126 with one violation.

These are software-reference timings, not generated-code hardware WCET.

## Status and rollback

E5 passed pure-function tests, gate symmetry/zero-volt-second tests,
S6-equivalence tests, checkpoint regression, chart/source synchronization,
physical port checks and zero-time model compilation. The reduced switched
bench supports the intended direction.

No full 24-module/full-SST E5 dynamic run has been executed. Promotion requires
reviewer approval first. A later full-SST result must be rolled back if it
produces sustained nonzero delta, new Vpri/LVdc degradation, loss of S6 healthy
path equivalence, or either DAB current peak above its existing limit.
