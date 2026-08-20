# v003 E1 failure and isolated E2 EPS recovery

## Scope

This work is an offline diagnosis and isolated controller build. It does not
run a new switching simulation and does not claim that E2 has passed the
0--0.52 s plant case.

Source evidence:

- Failed switching case: `E1_ac2_eps_0p52s_520uF_fixed_forecast`.
- Checkpoint window replayed at 1 us resolution: 0.080--0.106 s.
- Control decisions replayed every 50 us: 516.
- Exact observed command matches: 486/516. The remaining 30 commands are
  retained as observed actions, but their unlogged outer-plan state cannot be
  ranked exactly.
- All 195 `(phi,delta)` candidates are retained for each key decision. During
  the startup ramp, `grid_eligible` identifies the subset permitted by the
  unchanged production phase ramp.

## Root cause

E1 accidentally contains two power planners. The production SPS FCS first
chooses a 24-module phase plan, but the inner EPS selector then reoptimizes
LVdc/Vpri energy over the full `phi=-7:7, delta=0:2:24` grid. Its fallback also
uses the maximum predicted current violation across all 24 modules even though
the inner action can change only one module.

The earliest causal sequence is:

| Time | Module | Outer plan | E1 selected | E1 Ppri | E2 replay | E2 Ppri | Evidence |
|---:|---:|---:|---:|---:|---:|---:|---|
| 0.082400 s | 11 | `phi=0`, -0.221 kW | `phi=-2, delta=0` | -95.645 kW | `phi=0, delta=2` | -0.882 kW | 19 local feasible candidates; E1 inner cost reverses power despite the outer plan |
| 0.082650 s | 6 | `phi=1`, 51.574 kW | `phi=3, delta=4` | 132.081 kW | `phi=1, delta=0` | 51.590 kW | first high-phi/high-delta action |
| 0.083150 s | 1 | `phi=2`, 84.709 kW | `phi=0, delta=2` | -1.148 kW | `phi=2, delta=4` | 84.740 kW | global feasible count 0, but 19 local candidates are feasible |
| 0.083850 s | 7 | `phi=1`, 38.619 kW | `phi=0, delta=6` | -1.195 kW | `phi=1, delta=4` | 43.408 kW | all local full-peak tests fail because of the held prefix; E2 contracts the controllable cycle |

At 0.082400 s the measured state was
`x=[IdcL,Isec/n]=[124.394,92.556] A`, `Vpri=841.187 V`,
`VlvRaw=800.149 V`, and `VlvControl=800.253 V`. Load power was effectively
zero (`0.0064 W`); the pre-EPS primary/secondary targets were
-1.874/-2.194 kW and the outer SPS plan was -0.221/-0.221 kW.
Primary/secondary prediction biases were +79.623/+72.197 kW. E1 ranked the
-95.645 kW candidate first because its original LVdc cost fell from 0.555386
for the zero-EPS waveform to 0.149238. The missing fixed-plan residual was
0.819693 pu. E2 makes that departure cost 1.343793 and ranks the near-zero
power waveform first.

At the first high-phi/high-delta decision, 0.082650 s, module 6 had
`x=[0.704,-14.780] A`, `Vpri=847.874 V`, `VlvRaw=798.297 V`, and
`VlvControl=800.039 V`. The load was again effectively zero; pre-EPS targets
were 7.820/7.344 kW, primary/secondary biases were
-206.928/-217.610 kW, and 21 local candidates were feasible. The outer plan
requested 51.574/51.453 kW with `phi=1`, while E1 selected
`phi=3,delta=4` and 132.081/131.575 kW. E2 selects `phi=1,delta=0` and
51.590/51.469 kW from the same measured state.

At 0.083150 s the failure is not "all candidates are physically impossible."
Another module makes the global violation 0.043130, while module 1 still has
19 locally feasible candidates. E1 therefore enters its all-infeasible
fallback and sends -1.148 kW instead of the planned +84.709 kW. This is an
action/cost-coupling defect, not a current-model false-safe at that decision.

