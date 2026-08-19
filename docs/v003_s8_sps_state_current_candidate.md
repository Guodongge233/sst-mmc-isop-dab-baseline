# V003 S8 Boundary-Normalized SPS State-Current Candidate

## Scope

S8 is an isolated 520 uF/module candidate. It does not replace or modify the
F4/F5/S6 golden model/controller identities, does not use EPS, and has not run
a dynamic switching simulation. The implementation changes only DAB candidate
current prediction and current-candidate ordering.

```text
case       S8_ac2_sps_state_current_0p52s_520uF
model      models/TFFMMC_v003_s8_sps_state_current_no_mvdc.slx
controller controllers/SST_Controller_v003_s8_sps_state_current.m
plant      configs/v003_s8_sps_state_current_plant.m
case       configs/v003_s8_sps_state_current_case.m
```

The model name is 40 characters, below the 58-character SPS generated
S-function limit. The case is deeply equal to S6 except for `id`, `label`, and
`candidateVariant`. It retains continuous 0--0.52 s intent, C2 = 520 uF per
module, `FF_LvCapEstimate = 24*C2 = 12.48 mF`, no operating-point reuse, no
DAB preview, and no dedicated 4 mF MVDC capacitor.

## Model Parameter Evidence

Read-only `get_param` evidence from the S8 copy of the production plant gives:

| Quantity | Model path/parameter | Value |
| --- | --- | ---: |
| External DAB inductance | SST mask `L1` and DAB `Series RLC Branch/Inductance` | 2.5 uH, expression `L1` |
| External branch type | DAB `Series RLC Branch/BranchType` | `L` |
| Transformer units | DAB `Linear Transformer/UNITS` | `SI` |
| Primary winding | mask `TV1/TR1/TL1` | 833 V, 5.0 mOhm, 5.3 uH |
| Secondary winding | mask `TV2/TR2/TL2` | 800 V, 4.8 mOhm, 5.0 uH |
| Transformer ratio for state propagation | `TV1/TV2` | 833/800 = 1.04125 |
| Switching frequency | mask `Tf` | 20 kHz |
| Switch on resistance | all eight DAB1 bridge IGBT/Diode blocks | 1.0 mOhm each |

Because the external branch is configured as pure `L`, its displayed generic
resistance field is inactive. Two switches conduct in each full bridge state.
The primary-referred state parameters are therefore

```text
n_state = TV1/TV2 = 833/800

L_state = L1 + TL1 + n_state^2*TL2
        = 13.2210078125 uH

R_state = TR1 + 2*Ron + n_state^2*(TR2 + 2*Ron)
        = 14.372570625 mOhm
```

The validated steady SPS power/current formula retains its existing
`n_power = 25/24` and `Lsigma = 13.225347 uH`; changing that power law was
outside S8 scope. Only the new physical state propagation uses the exact model
mask ratio and referred SI parameters.

## Propagator

At each DAB decision, module `j` is first advanced under its actual active SPS
sequence to its own next carrier-cycle boundary. With gate step `dt_g`, period
samples `Ns`, global sample `k`, and module offset `o_j`:

```text
k   = floor(t/dt_g + 0.25)
o_j = round((j-1)*Ns/Ndab)
r_j = mod(k + o_j, Ns)

steps_to_boundary = 0,       r_j = 0
                    Ns-r_j,  otherwise
```

The active phase is used only during this alignment interval. At local carrier
phase zero, the candidate phase is latched and propagated for exactly one
complete 50 us period. Consequently every candidate's current metric covers
the same carrier phase and same duration; module-dependent latch delay is not
mixed with the common LVdc/Vpri/power benefit horizon.

For each constant bridge-state segment,

```text
L_state*di/dt = s_p*Vpri - s_s*n_state*Vlv - R_state*i

i_inf = (s_p*Vpri - s_s*n_state*Vlv)/R_state
i(k+1) = i_inf + (i(k)-i_inf)*exp(-R_state*dt_g/L_state)
```

The RMS calculation integrates the exact squared-current solution on every
segment:

```text
integral(i^2 dt) = i_inf^2*dt
                 + 2*i_inf*b*(1-exp(-a*dt))/a
                 + b^2*(1-exp(-2*a*dt))/(2*a)

a = R_state/L_state,  b = i(k)-i_inf
```

All segment edges contribute to `Ipk`; all segments contribute to `Irms`.

`IdcL` and `Isec/n_state` are independently propagated to the same local
boundary. Their predicted currents are combined by `max`, never addition:

```text
Ipk_state,pri = max(Ipk_from_IdcL, Ipk_from_Isec/n_state)
Irms_state,pri = max(Irms_from_IdcL, Irms_from_Isec/n_state)

Ipk_fused,pri = max(Ipk_steady_sps, Ipk_state,pri)
Ipk_state,sec = n_state*Ipk_state,pri
Ipk_fused,sec = max(n_power*Ipk_steady_sps, Ipk_state,sec)
```

This treats the primary and referred-secondary measurements as two views of
the distributed leakage/magnetizing path. It does not repeat S7's
`Isec_next = Isec_now + n*DeltaIdcL` update and does not double-count one
leakage state.

## Candidate Ordering

The existing LVdc, power, move, Vpri, balance, current-center, and hard-over
weights are unchanged. Their current terms now consume the fused prediction.
Candidate ordering is lexicographic:

