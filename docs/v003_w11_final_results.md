# V003 W11 Final Full-Switching Results

## 1. Executive conclusion

W11 is complete for the selected production-capacitance full-switching pair.
The final comparison uses the same repaired model, controller, initializer,
load chart, continuous startup, and task profile. The only control difference
is:

```text
R0: V003_TaskPreviewEnable = 0
R5: V003_TaskPreviewEnable = 1
```

Both runs pass all implemented hard constraints. The proposed task-energy MPC
acts only on the MMC energy trajectory; measured task preview into the DAB is
exactly `0 W`.

The result does **not** support a nominal full-storage Path A claim. With the
production `Cmvdc=4 mF`, the DAB voltage-oriented FCS is already fast and the
plant is energy-rich. R5 improves LVdc RMS error by only `1.30%` and IAE by
`1.09%`, while max error and Vpp are respectively `6.05%` and `7.20%` worse.

The defensible innovation result is Path B in the W8-calibrated average-model
design sweep: for the 5 ms task, the best deployable R0/R1 baseline requires
at least `0.20 pu = 0.8 mF`, while R5 passes at `0.10 pu = 0.4 mF`. This is a
`50%` reduction in the minimum tested dedicated MVDC capacitance. C1, C2, and
all FBSM capacitances remain fixed in this sweep. The production model itself
remains at the customer-required `4 mF` and no damping resistor was added.

## 2. Fairness proof

The original frozen R0 was run before the task manager was integrated, so it
was retained as historical evidence but was not used as the final strict pair.
One new no-preview run was executed with the current production files. This
did not tune or degrade R0; its principal metrics reproduce the frozen R0.

All following hashes are identical between final R0 and R5:

| Artifact | SHA-256 |
| --- | --- |
| model | `3ffa862c8497d7a26516796f555b1bfbbe22413260724428b3d717ba53872197` |
| controller | `a1cdc9dcacde360fe331dd084fb192195dc5d1308f077d4e05eb484db6cf016a` |
| initializer | `03de0a39ecc98f0de7648833ab274eed8a7c2cde9e891fb0856e66476d33ab2f` |
| controller chart text | `c85e453deb1ddd4e29300636de1946d6f67ab8d810261e16f1a23b75e395ed58` |
| load trace | `622afa469eb9963e934f52af2394a755c8840bf7390da390562cb605d60311ac` |
| load chart text | `5917f8e77ed97fc00bd9e69a0c6295846577b346d10fc34504e9dba8d3a6ae7e` |
| load chart body | `7ac102b4fb333881e20b0ef1479ac49bc565efd35f0d4229522182dfcb909355` |

The two case structs are equal after removing only `id`, `label`, and
`previewEnable`. Both are `t=0` continuous runs and use no operating point.
The final fairness audit is:

```text
results/repaired_v003/W11_final/W11_fairness_audit.csv
```

## 3. Plant and task

Production parameters used by both cases:

| Quantity | Value |
| --- | ---: |
| AC input | 10 kV line-line RMS, 50 Hz |
| MVDC reference | 20 kV |
| dedicated MVDC buffer | 4 mF |
| each FBSM capacitor | 1.8 mF, 132 total |
| each DAB C1 primary capacitor | 720 uF, 24 total |
| each DAB C2 output capacitor | 720 uF, 24 parallel |
| equivalent LVdc capacitance | 17.28 mF |
| LVdc reference / normal constraint | 800 V / 792--808 V |
| DAB modules | 24, carrier interleaving retained |
| simulation | continuous `0--0.9 s`, 1 us SPS sample |

Task profile:

| Start | Ramp | Target |
| ---: | ---: | ---: |
| 0.210 s | 10 ms | 0.30 MW |
| 0.300 s | 10 ms | 1.20 MW |
| 0.380 s | 100 ms | 2.40 MW |
| 0.680 s | 40 ms | 1.60 MW |

This covers startup/precharge, two fast rises, the specified 100 ms full-load
ramp, full-load operation, task decrease, and recovery.

## 4. Exact full-switching results

Task-window values are evaluated over `0.22--0.90 s` unless noted.
The MVDC estimate is the sum of the absolute primary capacitor voltages
(DBG channel 243). The LVdc metrics use the common output from `log_Vlv`.
The 500 µs trace is for plotting. The case CSVs preserve the original
extrema before the plotting data were resampled.

