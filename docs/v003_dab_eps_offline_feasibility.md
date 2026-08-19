# Offline Symmetric-EPS Feasibility Study

## Scope

This is an offline modulation study built after the S8 rollback in `5c59b53`.
It reads the saved S6 and S8 checkpoints and never invokes `sim`. It adds no
controller, model, case, runner route, MPC weight, or production gate.

The questions are narrow:

1. Can a two-degree-of-freedom EPS waveform provide a current-feasible Vpri
   recovery point that the production-quantized SPS alphabet lacks at the S8
   module-14 lock onset?
2. At the healthy S6 module-4 ramp event, does EPS reduce periodic steady-state
   peak current by enough to justify a formal executable candidate?

## Physical Parameters

All electrical parameters are read with `get_param` from the production
physical model, not copied from S7/S8 code:

| Quantity | Model value |
| --- | ---: |
| switching frequency / step | 20 kHz / 1 us |
| samples per period | 50 |
| transformer ratio, primary/secondary | 833/800 = 1.04125 |
| external / primary leakage / secondary leakage | 2.5 / 5.3 / 5.0 uH |
| primary-referred L | 13.2210078125 uH |
| primary / secondary winding R | 5.0 / 4.8 mOhm |
| switch Ron | 1.0 mOhm |
| primary-referred conducting-path R | 14.372570625 mOhm |
| primary / secondary peak screening levels | 285.219542 / 296.984848 A |

The external `Series RLC Branch` is confirmed as `BranchType=L` with
`Inductance=L1`; its dormant resistance field is not included. The conducting
path contains two primary and two secondary bridge devices, hence

```text
L = Lext + Lp + n^2*Ls
R = Rp + 2*Ron + n^2*(Rs + 2*Ron).
```

## EPS Definition

The internal shift is applied symmetrically to the primary bridge legs. With
electrical angle `theta` over one cycle:

```text
vp_bridge = +Vp, theta in [delta/2, pi-delta/2)
vp_bridge = -Vp, theta in [pi+delta/2, 2*pi-delta/2)
vp_bridge = 0,   otherwise

vs_bridge = n*Vlv*sign(sin(theta-phi)).
```

Thus `phi` is the external shift and the secondary square wave lags the center
of the primary active pulse. Both bridge voltages have exactly zero
volt-seconds. At the existing 1 us edge grid,

```text
q = 2*pi*fs*1 us = 0.125663706 rad.
```

`phi` uses integer `q` slots. Symmetric leg motion requires `delta/2` on each
leg, so `delta` uses even slot counts `0,2,...,12`; odd counts would require a
half-microsecond edge and are not realizable in the present model. `delta=0`
matches the SPS bridge sequence and its P/Ipk/Irms bit for bit.

For each 1 us segment,

```text
di/dt = (Vp*sp - n*Vlv*ss - R*i)/L.
```

The exact RL exponential is propagated over all 50 segments. The affine
one-cycle map is solved for `i(T)=i(0)`. `Ipk` is the maximum absolute current
over every segment edge; `Irms` uses the exact integral of `i(t)^2`. Reported
power satisfies

```text
Pprimary - Psecondary = R*Irms^2
```

to numerical precision.

## Scan Definition

The scan uses `phi=-7..7 q`, `delta=0,2,..,12 q`, 105 candidates per point.
The same-power window is

```text
max(2 kW, 3%*abs(P_required)).
```

If a modulation family has no point inside that window, the CSV labels its
displayed row `closest_power_fallback`; it is not counted as a same-power
result.

Representative states are selected automatically from the saved checkpoints:

| Point | t | module | Vpri / Vlv | required module power | basis |
| --- | ---: | ---: | ---: | ---: | --- |
| S6 low load | 0.265000 s | 10 | 845.91 / 799.80 V | 12.520 kW | series share + C1 balance |
| S6 1.2 MW plateau | 0.350000 s | 12 | 843.03 / 800.19 V | 50.035 kW | series share + C1 balance |
| S6 2.4 MW ramp event | 0.456700 s | 4 | 851.89 / 800.10 V | 141.532 kW | actual next-boundary SPS level 3 |
| S6 2.4 MW plateau | 0.502500 s | 11 | 839.76 / 799.73 V | 100.177 kW | series share + C1 balance |
| S8 module-14 lock onset | 0.426150 s | 14 | 1033.92 / 800.07 V | 100.361 kW | next SPS recovery total share + C1 balance |

The module-4 target deliberately follows the observed level-2 to level-3
decision. It therefore studies the reported peak event rather than replacing
it with an average `Pload/24` point.

## Results

| Point | SPS P / Ipk / Irms | best in-window EPS P / Ipk / Irms | Ipk change | status |
| --- | ---: | ---: | ---: | --- |
| S6 low load | 0.047 kW / 12.405 / 7.162 A | none | n/a | neither family resolves 12.52 kW per one module; 24-module interleaving supplies aggregate resolution |
| S6 1.2 MW plateau | 51.007 kW / 71.490 / 62.768 A | 48.855 kW / 70.790 / 61.545 A | -0.700 A, -0.980% | both current screens pass |
| S6 module-4 ramp | 141.532 kW / 204.539 / 183.635 A | 139.362 kW / 203.305 / 181.320 A | -1.234 A, -0.603% | both current screens pass |
| S6 2.4 MW plateau | 97.230 kW / 131.054 / 123.137 A | none | n/a | closest EPS is outside the 3% window |
| S8 module-14 lock | 120.448 kW / 314.327 / 175.149 A | 99.334 kW / 269.327 / 146.850 A | see note | EPS passes both current screens at -1.028 kW error |

At the S8 lock point the EPS solution is

```text
phi   = 0.251327412 rad  (2 slots)
delta = 0.753982237 rad  (6 slots)
P*    = 100.361426 kW
Pout  =  99.333910 kW
Ipk primary / secondary = 269.326664 / 280.436389 A
Irms primary / secondary = 146.850071 / 152.907637 A.
```

This is a genuine nonzero, same-power-window recovery point that the quantized
SPS set does not contain. The nearest SPS level is not a fair same-power
baseline: it overshoots the target by 20.086 kW and exceeds both current
screens. The EPS result therefore proves local modulation feasibility, not a
14.3% fair performance improvement over SPS.

## Decision

The S8 root cause is now sharper. At the lock state, the production-quantized
SPS alphabet has no action that simultaneously supplies the C1 recovery power
and respects both current screens. Feasible-first turns that missing action
into a zero-phase lock. This is an SPS action-set/ranking contradiction, not a
module-14 plant defect. The state-current predictor remains rejected because
its full closed-loop trajectory created the catastrophic state and EPS does
not validate that controller.

EPS is **not recommended for formal E1 implementation now**. At the healthy
S6 module-4 peak point it reduces periodic steady Ipk by only 1.234 A (0.603%)
and Irms by 2.314 A (1.260%), below the requested 5-10 A or 3-5% threshold.
Its useful S8 lock-point feasibility is too local to justify replacing the
healthy SPS production path. The 620 uF F5 baseline remains the selected
all-constraint baseline.

## Reproducibility

Run offline only:

```matlab
analyze_v003_dab_eps_feasibility
```

Compact outputs are under
`results/offline_dab_v003/EPS_S6_S8_feasibility/`:

- `representative_points.csv`
- `sps_eps_summary.csv`
- `eps_pareto.csv`
- `model_parameter_evidence.json`
- `eps_feasibility_report.json`
- `eps_pareto.png`

The 2.46 GB checkpoints, full switching traces, and any executable EPS model
are intentionally excluded.
