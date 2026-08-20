# v003 E1 failure and isolated E2 EPS recovery

## Scope

This is an offline diagnosis and isolated-controller correction. No switching
simulation was run, and E2 is not claimed to pass the 0--0.52 s plant case.

Evidence sources:

- Failed switching case: `E1_ac2_eps_0p52s_520uF_fixed_forecast`.
- Existing 1 us checkpoint window: 0.080--0.106 s.
- Replayed control decisions: 516 at 50 us spacing.
- Existing S6 and S8 checkpoints for two complete 24-module selector states.
- Candidate grid: `phi=-7:7`, `delta=0:2:24` (195 candidates before the
  unchanged startup phase-range mask).

The replay now treats logged E1 commands only as independent validation. It
never infers an outer plan from an observed command, changes that plan, or
forces the observed candidate to be selected. The reconstructed E1 selector
matches 407/516 complete 24-module command vectors. A reconstructed-E1
command mismatch marks all later rows as observed-command-conditioned
one-step replays because the missing persistent outer state cannot then be
recovered uniquely.

## SPS reference correction

E2 must realize the outer SPS action, not its own previous EPS waveform. For
the module currently being updated, the reference is therefore recomputed at
the same measured state and module-cycle boundary using the outer `phiPlan`
and `delta=0`:

```text
phiRef = electrical_level(phiPlan(module))
[Ppri_ref,Psec_ref] = coupled_cycle(xBoundary,Vpri,VlvRaw,phiRef,delta=0)
```

The boundary and full-cycle calculation now calls the same online
`v003_dab_eps_cycle_e2_codegen` helper and therefore uses the electrical turns
ratio `833/800`. The independent outer SPS planner alone retains its original
analytical power/current ratio `25/24`.

For every other module, the aggregate LVdc/Vpri prediction continues to use
its actual pending `phiNext,deltaNext`. The current module's actual
`deltaNext` remains part of waveform movement cost, but it cannot enter the
SPS power reference.

The saved E1 window provides two direct counterexamples to the old
self-reference:

| Decision | Outer SPS | Old actual-EPS plan Ppri/Psec | Correct SPS reference Ppri/Psec |
|---:|---:|---:|---:|
| 0.083150 s | `phi=2`, `delta=0` | 84.709390 / 84.492702 kW | 94.161738 / 93.828602 kW |
| 0.083850 s | `phi=1`, `delta=0` | 38.619206 / 38.444778 kW | 51.108580 / 50.905518 kW |

The old values include the pending EPS `delta` and therefore move when E2
moves. The corrected values represent the unchanged outer SPS action.

## Replay causality

The first recorded-E1 versus reconstructed-E2 command mismatch is:

| Event | Time | Recorded E1 action | Independent E2 replay |
|---|---:|---|---|
| Last matching command | 0.080350 s | module 4, `phi=1,delta=0` | same complete command vector |
| First recorded/reconstructed mismatch | 0.080400 s | module 5, `phi=1,delta=0` | replay update module 24, `phi=1,delta=0` |

At 0.080400 s the complete command-vector Hamming distance is two because the
recorded E1 update and reconstructed outer replay update different modules.
Consequently, 0.080400 s is not a proven first divergence of the inner E2
recovery selector. The input state at that decision is still on the last
recorded/reconstructed matching prefix. From 0.080450 s onward, rows are
explicitly marked
`observed_command_conditioned_one_step=true`: they evaluate E1 and E2 from the
recorded failed-E1 state at that instant and do not establish E2 closed-loop
stability.

## E1 defect and E2 mechanism

E1 contains two power planners. The production SPS FCS chooses a 24-module
phase plan, then the EPS selector reoptimizes LVdc/Vpri energy over the full
two-dimensional grid. Its original infeasible fallback also includes the
maximum current violation of all 24 modules, although one candidate changes
only one module.

E2 keeps the outer SPS FCS as the only power planner. For each candidate,
departure from the clean SPS reference is

```text
rP^2 = 0.5 * [((Ppri-Ppri_ref)/Pmodule)^2
            + ((Psec-Psec_ref)/Pmodule)^2]

Jfeasible = JE1 + wP*rP^2
```

`JE1` retains the existing LVdc energy, input/output power, Vpri spread,
zero-sum balance, movement, and current-centering terms and weights.

Feasibility is local to the module whose EPS waveform can be changed:

```text
vlocal^2 = max(Ipk_pri/Ilim_pri-1,0)^2
         + max(Ipk_sec/Ilim_sec-1,0)^2
```

If at least one local candidate is feasible, E2 minimizes `Jfeasible`. If all
local candidates are infeasible, the unchanged E2 recovery ranking is

```text
vf^2 = max(Ipk_future_pri/Ilim_pri-1,0)^2
     + max(Ipk_future_sec/Ilim_sec-1,0)^2

rT^2 = 0.5 * [(iTerminal_pri/Ilim_pri)^2
            + (iTerminal_sec/Ilim_sec)^2]

Jrecovery = sqrt(vf^2 + rT^2 + wP*rP^2)
```

`Ipk_future` starts at the controllable module-cycle boundary. Full peaks are
still reported for truthful feasibility; no time, module, phase, sign, or
upper/lower special case is introduced.

## Common-prefix evidence

At the 0.104900 s module-11 runaway decision, all 195 candidates share the
same uncontrollable decision-to-latch prefix:

