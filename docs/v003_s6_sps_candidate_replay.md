# S6 SPS Candidate Replay

## Purpose

This replay explains the S6 520 uF/module DAB primary-current event without
rerunning the switching plant and without changing production control. It
loads the existing S6 raw checkpoint, restricts analysis to 0.452 to 0.461 s,
finds the peak module, reconstructs its preceding selection and latch, and
re-evaluates the production 49-candidate SPS cost.

The reusable entry point is:

```matlab
report = replay_v003_s6_dab_candidates();
```

The script reads:

```text
results/repaired_v003/S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast/
S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast_raw_checkpoint.mat
```

It does not call `sim`, does not load the tester's 1.3 MB cycle CSV, and does
not write production DBG channels.

## Reproduced event

| Event | Exact result |
| --- | ---: |
| Peak module | 4 |
| Candidate decision | 0.456700 s |
| Held level to selected level | 2 to 3 |
| Selected phi | 0.376991118430775 rad |
| Module-4 Vpri at decision | 851.888470764007 V |
| Production SPS steady prediction | 206.497252201182 A |
| Recomputed selected cost | 0.070562165668894 |
| Hard-over cost | 0 |
| Module-4 latch | 0.456744 s |
| Actual IdcL peak | 287.791793186064 A at 0.456769 s |
| Underprediction | 81.294540984883 A, 28.2476925714% of actual |
| Decision to latch | 44 us |
| Latch to peak | 25 us |

The production steady SPS estimate is therefore below the subsequent actual
peak. The hard-over cost is zero because candidate selection sees
206.497252201182 A, not 287.791793186064 A. The sorter did not knowingly
select an over-limit candidate.

## Held and selected semantics

`DBG(137)` is used to identify the control-decision edge. The pre-decision
`phiActive` vector is the held `phiNext` selection state for this synchronized
steady event. The replay then evaluates all candidates and reports the new
selected vector separately; module 4 applies it only at its 0.456744 s latch.

Production `DBG(60)` is assigned on every chart evaluation. A repeated
algebraic evaluation at the same physical timestamp can therefore replace the
selected-candidate cost with a later base-cost value. At 0.456700 s the logged
value is 0.0487756643391119, while the independently recomputed selected cost
is 0.070562165668894. The offline result does not use `DBG(60)` as candidate
history.

State-corrected peak prediction is deliberately reported as `NaN` and
`not_available`; no S7 state predictor is used or restored.

## Compact outputs

All outputs are in the S6 result directory:

- `S6_sps_candidate_replay_peak_decision.csv`: all 49 candidates, local
  module state, held/selected phase, module/total power, steady current,
  every production cost component, validity, and chosen state.
- `S6_sps_candidate_replay_module_summary.csv`: 24-module actual current
  maxima and cycle-start steady SPS prediction maxima for the replay window.
- `S6_sps_candidate_replay_report.json`: source window, event timing,
  snapshot, production parameters, selection details, and output paths.

The untracked `S6_sps_steady_replay_0p452_0p461.csv`, raw checkpoint, full
traces, and MAT outputs remain outside the commit.