| Metric | R0 no-preview | R5 task-energy MPC | R5 change |
| --- | ---: | ---: | ---: |
| LVdc mean | 799.960 V | 799.946 V | -0.014 V |
| LVdc min / max | 798.398 / 801.701 V | 798.263 / 801.804 V | both pass |
| LVdc Vpp | 3.3036 V | 3.5414 V | 7.20% worse |
| LVdc RMS error | 0.47639 V | 0.47020 V | 1.30% better |
| LVdc IAE | 0.25924 V s | 0.25643 V s | 1.09% better |
| max absolute LVdc error | 1.7015 V | 1.8044 V | 6.05% worse |
| MVDC min / max | 19.949 / 20.115 kV | 19.951 / 20.084 kV | both pass |
| MVDC Vpp | 165.72 V | 132.76 V | 19.89% better |
| raw six-arm peak, full run | 524.89 A | 514.66 A | 1.95% better |
| sampled six-arm peak, first 2 ms | 165.41 A | 165.41 A | equal |
| phase RMS mismatch, last 20 ms | 0.3105% | 0.5391% | both below 1% |
| max phase-current THD, 0.82--0.88 s | 1.101% | 1.068% | both low |
| FBSM capacitor min / max | 1017.1 / 1133.1 V | 1014.5 / 1130.8 V | both pass |
| Vpri min / max | 778.3 / 882.1 V | 776.9 / 881.0 V | both pass |
| total-energy slope, last 100 ms | -24.398 kW | -0.914 kW | 96.25% smaller magnitude |
| estimated mean loss, last 20 ms | 106.91 kW | 103.70 kW | 3.00% lower |
| phi saturation | 0% | 0% | pass |
| power-command saturation | 0% | 0% | pass |
| full case pass | yes | yes | no added violation |

The historical CSV column `raw_peak_0_to_2ms_A` uses the saved arm trace
after downsampling. Only the full-run arm peak uses all original samples.

The final AC measurement window gives the following values.

| Metric | R0 | R5 |
| --- | ---: | ---: |
| P | 1.7220 MW | 1.7351 MW |
| Q | 2.654 kvar | 1.810 kvar |
| PF | 0.999948 | 0.999882 |
| P/S | 0.999948 | 0.999882 |
| iA/iB/iC RMS | 99.341/99.313/99.621 A | 100.389/100.331/99.849 A |

Thus the corrected phase-voltage semantics obey `|P|<=S`; the old pseudo-power
path is not used.

R5 task-manager activity:

```text
reserve max/min              = +5.698 / -8.694 kJ
required up/down max         = 5.698 / 8.694 kJ
minimum up/down headroom     = 79.007 / 70.281 kJ
maximum slack                = 6.053 kJ
infeasible ratio             = 5.06%
scheduler curtail ratio      = 5.17%
DAB preview absolute maximum = 0 W
allocation residual          = 0 J by construction
```

The trace reconstructs the primary-capacitor allocation by subtraction.
The zero residual therefore provides no independent energy measurement.
The infeasible and curtailment flags describe scheduler requests. Both
runs passed the reported plant constraints.

## 5. Why the visible LVdc difference is small

W8 measured:

```text
MMC delay       = 0.553 ms
MMC rise time   = 11.540 ms
MMC settling    = 20.546 ms
DAB lead        = 0.790 ms
energy lead     = 12.093 ms
```

The specified 100 ms full-load ramp is `4.87x` the repaired MMC settling
time. It is therefore not an energy-starved event. The DAB voltage FCS removes
the immediate LVdc mismatch, while the 4 mF MVDC capacitor easily buffers the
remaining upstream lag. Prediction cannot save meaningful energy in that
case, and it should not be claimed to do so.

R5 instead changes the upstream energy trajectory: it reduces MVDC swing and
removes the final aggregate energy drift without forcing a task-power command
into the DAB. That is the physically consistent benefit seen in the selected
full-switching run.

## 6. Path B storage result

The minimum-capacitance result comes from the W8-calibrated, PI-free average
model. Only `Cmvdc` is swept; C1, C2, and FBSM capacitances are fixed.

| Scenario | Best R0/R1 minimum | R5 minimum | Reduction |
| --- | ---: | ---: | ---: |
| nominal 100 ms | 0.15 pu = 0.6 mF | 0.10 pu = 0.4 mF | 33.3% |
| fast 5 ms | 0.20 pu = 0.8 mF | 0.10 pu = 0.4 mF | 50.0% |

For the selected fast-task boundary, the best deployable baseline is R1 at
`0.8 mF`, compared with R5 at `0.4 mF`:

```text
arm RMS change   = -1.96%
arm peak change  = -18.91%
loss change      = +1.284%
both hard-pass   = true
cost gate        = true
```

This passes the predefined Path B threshold and all cost limits. It is Level 2
evidence. A reduced-C full-switching run or experiment is still required
before claiming that exact `0.4 mF` boundary as hardware-validated.

## 7. Robustness and ablation

