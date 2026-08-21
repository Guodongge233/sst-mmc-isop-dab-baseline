# E4 Root Cause and Faithful E5 Reduced-Bench Recheck

## Scope

This package diagnoses the saved E4 full-SST failure, corrects the timing and
measurement fidelity of the four-module switched ISOP-DAB bench, and rechecks
the unchanged isolated E5 algorithm. No full-SST simulation was run. The S6
production controller/model and the production E5 controller/selector are
unchanged by this correction.

The faithful recheck does not pass E5. That negative result is retained rather
than compensated by another control change.

## E4 full-SST failure and root cause

The source case is `E4_ac2_eps_allocator_0p52s_520uF_fixed_forecast` at source
commit `f16d425d6dff88fe8539039f05590e138b843461`. It has C1 = 720 uF/module,
C2 = 520 uF/module, no dedicated 4 mF MVDC capacitor and zero DAB task preview.

The saved full-SST run reached 404.121350 A IdcL and 405.692446 A Isec in
module 14. Its first recorded substitution was at 0.313550 s, first unresolved
set at 0.415450 s and first actual two-side current exceed at 0.455977 s.

The primary code defect is the E4 power-model inconsistency:

```text
outer model:   Pmodel = sum_j dab_power_sps(phi_j)
physical gate: vbridge_j = dab_eps_gates(phi_j,delta_j)
```

A new `delta` therefore changed physical bridge power after an SPS-only outer
decision. The delayed measured bias corrected the previous waveform, the next
outer decision changed `phi`, and the fixed-phi allocator expanded `delta`
again. This sustained phi/delta interaction preceded empty feasible sets and
the current growth. Candidate generation itself remained complete.

The existing SPS/coupled-state predictor also has a separate residual error.
For example, the saved S6 module-17 event at 0.492600 s predicted
279.721104/272.661766 A and reached 285.998056/280.841705 A. That finite error
does not explain E4's sustained delta feedback and must not be conflated with
the outer SPS/EPS model mismatch.

The E4 manifest mechanism text was corrected in
`scripts/configure_v003_ac2_minimal_case.m`. This is metadata only.

## Corrected four-module switched bench

`models/ISOP_DAB_4cell_v003_e45_switched.slx` contains four physical DAB
modules, 32 switched IGBTs, input-series/output-parallel connections, C1 =
720 uF/module, C2 = 520 uF/module and Clv = 4*C2 = 2.08 mF. There is no
dedicated 4 mF MVDC capacitor.

The electrical parameters are:

| Parameter | Value |
|---|---:|
| Physical transformer and coupled predictor ratio | 833/800 |
| S6 outer analytic SPS model ratio | 25/24 |
| Switching frequency / gate step | 20 kHz / 1 us |
| Lext / Lp / Ls / Lm | 2.5 / 5.3 / 5.0 / 500 uH |
| Rp / Rs / switch Ron | 5.0 / 4.8 / 1.0 mOhm |

Modules `[4,6,14,17]` are selected automatically from the saved histories.
Their retained production carrier offsets are `[6,10,27,33]` samples.

The corrected scheduler performs one common FCS update every 50 us. At that
instant it evaluates the held waveform through each module's future boundary,
using 44/40/23/17 us prefixes for these four offsets. `phiNext/deltaNext` are
then held and latched only when each local carrier cycle advances. A generic
timing test additionally covers nonzero one-sample and 49-sample prefixes.

The future S6 plan is reconstructed from the active waveform immediately after
each module's next boundary. `DBG(112+j)` active hold is no longer presented as
the future plan. S6 and E4 modes replay their recorded future commands and
reproduce their switched physical consequences. They do not independently
regenerate the source outer-controller decisions.

The source replay now covers 0.300000 through 0.500000 s, including the saved
module-17 event at 0.492600 s. The bench retains physical bridges,
transformers, capacitors, currents, interleaving and latches. It replays the
omitted MMC/LV environment and only four selected modules, so it does not prove
24-module/full-SST closed-loop behavior or preserve every later full-SST
current state exactly.

## Corrected switched results

