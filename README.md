# Predictive control for a 2.4 MW solid-state transformer

[中文说明](README.zh-CN.md) · [Reproduce the experiment](docs/reproduce.md) · [Switching model](models/TFFMMC_fullMMC_ISOPDAB_v003_repaired.slx) · [Results and limits](docs/v003_w11_final_results.md)

Can a data center use advance notice of a load change to steady its DC link? This MATLAB/Simulink project lets you compare two runs of the same solid-state transformer (SST) with workload preview switched off and on.

The simulated load climbs to 2.4 MW and falls back to 1.6 MW. With preview enabled, the **20 kV link swings 19.89% less**, while the **800 V output swings 7.20% more**. Both cases keep the output within 792–808 V during the evaluation window.

![Simulated load steps from 0 to 2.4 MW and back to 1.6 MW, above the 20 kV link deviation with and without MMC preview](docs/w11.svg)

## Inspect the experiment

Run this command from the repository root with Python 3.8+ and the standard library. It reads the two case CSVs and recomputes peak-to-peak values from the saved extrema.

```sh
python scripts/compare_w11.py
```

| Measurement | Preview off (R0) | Preview on (R5) | Change |
| --- | ---: | ---: | ---: |
| 20 kV link, peak to peak | 165.725 V | 132.757 V | −19.89% |
| 800 V output, peak to peak | 3.304 V | 3.541 V | +7.20% |
| 800 V output, RMS error | 0.47639 V | 0.47020 V | −1.30% |
| Peak absolute arm current | 524.89 A | 514.66 A | −1.95% |

Voltage statistics cover 0.22–0.90 s. The arm peak includes startup from t = 0. The chart uses [500 µs samples](results/repaired_v003/W11_final/W11_physical_trace_500us.csv). For exact values, see the [case metrics](results/repaired_v003/W11_final/W11_physical_metrics.csv) and [comparison](results/repaired_v003/W11_final/W11_physical_comparison.csv).

## How the controller uses preview

A three-phase 10 kV grid feeds a modular multilevel converter (MMC) with 132 full-bridge submodules. A 20 kV link connects it to 24 input-series, output-parallel dual-active bridges (ISOP-DAB) supplying the 800 V load.

Every millisecond the [energy manager](controllers/v003_task_energy_manager_core.m) evaluates 81 candidate power sequences over 24 ms. It uses the forecast and measured capacitor voltages to plan energy reserves in the MMC. The [DAB controller](controllers/SST_Controller_v003_repaired.m) regulates output voltage from local measurements. Its logged forecast input stays at 0 W.

The [paired cases](configs/v003_repaired_cases.m) share the plant, controller, initial conditions and load schedule. The only control change is `V003_TaskPreviewEnable`. The [W11 experiment](docs/v003_w11_final_results.md) uses a 4 mF link capacitor, 1 µs electrical sampling and a continuous start. These are simulation results. The [smaller-capacitor sweep](docs/v003_w10_fair_comparison.md) uses an average model and needs separate switching and hardware validation.

## Run the MATLAB checks

The reference setup uses MATLAB R2024b, Simulink, Stateflow and Simscape Electrical with Specialized Power Systems. In MATLAB, start at the repository root.

```matlab
setup_baseline_paths;
results = runtests('tests');
assertSuccess(results);
```

The [reproduction guide](docs/reproduce.md) includes a 250 µs startup example, full-run commands and expected runtimes. For a closer look, see the [power and voltage plots](results/repaired_v003/W11_final/W11_physical_voltage_power.png), [energy accounting](docs/v003_power_energy_ledger.md) and [controller signals](docs/v003_repaired_dbg_channels.md).

## Contributing and license

[Contributions](CONTRIBUTING.md) are welcome, especially independent reproductions, alternate load profiles and improvements to the measurement scripts. The [v002 study](docs/v002_validation.md) remains available for historical comparisons.

The original code, models and documentation are available under the [MIT License](LICENSE). MathWorks products and third-party components retain their own licenses.
