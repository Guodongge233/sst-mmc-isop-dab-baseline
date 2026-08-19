# Offline Symmetric-EPS State-Reachability Study

## Scope

This correction extends the offline EPS study after the S8 rollback in
`5c59b53`. It reads the saved S6/S8 checkpoints and never invokes `sim`. It
does not add an E1 controller or change a production controller, model, case,
runner route, modulation weight, or safety boundary.

Two questions are deliberately kept separate:

1. **Periodic steady target:** what power and current belong to an EPS orbit
   satisfying `i(T)=i(0)` at fixed `Vpri` and `Vlv`?
2. **State-aware trajectory:** what first-cycle and multi-cycle behavior is
   reachable from the logged `IdcL`, `Isec`, active SPS phase, module carrier
   offset, and decision-to-latch delay?

A periodic point is an orbit target. It is not evidence that the same point
is reachable safely from a switching checkpoint.

## Physical Model

All parameters are read with `get_param` from the production plant:

| Quantity | Value |
| --- | ---: |
| switching frequency / plant step | 20 kHz / 1 us |
| slots per cycle | 50 |
| transformer ratio `n=Vp/Vs` | 833/800 = 1.04125 |
| external / primary / secondary leakage | 2.5 / 5.3 / 5.0 uH |
| primary-referred leakage `L` | 13.2210078125 uH |
| primary / secondary winding resistance | 5.0 / 4.8 mOhm |
| switch `Ron` | 1.0 mOhm |
| primary / referred-secondary path resistance | 7.0 / 7.372570625 mOhm |
| total primary-referred resistance `R` | 14.372570625 mOhm |
| C1 | 720 uF/module |
| primary / secondary current screens | 285.219542 / 296.984848 A |

The reduced leakage-state propagation is

```text
di_p/dt = (Vpri*s_p - n*Vlv*s_s - R*i_p)/L.
```

The logged current identity is checked first:

```text
Imag = IdcL - Isec/n
Isec = n*(IdcL - Imag).
```

`IdcL` is the single forced leakage-current state. `Isec` is reconstructed
from that state and the magnetizing residual; the two measured currents are
not propagated as independent states. S6 module 4 and S8 module 14 satisfy
this identity at solver precision. The broader log audit also records 35 of
120 samples with more than 1 mA mismatch, maximum 37.383216 A, caused by the
known duplicated/missing `ImagDab` multimeter channels. For those channels the
state uses the algebraic identity while retaining the raw `ImagDab` value in
`current_identity_audit.csv`.

Each 1 us RL segment is propagated exactly. Segment-edge peak and exact RMS
currents are retained. The cycle reports `Pprimary`, `Psecondary`, conduction
loss, and updates C1 by

```text
E1[k+1]   = 0.5*C1*Vpri[k]^2 + Tsw*(Pin - Pprimary)
Vpri[k+1] = sqrt(2*E1[k+1]/C1).
```

Therefore `Pprimary` is the C1 extraction variable. `Psecondary` is reported
separately as the cycle contribution toward LVdc.

## EPS Grid

The primary full bridge uses symmetric internal shift; the secondary square
wave uses external phase `phi`:

```text
s_p = +1 on [delta/2, pi-delta/2),
      -1 on [pi+delta/2, 2*pi-delta/2),
       0 otherwise
s_s = sign(sin(theta-phi)).
```

Both bridges have zero volt-seconds. The requested physical grid is
`phi_level=-7..7` and `delta_level=0..24`. Because symmetric gate edges move
by `+/-delta/2` and the plant gate step is 1 us, odd delta levels would need a
0.5 us edge. The realizable set is consequently `delta_level=0,2,...,24`, or
15 x 13 = 195 candidates. `delta=0` reduces exactly to production SPS.

The power window is `max(2 kW, 3%*abs(Pprimary_target))`. Selection labels a
row outside that window as `closest_power_fallback`; such a row is not a
same-power result.

## S8 Lock State

The risk module is selected automatically as the module reaching the largest
future Vpri. Its lock decision is selected as the last nonzero phase command
before the persistent zero-phase tail. This recovers module 14, decision
0.426150 s, with the preceding scan endpoint at 0.426100 s; neither module nor
time is hard-coded in the selection.

At the lock decision:

```text
Vpri = 1033.918148 V
Pin  = 93.307166 kW                 C1 hold target
Psecondary is reported separately
boundary IdcL            = -194.051082 A
boundary Isec/n          = -215.231583 A
```

For the reviewer candidate `phi_level=2`, `delta_level=6`, the reachable
first cycle gives:

```text
Pprimary / Psecondary = 98.455772 / 98.082820 kW
Ipk primary/secondary = 377.958900 / 414.505372 A
Irms primary/secondary = 183.301900 / 204.437361 A.
```

This reproduces the requested boundary and peak values. It is not
current-feasible. Across all 195 reachable first-cycle candidates, only four
pass both current screens. Their maximum `Pprimary` is 60.551747 kW, below
`Pin=93.307166 kW`; hence none can stop C1 charging at the lock state. The
periodic same-power candidates in the CSV are not reachable recovery actions
from this logged state.