## Common-prefix test

At the 0.104900 s module-11 runaway decision, all 195 candidates have the
same uncontrollable decision-to-latch prefix:

- Primary prefix peak: 1299.584296 A for every candidate.
- Secondary prefix peak: 1328.589116 A for every candidate.
- 165/195 candidates have full-cycle peaks exactly equal to that prefix.
- Local normalized violation spans 4.971325--7.047856, while controllable
  future violation spans 3.544125--7.047856.

Thus a full peak that includes the common prefix cannot describe how a new
candidate returns toward the feasible set. E1's old fallback can be decided by
the remaining power term after that shared peak dominates. E2 keeps the full
peak for truthful feasibility reporting, but uses future and terminal current
only after no locally feasible candidate exists.

## E2 formulation

E2 is isolated from production and E1. The outer SPS FCS remains the only
energy/power planner. For each EPS candidate, its fixed module targets are
captured before candidate replacement:

```text
rP^2 = 0.5 * [((Ppri-Ppri_plan)/Pmodule)^2
            + ((Psec-Psec_plan)/Pmodule)^2]

Jfeasible = JE1 + wP*rP^2
```

`JE1` is unchanged: LVdc energy, input/output power, Vpri spread, zero-sum
balance, movement, and current-centering costs keep their existing weights.
The added term reuses the existing `wP`; no weight is tuned.

Feasibility is module-local because one EPS action changes one module:

```text
vlocal^2 = max(Ipk_pri/Ilim_pri-1,0)^2
         + max(Ipk_sec/Ilim_sec-1,0)^2
```

If at least one local candidate is feasible, E2 minimizes `Jfeasible`. If all
local candidates are infeasible, it minimizes one continuous physical
recovery residual:

```text
vf^2 = max(Ipk_future_pri/Ilim_pri-1,0)^2
     + max(Ipk_future_sec/Ilim_sec-1,0)^2

rT^2 = 0.5 * [(iTerminal_pri/Ilim_pri)^2
            + (iTerminal_sec/Ilim_sec)^2]

Jrecovery = sqrt(vf^2 + rT^2 + wP*rP^2)
```

`Ipk_future` begins at the candidate's module-cycle boundary and excludes the
uncontrollable held prefix. No candidate is disabled, and no time, module,
phase, direction, or upper/lower-arm exception is used. If a hard limit is
already exceeded, E2 reports infeasibility honestly and chooses the waveform
that contracts controllable current while remaining close to the planned
primary/secondary power direction.

## Checkpoint replays

The approved independent fixtures give these E2 selections:

| Fixture | Planned waveform/power | E2 selection | Predicted primary/secondary peak | Predicted primary/secondary power |
|---|---|---|---|---|
| Healthy S6 module 4 | `phi=3, delta=0`, 142.736/141.995 kW | `phi=3, delta=2` | 234.587/227.101 A | 139.808/139.289 kW |
| Healthy S8 module 14 lock point | `phi=1, delta=0`, 63.073/62.776 kW | `phi=1, delta=0` | 279.327/265.988 A | 63.073/62.776 kW |

The S8 fixture proves the fixed plan is not replaced by the old `phi=0`
charge lock. A deliberately overloaded fixture selects `phi=0,delta=10`,
which is a nonzero EPS waveform transferring +2.884/+3.753 kW while reducing
controllable future current. It is not presented as a power-regulation point.
Reapplying the healthy state immediately returns to `phi=1,delta=0`, so there
is no persistent selector state that can lock zero phase or retain the
high-delta recovery waveform after the current state is healthy.

The 0.080--0.106 s trace-conditioned sequence replays E2 commands in order,
but retains failed-E1 measured states and voltages. It is useful only for
causal ranking, not as a closed-loop plant result. Through the common causal
prefix ending at 0.082400 s, all 44 selected candidates are locally feasible;
predicted maxima are 274.483 A primary and 292.230 A secondary. After E1 and
E2 commands diverge, the recorded E1 Vpri/LVdc states are no longer a valid E2
plant trajectory.

