# Offline Coupled-State SPS/EPS Feasibility Study

## Scope

This correction replaces the reduced single-current replay in `3e9dcd7` with
the physical two-current DAB T-equivalent. It reads saved S6/S8 checkpoints;
no dynamic simulation was run. It does not implement E1 or change any
production controller, model, case, runner route, weight, or safety limit.

Periodic and checkpoint-state results remain separate:

1. A periodic result solves `x(T)=x(0)` at fixed bridge voltages.
2. A state-aware result starts from the measured module latch boundary and
   propagates a candidate from that physical state.

## Coupled DAB Model

`get_param` on the production plant gives:

| Parameter | Value |
| --- | ---: |
| `fs`, electrical step | 20 kHz, 1 us |
| `n=Vp/Vs` | 833/800 = 1.04125 |
| `Lext`, `Lp`, `Ls`, `Lm` | 2.5, 5.3, 5.0, 500 uH |
| `Rp`, `Rs`, switch `Ron` | 5.0, 4.8, 1.0 mOhm |
| `Rm` | 1 GOhm |
| `C1` | 720 uF/module |
| primary/secondary current screens | 285.219542/296.984848 A |

Define primary-referred states and bridge inputs as

```text
x  = [i1; i2] = [IdcL; Isec/n]
im = i1-i2 = ImagDab
u  = [Vpri*sp; n*Vlv*ss].
```

With `L1=Lext+Lp`, `L2=n^2*Ls`,
`R1=Rp+2*Ron`, and `R2=n^2*(Rs+2*Ron)`, the two winding equations are

```text
M xdot = -R x + D u

M = [L1+Lm  -Lm   ] = [ 507.800  -500.000] uH
    [-Lm     L2+Lm]   [-500.000   505.421] uH

R = diag(R1,R2) = diag(7.000000,7.372571) mOhm
D = diag(1,-1)
A = -inv(M)R
B =  inv(M)D.
```

The extracted numerical matrices are

```text
A [1/s] = [-531.799176  -554.096334
           -526.095243  -562.740237]

B [A/(V*s)] = [ 75971.310900  -75156.463350
                 75156.463350  -76328.904178].
```

For every constant bridge state and 1 us interval,

```text
x[k+1] = Phi*x[k] + Gamma*u[k]
Phi     = expm(A*dt)
Gamma   = integral_0^dt exp(A*tau)B dtau.
```

State, squared-state, primary-power, and secondary-power integrals are
computed analytically. The squared-state integral uses the Kronecker sum
`A kron I + I kron A`, so primary and secondary RMS are integrated from their
own trajectories. Magnetic energy is `0.5*x'*M*x`, and each cycle verifies

```text
Pprimary - Psecondary
  = R1*Irms_primary^2 + R2*(Irms_secondary/n)^2 + DeltaEmag/Tsw.
```

`Rm` is omitted from the two-state propagator because it is 1 GOhm in the
actual transformer block. At the 1.3*833 V operating bound, omission changes
the current identity by at most 1.0829 uA and omits at most 1.172672 mW per
module. The checkpoint identity itself is satisfied within 5.8e-8 A on both
committed event fixtures.

## Electrical Timing And Fixture Regression

The saved gate/bridge traces establish one uniform event convention:

```text
at latch t:       phi log contains the selected command,
                  bridge voltage is still the pre-event electrical state;
at t+1 us:        the selected bridge state appears electrically.
```

Thus the interval from sample `k` to `k+1` uses the bridge-voltage sample at
`k+1`. This is a general discrete-time convention, not a time or module
exception. It verifies both transitions:

- S8 module 14: `level 1` at `0.426173^-`, `level 0` after the latch.
- S6 module 4: `level 2` at `0.456744^-`, `level 3` after the latch.

The independent fixtures contain raw checkpoint time, `Vpri`, `Vlv`, both
bridge voltages, phi, `IdcL`, `Isec`, and `ImagDab`. They do not call the
propagator while being generated.