At the predefined screening storage point, R5 passes the announced cases for:

```text
10% forecast sigma
amplitude +20% / -20%
timing +10 ms / -10 ms
10 ms pre-event dropout
15 ms pre-event task cancellation
```

Unexpected, unannounced task insertion fails the MVDC gate and remains
explicitly reported. Direct predicted-power injection into the DAB is the R2
negative control; it produces a large LVdc excursion and fails. Neither case
is hidden from the claim matrix.

## 8. Figures and tables

Primary physical figures:

```text
results/repaired_v003/W11_final/W11_topology_control_hierarchy.png
results/repaired_v003/W11_final/W11_physical_voltage_power.png
results/repaired_v003/W11_final/W11_physical_startup_ac.png
results/repaired_v003/W11_final/W11_physical_energy.png
results/repaired_v003/W11_final/W11_physical_capacitors_dab.png
```

Average-model and paper-screening figures:

```text
results/repaired_v003/W10_average_screening/W10_R0_R6_ablation.png
results/repaired_v003/W10_average_screening/W10_forecast_robustness.png
results/repaired_v003/W10_average_screening/W10_storage_boundary.png
results/repaired_v003/W11_final/W11_tested_ramp_pass_map.png
results/repaired_v003/W11_final/W11_LV_arm_loss_pareto.png
```

Complete figure-to-requirement mapping:

```text
results/repaired_v003/W11_final/W11_figure_index.csv
```

Compact reproducible tables:

```text
results/repaired_v003/W11_final/W11_physical_metrics.csv
results/repaired_v003/W11_final/W11_physical_comparison.csv
results/repaired_v003/W11_final/W11_raw_arm_current_audit.csv
results/repaired_v003/W11_final/W11_current_quality.csv
results/repaired_v003/W11_final/W11_claim_gate_summary.csv
results/repaired_v003/W11_final/W11_path_B_cost_evidence.csv
results/repaired_v003/W11_final/W11_claim_evidence_matrix.csv
results/repaired_v003/W11_final/W11_physical_trace_500us.csv
results/repaired_v003/W11_final/W11_manifest.json
```

The full MAT files remain local and ignored by Git. The 500 us compact trace
and selected figures are versioned so the comparison remains inspectable.

## 9. Runtime evidence

```text
R0 full-switching wall time = 12.525 h
R5 full-switching wall time = 12.662 h
task-manager host MATLAB benchmark = about 51.8 us/call
```

The host benchmark is not embedded WCET. Code-generation timing on the target
processor remains required before claiming a 50 us real-time deadline.

## 10. Commands and tests

For a clean checkout, start with the [reproduction guide](reproduce.md).
The following commands describe the original study. Rebuilding updates
the case directories and requires the two full MAT files generated below.

Final case commands:

```matlab
setup_baseline_paths;
[result,data,manifest] = run_v003_repaired_case( ...
    'R5_robust_task_energy_full');
[result,data,manifest] = run_v003_repaired_case( ...
    'R0_same_controller_no_preview_full');
```

Artifact build:

```matlab
result = build_v003_w11_final_results();
```

Regression suite:

```matlab
suite = testsuite('tests','Name','test_v003_repaired*');
results = run(suite);
```

Historical result at `9800e47b` before the additional failure test

```text
60 passed, 0 failed, 0 incomplete
```

## 11. Files changed in W11

```text
configs/v003_repaired_cases.m
scripts/build_v003_w11_final_results.m
tests/test_v003_repaired_w11.m
docs/v003_w11_final_results.md
results/repaired_v003/R0_same_controller_no_preview_full/*_metrics.csv
results/repaired_v003/R0_same_controller_no_preview_full/*_manifest.json
results/repaired_v003/R5_robust_task_energy_full/*_metrics.csv
results/repaired_v003/R5_robust_task_energy_full/*_manifest.json
results/repaired_v003/W11_final/*
```

The case configuration was frozen in commit `a76a8da` before the 12.5-hour R0
run. Earlier accepted W9/W10 and selected R5 work is in `7d6ac36` and
`25e7953`.

## 12. Remaining claim boundaries

1. Do not claim nominal full-storage Path A dynamic superiority.
2. Do not claim that the exact `0.4 mF` boundary has full-switching or hardware validation.
3. Do not claim unexpected unannounced insertion is feasible.
4. Do not claim the host MATLAB timing number is embedded controller WCET.
5. Do not call the 5/100 ms endpoint plot a fully identified maximum-ramp boundary; Path C is not claimed.

Within those boundaries, the final evidence supports a task-oriented,
MMC-only predictive energy-reserve controller that preserves fast independent
DAB voltage control and reduces the minimum tested upstream storage required
for announced task transients.