- Primary prefix peak: 1299.584296 A for every candidate.
- Secondary prefix peak: 1328.589116 A for every candidate.
- 165/195 full-cycle peaks are exactly prefix-dominated.
- Local violation spans 4.971325--7.047856, while controllable future
  violation spans 3.544125--7.047856.

This is why full peak alone cannot rank recovery once the held prefix is
already beyond a limit. E2 changes only that fallback comparison; it does not
claim a hard limit can be recovered retroactively.

## Complete S6/S8 fixtures

Each fixture contains measured `Vpri`, `IdcL`, `Isec`, active waveform,
recorded outer SPS plan, predicted primary/secondary power and peaks,
zero-sum `pBal`, LVdc values, measured powers, loss, limits, capacitance, and
weights for all 24 modules. No other module is filled with 833 V, zero power,
or a fabricated current.

Both source checkpoints predate E1 and do not contain E1's persistent
per-module primary/secondary prediction arrays. Their two prediction biases
are therefore reconstructed as measured filtered side power minus the
same-snapshot coupled active-waveform prediction. This is a physically
consistent complete selector input, but it is not claimed bit-exact to an
unavailable E1/E2 persistent history.

With the reconstructed checkpoint bias, the same online E2 selector and an
independent 195-candidate enumeration give:

| Fixture | Recorded outer SPS reference Ppri/Psec | Final E2 rank-1 action | Ppri/Psec | Ipk primary/secondary | Total cost |
|---|---:|---:|---:|---:|---:|
| S6 module 4, 0.456700 s | 141.909646 / 141.186316 kW | `phi=3,delta=2` | 139.003524 / 138.495301 kW | 226.964565 / 220.969112 A | 0.0709635311 |
| S8 module 14, 0.426150 s | 0.681729 / 0.548221 kW | `phi=0,delta=0` | 0.681729 / 0.548221 kW | 215.647488 / 203.661968 A | 5.4776179911 |

For S6, the rank-1 cost components are: LVdc 0.000316773, power
0.000000923, movement 0.002000000, Vpri 0.043971919, balance 0.012677955,
current 0.010843439, and SPS-trajectory 0.001152522.

The S6 bias is reconstructed from measured filtered side power minus the
same-snapshot coupled active-waveform prediction:

- Primary bias: -87.523646 kW.
- Secondary bias: -141.398427 kW.

Therefore `phi=3,delta=2` rank 1 is explicitly conditioned on that
reconstructed bias and is not bit-exact evidence for unavailable persistent
E1/E2 history. Setting both reconstructed biases to zero on the otherwise
identical complete fixture changes rank 1 to `phi=3,delta=4`.

For S8, `phi=0,delta=0` is the recorded plan from the rolled-back S8 outer
controller, not an action shown to be reachable from the production/E2 outer
planner. Re-evaluating the same snapshot with the unchanged production/E2 SPS
outer-cost equation, while retaining the source S8 outer SPS bias and
controller-voltage semantics, gives level-1 cost 5.183783 and level-0 cost
5.694614, so level 1 is preferred. The reference-preserving E2 inner selector
chooses zero only when conditioned on the rolled-back zero outer plan. This
point therefore neither proves an E2-reachable zero-phase self-lock nor proves
that E2 avoids such a self-lock.

## Predictor gap

At the 0.104955 s failed-E1 peak:

- Held online DBG prediction at 0.104948 s: 1416.067/1472.794 A.
- Actual primary/secondary peak: 1551.366/1587.701 A.
- Apparent underestimate: 8.721%/7.237%.
- Replaying the observed `phi=7,delta=2` action from the actual 0.104900 s
  measurement predicts 1506.417/1542.101 A, leaving 2.897%/2.872%.

The remainder is already present in boundary-current error and in held
prediction timing while Vpri/LVdc vary. No observer is added in this change.

## Isolation and status

- Golden production and failed E1 controller/model/config routes are
  unchanged.
- E2 candidate grid, gates, weights, MMC, FBSM, Vpri balance, startup,
  capacitances, and interleaving are unchanged.
- `DBG(1:256)` remains source-identical to E1.
- Runtime search remains 195 candidates x 50 coupled steps for the updated
  module, plus the existing 24 x 50 plan refresh.
- This package supports reviewer inspection and compile validation only. It
  does not claim a dynamic E2 pass.

## Evidence artifacts

- `E1_decision_replay_0p080_0p106.csv`: all 516 one-step decisions,
  recorded-E1 versus reconstructed-E1/E2 command validation, clean SPS
  reference, and both selectors.
- `E1_key_candidate_replay.csv`: 195 candidates for each retained causal
  event with power, both current peaks, terminal current, every cost term,
  and E1/E2 rank.
- `E1_failure_window_replay.json`: compact causality and predictor summary.
- `E2_trace_conditioned_sequence_0p080_0p106.csv`: sequential E2 commands
  against recorded E1 electrical states; not a post-divergence plant result.
- `tests/fixtures/v003_e2_full_selector_fixture.csv` and `.json`: compact
  complete S6/S8 24-module selector inputs and evidence boundary.
- `E2_checkpoint_fixture_replay.csv`, `.json`, and
  `E2_full_fixture_candidate_replay.csv`: online selection, all 195 candidates,
  reconstructed-bias/zero-bias conditioning, SPS outer-cost comparison, cost
  components, and final ranks for both complete fixtures.