```text
primary limit   = 1.20*sqrt(2)*140 kVA/833 V = 285.219541991 A
secondary limit = 1.20*sqrt(2)*140 kVA/800 V = 296.984848098 A

feasible = Ipk_fused,pri <= primary limit
        && Ipk_fused,sec <= secondary limit

violation = max((Ipk_fused,pri-primary limit)/primary limit,
                (Ipk_fused,sec-secondary limit)/secondary limit,
                0)
```

If at least one feasible candidate exists, an infeasible candidate cannot beat
it. Feasible candidates retain the original total-cost ordering. If every
candidate is infeasible, the selector minimizes normalized violation first and
then the original total cost. No large arbitrary constant, module exception,
time window, phase exception, or power-direction exception is used.

## Difference From S7

S7 evaluated instantaneous signed ripple over `latchDelay_j + Tsw` and placed
those unequal horizons directly beside common 50 us energy benefits. Since the
control period equals the switching period, each module was sampled at a fixed
but different carrier phase. That converted ripple phase and latch delay into
a persistent module identity, eventually locking module 14 at zero phase and
driving Vpri runaway.

S8 instead separates two operations:

1. Active-sequence propagation aligns the measured state to each module's own
   next carrier boundary.
2. Every candidate is scored only over the following identical 50 us local
   cycle.

The alignment interval establishes the initial condition but is not added to
the candidate's energy-benefit horizon. Secondary current is an independent
referred-state envelope, not an accumulated offset. These are structural
differences from S7; no S7 controller/helper is referenced by S8.

## Offline S6 Replay

The reusable replay reads the existing S6 raw checkpoint and evaluates all DAB
decisions from 0.452 to 0.461 s without rerunning the plant.

At the original module-4 decision (`t = 0.456700 s`, level 2 to 3), the actual
primary peak was 287.791793186 A at 0.456769 s:

| Module-4 option | Old steady Ipk | S8 state/fused Ipk | S8 Irms | Secondary fused Ipk | Feasible | Old chosen | S8 chosen |
| --- | ---: | ---: | ---: | ---: | --- | --- | --- |
| level 1, decrease | 127.431129 A | 127.866307 A | 78.456347 A | 133.140793 A | yes | no | no |
| level 2, hold | 143.479440 A | 167.938779 A | 127.366121 A | 174.866254 A | yes | no | no |
| level 3, increase | 206.497252 A | 290.920157 A | 203.905727 A | 302.920613 A | no | yes | no |

The old selected cost remains exactly `0.070562165668894`. S8 classifies that
candidate infeasible and selects module 2 level 2 to 3 instead:

```text
primary steady/state/fused = 203.894384 / 230.623859 / 230.623859 A
primary Irms               = 185.842745 A
secondary fused            = 240.137093 A
S8 total cost              = 0.073586466988254
feasible                   = true
```

Full saved-window replay results:

```text
decisions                         180
valid candidate evaluations       8820
steady false-safe candidates       285
steady false-safe chosen decisions   2
high-Vpri increase opportunities  2067
current-feasible opportunities    1932
S7-style high-Vpri/phi-zero lock signals 0
```

This is a one-step counterfactual replay on S6 plant states. It proves that S8
detects and redirects the documented false-safe decisions; only a separately
approved dynamic S8 run can prove the closed-loop trajectory.

## Runtime Diagnostics

The isolated S8 chart keeps `DBG` at `[256 1]` and preserves every DBG channel
with exactly the same meaning as the golden energy-trajectory controller. S8
does not overwrite `DBG(20)`, `DBG(24:33)`, `DBG(38)`, `DBG(40:44)`,
`DBG(46)`, `DBG(50)`, or `DBG(59:63)`, and it does not add another output or
logging line. In particular, `DBG(40)`, `DBG(43)`, and `DBG(44)` remain the DAB
model, primary bridge-power, and secondary bridge-power diagnostics used by
the runner's power ledger.

Candidate-level S8 diagnostics are not separately exported at runtime. The
submitted offline replay remains the source for steady/state/fused peak, RMS,
feasibility, cost-component, and chosen-candidate evidence. After an approved
dynamic run, the selected behavior can be reconstructed from actual phase,
gate, current, and voltage traces and compared with the offline replay.

## Verification

```text
MATLAB unit/config/get_param/chart tests  13 passed, 0 failed, 0 incomplete
chart source sync                        PASS
DBG size                                 [256 1]
DBG semantics vs golden controller       exact match
dedicated 4 mF MVDC capacitor            absent
runtime C2 / FF_LvCapEstimate            520 uF / 12.48 mF
SimulationCommand=update compile         PASS, 35.608 s
dynamic switching simulation             not run
```

The compile emitted the existing SPS near-singular matrix warnings but
completed successfully. No `sim` call was used.

## Evidence Files

```text
results/repaired_v003/S8_ac2_sps_state_current_0p52s_520uF/
  S8_s6_peak_decision_candidates.csv
  S8_s6_module4_level_candidates.csv
  S8_s6_window_decisions.csv
  S8_s6_module_summary.csv
  S8_s6_offline_replay_report.json
```

The 2.46 GB S6 raw checkpoint and the 1.3 MB per-cycle CSV remain untracked.

## Rollback Condition

S8 remains isolated until reviewer approval and a dynamic switching result.
Revert the candidate, rather than stacking a compensator, if a dynamic run
shows any module Vpri/FBSM collapse, a persistent zero-phase allocation lock,
loss of LVdc regulation, current no better than S6, or a P0/P1 regression.
