# V003 E4 fixed-phi constraint-preserving EPS candidate

## Scope and source identity

This work returns to the stable S6 SPS route and does not extend E3 recovery.
No switching simulation was run while preparing E4.

The saved S6 checkpoint and manifest agree exactly on the following identity:

| Item | Value |
|---|---|
| Case | `S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast` |
| Model | `models/TFFMMC_fullMMC_ISOPDAB_v003_ac2_energy_trajectory_no_mvdc.slx` |
| Model SHA-256 | `4a6346d8952cb6ee7109806a281d098cb3eff7c6b3640e214549202e5861a31c` |
| Controller | `controllers/SST_Controller_v003_ac2_energy_trajectory.m` |
| Controller/chart SHA-256 | `b093ecbb786d242b3e6c434b8296de7fd56c07bf6953258307585600ee8403ed` |
| Initializer SHA-256 | `781b60ecf699e24485e5a99e72fac1e921983e32e8fe61185481a153456d02fb` |
| Load trace SHA-256 | `5917f8e77ed97fc00bd9e69a0c6295846577b346d10fc34504e9dba8d3a6ae7e` |
| Manifest physical parent | `ac2be24a702b2f11906d4f240b7c40b89233ae2d` |
| S6 case commit | `e34761c8347849456eff24d022daf83fe94ce7bc` |

The present production source also contains the approved diagnostic-only LVdc
capacitance correction from `20c3057a616ee61a27a0be6f973bc04938bf31ad`.
The coupled two-state DAB physics is the approved `fe609488` implementation.
Git diff confirms that this E4 work does not modify the production model or
controller.

The S6 plant has no dedicated 4 mF MVDC capacitor. `C1=720 uF/module`,
`C2=520 uF/module`, and both plant and controller use
`Clv_eq=24*C2=12.48 mF`.

## Complete S6 scan

The audit reads the saved 1 us checkpoint and reconstructs every complete
50 us decision horizon from 0.080000 through 0.519900 s. For each of 8,799
global decisions and all 24 modules, it propagates

`x = [IdcL; Isec/n]`

from the measured decision state through the held SPS prefix to that module's
next interleaved cycle boundary, then through one complete cycle of the saved
outer SPS `phiPlan`. The model is

`M*dx/dt = -R*x + diag([1,-1])*[Vpri*sp; n*Vlv*ss]`,

using the transformer/leakage/resistance/switch parameters obtained by
`get_param` and the approved exact 1 us state transition.

| Full recorded-history statistic | Result |
|---|---:|
| Global decisions | 8,799 |
| Module decisions | 211,176 |
| Predicted SPS violations | 211 |
| Actual decision-to-cycle-end violations | 3 |
| Actual controllable-cycle violations | 2 |
| Predicted-safe but actual horizon violations | 1 |
| Predicted violations with a feasible fixed-phi EPS delta | 209 |
| Predicted violations with no feasible delta | 2 |
| One-step feasible fraction | 99.052% |

The two one-step no-feasible rows are module 4 at 0.456750 and 0.456800 s.
Both are caused by an already committed prefix peak. The allocator cannot
alter that prefix and therefore correctly returns the original SPS waveform.
In continuous counterfactual replay, the earlier delta-2 action changes the
state before those decisions, so neither row remains unresolved.

The only recorded false-safe event is module 17 at 0.492600 s: prediction
`279.721104/272.661766 A` (primary/secondary), actual
`285.998056/280.841705 A`. Thus E4 deliberately does not claim perfect hard
constraint enforcement without a prediction margin; no margin was added.

## Module 4 peak event

At the S6 decision `t=0.456700 s`, module 4 changes outer SPS level 2 to 3
and latches at `0.456744 s`.

| Quantity | SPS delta 0 | Selected EPS delta 2 |
|---|---:|---:|
| Predicted primary peak | 291.916721 A | 226.964565 A |
| Predicted secondary peak | 286.133613 A | 220.969112 A |
| Predicted primary power | 141.909646 kW | 139.003524 kW |
| Predicted secondary power | 141.186316 kW | 138.495301 kW |
| Primary power change | - | -2.906122 kW |
| Secondary power change | - | -2.691015 kW |

The saved plant peak is `287.791793 A` primary and `285.176459 A`
secondary. Of the 13 fixed-phi candidates, only delta 2 and delta 4 are
two-side feasible. Delta 2 is selected because its primary/secondary power
trajectory is closest to the original SPS action.

Across all 209 independent one-step substitutions, the signed power-energy
changes are `-29.9976 J` primary and `-27.6923 J` secondary. Treating the
absolute secondary error `27.6923 J` as acting in one direction gives a
conservative `2.7689 V` LVdc energy bound for 12.48 mF. This is deliberately
conservative because those independent rows share recorded S6 states.

