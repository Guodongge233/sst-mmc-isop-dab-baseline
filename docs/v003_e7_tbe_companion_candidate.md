# V003 E7 SPS source-half-step correction and stop-loss

## Status

This follow-up corrects the mathematical interpretation rejected in
`f7658d4`. It does not change the E7 selector, candidate grid, ranking,
outer SPS planner, gates, plant, parameters, MMC, FBSM, load or S6 files.

The corrected reduced map matches an independent literal transcription of
the R2024b SPS source to `1.137e-13 A`, but it does not match the 14 saved
physical switching edges: maximum 1 us errors are `65.017 A` primary and
`66.972 A` secondary. The required offline gate therefore fails and no new
four-module switching run was started. The successful B15 run in
`f7658d4` used the rejected equation and is retained only as historical
experiment evidence, not as promotion evidence.

## Authoritative R2024b algorithm

The authority is:

`D:/Matlab2024b/toolbox/physmod/powersys/powersys/sfun_spssw_discc_DSS.c`

At `mdlOutputs(t_k)`, `xD` is the SPS discrete endpoint committed by the
preceding `mdlUpdate`; `xLast` is the endpoint saved before that preceding
update. `uLast` is saved with `xLast`. The source first keeps the old
topology matrices, applies the switch rank-one matrix updates, and then has
both old and new topology matrices available:

```text
xkm12 = (As_old + I)/2 * xLast + Bs_old/2 * uLast
xkp12 = (As_new + I)/2 * xD    + Bs_new/2 * uCurrent
xobs  = 0.5 * (xkm12 + xkp12)
xnext = (As_new + I)/2 * xkp12 + Bs_new/2 * uCurrent
```

Source locations are:

| Operation | R2024b source lines |
|---|---:|
| `xkm12` with old `As/Bs` | 3186-3210 |
| switch matrix update old -> new | 3226-3308 |
| `xkp12` with new `As/Bs` | 3320-3351 |
| corrected output from `0.5*(xkm12+xkp12)` | 3353-3372 |
| save `xLast=xD`, `uLast=uCurrent` | 3504-3508 |
| calculate `xtmp=xnext` | 3510-3555 |
| commit `xD=xtmp` | 3597 |

Thus `xtmp` is not an alternative observable state. It is the temporary
next endpoint committed to `xD`. On a sample with no switch change, the
source uses:

```text
xobs  = xD
xnext = As_new*xD + Bs_new*uCurrent
```

The rejected E7 equation was instead:

```text
zT  = As*z + Bs/2*(uOld+uNew)
zBE = ABE*z + BBE*uNew
x   = 0.5*(zT+zBE)
```

It averaged two full-step endpoints. Neither `zT` nor `zBE` is the source
pair `xkm12/xkp12`, so its apparent edge accuracy was not source-derived.

## Compiled-network mapping

A zero-time R2024b compile and `power_analyze` of
`ISOP_DAB_4cell_v003_e7_tbe_comp_switched` gives:

- Discrete `Tustin/Backward Euler (TBE)`, `Ts=1 us`, `TBEON=1`;
- generated `sfun_spssw_discc` network;
- 17 independent states, 35 inputs, 71 outputs and 33 switches;
- 24 `power_analyze` state names when seven dependent states are included.

For DAB module 1, independent states 6, 7 and 8 are transformer winding 1,
winding 2 and magnetizing current. The compiled output map proves:

```text
output row 55: IdcL = state6, direct feedthrough norm = 0
output row 57: Isec = -state7, direct feedthrough norm = 0
```

With `n=833/800`, the approved local state maps to the SPS states as:

```text
x = [IdcL; Isec/n]
state6 = x1
state7 = -n*x2
state8 = x1-x2 = ImagDab
```

The checkpoint identity `ImagDab=IdcL-Isec/n` fixes the sign and winding
mapping. The mapping and zero feedthrough values are recorded in
`E7_powergui_network_audit.json`.

## Reduced two-state matrices

The local electrical model remains:

```text
M dx/dt = -R*x + D*u
x = [IdcL; Isec/n]
u = [Vpri*spri; n*Vlv*ssec]
D = diag(1,-1)
M = [Lext+Lp+Lm, -Lm; -Lm, n^2*Ls+Lm]
R = diag(Rp+2Ron, n^2*(Rs+2Ron))
```

Using the model values `Lext=2.5 uH`, `Lp=5.3 uH`, `Ls=5.0 uH`,
`Lm=0.5 mH`, `Rp=5 mOhm`, `Rs=4.8 mOhm`, `Ron=1 mOhm`, and `dt=1 us`:

```text
As = (M/dt+R/2)^-1 (M/dt-R/2)
Bs = (M/dt+R/2)^-1 D
H  = (As+I)/2
G  = Bs/2

As = [ 0.999468487826572  -0.000553793258623
      -0.000525807483918   0.999437563689990 ]

Bs = [ 0.075930310490307  -0.075115354846130
       0.075115354846130  -0.076287680189213 ]
```

In this reduced coordinate system the bridge topology is represented by
the signed input `u`, so `As_old=As_new=As` and `Bs_old=Bs_new=Bs`. This is
a strict construction from the local physical circuit, not a fitted map.

The full compiled 17-state SPS network is different: its full `As/Bs`
matrices change with switch topology and include the LV capacitor, four C1
states and all transformer states. The two-state predictor omits those
network states. This distinction explains why source-faithful algebra in
the reduced model need not reproduce the full switched-network output.