| Fixture | latch state `[IdcL,Isec/n]` A | actual peak `[pri,sec]` A | coupled replay peak `[pri,sec]` A | error `[pri,sec]` A |
| --- | ---: | ---: | ---: | ---: |
| S8 module 14, level 0 | `[-247.935363,-228.351165]` | `[250.667254,240.556574]` | `[250.554533,240.434662]` | `[-0.112721,-0.121912]` |
| S6 module 4, level 3 | `[-130.317185,-113.167102]` | `[287.791793,285.176459]` | `[287.941532,284.671181]` | `[+0.149739,-0.505278]` |

All four peak errors pass the 0.75 A fixture tolerance. That tolerance covers
the 1 us electrical sampling instant; it is not widened to hide an L/R,
turns-ratio, or current-mapping error.

## EPS Grid

The offline EPS bridge has symmetric primary internal shift and secondary
external phase:

```text
sp = +1 on [delta/2, pi-delta/2)
     -1 on [pi+delta/2, 2*pi-delta/2)
      0 otherwise
ss = sign(sin(theta-phi)).
```

`phi_level=-7..7`. Symmetric `+/-delta/2` edges on a 1 us hardware grid make
only `delta_level=0,2,...,24` realizable; odd levels require a 0.5 us edge.
The complete physical grid therefore contains `15*13=195` candidates.
`delta=0` is bit-for-bit the SPS waveform in the offline model.

Power matching uses `Pprimary`, because that is C1 extraction. `Psecondary`
is reported separately as the contribution to LVdc. The matching window is
`max(2 kW,3%*abs(Pprimary_target))`; a `closest_power_fallback` row is not a
same-power result.

## Four S6 Points

Entries are `Pprimary/Psecondary kW; Ipk_primary/Irms_primary A;
Ipk_secondary/Irms_secondary A`. EPS is the minimum-primary-peak row in the
power window.

| Point | Mode | SPS | EPS | Result |
| --- | --- | --- | --- | --- |
| low load, 0.265 s | periodic | `0.035/0.034; 19.710/11.383; 1.144/0.718` fallback | `14.159/13.046; 558.003/273.969; 596.238/294.149` | EPS matches power but violates both screens |
| low load, 0.265 s | state-aware | `-0.111/-0.110; 29.677/14.895; 17.464/16.388` fallback | `12.521/7.724; 1069.107/579.763; 1127.331/606.952` | EPS is not physically usable |
| 1.2 MW, 0.350 s | periodic | `50.736/50.679; 79.679/63.279; 69.881/65.282` | `48.595/48.540; 78.290/61.730; 69.844/64.501` | small periodic benefit |
| 1.2 MW, 0.350 s | state-aware | `50.845/50.786; 83.579/63.497; 69.527/65.350` | `48.045/47.997; 136.594/85.042; 133.699/90.651` | EPS is worse; SPS remains preferred |
| 2.4 MW ramp, 0.456700 s | periodic | `141.108/140.623; 211.901/183.748; 201.938/191.248` | `138.940/138.467; 209.980/181.324; 201.678/189.006` | only 1.921 A periodic gain |
| 2.4 MW ramp, 0.456700 s | state-aware | `142.736/141.995; 300.167/203.469; 292.912/211.279` | `139.808/139.289; 234.587/183.309; 227.101/190.880` | EPS passes both screens and removes 65.580 A/21.848% primary peak |
| 2.4 MW plateau, 0.502500 s | periodic | `96.410/96.193; 135.476/122.845; 141.739/128.222` fallback | `102.320/100.424; 561.573/359.625; 599.933/381.693` | EPS matching row violates both screens |
| 2.4 MW plateau, 0.502500 s | state-aware | `96.439/96.229; 139.049/122.888; 146.602/128.306` fallback | `101.594/99.254; 818.289/440.516; 856.754/458.580` | SPS is healthy; EPS is not usable |

The state-aware scan holds the candidate bridge voltages at the measured
latch-boundary values over each 50 us candidate cycle. That is conservative
for the S6 event because its measured C1 voltage falls within the executed
cycle: the candidate scan predicts 300.167 A for SPS while the checkpoint
cycle reaches 287.792 A. The separate measured-voltage regression above shows
that this difference comes from the voltage trajectory, not the coupled L/R
equations. The EPS result retains about 50.6 A margin to the primary screen,
so the isolated dynamic E1 test remains justified; this document does not
claim the counterfactual waveform is already dynamically validated.

