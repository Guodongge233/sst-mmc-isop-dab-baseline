# V003 No-MVDC LVdc Capacitance Baseline

## Approved production route

The selected baseline is the continuous-from-zero, no-operating-point,
fixed-forecast energy-trajectory route. Its production files are:

- Model: `models/TFFMMC_fullMMC_ISOPDAB_v003_ac2_energy_trajectory_no_mvdc.slx`
- Controller: `controllers/SST_Controller_v003_ac2_energy_trajectory.m`
- Energy trajectory core: `controllers/v003_task_energy_trajectory_core.m`
- Plant configuration: `configs/v003_ac2_energy_trajectory_plant.m`
- Case configuration: `configs/v003_ac2_minimal_cases.m`
- Initialization: `init/init_v003_ac2_golden_defaults.m`
- Runner: `scripts/run_v003_ac2_minimal_case.m`

The governing commits are:

| Commit | Role |
| --- | --- |
| `ac2be24a702b2f11906d4f240b7c40b89233ae2d` | Established physical operation without the dedicated MVDC buffer capacitor. |
| `b511a3b53f81e2ed7e4a78e8ecf56ec7e278e5ef` | Routed the existing symmetric MPC executable energy state to the plant. |
| `b7781b14e021f73ecb7739481fa13ee254d97765` | Added the 620 uF short case and corrected case metadata. |
| `ac41d2819d7c10f0b24a67c813b925c3084e9e10` | Added the F5 620 uF full case and dynamic report window. |
| `e34761c8347849456eff24d022daf83fe94ce7bc` | Added the S6 520 uF short case. |
| `525286b` / `b1cf3cb` | Introduced the isolated S7 state-prediction experiment; this route is rejected. |
| `e4ec543cd26bf67b6e5e73af4015604b039d1725` | Removed the failed S7 production candidate and restored the F4/F5/S6 route. |

The generated manifests retain `parent_commit=ac2be24` as the golden physical
provenance. F4, F5, and S6 use the same production model/controller run
identity recorded in their manifests.

## Capacitance identity

For the selected F5 baseline:

- The dedicated 4 mF MVDC capacitor is physically absent:
  `dedicated_mvdc_capacitor_present=false`.
- The controller MVDC capacitor state is zero:
  `controller_mvdc_cap_estimate_F=0` and `FF_MvdcBufferCap=0`.
- DAB primary capacitor `C1` remains `0.00072 F` per module (`720 uF`).
- LVdc capacitor `C2` is `0.00062 F` per module (`620 uF`).
- With 24 parallel output modules, `Clv_eq=24*C2=0.01488 F`.
- The controller uses the same value: `FF_LvCapEstimate=0.01488 F`.

No fictional MVDC capacitor energy state participates in this baseline.

## Sweep evidence

| Case | C2/module | Simulated interval | Result | Task-window LVdc | Raw arm peak | DAB primary raw peak |
| --- | ---: | ---: | --- | ---: | ---: | ---: |
| F4 | 720 uF | 0 to 0.9 s | Full PASS | 798.300924127749 to 801.681374217261 V | 1099.70570049315 A | 278.067861286664 A |
| F5 | 620 uF | 0 to 0.9 s | Full PASS | 797.382086111514 to 801.971677868314 V | 995.743300506766 A | 280.941950596697 A |
| S6 | 520 uF | 0 to 0.52 s | Voltage-path near-pass; not a validated baseline | 797.874577838509 to 802.0246304438 V | 1156.88266970801 A | 287.791793186064 A |
| S7 | 520 uF | 0 to 0.52 s | Rejected and rolled back | 785.67436670164 to 802.345946705581 V | 1331.16023568842 A | 7342.35084443534 A |

S7 was an experimental controller route, not another capacitance point. Its
state predictor caused module-level Vpri runaway (`-1.16876156020363` to
`8882.53427735483 V`) and was removed by `e4ec543`.

## F5 exact metrics

F5 is a continuous 0 to 0.9 s run. Task metrics use 0.22 to 0.9 s, final
energy slopes use 0.8 to 0.9 s, and the normal power-ledger window begins at
0.8800245 s. Values below are copied from the generated F5 metrics row.

