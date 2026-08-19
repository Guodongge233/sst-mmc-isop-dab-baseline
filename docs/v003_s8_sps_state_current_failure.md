# S8 SPS State-Current Candidate Failure and Rollback

## Scope

S8 was an isolated 520 uF/module candidate built in commits `b964f52` and
`a348a74`. Its dynamic result is a catastrophic physical regression. This
round ran no switching simulation. The analysis below replays the saved S8
checkpoint and compares the saved S6/S8 traces. Commit A removes every active
S8 controller, model, plant, case, runner route, and test. The case-consistent
LVdc energy-capacitance fix from `20c3057` and the S6 replay from `ae2c696`
remain intact.

## Dynamic Result

| Quantity | S8 result |
| --- | ---: |
| module 14 zero-phase lock | 0.426173-0.520000 s |
| module 14 Vpri hard-high crossing | 0.426484 s |
| module 14 Vpri maximum | 8826.828907 V |
| module 18 Vpri minimum | -1.891132 V |
| IdcL peak | 7295.817376 A, module 14 at 0.519973 s |
| Isec peak | 7498.271154 A, module 14 at 0.519973 s |
| LVdc minimum | 784.936869 V |
| raw arm-current peak | 1653.979784 A |
| FBSM range | 588.574936-1314.476734 V |
| whole-SST ledger RMS residual | 945.372688 kW |
| physical/controller/manifest Clv | 12.48/12.48/12.48 mF |

The LVdc-capacitance diagnostic correction is therefore dynamically verified;
it did not cause or conceal the S8 failure.

## Divergence Timeline

The lightweight DAB trace first observes any S6/S8 phase-command difference
at 0.080810 s on module 1: S6 is at 0 and S8 is at 0.125663706 rad. Module 14
first differs at 0.169235 s with the same S6/S8 values. These early differences
show that the new ranking changes the trajectory long before the final fault;
they are not themselves treated as a time-specific root cause.

The causal lock sequence is reconstructed from the full S8 checkpoint:

1. At decision 0.426100 s, S8 raises module 14 from level 0 to level 1. It
   latches at 0.426123 s. The predictor gives 277.478377 A primary and
   288.924360 A secondary; the executed cycle reaches 264.991565 A and
   252.940144 A. Both remain below the 285.219542/296.984831 A screening
   limits, but Vpri still rises at 39.498451 kV/s.
2. At decision 0.426150 s, Vpri14 is 1033.918 V and the balance request asks
   module 14 to extract 7.054260 kW more than its series input share.
3. S8 selects level 0. At the shared 0.426173 s timestamp, the pre-latch
   observation still has the previously held level 1; the latch event then
   changes the held command to level 0. The post-event command remains at
   level 0. The first zero-phase cycle raises Vpri at 117.596373 kV/s, making
   the unavailable recovery action progressively more stressful.
4. Immediately before that latch event S8 is therefore still at level 1;
   immediately after it S8 is at level 0 while S6 remains at level 2. This
   event-ordered level-1-to-level-0 transition is the decisive S6/S8 action
   divergence at the runaway onset.

## Candidate Contradiction

For C1 energy,

```text
dVpri/dt = (Pin - Pmodule)/(C1*Vpri).
```

The exact module-14 candidates at decision 0.426150 s are:

| level | Pmodule | Pin | dVpri/dt | primary Ipk steady/state | secondary Ipk steady/state | feasible | old cost | S8 cost |
| ---: | ---: | ---: | ---: | ---: | ---: | :---: | ---: | ---: |
| 0 | 0.000 kW | 87.173 kW | +117.102 kV/s | 189.517/215.232 A | 197.413/224.110 A | yes | 5.694614 | 5.696989 |
| 1 | 62.547 kW | 90.454 kW | +37.488 kV/s | 252.532/308.535 A | 263.054/321.262 A | no | 5.183783 | 113.130524 |
| 2 | 119.882 kW | 93.461 kW | -35.491 kV/s | 315.548/431.379 A | 328.696/449.173 A | no | 187.899306 | 4215.413654 |

Level 1 has lower original cost than level 0 but still charges C1. Level 2 is
the only available one-step SPS action that reverses the capacitor slope, and
its steady SPS estimate already exceeds both current limits before the state
envelope is applied. Consequently, the current production-quantized SPS
alphabet contains no action that is both Vpri-recovering and current-feasible
at this state.

The state predictor is conservative on the immediately preceding level-1
cycle by 12.487 A primary and 35.984 A secondary. That conservatism helps
reject level 1 at the next decision, but correcting it alone cannot create a
feasible recovery action because level 1 does not discharge C1 and level 2 is
already over-limit in the steady estimate.

## Root Cause

The exact contradiction is the combination of a constrained SPS action set
and lexicographic feasible-first ranking. Once module 14 reaches this state,
the only recovery action is over the current thresholds. Feasible-first then
ranks zero phase ahead of the lower original-cost nonzero hold, removes all
module output power, and drives Vpri farther into the same infeasible region.
This is not a module-14 defect or a time-window defect, and adding a second
controller on top would only mask the contradiction.

S8 is therefore rejected and rolled back. S6 remains a voltage-path near-pass,
not an all-constraint baseline. This rollback does not decide whether an
isolated EPS candidate is worthwhile; that decision requires the separate
state-aware reachability evidence in `v003_dab_eps_offline_feasibility.md`.

## Evidence Retention

Committed lightweight evidence:

- `S8_ac2_sps_state_current_0p52s_520uF_metrics.csv`
- `S8_ac2_sps_state_current_0p52s_520uF_manifest.json`
- `S8_ac2_sps_state_current_0p52s_520uF_failure.json`
- `S8_failure_module14_candidates.csv`
- `S8_failure_rootcause_summary.json`

The 2.46 GB checkpoint, full traces, MAT files, and prior S8 executable files
remain outside this commit. Historical S8 commits and the tester result path
retain full provenance.
