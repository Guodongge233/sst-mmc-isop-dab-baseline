# V003 E6 Tustin-edge EPS candidate

## Status

E6 is an isolated reduced-bench candidate. It is **not approved for
promotion** because its only switched run retained one primary-current
false-safe event. No full-SST E6 simulation was run.

The stable S6 production controller and the rejected E5 experiment remain
unchanged. E6 changes one physical mechanism only: the discrete propagation
used for the EPS prefix, candidate current, RMS current, and bridge power.

## Physical discrete model

The approved primary-referred state is

```text
x = [IdcL; Isec/n]
u = [Vpri*spri; n*Vlv*ssec]
M*dx/dt = -R*x + diag([1,-1])*u
```

For the 1 us SPS powergui Tustin/Backward-Euler network, E6 uses

```text
AT = (M/dt + R/2)^-1 * (M/dt - R/2)
BT = (M/dt + R/2)^-1 * diag([1,-1])/2
x[k+1] = AT*x[k] + BT*(u_previous + u_current)
```

The measured `x[k]` is one electrical sample behind the current gate sample.
Therefore the first prediction step uses bridge slots `(k-1,k)`. The held
prefix uses every adjacent pair through slot 49. The active-to-candidate latch
edge uses `(active slot 49,candidate slot 0)`. Candidate power and RMS use the
same Tustin state track over all 50 adjacent candidate edges, including the
`49 -> 0` closure. No edge is duplicated or omitted.

The model parameters remain the physical values already extracted with
`get_param`: `n=833/800`, `Lext=2.5 uH`, `Lp=5.3 uH`, `Ls=5.0 uH`,
`Lm=0.5 mH`, `Rp=5 mOhm`, `Rs=4.8 mOhm`, switch `Ron=1 mOhm`, and
`fs=20 kHz`.

## Reviewer benchmark reconstruction

At the saved E5 m14 decision at source `0.486800 s`, the measured state was
`IdcL=-16.385383 A`, `Isec=-33.737440 A`, `Vpri=884.163557 V`, and
`Vlv=799.356172 V`. Ten Tustin edges predict
`-123.986262/-129.126306 A`; the switched model measured
`-124.068391/-129.211171 A` at source `0.486810 s`.

For the E5-selected `(phi=3,delta=4)` waveform:

| Source decision | Old ZOH peak (A) | E6 TBE same-action peak (A) | Switched peak (A) |
|---|---:|---:|---:|
| 0.486800 s | 245.891 / 234.115 | 303.775 / 295.390 | 301.363 / 292.894 |
| 0.498850 s | 249.655 / 238.350 | 307.556 / 299.643 | 305.168 / 297.161 |

Thus the roughly 55 A primary underprediction is removed. The same-action TBE
prediction is conservative by 2.412 A and 2.388 A at the two events. With the
candidate grid and E5 lexicographic ordering unchanged, E6 selects
`(phi=3,delta=2)` at both saved states, predicting respectively
`244.436/232.595 A` and `248.203/236.835 A`.

Evidence:

- `results/repaired_v003/E6_4cell_switched/offline/E6_tbe_event_summary.csv`
- `results/repaired_v003/E6_4cell_switched/offline/E6_tbe_event_candidates.csv`
- `results/repaired_v003/E6_4cell_switched/offline/E6_tbe_event_comparison.png`

## Isolated implementation

The production E6 copy uses the original S6 outer SPS planner, phase grid
`-7:7`, symmetric EPS delta grid `0:2:24`, current limits, and E5
lexicographic ordering. The selected Tustin candidate supplies both
`pPredPrimary` and `pPredSecondary`; `pTotal` and `pModel` no longer mix the
Tustin candidate with the old analytic SPS power for that waveform.

Healthy predicted-safe SPS commands still output `(phiPlan,0)`, so their gate
vectors remain bit-equivalent to S6. The old ZOH helpers remain present solely
for historical E1-E5 replay.

The four-module testbench is an isolated copy of the approved E45 topology:
four input-series/output-parallel modules, 32 production switches, 1 us gates,
20 kHz switching, source carrier offsets, module-local latch boundaries,
`C1=720 uF/module`, `C2=520 uF/module`, and `Clv_eq=2.08 mF`. It replays source
`0.300-0.500 s` and does not simulate the full SST.

## Single switched result

The only E6 switched run is
`B14_E6_tbe_m4_m14_fixture`:

| Metric | E6 result | Requirement | Status |
|---|---:|---:|---|
| IdcL peak | 285.673882 A | <=285.219542 A | FAIL by 0.454340 A (0.159%) |
| Isec peak | 284.124367 A | <=296.984848 A | PASS |
| LVdc | 797.098016-804.979351 V | 792-808 V | PASS |
| Vpri | 770.328914-918.373878 V | healthy/no collapse | PASS |
| Mean primary power | 270.982252 kW | preserve S6 | within -1.511 W |
| Mean secondary power | 262.049547 kW | preserve S6 | within -1.043 W |
| Power closure ratio | 3.1569% | <=5% | PASS |
| Task substitutions | 2 | diagnostic | recorded |
| Task unresolved | 0 | 0 | PASS |
| Final delta | 0 | 0 | PASS |
| False-safe events | 1 | 0 | FAIL |

E6 reduced the rejected E5 primary peak from `305.167638 A` to
`285.673882 A` and the S6 peak from `288.401712 A`, but did not clear the
screening limit with margin.

### First failure

At source decision `0.498900 s`, m14 held `(phi=3,delta=2)` and the outer SPS
plan requested `(phi=3,delta=0)`. The module had 23 us to its latch. The Tustin
selector predicted `274.643412/272.213026 A` and therefore retained the base
SPS action without enumerating EPS alternatives. The switched next-cycle peaks
were `285.673882/283.541441 A`. The primary residual prediction error was
`11.030469 A`, producing the sole 0.454340 A threshold exceedance. The compact
result retains the decision and cycle maximum, but not the exact 1 us peak
timestamp; it lies in the latch window following source `0.498923 s`.

This is not the old missing-edge error: the preceding source decisions at
`0.486800 s` and `0.498850 s` were safely substituted to delta 2, with actual
peaks `236.752/224.893 A` and `236.371/224.910 A`. The remaining error is a
separate plant-versus-constant-boundary prediction residual. This round does
not add a margin, observer, guard, or fallback to compensate it.

The m17 source `0.492600 s` check also remained healthy: prediction
`266.443/262.073 A`, actual `258.864/262.394 A`, no false-safe.

## Verification

- 12 focused MATLAB unit tests passed.
- Independent matrix reference and codegen helper agree within `2e-13 A` per
  edge.
- New shared helper files report zero `checkcode` findings. The copied full
  controller retains the same inherited `checkcode` findings as E5.
- Full and reduced E6 chart sources match their controller files.
- Full E6 zero-time update passed with `sim_called=false`, `DBG=[286 1]`, and
  `IdcSec=[1 24]` on input 21.
- Reduced E6 zero-time update passed; no dynamic full-SST case was run.
- Warm interpreted selector timing was `0.006 ms` on the healthy path and
  `0.953 ms` for a 195-candidate event, versus E5 `0.017 ms` and `0.695 ms`.
  This is host timing, not generated-code WCET.

## Decision boundary

E6 is retained as an isolated failed experiment and is not promoted. Per the
stop-loss instruction, no additional control mechanism is stacked on this
candidate and no second switched run is performed. Any future work on the
remaining 11 A residual requires a separately reviewed physical hypothesis.