| Metric | S6 replay | E4 command replay | E5 unchanged |
|---|---:|---:|---:|
| IdcL peak (A) | 288.401712 | 397.265881 | 305.167638 |
| Isec peak (A) | 286.355348 | 435.276605 | 297.161308 |
| IdcL RMS max (A) | 94.421192 | 99.168124 | 94.354445 |
| Isec RMS max (A) | 97.611199 | 105.286551 | 97.387373 |
| LVdc min/max (V) | 797.098016 / 804.979351 | 796.905676 / 804.979351 | 797.097721 / 804.979351 |
| Vpri min/max (V) | 770.328914 / 918.373878 | 738.616893 / 923.781376 | 770.328914 / 918.373878 |
| Mean Pprimary (kW) | 270.983763 | 270.501235 | 270.903512 |
| Mean Psecondary (kW) | 262.050590 | 261.952828 | 261.988162 |
| Energy closure ratio | 3.1571% | 3.0081% | 3.1518% |
| Energy closure error (J) | 1677.275946 | 1596.384527 | 1673.997464 |
| Delta max/final | 0 / 0 | 8 / 4 | 4 / 0 |
| Substitution count | 0 | 1584 | 110 |
| Unresolved count, total/task | 0 / 0 | 1117 / diagnostic | 4 / 0 |
| False-safe decisions | 0 | 11 | 2 |

The corrected `model_primary_error_rms_W` uses `DBG3-DBG1`, not `DBG3-DBG2`.
The values are 58.764768, 71.509017 and 57.770018 kW for S6, E4 and E5.
Copper-energy accounting now uses the physical 1 mOhm switch Ron once.

E4 still reproduces the intended regression: primary/secondary peaks rise
37.747%/52.006%, delta remains nonzero, and unresolved actions accumulate.
This is a recorded-command replay with physical switched consequences, not an
independent E4 closed-loop regeneration.

E5 transfers essentially the same power as S6. Its mean primary/secondary
differences are -80.251308/-62.427176 W, so the result is not obtained by
reducing required power. Nevertheless, E5 is worse than S6 in both peak
currents and violates both established limits. It therefore fails this
faithful reduced test.

## First E5 causal failure

The first corrected-bench E5 false-safe occurs at source decision 0.486800 s
in source module 14. The original SPS plan is already predicted unsafe at
361.980757/362.780973 A. E5 selects `(phi,delta)=(3,4)`, predicted at
245.890718/234.115009 A with 16 feasible candidates, but the switched next
cycle reaches 301.363482/292.894476 A. The primary prediction misses by
55.472764 A and crosses the 285.219542 A limit.

The maximum event occurs at source decision 0.498850 s, again in module 14:

| Quantity | Value |
|---|---:|
| Base SPS prediction | 366.144472 / 366.698956 A |
| Selected `(phi,delta)` | `(3,4)` |
| Selected prediction | 249.654611 / 238.350393 A |
| Switched next-cycle peak | 305.167638 / 297.161308 A |
| Feasible candidates reported | 17 |

Thus the corrected scheduling exposes a candidate-predictor false-safe. It is
not an empty-set fallback, persistent-delta failure or reduced-power result.
Per the review boundary, production E5 was not changed to compensate it.

## Module-17 coverage

At source time 0.492600 s the corrected bench records:

| Case | Predicted IdcL/Isec (A) | Actual next-cycle IdcL/Isec (A) | False-safe |
|---|---:|---:|---:|
| S6 | 268.206209 / 262.173280 | 258.900124 / 262.368191 | no |
| E4 replay | 187.659879 / 175.555586 | 184.044965 / 171.271170 | no |
| E5 | 265.170198 / 264.076567 | 256.102490 / 264.336656 | no |

The timestamp and future `phi=3` action are covered, but the four-module replay
does not recreate the full-SST S6 module-17 initial current that produced
285.998056 A. Therefore this bench observation measures E5 on its own switched
trajectory; it neither erases nor reproduces the saved full-SST residual.

## Verification and status

The correction passes unit tests for common-FCS scheduling, future-plan
reconstruction, 1/49-sample prefixes, EPS gate symmetry, S6 isolation,
chart/source synchronization and metric channel semantics. New/changed MATLAB
files have zero `checkcode` findings, and the four-module model completes a
zero-time update compile. The existing near-singular Specialized Power Systems
warning remains unchanged.

No full-SST run was executed. S6 production and production E5 files have zero
diff in this correction. E5 remains isolated and is not approved for a costly
full-SST run because the faithful reduced switched bench now demonstrates two
false-safe decisions and higher peak current than S6.
