# Reproducing the SST preview comparison

[Project overview](../README.md) · [中文说明](../README.zh-CN.md) · [Full study](v003_w11_final_results.md)

Run the commands from the root of a clean checkout. Each section works independently. The Python and MATLAB test paths use the archived files and do not launch full switching runs.

## 1. Inspect the saved measurements

```sh
python scripts/compare_w11.py
python scripts/compare_w11.py --svg docs/w11.svg
```

Python 3.8+ with the standard library is sufficient. The first command prints a table. The second also redraws the chart. The inputs are the [R0 CSV](../results/repaired_v003/R0_same_controller_no_preview_full/R0_same_controller_no_preview_full_metrics.csv), [R5 CSV](../results/repaired_v003/R5_robust_task_energy_full/R5_robust_task_energy_full_metrics.csv) and [plotting trace](../results/repaired_v003/W11_final/W11_physical_trace_500us.csv).

For each voltage the script subtracts the recorded task minimum from the maximum. It calculates signed change as `100 × (R5 − R0) / R0`. The original comparison CSV uses the opposite sign for improvement. The SVG shows the load measured in R0 and the deviation of the link estimate from 20 kV in both runs. The controller estimates the link from the summed magnitudes of all 24 primary capacitor voltages. The 500 µs samples smooth over some extrema.

## 2. Run the MATLAB tests

The study used MATLAB R2024b on Windows with Simulink, Stateflow and Simscape Electrical (Specialized Power Systems). Start a fresh session so another checkout cannot shadow a model or function.

```matlab
setup_baseline_paths;
results = runtests('tests');
assertSuccess(results);
```

For just the paired comparison, use `runtests('tests/test_v003_repaired_w11.m')` after setting up the paths. These checks cover the two case configurations, loaded evidence, forecast isolation and failure reporting. The full suite also inspects the Simulink model and exercises controller functions.

## 3. Run a short switching simulation

This example takes the forecast inputs from an earlier 250 µs startup experiment and runs them through the current controller. It writes to a separate case directory. Use a new ID to keep multiple runs.

```matlab
setup_baseline_paths;
sourceId = 'W9_preview_nonzero_runtime_250us';
saved = jsondecode(fileread(fullfile('results','repaired_v003',sourceId, ...
    [sourceId '_manifest.json'])));
cfg = saved.case_config;
cfg.id = 'W9_local_preview';
cfg.label = '250 us preview smoke test';
[result,~,manifest] = run_v003_repaired_case(cfg);
disp([result.pass result.task_manager_reserve_max_J result.task_manager_dab_preview_abs_max_W]);
assert(result.pass && result.task_manager_reserve_max_J > 0);
assert(result.task_manager_dab_preview_abs_max_W == 0);
assert(isfile(manifest.task_energy_trace_csv));
```

The three printed values are the startup result flag, the largest requested reserve in joules and the largest absolute forecast power sent to the DAB in watts. Expect a positive reserve and zero DAB forecast power. The W11 manager integrates power over each prediction block differently from the older W9 implementation. The saved W9 reserve is historical. This short run checks startup and signal routing only.

## 4. Rebuild the full switching comparison

Use a separate checkout for new simulations. The runner writes to the named case directories and updates tracked summaries. The original wall times were 12.53 h for R0 and 12.66 h for R5. Actual times depend on the host.

```matlab
setup_baseline_paths;
r0 = run_v003_repaired_case('R0_same_controller_no_preview_full');
r5 = run_v003_repaired_case('R5_robust_task_energy_full');
disp([r0.pass r5.pass]);
comparison = build_v003_w11_final_results();
```

Both cases start at zero and run through 0.9 s without restoring an operating point. The load targets are 0.30, 1.20, 2.40 and 1.60 MW. The [case definitions](../configs/v003_repaired_cases.m) give the ramp timing.

The builder reads both newly generated MAT files and the committed [W10 screening tables](../results/repaired_v003/W10_average_screening). The repository includes compact traces and metrics. Full MAT files and some intermediate CSVs named in the manifests are generated locally. Paths in the case manifests are relative to the repository root.

For a different workload, compare the new measurements directly. The W11 claim matrix and figure captions describe the original experiment and contain study-specific interpretations. The [W10 capacitance study](v003_w10_fair_comparison.md) uses an average model calibrated from the [W8 data](../results/repaired_v003/W8_identification).

## Provenance

The model, controller and paired results come from [the original W11 commit](https://github.com/Guodongge233/sst-mmc-isop-dab-baseline/commit/9800e47b228e0f960676eb724bdfaa4fd9301bf1). The public runner applies the same checks to both full-task cases. The earlier runner selected the full checks by the R0 name prefix. Replaying the saved per-case checks gives a pass for both runs. The [regression test](../tests/test_v003_repaired_w11.m) also verifies that a failed voltage constraint is reported for either setting.
