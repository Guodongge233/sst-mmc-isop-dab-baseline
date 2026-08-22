# V003 E7 topology-change TBE companion candidate

## Scope and status

E7 is an isolated experiment based on `6b2d4d6`. It changes only the DAB
candidate predictor at an electrical bridge-state transition. S6, E4, E5,
E6, the outer SPS planner, candidate grid, ranking, gates, capacitances,
load, MMC, FBSM and task-preview paths are unchanged.

The offline edge audit and the single four-module switched validation pass.
No full-SST dynamic simulation was run, so this is a reduced-bench result,
not a production promotion claim.

## Model identity

- Full compile-only model:
  `models/TFFMMC_fullMMC_ISOPDAB_v003_e7_tbe_comp_no_mvdc.slx`
- Full controller source:
  `controllers/SST_Controller_v003_e7_tbe_companion_eps.m`
- Four-module switched model:
  `models/ISOP_DAB_4cell_v003_e7_tbe_comp_switched.slx`
- Four-module controller source:
  `controllers/ISOP_DAB_Controller_v003_e7_4cell.m`
- Candidate selector:
  `controllers/v003_dab_e7_select_one_codegen.m`
- Shared topology companion helpers:
  `controllers/v003_dab_tbe_companion_init_codegen.m` and
  `controllers/v003_dab_tbe_companion_edge_codegen.m`
- Full-SST isolated case:
  `E7_ac2_tbe_companion_0p52s_520uF_fixed_forecast`

The full model name is 47 characters and the reduced model name is 40,
both below the SPS generated-name limit. Chart/source synchronization and
zero-time update compile pass for both models. `DBG(1:286)` retains the E6
meaning.

## Powergui evidence

R2024b compiles the four-module plant as:

- `powergui`: Discrete, `Tustin/Backward Euler (TBE)`, 1 us;
- generated function: `sfun_spssw_discc`;
- `TBEON=1`;
- 17 states, 35 inputs, 71 outputs and 33 switches.

The installed source
`D:/Matlab2024b/toolbox/physmod/powersys/powersys/sfun_spssw_discc_DSS.c`
detects a switch change at line 3510, documents two half-step BE states at
lines 3511-3523, and forms corrected observable outputs by their one-half
interpolation at lines 3353-3372. The machine-readable evidence is
`results/repaired_v003/E7_4cell_switched/offline/E7_powergui_network_audit.json`.

The model parameters read with `get_param` are `n=833/800`, `fs=20 kHz`,
`Lext=2.5 uH`, `Lp=5.3 uH`, `Ls=5.0 uH`, `Lm=0.5 mH`, `Rp=5 mOhm`,
`Rs=4.8 mOhm`, and switch `Ron=1 mOhm`. The reduced case retains
`C1=720 uF/module` and `C2=520 uF/module`.

## Discrete equations

For `x=[IdcL; Isec/n]`, `u=[Vpri*spri; n*Vlv*ssec]`:

```text
M dx/dt = -R x + D u,  D = diag(1,-1)
M = [Lext+Lp+Lm, -Lm; -Lm, n^2*Ls+Lm]
R = diag(Rp+2Ron, n^2*(Rs+2Ron))
```

E6 treated the measured current as the uncorrected Tustin state on every
edge:

```text
AT = (M/dt + R/2)^-1 (M/dt - R/2)
BT = (M/dt + R/2)^-1 D/2
x[k+1] = AT*x[k] + BT*(u[k] + u[k+1])
```

E7 retains a separate uncorrected Tustin companion `z`:

```text
z[k+1] = AT*z[k] + BT*(u[k] + u[k+1])
ABE = (M/dt + R)^-1 (M/dt)
BBE = (M/dt + R)^-1 D
b[k+1] = ABE*z[k] + BBE*u[k+1]
```

The observable current is:

```text
x[k+1] = z[k+1]                         no bridge-state change
x[k+1] = 0.5*(z[k+1] + b[k+1])         bridge-state change
```

If the input measurement is itself a corrected switching sample, E7 first
recovers the prior Tustin companion algebraically. This prevents the
switching correction from being counted again on the following sample.
The topology test is only
`previous primary/secondary state ~= current primary/secondary state`; it
has no module, time, current-direction, phase or bridge-arm exception.

Prefix propagation, active-to-candidate latch, all 50 candidate-cycle
edges, the 49-to-0 closure edge, peak/RMS and bridge-power integration use
this same trajectory.

## Cross-edge audit

