# v003 no-MVDC E8 root-cause repair

> Historical E8 repair record. The one-bit selector described below was
> falsified by E10 because it prevented constant-count capacitor-balancing
> swaps. The active follow-up is `v003_no_mvdc_e10_rootcause_repair.md`.

## Scope

This repair loop was started after the single full-task E8 run failed. No
second long case was launched. The 4 mF dedicated MVDC capacitor remains
absent; `C1=720 uF/module` and `C2=720 uF/module` are unchanged.

## E8 outcome

| Metric | E7 | E8 |
|---|---:|---:|
| Runtime | 13.702 h | 13.187 h |
| Raw arm-current peak | 875.50 A | 1726.97 A |
| Peak time | 0.597044 s | 0.708355 s |
| Task LVdc peak-to-peak | 4.030 V | 10.461 V |
| Task FBSM min/max | 834.84 / 1311.20 V | 768.56 / 1380.55 V |
| Task Vpri min/max | 763.03 / 907.03 V | 748.52 / 895.33 V |
| IdcL raw peak | 291.49 A | 317.18 A |
| Isec raw peak | 286.04 A | 324.02 A |

E8 therefore disproved the 50 us final-layer arm-energy prediction. It
improved the three-phase RMS mismatch but made the actual switching plant
less safe.

## Verified root causes

1. The old arm selector globally re-sorted all 22 modules every 1 us. In
   the saved E7/E8 traces, the maximum set Hamming distance is 22 and the
   median is 12. A sign reversal can therefore replace almost the complete
   inserted set even when insertion count barely changes.
2. The arm candidate evaluated capacitor-energy change over 50 us although
   its switching action executes every 1 us. This exaggerated a one-step
   action by a factor of 50 and let the energy term dominate physical
   current recovery.
3. The DAB candidate loop accepted `IdcL` and `IdcSec`, but its current gate
   used only a steady-state SPS formula. E8 produced 317.18 A while this
   path did not propagate the measured transient state into candidate
   feasibility.
4. Uniform waveform decimation omitted the exact 1726.97 A sample from the
   saved arm waveform even though the scalar metric saw it.

## Implemented repair

- MMC insertion sets are stateful. With the candidate count constrained to
  `n(k)-1`, `n(k)`, or `n(k)+1`, the new ordering proves a maximum one-bit
  set change per arm and plant step. Capacitor-balancing priority is retained
  for the one module being inserted or removed.
- The arm energy prediction horizon is the physical `TsPlant=1 us`; current
  recovery breaks ties once measured current enters the guard region.
- DAB current prediction starts from measured `IdcL` and `IdcSec`, holds the
  active phase until the module-specific carrier boundary, then integrates
  the candidate bridge voltage for one full cycle. A switching-edge event
  implementation is exactly cross-checked against a 1 us brute-force model.
- Diagnostics 266-271 record arm Hamming distance, inserted-voltage step,
  sampled arm current, active MMC preview power, and DAB candidate current
  peak/violation.
- Saved data now retains the entire first 2 ms and every channel's signed and
  absolute extrema.

## 4 mF audit

The current production sources contain zero active references to
`FF_MvdcBufferCap`, `Cmvdc`, `wMvdc`, `dEMvdc`, `VdcRefTask`, or
`pGridVdcCtrl`. The model contains zero dedicated MVDC capacitor blocks and
the controller chart contains zero retired MVDC parameters. The remaining
`vdcEst=sum(abs(Vpri))` and `wVpri` signals describe the real 24-series C1
terminal and must remain in the physical controller.

## Verification before another long run

- 21 focused MMC/DAB tests pass, including the exhaustive one-bit selector
  property and exact event-integrator/brute-force equivalence.
- The final hash-matched 250 us continuous compile smoke passes in 25.715 s.
- Smoke raw arm peak is 189.91 A.
- Smoke per-step arm Hamming maximum is 1.
- Smoke inserted-voltage step maximum is approximately 1097 V.
- No full-task claim is made until the next single 0.9 s run finishes.

Reproducible outputs are under
`results/repaired_v003/no_mvdc_e8_rootcause/`.
