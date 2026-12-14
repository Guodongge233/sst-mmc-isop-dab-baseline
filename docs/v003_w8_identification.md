# V003 W8 Repaired-Path Identification

## Scope And Evidence Contract

W8 does not tune the proposed controller. It identifies the repaired plant
paths needed by W9. Dynamic calibration comes from the accepted continuous
full-switching no-preview case
`R0_absolute_arm_energy_fcs_no_preview_full_r3`; the composite average record
then applies up/down steps, deterministic PRBS, and `2/5/8%` rated-power
amplitudes at `0.3/1.2/2.4 MW` in one execution. The average model contains no
PI controller and is not an alternative performance plant.

Model-mask evidence remains `C1=C2=720e-6 F`; the common LV capacitance is
`24*C2=17.28 mF`. The long `0.9 s` result stores its DAB trace at about
`46 us`, too close to the `50 us` switching period to sample capacitor pulse
current without aliasing. W8 therefore rejects that current trace and uses
the existing `5 us` and `7 us` physical C2-current logs. Over `1 ms` energy
windows they give individual gains `0.97239` and `0.96887`, correlation
`0.99184` and `0.96900`; the combined fit is `0.97348` with 95% CI
`0.96870..0.97825` and NRMSE `0.81292`.

## Full-Switching Calibration

| Path | delay10 | rise 10-90 | settling 2% | gain | NRMSE | energy lead |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `uMMC -> PgridTrue` | `0.553 ms` | `11.540 ms` | `20.546 ms` | `0.99924` | `0.89087` | `12.093 ms` |
| `uMMC -> W_FBSM` rate allocation | same | same | integrator | `0.16702` | `0.05536` | `12.093 ms` |
| `uMMC -> W_MVDC` rate allocation | same | same | integrator | `0.81152` | `0.49066` | `12.093 ms` |
| `iZ_common -> W_FBSM` | structural | structural | integrator | `60.123 kW/A` | closed-loop collinear | `0` |
| `phi model -> Pdab_primary` | `0.036 ms` | `0.754 ms` | `1.342 ms` | `0.99344` | `0.95943` | `0.790 ms` |
| `Pdab -> E_LV` | `0` | `0` | integrator | `0.97348` | `0.81292` | `0` |

The natural closed-loop trace cannot independently identify common-current
gain because `P_ac` and `iZ_common` are strongly collinear. W8 therefore uses
the physical repaired sign equation, `dW_FBSM/dt` contribution
`=3*Vdc*iZ_common`, bounded by measured Vdc, and exercises that channel
independently in the composite record. It is not presented as a natural-trace
fit.

The measured operating points are:

| Point | Pload | Pgrid true | Pdab primary | LVdc | MVDC |
| --- | ---: | ---: | ---: | ---: | ---: |
| `0.3 MW` | `0.300 MW` | `0.434 MW` | `0.314 MW` | `799.89 V` | `20.059 kV` |
| `1.2 MW` | `1.200 MW` | `1.690 MW` | `1.233 MW` | `800.14 V` | `20.052 kV` |
| `2.4 MW` | `2.400 MW` | `2.606 MW` | `2.466 MW` | `799.71 V` | `20.045 kV` |

## Timing Decision

The data replace the unsupported `37 ms`, `0.72`, `40 ms`, and `120 ms`
production assumptions:

| Decision | W8 value |
| --- | ---: |
| supervisory sample | `1 ms` |
| four candidate blocks | `4 x 6 ms` |
| execution horizon | `24 ms` |
| usable preview range | `13..30 ms` |
| MMC path gain | `0.999241` |
| nominal MMC dynamic deficit | `12.605 kJ` |

The default repaired initializer now uses `30 ms`, `24 ms`, and `0.999241`.
The old fixed `60 kJ` cap is removed. The interim W8 scalar audit guard
`1.25*2.4 MW*5.252 ms = 15.756 kJ` has now been replaced in W9 by measured
headroom-aware robust allocation; the scalar remains identification
provenance only and is not part of the production strategy.

## Interpretation Of The 100 ms Ramp

Prediction does not reduce the load's energy demand. It only changes when the
grid/MMC supplies energy. The standard `100 ms` ramp is `4.87` times slower
than the repaired MMC 2% settling time, so it is explicitly classified as a
non-degradation case, not the principal task-announcement advantage case.
For that ramp a strong no-preview controller can already keep LVdc tight by
drawing the short mismatch from upstream capacitors while the DAB reacts in
about `0.79 ms`. The proposed method can only reduce this upstream transient
energy swing; any claim of energy saving or large LVdc improvement on this
trace would be unsupported.

W10 must seek advantage only where the identified MMC lag, grid ramp/current
constraints, reduced storage, or forecast uncertainty makes the upstream
energy deficit active. It must retain the strong `100 ms` no-preview result
unchanged.

## Reproducer And Artifacts

Commands:

```matlab
identify_v003_repaired_natural_paths
run_v003_w8_composite_average_identification
runtests('tests/test_v003_repaired_w8.m')
```

Artifacts:

- `results/repaired_v003/W8_identification/W8_natural_path_identification.csv`
- `results/repaired_v003/W8_identification/W8_lv_cap_energy_validation.csv`
- `results/repaired_v003/W8_identification/W8_natural_operating_points.csv`
- `results/repaired_v003/W8_identification/W8_composite_average_paths.csv`
- `results/repaired_v003/W8_identification/W8_identified_timing_decisions.csv`
- `results/repaired_v003/W8_identification/W8_composite_average_identification.png`
- `results/repaired_v003/W8_identification/W8_composite_average_identification_manifest.json`

Open issue: final W11 selected full-switching preview runs must confirm that
the W9 supervisor respects the identified local model under forecast errors;
the average record alone cannot be called paper-ready performance evidence.
