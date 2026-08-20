# V003 E2 failure diagnosis and isolated E3 full-plan EPS candidate

## Scope

This work uses only the saved E2 switching checkpoint from:

`results/repaired_v003/E2_ac2_eps_recovery_0p52s_520uF_fixed_forecast`

No new switching simulation was run. Production, E1, and E2 controllers and
models remain unchanged. E3 is an isolated candidate with the same plant,
520 uF/module C2, load, outer SPS plan, weights, coupled DAB predictor,
interleaving, and latch behavior as E2.

The saved electrical traces are post-step values. A controller decision at
time `t` therefore consumes the electrical state logged at `t-1 us`; the new
gate state acts over `[t,t+1 us]`. Applying this convention reconstructs
7,634 of 7,636 unambiguous changed-module decisions, or 99.9738%. The key
decisions at 0.319800, 0.459650, and 0.459700 s match the logged E2 commands.

## E2 root cause

E2 first runs the outer 24-module SPS planner. Its inner EPS selector then
evaluates 195 `(phi,delta)` candidates for only one scheduled module. If the
outer planner holds, a round-robin cursor chooses that module. Candidate
feasibility and fallback are local to the scheduled module. A violation in
another module is present in the soft total cost, but it cannot redirect the
EPS update to that module.

This is the demonstrated root cause of the first selected-plan violation.
At the 0.319800 s decision:

| Quantity | E2 trace/replay |
| --- | ---: |
| Outer SPS changed module | 0 (hold) |
| E2 cursor update module | 12 |
| Worst base-plan module | 14 |
| Base full-plan violation | 0.300310094170 |
| Module 12 local feasible candidates | 22 |
| Module 14 `IdcL`, `Isec` state | 98.883091 A, 81.252962 A |
| Module 14 `Vpri`, held `(phi,delta)` | 832.873263 V, `(2,0)` |
| Module 14 base predicted peaks | 339.623948 A, 365.871394 A |
| `Pload`, primary/secondary bias | 1.198967831 MW, -70.502419/-126.054052 kW |
| E2 selected action | module 12, `(1,0)` |
| E2 selected peaks and power | 67.910842/87.605443 A, 49.765321/49.711787 kW |
| E2 post-action full-plan violation | 0.300310094170 |

The first raw selected-plan violation is latched at 0.319823 s. The tester's
0.319841 s value is from its sampled report window. At the next 0.319850 s
decision, E2 updates module 7 while module 14 remains the worst module and the
full-plan violation remains 0.282863343273. E2 does not schedule module 14
until the 0.319900 s decision.

The 0.459700 s event confirms both the usefulness and the boundary of this
diagnosis. Before the update, module 14 has `Vpri=853.669858 V`,
`IdcL=-173.085913 A`, `Isec=-193.004910 A`, held `(3,8)`, and a base
prediction of 294.832332/321.797275 A. E2 chooses a locally feasible `(3,8)`
candidate with 235.401231/262.631463 A predicted peaks, but its latch is at
0.459723 s, after the physical 0.459701 s overcurrent. Thus a one-step replay
at 0.459700 s cannot claim prevention of that already developing event.

The evidence supports a scheduling/ordering defect in E2. It does not prove
that the coupled predictor is exact. The observed 0.459701 s error still
contains boundary-voltage change, measurement timing, and held-waveform
uncertainty. No margin, observer, or weight change is added here.

## E3 control law

E3 replaces only the inner EPS module scheduler/ranker. It first computes
the base controllable-future violation:

`VfutureBase^2 = sum_j(max(IfuturePri_j/IpriLim-1,0)^2 + max(IfutureSec_j/IsecLim-1,0)^2)`.

When this value is exactly zero, E3 executes the original E2
`changedModuleBest/epsUpdateCursor` scheduler and calls the original
195-grid E2 selector without changing its inputs or ordering. The selected
module, cursor, complete phi/delta vectors, predictions, and `DBG(1:286)`
therefore remain E2-equivalent. A hard violation caused only by an already
incurred prefix does not activate recovery.

When `VfutureBase^2 > 0`, the active set is strictly

`A = {j : futureContribution_j > 0}`.

