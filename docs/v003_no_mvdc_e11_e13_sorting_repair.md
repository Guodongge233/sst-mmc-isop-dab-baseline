# v003 no-MVDC bounded FBSM sorting repair

## Scope

After E10 failed, no additional long simulation was launched. The repair was
derived from compact traces of every one of the 132 FBSM capacitor voltages,
all six raw arm currents, packed gate states, insertion counts, and controller
diagnostics. C0 remained 1.8 mF per FBSM, C1 remained 720 uF per DAB primary,
and C2 remained 720 uF per module. No MPC weight was changed.

The dedicated 4 mF MVDC capacitor remains absent. The no-MVDC audit still has
zero active hits for `FF_MvdcBufferCap`, `Cmvdc`, `wMvdc`, `dEMvdc`,
`VdcRefTask`, and `pGridVdcCtrl`. The retained `vdcEst` and `wVpri` quantities
belong to the physical 24-series DAB-primary capacitor string, not to a hidden
parallel MVDC capacitor.

## E11 diagnosis

E11 restored one-in/one-out balancing swaps while keeping count changes to one
module. It removed the E10 state lock but still failed the FBSM startup gate.

| Metric | E11 |
|---|---:|
| Raw arm-current peak | 419.06 A at 8.870 ms |
| State Hamming maximum | 2 |
| FBSM minimum / maximum | 947.52 / 1249.14 V |
| FBSM span | 301.62 V |
| Maximum within-arm standard deviation | 60.79 V |
| AC breaker close | 9.925 ms |

The six capacitor-vector to PWM-vector mappings were identified directly from
`dVcap/dt` and packed switch states. The identity mapping was the best match
for 95.5% to 100% of modules in every arm; the reverse mapping match ratio was
zero. All six identified capacitor-current polarities were positive. Vector
permutation and charge/discharge sign errors were therefore excluded.

The decisive result was transition timing. For every arm, the recorded gate
transition matched the bounded selector evaluated with the `t-1` sample in
100% of 11,449 eligible transitions. Match ratios using the apparent current
sample were only 74.3% to 76.2%. Instantaneous arm current changed sign about
260 to 267 times per millisecond, so the one-sample stale sign made the
selector anti-balancing for roughly half of active samples.

## Predictor selection

Offline replay used the recorded insertion-count trajectory and measured
capacitor voltages; it did not alter or re-run the plant. A first-order
prediction was selected instead of a filter or quadratic extrapolator.

For the E12 trajectory, predicting only the next interval start with
`2*i(k)-i(k-1)` gave 81.7% mean charge-sign accuracy. The FBSM capacitor
receives charge over the full following 1 us gate interval, so the correct
first-order target is its mean current:

`i_interval = 2.5*i(k) - 1.5*i(k-1)`

This raised mean interval-charge sign accuracy to 91.0% and changed the
six-arm mean variance drive from -0.465 kV A to -1.945 kV A. Quadratic start
prediction had only 82.1% sign accuracy and was rejected. The predicted
current is used only to choose capacitor-balancing priority. The measured arm
current still controls the 480 A swap inhibit and all 1.2 kA safety checks.

## Short-case validation

| Metric | E11 bounded swap | E12 endpoint prediction | E13 interval prediction |
|---|---:|---:|---:|
| Raw arm-current peak (A) | 419.06 | 279.76 | 275.48 |
| FBSM minimum (V) | 947.52 | 961.24 | 990.98 |
| FBSM maximum (V) | 1249.14 | 1214.08 | 1188.55 |
| FBSM span (V) | 301.62 | 252.84 | 197.57 |
| Max within-arm std (V) | 60.79 | 44.54 | 28.76 |
| State Hamming maximum | 2 | 2 | 2 |
| Breaker close (ms) | 9.925 | 9.931 | 9.985 |
| Startup physical gate | fail | fail | pass |

The E13 gate requires the uncropped raw arm peak to remain below 1.2 kA,
Hamming distance to remain at most two, all FBSM voltages to remain inside
987.3 to 1206.7 V, and synchronized breaker closure. E13 passed all four.
The generic case `pass` flag remains false because a 12 ms startup-only trace
cannot satisfy the normal-window AC power-factor assertion; that assertion is
not used as the startup-repair gate.

## Evidence

- `results/repaired_v003/no_mvdc_e11_rootcause/`
- `results/repaired_v003/no_mvdc_e12_rootcause/`
- `results/repaired_v003/no_mvdc_e13_rootcause/`
- `results/repaired_v003/no_mvdc_e13_rootcause/e11_e12_e13_startup_comparison.png`
- `results/repaired_v003/no_mvdc_e13_rootcause/e11_e12_e13_startup_comparison.csv`

## Remaining gate

E13 proves only the 0 to 12 ms startup layer. It does not establish a repaired
no-MVDC baseline, a full task result, or an acceptable C2 minimum. The next
necessary simulation is one continuous short no-load/DAB-start case. A full
0.9 s task case and the 100 uF-per-module C2 reduction sequence remain blocked
until that intermediate physical gate passes.