## Initialization and propagation

The electrical bridge voltage follows the generated gate by one 1 us SPS
sample. For controller local slot `q`, the measured bridge topology is
`s(q-1)`. Initialization therefore uses `s(q-3), s(q-2), s(q-1)`.

Let `F,f` describe the source update that produced the current `xD` from
the current `xLast`:

```text
F = H^2, f = (H+I)G*uPrevious   if the preceding topology changed
F = As,  f = Bs*uPrevious       otherwise
xD = F*xLast + f
```

If the topology changed into the measured sample, the measured current is:

```text
y = 0.5*(H*xLast + G*uPrevious + H*xD + G*uCurrent)
```

Substituting `xD=F*xLast+f` gives one nonsingular 2x2 solve for `xLast`.
The current update is then applied, and propagation carries the exact
source pair `(xLast,xD)` to the next output. Prefix, latch, all candidate
cycle edges and the 49->0 closure edge use that pair. Peak, RMS and bridge
power use the physical `xobs` samples, not either hidden endpoint.

The desktop reference directly executes the four source equations with
matrix operations. It does not call the code-generation helper. A
consecutive-switching test verifies no hidden-state drift.

## Fourteen-edge audit

The immutable fixture contains 14 independent saved topology edges from
S8, S6 and E4: seven primary-only, five secondary-only and two simultaneous
edges, covering 12 distinct joint transition combinations. It includes
`+/-1 <-> 0`, direct `+1 <-> -1`, positive/negative currents and multiple
Vpri values.

| Map | max 1 us IdcL error | max 1 us Isec error | max 10 us IdcL error | max 10 us Isec error |
|---|---:|---:|---:|---:|
| E6 Tustin | 47.461 A | 49.745 A | diagnostic only | diagnostic only |
| rejected E7 full-step average | 0.050 A | 0.052 A | historical 0.210 A | historical 0.218 A |
| corrected source-half-step reduced map | 65.017 A | 66.972 A | 67.408 A | 69.437 A |

The independent source transcription and code-generation helper agree to
`1.137e-13 A`. Therefore the large error is not a transcription bug. For
the S6 module-4 `+1 -> -1` primary edge at `0.456720 s`:

| Quantity | IdcL | Isec |
|---|---:|---:|
| switched checkpoint | 76.093 A | 58.725 A |
| E6 Tustin | 108.417 A | 92.021 A |
| rejected E7 average | 76.128 A | 58.761 A |
| corrected source-half-step reduced map | 140.741 A | 125.317 A |

The rejected average happened to approximate the dependent current output
jump of the full network. That fit does not validate its derivation.

## Saved decision replay

Values below are candidate-cycle peak `IdcL/Isec`, not one-step currents:

| Source decision/action | E6 | rejected E7 | corrected source E7 | switched actual |
|---|---:|---:|---:|---:|
| `0.486800 s`, `(phi,delta)=(3,4)` | 245.891/234.115 | 303.775/295.390 | 361.658/356.663 | 301.363/292.894 |
| `0.498850 s`, `(3,4)` | 249.655/238.350 | 307.556/299.643 | 365.455/360.934 | 305.168/297.161 |
| `0.498900 s`, held `(3,2)` -> SPS `(3,0)` | 274.643/272.213 | 290.413/288.444 | 299.076/291.209 | 285.674/283.541 |

For the first two events, the corrected selector's base SPS action remains
safe and it does not scan the candidate grid. At `0.498900 s`, the full
peak is above the primary limit but the selector's existing future-only
trigger does not scan; that selector behavior is deliberately unchanged in
this reviewer-limited patch.

The reviewer-reported `0.498902 s` electrical sample is not present in the
committed B15 trace, which is retained at 10 us resolution. No corrected
value is fabricated from an unavailable hidden `xLast/xD` pair. The saved
`0.498900 s` decision and complete-cycle peak above are the auditable local
evidence; the 14 checkpoint-backed 1 us edges already fail the required
cross-event condition.

## Decision and evidence

The offline condition is false, so the mandated stop-loss applies:

```text
offline_cross_event_pass = false
stop_before_dynamic      = true
new switching runs       = 0
tester authorization     = no
```

The warm interpreted benchmark uses a synthetic `300 A` state that is
verified to enumerate all 195 candidates. E7 takes `1.2755 ms` versus
`1.0680 ms` for E6 (`1.194x`); its healthy fast path takes `0.0089 ms`.
These are host timings, not generated-code WCET results.

No margin, guard, observer, fallback, weight change or event-specific
coefficient was added. A future predictor would need either the relevant
full-network SPS internal state/topology map or a separately justified
projection that retains its missing energy states. That is outside this
minimal correction.

Lightweight evidence:

- `results/repaired_v003/E7_4cell_switched/offline/E7_powergui_network_audit.json`
- `results/repaired_v003/E7_4cell_switched/offline_source_corrected/E7_source_edge_audit.json`
- `results/repaired_v003/E7_4cell_switched/offline_source_corrected/E7_source_edge_1us.csv`
- `results/repaired_v003/E7_4cell_switched/offline_source_corrected/E7_source_edge_10us.csv`
- `results/repaired_v003/E7_4cell_switched/offline_source_corrected/E7_source_saved_event_summary.csv`

No MAT file, checkpoint or large raw trace is part of this correction.