Only modules in `A` are scanned, and every candidate
`u=(module,phi,delta)` is applied to the same post-action plan:

`outer phiPlan + all held deltaNext + candidate replacement at one module`.

For module `j`, define normalized hard current violation

`h_j^2 = max(IpkPri_j/IpriLim-1,0)^2 + max(IpkSec_j/IsecLim-1,0)^2`.

The candidate-specific full-plan violation is

`Vhard(u) = sqrt(sum_j h_j(u)^2)`.

The primary and secondary limits remain 285.219541991 A and
296.984848098 A. E3 precomputes the base 24-module sums and evaluates a
candidate by subtraction and replacement:

`Vhard(u)^2 = VhardBase^2 - h_module,base^2 + h_module,u^2`.

All active modules are scanned. The same subtraction/replacement update is
used for controllable future peak violation and terminal current norm.
Ranking is:

1. A fully feasible post-action plan always beats an infeasible plan.
2. Among fully feasible plans, retain the unchanged E2 total cost.
3. If no fully feasible plan exists, minimize candidate-specific controllable
   future full-plan violation.
4. Break a tie with the full terminal-current/SPS-reference recovery residual,
   then the unchanged E2 cost.

This differs from the rejected E1 global boolean. E1 assigned the same global
state to every candidate. E3's scalar changes with each candidate by removing
that module's base contribution and adding its candidate contribution, so a
candidate that repairs the violating module ranks ahead of an action on an
unrelated healthy module.

No MPC weight, gate truth table, EPS grid, MMC/FBSM logic, capacitor, load,
outer SPS cost, Vpri balancing law, latch, or interleaving rule changes.

## Counterfactual results

At 0.319800 s, 16 candidate actions make the complete post-action plan
feasible. E3 selects module 14 `(phi,delta)=(2,4)`:

| Metric | E2 selected module 12 `(1,0)` | E3 module 14 `(2,4)` |
| --- | ---: | ---: |
| Primary/secondary peak (A) | 67.910842 / 87.605443 | 215.504561 / 235.658198 |
| Terminal primary/secondary (A) | -67.740399 / -51.040559 | 77.576360 / 98.706005 |
| Primary/secondary power (kW) | 49.765321 / 49.711787 | 88.444985 / 88.240569 |
| Full-plan violation | 0.300310094170 | 0 |

The trace-conditioned next decision at 0.319850 s again selects module 14
`(2,4)` and produces a zero predicted full-plan violation. This is a two-step
counterfactual on the recorded E2 state sequence, not an E3 closed-loop proof.

At 0.459700 s, no candidate can remove the already incurred module 2 prefix
violation of 0.009824821244. E3 therefore enters its continuous fallback and
selects module 14 `(2,2)`:

| Metric | E2 module 14 `(3,8)` | E3 module 14 `(2,2)` |
| --- | ---: | ---: |
| Primary/secondary peak (A) | 235.401231 / 262.631463 | 276.469487 / 271.757413 |
| Terminal primary/secondary (A) | 42.125302 / 64.741356 | 35.195298 / 57.507094 |
| Primary/secondary power (kW) | 108.821247 / 108.378666 | 97.602687 / 97.238406 |
| Full-plan violation | 0.009824821244 | 0.009824821244 |
| Controllable future violation | 0 | 0 |

The equal nonzero hard value is the other module's uncontrollable prefix, not
a shared global fallback flag. At 0.459650 s, all future contributions are
zero while module 2 owns only an incurred prefix. The corrected fast path
therefore reproduces E2 exactly: module 14 `(3,8)`, rather than the former
unnecessary E3 module 1 intervention.

For the complete saved S6 module 4 fixture, E3 selects module 4 `(3,2)` from
17 fully feasible actions, with predicted peaks 226.964565/220.969112 A and
primary/secondary powers 139.003524/138.495301 kW. At the healthy
0.083150 s snapshot, the fast path is bit-equivalent to E2 and selects module
23 `(0,2)`; the cursor advances from 22 to 23. At the real 0.457200 s
two-active fixture, modules 2 and 14 are both scanned, 390 candidates are
evaluated, and module 14 `(2,4)` is the global recovery choice. Its predicted
peaks are 224.733290/232.652357 A and the residual full-plan violation is
0.029095, caused by the other module's prefix. These are offline one-step
results, not a switching result for E3.