The fixture contains 14 independent topology-change edges spanning
primary `+/-1 <-> 0`, primary direct `+1 <-> -1`, secondary
`+1 <-> -1`, single-side and simultaneous commutation, positive/negative
currents, and different Vpri values.

| Discrete map | max 1 us IdcL error | max 1 us Isec error | max 10 us IdcL error | max 10 us Isec error |
|---|---:|---:|---:|---:|
| Pure Tustin | 47.461170 A | 49.744833 A | n/a | n/a |
| Full-step BE | 32.463265 A | 33.438853 A | n/a | n/a |
| E7 companion | 0.027514 A | 0.028707 A | 0.210002 A | 0.217762 A |

This is a single network-derived map across all edge classes; no event
coefficient was fitted.

## Saved-event replay

| Source decision | Action being checked | old E6 prediction | E7 prediction | switched actual | E7 selected action and prediction |
|---|---|---:|---:|---:|---|
| 0.486800 s | `(3,4)` | 245.891/234.115 A | 303.775/295.390 A | 301.363/292.894 A | `(3,2)`, 244.436/232.595 A |
| 0.498850 s | `(3,4)` | 249.655/238.350 A | 307.556/299.643 A | 305.168/297.161 A | `(3,2)`, 248.203/236.835 A |
| 0.498900 s | held `(3,2)` to SPS `(3,0)` | 274.643/272.213 A | 290.413/288.444 A | 285.674/283.541 A | `(3,2)`, 237.891/226.488 A |

Values are `IdcL/Isec`. At 0.498900 s E7 converts the E6 false-safe into a
detected base-plan violation and finds 12 feasible candidates.

## One reduced switched run

Exactly one new switched case was run:
`B15_E7_tbe_comp_m4_m14_fixture`, covering source 0.300-0.500 s and the
module-17 0.492600 s window.

| Metric | E7 result | Requirement/status |
|---|---:|---|
| IdcL peak | 278.837469 A | 6.382073 A below 285.219542 A |
| Isec peak | 284.124367 A | 12.860481 A below 296.984848 A |
| IdcL/Isec maximum RMS | 94.419475 / 97.582800 A | bounded |
| LVdc | 797.098016-804.979351 V | within 792-808 V |
| Vpri | 770.328914-918.373878 V | healthy |
| false-safe events | 0 | pass |
| task-window substitutions | 7 | diagnostic |
| task-window unresolved | 0 | pass |
| final delta | 0 | pass |
| power closure ratio | 3.156692% | below 5% |
| runtime | 11.5102 s | four-module bench |

The primary peak is associated with source module 14 at 0.499000 s; the
secondary peak is associated with source module 17 at 0.463800 s. Four
unresolved diagnostics occur at bench initialization before the task
window; task-window unresolved remains zero.

At the module-17 0.492600 s event, prediction is
266.372323/261.999128 A and switched peak is
258.793378/262.445459 A; it is not false-safe.

The load command is exactly the same as S6. Mean secondary power is
262046.992 W versus 262050.590 W in S6, a -3.597 W (-0.001373%) numerical
trajectory difference; power-tracking RMS improves from 70074.276 W to
70040.845 W. Thus the current reduction is not obtained by curtailing the
required power, while the literal nonnegative mean-power difference is not
claimed.

Compared with the same reduced S6 case, E7 lowers the primary peak by
9.564243 A. Compared with E6, it lowers it by 6.836413 A and removes the
one E6 false-safe event.

## Runtime cost

Warm interpreted MATLAB timing is 0.0072 ms on a healthy fast path and
1.2418 ms for one violating module's 195-candidate scan. The violating
scan is 1.347 times E6. Each candidate uses 51 edge propagations. These are
host timings, not generated-code WCET claims.

## Evidence and boundary

- Edge fixture: `tests/fixtures/v003_dab_e7_topology_edges.csv`
- Edge audit: `results/repaired_v003/E7_4cell_switched/offline/`
- Dynamic metrics and compact event tables:
  `results/repaired_v003/E7_4cell_switched/B15_E7_tbe_comp_m4_m14_fixture/`
- Comparison table and figure:
  `results/repaired_v003/E7_4cell_switched/final_comparison/`

The 12.2 MB compact time trace and all MAT/checkpoint data remain local and
are intentionally excluded from Git. A full-SST dynamic run remains the
promotion boundary. Roll back E7 if that later validation introduces a
new physical violation, a false-safe event, task-window unresolved action,
or sustained delta; do not compensate such a failure by layering another
controller over E7.