## Sequential counterfactual

A second replay propagates all 24 coupled current states continuously from
0.08 to 0.52 s while retaining the recorded S6 `Vpri`, raw `Vlv`, and outer
`phiPlan`. This replay triggers only three substitutions: module 4 for two
cycles and module 1 for one cycle. It has no unresolved event, all final
deltas are zero, and all states remain finite.

| Sequential statistic | Result |
|---|---:|
| Maximum primary current | 285.275104 A at 0.492600 s, module 17 |
| Primary screening value | 285.219542 A |
| Maximum secondary current | 292.697953 A at 0.460809 s, module 23 |
| Secondary screening value | 296.984848 A |
| Maximum consecutive nonzero-delta cycles | 2 |
| Signed primary energy change | -0.439200 J |
| Signed secondary energy change | -0.406839 J |

The remaining primary excess is `0.055562 A` (`0.0195%`) and is the same
model false-safe mechanism noted above, not an EPS fallback. E4 therefore has
strong offline support for a dynamic test but is not described as a dynamic
constraint pass.

For the module-4 transition, the first four cycle deltas are `[2,2,0,0]`.
Every cycle has zero primary and secondary bridge-state sum, the propagated
current has no reset discontinuity, and delta is already zero by cycle 3.

## E4 control law

E4 leaves the production S6 outer FCS, module power planning, LVdc objective,
Vpri zero-sum balancing, phi latch, MMC, FBSM, task trajectory, and all weights
unchanged. For each module it evaluates the immutable SPS action
`u0=(phiPlan,0)`.

1. If both predicted peaks are within `285.219542 A` and `296.984848 A`, E4
   outputs delta 0 exactly.
2. Otherwise it keeps `phi=phiPlan` and evaluates `delta={0,2,...,24}`.
3. Among two-side feasible deltas it lexicographically minimizes:
   `sqrt((Ppri-Ppri_SPS)^2+(Psec-Psec_SPS)^2)`, normalized current peak,
   delta movement, then delta level.
4. If no feasible delta exists, it returns the original SPS delta 0 and logs
   the unresolved condition. It does not invoke a recovery controller.

Safe modules are reset to delta 0 at every outer update. Delta and phi latch
together at each module's existing interleaved cycle boundary and remain held
within the cycle. `dab_eps_gates` with delta 0 is bit-equivalent to the
production `dab_sps_gates` truth table.

This differs structurally from E1/E2/E3: E4 never selects phi, never chooses a
module for power recovery, never ranks a 24-module post-action plan, and never
uses a fallback to repair an infeasible state. EPS is only a feasible waveform
substitute for the already selected SPS action.

## Isolated implementation

| Artifact | Path |
|---|---|
| Controller | `controllers/SST_Controller_v003_e4_eps_allocator.m` |
| Model | `models/TFFMMC_fullMMC_ISOPDAB_v003_ac2_e4_eps_no_mvdc.slx` |
| Plant config | `configs/v003_e4_eps_allocator_plant.m` |
| Case | `E4_ac2_eps_allocator_0p52s_520uF_fixed_forecast` |
| Allocator | `controllers/v003_dab_e4_fixed_phi_allocator_codegen.m` |
| Audit | `scripts/audit_v003_s6_e4_allocator.m` |

`IdcSec` was already present in S6 as controller input 21, size `1x24`, unit A,
positive from transformer secondary toward the secondary bridge, sourced from
SST output 17. No new physical sensor or model connection was needed.

`DBG(1:256)` is unchanged. E4 alone uses `DBG(257:280)` for the 24 held delta
levels, `DBG(281)` for the current decision's substitution count, and
`DBG(282)` for its unresolved count.

## Verification and cost

- `test_v003_e4_eps_allocator`: 5/5 passed.
- Stateflow chart text matches the E4 controller source.
- Model update/zero-time compile passed with model-name length 46,
  `DBG=[282 1]`, `IdcSec=[1 24]`, `C2=520 uF`,
  `FF_LvCapEstimate=12.48 mF`, and MVDC controller capacitance zero.
- Existing SPS near-singular network warnings remain during update; compile
  completes successfully.
- MATLAB interpreted benchmark: 24 healthy modules take `0.102444 ms` for
  1,774 segment propagations. One unsafe module takes `0.130209 ms` for 2,374
  segments, `1.271x` the healthy path. Generated-code real-time timing remains
  to be measured; this benchmark is algorithmic comparison, not WCET.

No 0-0.52 s switching simulation has been run for E4. The rollback condition
for the eventual single dynamic validation is any new LVdc/Vpri/FBSM collapse,
loss of S6 phi planning, persistent nonzero delta, or current behavior worse
than stable S6.
