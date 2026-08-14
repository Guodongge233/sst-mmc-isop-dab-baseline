# V003 no-MVDC 0.3 MW small-load gate

## Case contract

- Case: `E28_no_mvdc_energy_path_repair_0p3MW_0p12s`.
- Plant: repaired full-switching MMC-ISOP-DAB without the dedicated 4 mF
  MVDC capacitor.
- Controller: the same no-preview controller validated by E27.
- C0/C1/C2: 1.8 mF, 720 uF, and 720 uF per module.
- Continuous simulation: `0 -> 0.12 s`, no operating-point restore.
- Load: zero through 85 ms, linear ramp to 0.3 MW at 100 ms, then a
  20 ms platform.
- Preview: disabled. The forecast copy is configuration-only and contributes
  zero task reserve or MMC preview power.

## Result

The formal runner passes with `failure_class = none`.

| Metric | 100--120 ms result |
| --- | ---: |
| Load truth | 297.65 kW |
| Grid active power truth | 333.45 kW |
| MMC DC-terminal power | 320.38 kW |
| DAB primary power | 313.78 kW |
| AC power factor | 0.99887 |
| iA / iB / iC RMS | 19.43 / 19.16 / 19.23 A |
| Phase RMS mismatch | 1.438% |
| LVdc range | 798.43--801.20 V |
| LVdc peak-to-peak | 2.770 V, 0.346% of nominal |
| C1 stack range | 19.729--19.780 kV |
| C1 stack peak-to-peak | 50.77 V, 0.254% of nominal |
| FBSM capacitor range | 1077.72--1107.33 V |
| Vpri range | 781.27--856.34 V |
| Raw arm peak, 100--120 ms | 101.41 A |
| Raw arm peak including startup | 130.16 A |
| FBSM energy slope | +9.48 kW |
| Whole physical-buffer slope | +9.83 kW |
| Phase-shift saturation ratio | 0 |
| Power-command saturation ratio | 0 |
| Candidate current/energy violations | 0 / 0 |

The grid supplies the load, converter loss, and post-ramp buffer recovery.
The FBSM, C1, Vpri, LVdc, arm-current, DAB, and power-ledger constraints all
pass. The full task remains no-preview, and no dedicated MVDC energy state is
present in the controller.

## Limitation

The 20 ms platform is a small-load physical gate, not a final steady-state
claim. FBSM energy rises by approximately 199 J over the platform and the
whole buffer slope is +9.83 kW, indicating intentional restoration after the
load ramp. The values remain well inside limits and energy is not jointly
depleting, but a longer/full task case is still required before freezing the
720 uF no-MVDC baseline or beginning the C2 reduction sequence.

## Evidence

- `results/repaired_v003/E28_no_mvdc_energy_path_repair_0p3MW_0p12s/`
- `results/repaired_v003/no_mvdc_endurance_audit/E28_endurance_summary.csv`
- `results/repaired_v003/no_mvdc_small_load_gate/E28_small_load_summary.csv`
- `results/repaired_v003/no_mvdc_small_load_gate/E28_small_load_gate.png`