| Quantity | Exact value |
| --- | ---: |
| LVdc mean/min/max/pp | 799.979221390921 / 797.382086111514 / 801.971677868314 / 4.5895917567999 V |
| LVdc RMS error | 0.53098562833576 V |
| Raw six-arm current peak | 995.743300506766 A at 0.459372 s |
| DAB primary `IdcL` raw peak | 280.941950596697 A at 0.504006 s, module 10 |
| DAB secondary `Isec` raw peak | 276.881236257331 A at 0.505045 s, module 6 |
| MVDC min/max/pp | 19644.6879108178 / 20426.5258283951 / 781.837917577264 V |
| FBSM capacitor min/max | 997.564954711152 / 1165.60843649066 V |
| Vpri min/max | 783.510442579771 / 888.85421781325 V |
| Vpri module standard deviation mean/max | 11.5673766891656 / 27.0854341086785 V |
| AC true P/Q/S | 1777157.60737488 W / -547.336119620853 var / 1777286.65812048 VA |
| AC Vll RMS / line-current RMS | 10000.0000003699 V / 102.611693045503 A |
| AC phase-current RMS A/B/C | 102.704042981173 / 102.570324406763 / 102.560649156518 A |
| AC phase RMS mismatch / negative sequence | 0.00139744165167414 / 0.000880432289833039 |
| Power factor | 0.999927388896435 |
| Ledger MMC DC / DAB primary / DAB secondary / load | 1684005.18873269 / 1643472.42250678 / 1588846.6331799 / 1599990.32859876 W |
| Whole-SST ledger residual RMS/mean | 40484.7257233602 / -14709.6570379409 W |
| Power-ledger result | `power_ledger_pass=1` over 18000 cycles |
| Final FBSM/MVDC/Vpri/total energy slopes | 11630.3625659028 / 0 / 558.588007855741 / 12282.1033553196 W |
| Phi/Pcmd saturation ratio | 0 / 0 |
| Task-window phi/Pcmd saturation mean | 0 / 0 |
| Estimated total loss | 106757.533645356 W |
| DAB preview leakage | `task_manager_dab_preview_abs_max_W=0`; isolation PASS |
| Overall result | `pass=1`, `failure_class=none` |

## Why S6 does not qualify

S6 keeps the voltage and module paths healthy over its short 0 to 0.52 s
window: LVdc is `797.874577838509` to `802.0246304438 V`, MVDC is
`19581.8527169403` to `20444.440085924 V`, FBSM capacitors are
`1007.21832250372` to `1159.20806318875 V`, Vpri is `784.790786039183` to
`886.337340326187 V`, AC balance passes, PF is `0.999741039544875`, and the
power ledger passes.

It is not an all-constraint baseline for two independent reasons:

1. `IdcL_raw_peak_A=287.791793186064 A` at `0.456769 s` in module 4. This is
   `2.572251 A` above the `285.219542 A` engineering screening threshold, so
   `dab_current_pass=0`.
2. Its 0.50 to 0.52 s endpoint gives FBSM/Vpri/total energy slopes of
   `-147050.346227757`, `-4897.30849770328`, and `-151892.101994409 W`.
   This 20 ms transition endpoint cannot establish final steady energy drift;
   it is not a substitute for a complete 0.9 s run.

S6 is therefore a voltage-path near-pass, not a fully validated baseline.

## Auditable package

Only each case's generated `metrics.csv` and `manifest.json` are retained in
the compact package:

- `results/repaired_v003/F4_ac2_energy_trajectory_full_720uF_fixed_forecast/`
- `results/repaired_v003/F5_ac2_energy_trajectory_full_620uF_fixed_forecast/`
- `results/repaired_v003/S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast/`
- `results/repaired_v003/S7_ac2_dab_state_prediction_0p52s_520uF_fixed_forecast/`

Raw checkpoints, MAT result bundles, numerical/full/task/startup/power-ledger
traces, PNGs, and failure sidecars are intentionally excluded. The manifests
still identify those original run artifacts, but this Git package contains
only the small files needed to audit configuration identity and reported
metrics.

## Scoped conclusion

`620 uF/module` is the smallest value with a complete continuous 0 to 0.9 s
all-constraint PASS among the tested `720/620/520 uF` values. It is not proven
to be the global physical minimum. The approved baseline remains the F5
no-4mF production route; S7 remains rejected and rolled back.