The restricted four-cycle search keeps only candidates that, on every cycle,
pass both current screens, remain in the same-`Pprimary` window, and satisfy
`Pprimary>=Pin` so C1 does not charge. For S6 module 4 it selects:

| cycle | phi/delta level | Pprimary/Psecondary kW | Ipk pri/sec A | Irms pri/sec A | Vpri end V |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | `3/2` | `139.808/139.289` | `234.587/227.101` | `183.309/190.880` | 852.502 |
| 2 | `3/2` | `139.136/138.630` | `227.031/219.304` | `182.294/189.967` | 848.786 |
| 3 | `3/2` | `138.474/137.979` | `219.765/211.809` | `181.422/189.200` | 845.109 |
| 4 | `3/2` | `137.822/137.336` | `212.777/210.157` | `180.677/188.563` | 841.470 |

## S8 Lock State

The risk module remains selected from the checkpoint as the module with the
largest future `Vpri`; no module or time is hard-coded into the search. At the
module-14 latch boundary:

```text
t_latch              = 0.426173 s
x                     = [-247.935363;-228.351165] A
Vpri/Vlv              = 1034.251778/797.273040 V
C1 primary target Pin = 92.894502 kW.
```

This target is distributed from the coupled SPS `Pprimary` requirement;
`Psecondary` is not reused as the C1 target.

Across all 195 state-aware first-cycle candidates, only three pass both
current screens. Their maximum `Pprimary` is 63.072650 kW, below Pin; no
candidate is both same-power and current-feasible. For the previously cited
`phi=2, delta=6` point, the corrected model gives

```text
Pprimary/Psecondary = 97.069953/96.943373 kW
Ipk primary/secondary = 427.845353/428.121938 A
Irms primary/secondary = 213.734370/217.541654 A.
```

The backward diagnostic is deliberately scoped. It checks 201 decisions from
0.416100 to 0.426100 s, and only the subset requiring every cycle to have the
same primary power, noncharging C1, and both current screens. It finds zero
one-cycle and zero four-cycle feasible starts in that 10 ms window. This is
not a global latest-safe-intervention claim.

## Correction Versus The Reduced Model

| Quantity | reduced model in `3e9dcd7` | coupled correction |
| --- | ---: | ---: |
| S8 latch boundary `IdcL/Isec/n` A | `-194.051/-215.232` | `-247.935/-228.351` checkpoint truth |
| S8 `phi=2,delta=6` Ipk pri/sec A | `377.959/414.505` | `427.845/428.122` |
| S6 state-aware SPS Ipk pri/sec A | `279.156/302.921` | `300.167/292.912` |
| S6 state-aware EPS Ipk pri/sec A | `215.229/236.369` | `234.587/227.101` |
| S6 primary peak reduction | `63.928 A, 22.900%` | `65.580 A, 21.848%` |

The prior qualitative decision survives, but only after replacing its
incorrect current decomposition and reachability boundary.

## Decision

The corrected evidence recommends proceeding to an **isolated E1 EPS
candidate** later:

- production SPS already violates the measured S6 primary screen;
- a same-primary-power EPS first cycle passes both current screens with a
  significant predicted reduction;
- the same action has a four-cycle feasible continuation;
- the measured-voltage coupled SPS fixture replay is accurate within 0.505 A.

This is a recommendation for the next isolated build, not an E1 implementation
or a production claim. The S8 lock state remains unrecoverable in the tested
restricted subset; it does not justify declaring the 520 uF direction closed
or returning to 620 uF as the final answer.

## Reproduction

Offline commands only:

```matlab
extract_v003_dab_coupled_fixtures
analyze_v003_dab_eps_feasibility
runtests('tests/test_v003_dab_symmetric_eps_offline.m')
```

Compact outputs are in
`results/offline_dab_v003/EPS_S6_S8_feasibility/`, including the full 195-row
S6/S8 grids, four-point summary, restricted reachability scan, four-cycle
sequence, checkpoint fixture replay, parameter evidence, JSON report, and
Pareto plot. The independent raw fixture is under `tests/fixtures/`. GB-scale
checkpoints and full traces remain uncommitted.