## Predictor gap

Tester comparison at the 0.104955 s actual peak gives:

- Held online DBG prediction at 0.104948 s: 1416.067/1472.794 A.
- Actual primary/secondary peak: 1551.366/1587.701 A.
- Apparent underestimate: 8.721%/7.237%.

DBG281/282 are maxima of asynchronously latched, held per-module predictions;
they are not recomputed at the physical peak. Replaying the observed
`phi=7,delta=2` action from the actual 0.104900 s measurement predicts
1506.417/1542.101 A, reducing the gap to 2.897%/2.872%. The predicted latch
boundary is -1001.384/-1042.099 A, while the measured boundary is
-956.109/-995.074 A, so the remaining error is already present before the
candidate cycle. Across that interval Vpri varies 1428.613--1445.899 V and
LVdc 0.079--0.293 V. This supports held-waveform timing plus constant
decision-voltage approximation as the residual source; E2 does not add an
observer.

## Why the approved S6 point did not appear online

The 234.587/227.101 A result is conditioned on the healthy S6 checkpoint:
LVdc about 799.638 V, positive `phi=3`, and the corresponding current state.
By 0.4567 s the failed E1 run already had LVdc near -0.15 V, saturated negative
phase, and high delta. Its 295.206/302.445 A window is therefore a different
state, target, and ranking problem. The approved candidate was not rejected
under an equivalent online state; the run never reached that state because it
diverged at 0.0824--0.0832 s.

## Isolation and status

- Golden production controller/model and failed E1 artifacts are unchanged.
- E2 grid remains `phi=-7:7`, `delta=0:2:24`.
- DAB gates, weights, MMC, FBSM, Vpri balance, startup, trace, C1, C2, and
  module interleaving are unchanged.
- `DBG(1:256)` is bit-for-bit source-identical to E1/production semantics.
- E2 retains the existing 286-element isolated debug extension.
- Zero-time update compile passes for
  `TFFMMC_v003_e2_eps_recovery_no_mvdc` with C2=520 uF/module,
  `FF_LvCapEstimate=12.48 mF`, and no MVDC capacitor state.
- Runtime search size is unchanged from E1: 195 x 50 = 9750 coupled state
  steps for the updated module plus 24 x 50 = 1200 plan-refresh steps per
  50 us decision. No `ode45` or runtime `expm` is used.

E2 is ready for reviewer inspection, not for a dynamic-pass claim. A future
switching run is justified only after review; rollback criterion is any new
LVdc/Vpri collapse, any current regression relative to S6, or failure to
select the healthy S6 `phi=3,delta=2` opportunity online.

## Evidence artifacts

- `results/repaired_v003/E2_ac2_eps_recovery_offline/E1_decision_replay_0p080_0p106.csv`:
  all 516 decisions at 50 us spacing, with measured state, plan, observed E1
  command, feasibility counts, prediction, costs, and E2 counterfactual.
- `results/repaired_v003/E2_ac2_eps_recovery_offline/E1_key_candidate_replay.csv`:
  all 195 candidates at each causal decision used above, including both
  current peaks, terminal currents, all original cost components, original
  and E2 ranks.
- `results/repaired_v003/E2_ac2_eps_recovery_offline/E1_failure_window_replay.json`:
  compact causal-chain and predictor-gap summary.
- `results/repaired_v003/E2_ac2_eps_recovery_offline/E2_trace_conditioned_sequence_0p080_0p106.csv`:
  sequential command replay against the recorded E1 state trace, explicitly
  not a closed-loop plant trajectory after the first command divergence.
- `results/repaired_v003/E2_ac2_eps_recovery_offline/E2_checkpoint_fixture_replay.csv`
  and `.json`: healthy S6, healthy S8, and overloaded-recovery fixture results.
