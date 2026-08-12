# v003 Experiment: Remove the Dedicated 4 mF MVDC Capacitor

> Status note (2026-08-13): this file records the first E1 experiment and is
> retained as historical evidence. Its statements that the production model
> was unchanged and that `FF_MvdcBufferCap=0` selected an experimental path
> are superseded by `docs/v003_no_mvdc_controller_audit.md`. The production
> no-MVDC path now has no such parameter or energy state at all.

## Scope

This experiment removes only the dedicated capacitor block
`Solid-state Transformer/MVDC_Buffer_Capacitor` from a copy of the repaired
full-switching plant. The production repaired model remains unchanged.

The single physical case runs continuously from 0 to 0.9 s with the selected
MMC task-energy preview and the independent voltage-oriented DAB FCS. It covers
precharge, staged load rise, the 2.4 MW plateau, load reduction, and recovery.
No MPC weight, load trace, switching frequency, C1, C2, FBSM capacitance, or
DAB parameter was tuned for this experiment.

## Model and Control Changes

| Item | 4 mF baseline | Experiment |
|---|---:|---:|
| dedicated MVDC capacitor | 4.0 mF | physically absent |
| controller `Cmvdc` | 4.0 mF | 0 F |
| `Wmvdc` and `Wmvdc_ref` | active | zero |
| MVDC reserve headroom | active | zero |
| task-energy allocation to MVDC | active | identically zero |
| C1 per DAB primary module | 720 uF | 720 uF |
| C2 per DAB secondary module | 720 uF | 720 uF |
| FBSM capacitance | 1.8 mF | 1.8 mF |

The controller now obtains `Cmvdc` from `FF_MvdcBufferCap`. Existing production
cases still supply 4 mF, so their control law is unchanged. The no-cap case
supplies zero. A unit test verifies that nonzero task reserve produces exactly
zero `dE_MVDC` when this parameter is zero.

## Execution

```matlab
cfg = v003_repaired_cases('E1_no_mvdc_cap_preview_full');
[result,data,manifest] = run_v003_repaired_case(cfg);
```

The full-switching run required 47,884 s (13.30 h). The SPS network issued a
near-singular-matrix warning after the direct shunt branch was removed, but the
continuous simulation completed without numerical termination.

## Results

| Metric | 4 mF | No dedicated capacitor | Change |
|---|---:|---:|---:|
| LVdc mean | 799.946 V | 799.940 V | -0.006 V |
| LVdc minimum | 798.263 V | 797.917 V | -0.346 V |
| LVdc maximum | 801.804 V | 802.124 V | +0.320 V |
| LVdc Vpp | 3.541 V | 4.207 V | +18.80% |
| LVdc RMS error | 0.470 V | 0.479 V | +1.91% |
| MVDC minimum | 19.951 kV | 19.618 kV | -0.333 kV |
| MVDC maximum | 20.084 kV | 20.510 kV | +0.427 kV |
| MVDC Vpp | 132.76 V | 892.28 V | +572.12% |
| Vpri minimum / maximum | 776.91 / 880.97 V | 768.37 / 886.89 V | span +13.89% |
| FBSM minimum / maximum | 1014.53 / 1130.82 V | 997.24 / 1161.44 V | span +41.20% |
| raw arm-current peak | 514.66 A | 1222.86 A | +137.61% |
| estimated loss | 103.70 kW | 104.61 kW | +0.88% |
| absolute final energy slope | 0.914 kW | 20.443 kW | +2135.8% |

The no-cap result still satisfies the original 792-808 V LVdc band and the
original 18-22 kV MVDC selected range. FBSM and Vpri also remain inside their
existing voltage limits. Therefore, the 4 mF capacitor is not required to keep
the voltages bounded for this one tested trace.

It does not pass the complete physical gate because the unignored raw arm
current reaches 1222.86 A at 0.298905 s, above the 1.2 kA limit. The original
result file says `pass=1` because the pre-fix runner applied the complete task
gate only to `R0_*` IDs. The runner is corrected so every case with
`taskMetricsEnable=true` receives the same gate. The corrected aggregate result
for this experiment is **FAIL**, with raw arm current as the only failed gate.

## Peak Event

The peak occurs about 1.1 ms before the 0.300 s task transition. At the nearest
saved samples:

| Quantity | Value |
|---|---:|
| actual load | 0.300 MW |
| AC input power | 0.847 MW |
| task reserve | 5.550 kJ |
| allocation to MVDC | 0 J |
| allocation to FBSM | 5.182 kJ |
| allocation to Vpri | 0.368 kJ |
| iBP / iBL | 1182.9 / 1137.2 A |
| B-phase common arm current `(iBP+iBL)/2` | approximately 1160 A |
| B-phase differential current `iBL-iBP` | approximately -45.7 A |

The event is consequently an energy/circulating-current transient, not a large
grid load current. With no MVDC capacitor, 93.4% of the requested positive
reserve at this instant is assigned to FBSM energy. The MMC input exceeds the
instantaneous load by about 0.547 MW while that reserve is being established.

## Conclusion

Deleting the 4 mF branch is feasible from the voltage-regulation perspective
for the tested task trace: LVdc remains within +/-1%, and MVDC has about 4.46%
Vpp instead of becoming unstable. Direct deletion is not yet acceptable under
the current preview allocation because it transfers the precharge burden to
FBSM energy and creates a raw arm-current limit violation.

The next control change, if pursued, should constrain the FBSM reserve charging
rate or circulating-current consequence when `Cmvdc=0`. It should not restore a
fictional MVDC energy state, and it should not alter the fast DAB voltage MPC.
No such retuning is included in this experiment.

Static analysis reports no issue in the new analysis or test files. The final
repository regression result is 76 passed, 0 failed, and 0 incomplete.

## Artifacts

- `results/repaired_v003/E1_no_mvdc_cap_comparison/no_mvdc_cap_voltage_power_comparison.png`
- `results/repaired_v003/E1_no_mvdc_cap_comparison/no_mvdc_cap_storage_current_comparison.png`
- `results/repaired_v003/E1_no_mvdc_cap_comparison/no_mvdc_cap_summary.csv`
- `results/repaired_v003/E1_no_mvdc_cap_comparison/no_mvdc_cap_peak_event.csv`
- `results/repaired_v003/E1_no_mvdc_cap_comparison/no_mvdc_cap_gate_audit.csv`
- `results/repaired_v003/E1_no_mvdc_cap_comparison/no_mvdc_cap_assessment.json`
- `results/repaired_v003/E1_no_mvdc_cap_comparison/no_mvdc_cap_compact_trace.csv`