The deterministic backward scan starts at the decision immediately before
the inferred lock and walks every earlier controller decision. A candidate is
retained only when, on every cycle:

```text
Ipk_primary <= 285.219542 A
Ipk_secondary <= 296.984848 A
abs(Pprimary-Ptarget) <= max(2 kW,3%*abs(Ptarget))
Pprimary >= Pin.
```

The state is `[IdcL, Imag residual, Vpri]`; no beam pruning, module exception,
or time exception is used. The four-cycle horizon is 200 us. The latest fully
reachable start is 0.389100 s, with `Vpri=836.613285 V`,
`Pin=Ptarget=50.964386 kW`, and sequence:

```text
phi_level   = [1 1 1 1]
delta_level = [0 0 0 0]
max normalized current = 0.349132.
```

This all-SPS member of the EPS grid identifies when the saved S8 trajectory
was last four-cycle recoverable under the stated constraints. First-cycle
solutions at 0.389250 and 0.389300 s do not remain feasible for four cycles;
no later decision through 0.426100 s does.

## S6 Representative Points

The following table reports the minimum-primary-peak SPS and EPS rows at the
same primary-power target. `Fallback` means the row misses the power window.
Values are `Pprimary / Psecondary / Ipk_primary / Irms_primary`.

| S6 point | analysis | SPS | EPS | interpretation |
| --- | --- | ---: | ---: | --- |
| low load, 0.265 s | periodic | 0.043/0.042 kW, 11.178/6.454 A (fallback) | 14.256/13.149 kW, 563.995/277.462 A | EPS matches power but violates current |
| low load, 0.265 s | state-aware | -0.148/-0.022 kW, 28.281/17.856 A (fallback) | 12.599/7.901 kW, 1079.094/584.956 A | EPS matches power but is unreachable safely |
| 1.2 MW plateau, 0.350 s | periodic | 51.068/51.011 kW, 71.552/62.774 A | 48.914/48.859 kW, 70.847/61.549 A | both pass |
| 1.2 MW plateau, 0.350 s | state-aware | 51.101/50.993 kW, 74.409/62.876 A | 48.290/48.195 kW, 128.524/84.838 A | both pass; SPS is lower current |
| 2.4 MW ramp, 0.456700 s | periodic | 142.016/141.532 kW, 204.539/183.635 A | 139.835/139.362 kW, 203.305/181.320 A | periodic EPS gain only 1.234 A |
| 2.4 MW ramp, 0.456700 s | state-aware | 142.880/142.272 kW, 279.156/199.072 A | 139.962/139.565 kW, 215.229/181.859 A | EPS passes both screens; SPS secondary peak is 302.921 A |
| 2.4 MW plateau, 0.502500 s | periodic | 97.034/96.817 kW, 127.780/122.838 A | 102.978/101.089 kW, 567.558/362.469 A (fallback) | SPS is healthy |
| 2.4 MW plateau, 0.502500 s | state-aware | 96.982/96.785 kW, 132.524/122.866 A | 102.167/99.842 kW, 820.453/440.629 A | EPS power row violates current; SPS is healthy |

At the actual S6 module-4 event, `phi=3`, `delta=2` reduces the state-aware
primary peak by 63.927526 A (22.9003%) and RMS by 17.212103 A (8.6462%). It
also reduces the secondary peak from 302.920613 to 236.369400 A while keeping
the primary-power error at -2.054583 kW, inside the 4.260493 kW window.

The same action remains reachable for four cycles. The selected sequence is
`phi=[3 3 3 3]`, `delta=[2 2 2 2]`; primary peaks fall from 215.228887 to
194.619467 A and secondary peaks from 236.369400 to 213.064802 A. All cycles
meet the current and C1-input conditions.

## Decision

The earlier periodic conclusion based on a 1.234 A benefit is insufficient:
repaired SPS already fails the measured transient current screen, whereas the
state-aware EPS candidate removes that transient violation at the healthy S6
peak and has a four-cycle reachable continuation. Under the requested rule,
the evidence supports proceeding to an **isolated E1 EPS controller
candidate**. This commit does not implement E1 and does not change the golden
SPS production route.

The S8 lock state itself remains unreachable with this EPS grid; the offline
result does not claim that EPS can recover a trajectory after it has entered
that state. It instead provides a concrete healthy-state case where EPS is
worth testing as an isolated executable candidate.

## Reproducibility

Run offline only:

```matlab
analyze_v003_dab_eps_feasibility
```

Compact outputs are under
`results/offline_dab_v003/EPS_S6_S8_feasibility/`:

- `representative_points.csv`
- `sps_eps_summary.csv`
- `state_aware_s8_lock_grid.csv`
- `state_aware_s6_module4_grid.csv`
- `state_aware_reachability_scan.csv`
- `current_identity_audit.csv`
- `eps_pareto.csv`
- `model_parameter_evidence.json`
- `eps_feasibility_report.json`
- `eps_pareto.png`

The 2.46 GB checkpoint, full switching traces, and executable EPS model remain
excluded.