## Isolated implementation

- Controller: `controllers/SST_Controller_v003_e3_eps_full_plan.m`
- Full-plan predictor: `controllers/v003_dab_eps_plan_e3_codegen.m`
- Hybrid scheduler: `controllers/v003_dab_eps_select_e3_hybrid_codegen.m`
- Active-module recovery selector: `controllers/v003_dab_eps_select_e3_codegen.m`
- Comparator: `controllers/v003_dab_eps_candidate_better_e3.m`
- Model: `models/TFFMMC_v003_e3_eps_full_plan_no_mvdc.slx`
- Case: `E3_ac2_eps_full_plan_0p52s_520uF_fixed_forecast`
- Plant/config: `configs/v003_e3_eps_plant.m`,
  `configs/v003_e3_eps_case.m`

`DBG(1:256)` is unchanged from E2. `DBG(257:286)` retains the E2 meanings.
The isolated E3 extension is:

- `DBG(287)`: selected module
- `DBG(288)`: full-plan feasible candidate count
- `DBG(289)`: selected full-plan normalized violation
- `DBG(290)`: recovery path active (`VfutureBase^2 > 0`)

The model name is 36 characters, below the SPS generated S-function limit.
There is no dedicated MVDC capacitor, C2 is 520 uF/module, the controller
LVdc energy capacitance is 12.48 mF, and `IdcSec` remains input port 21 with
dimension `[1 24]`.

## Computation and verification

The warm MATLAB `timeit` benchmark on saved fixtures is:

| Path | Active modules | Candidates | 1 us cycle segments | Time (ms) | Relative to E2 |
| --- | ---: | ---: | ---: | ---: | ---: |
| E2 warm | 0 | 195 | 9,750 | 0.565177 | 1.0000 |
| E3 healthy fast path | 0 | 195 | 9,750 | 0.555327 | 0.9826 |
| E3 one-module recovery | 1 | 195 | 9,750 | 0.618827 | 1.0949 |
| E3 two-module recovery | 2 | 390 | 19,500 | 0.986948 | 1.7463 |

Thus the healthy path no longer carries the former 24-module/4,680-candidate
scan. Recovery cost grows with the number of active modules. Timings are host
MATLAB measurements, not hardware WCET.

Offline evidence consists of 223 decisions, 5,352 module rows, 2,278 compact
hold/top-candidate rows, and 144 fixture rows. The unit suite covers the E2
bit-equivalent fast path, prefix-only fast path, one- and two-active recovery,
S6 module 4, comparator semantics, production isolation, chart/source sync,
and debug-map identity. `checkcode` reports no warnings in the new helpers,
replay, benchmark, build, or compile scripts. Zero-time model update compile
passes without calling `sim`.

## Evidence boundary and rollback

E3 is ready for code review, not for a dynamic-pass claim. The expensive
0-0.52 s switching case was intentionally not run. Roll back E3 if review
finds that candidate replacement is not based on the same outer plan, if
`DBG(1:286)` differs from E2, if code-generation timing is infeasible, or if a
later authorized switching run recreates single-module overcurrent, Vpri
runaway, or LVdc collapse. Production, E1, and E2 remain independently
reproducible regardless of this candidate.

## Evidence files

- `results/repaired_v003/E3_e2_full_plan_offline/E2_decision_replay_0p318_0p322_0p455_0p462.csv`
- `results/repaired_v003/E3_e2_full_plan_offline/E2_full_plan_module_summary.csv`
- `results/repaired_v003/E3_e2_full_plan_offline/E2_key_full_plan_candidates.csv`
- `results/repaired_v003/E3_e2_full_plan_offline/E2_full_plan_failure_replay.json`
- `results/repaired_v003/E3_e2_full_plan_offline/E2_full_plan_snapshot_fixture.csv`
- `results/repaired_v003/E3_e2_full_plan_offline/E3_fast_path_benchmark.json`
