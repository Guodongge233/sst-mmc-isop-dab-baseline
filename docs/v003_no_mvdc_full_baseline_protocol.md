# V003 no-MVDC full-baseline and LVdc-capacitance protocol

## Frozen plant and controller

- Production model: `TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap`.
- Dedicated 4 mF MVDC capacitor: absent.
- C0/C1/C2 for the baseline: 1.8 mF, 720 uF, and 720 uF per module.
- Controller: `SST_Controller_v003_repaired` with no PI control.
- Every run is continuous from `t = 0`; the known-bad operating point is not used.

## Full-task trace

The frozen trace is identical for no-preview and preview cases:

| Time | Target load | Ramp |
| ---: | ---: | ---: |
| 0.210 s | 0.30 MW | 10 ms |
| 0.300 s | 1.20 MW | 10 ms |
| 0.380 s | 2.40 MW | 100 ms |
| 0.680 s | 0 MW | 100 ms |

The 2.4 MW platform lasts from 0.480 to 0.680 s. The load reaches zero at
0.780 s, leaving 120 ms for post-task energy and voltage recovery before the
0.900 s stop time.

## Required order

1. Run `E29_no_mvdc_repaired_no_preview_full_720uF` once.
2. If E29 passes the complete physical gate, freeze it as the no-preview
   baseline and run `E30_no_mvdc_repaired_preview_full_720uF` once.
3. Only after E30 passes, reduce C2 by exactly 100 uF/module per invocation:
   620, 520, 420, 320, 220, 120, and 20 uF/module.
4. Stop at the first failed complete gate. Do not skip directly to a smaller
   capacitor and do not run the remaining list in a batch.

## Frozen gates

- LVdc must remain within 792--808 V during the evaluated task window.
- Raw six-arm current includes startup and must remain below 1.2 kA.
- FBSM and Vpri limits, phase-current balance, AC P/Q truth, DAB saturation,
  and final physical-buffer energy slope must all pass the existing runner.
- The controller LV-energy estimate must equal `24*C2` for every physical
  C2 value.
- A result is reusable only when controller, model, load, and chart hashes
  match the current production files.
