# S8 SPS State-Current Failure And Rollback

## Scope

S8 was the isolated 520 uF/module candidate in `b964f52` and `a348a74`.
Its dynamic result is a catastrophic regression, so `5c59b53` removed its
active controller, model, plant, case, runner route, and tests. This document
retains compact failure evidence. No simulation was run for this correction.

## Dynamic Result

| Quantity | S8 result |
| --- | ---: |
| module 14 zero-phase lock | 0.426173-0.520000 s |
| module 14 Vpri hard-high / maximum | 0.426484 s / 8826.828907 V |
| module 18 Vpri minimum | -1.891132 V |
| IdcL peak | 7295.817376 A, module 14 at 0.519973 s |
| Isec peak | 7498.271154 A, module 14 at 0.519973 s |
| LVdc minimum | 784.936869 V |
| raw arm-current peak | 1653.979784 A |
| FBSM range | 588.574936-1314.476734 V |
| whole-SST ledger RMS residual | 945.372688 kW |
| physical/controller/manifest Clv | 12.48/12.48/12.48 mF |

The LVdc-capacitance diagnostic fix was therefore active and consistent; it
did not cause or conceal the S8 failure.

## Event Ordering

At decision 0.426100 s, S8 raises module 14 from level 0 to level 1, which
latches at 0.426123 s. At decision 0.426150 s, S8 selects level 0. The shared
0.426173 s timestamp must be read in event order:

```text
0.426173^- : held level 1, old bridge-voltage state
latch event: command becomes level 0
0.426174   : level-0 bridge state first appears electrically.
```

Thus `0.426173 s` is not simultaneously two electrical levels. The command
log is post-event while the same-time bridge-voltage log is pre-event; this
one-sample convention is verified for both S8 module 14 and S6 module 4.

The first level-0 cycle has checkpoint truth

```text
latch x=[IdcL,Isec/n] = [-247.935363,-228.351165] A
actual Ipk primary/secondary = 250.667254/240.556574 A.
```

## Corrected Physical Interpretation

The single-current reduced replay formerly quoted in this document is
superseded by the physical transformer T-equivalent in
`v003_dab_eps_offline_feasibility.md`. The corrected state is
`x=[IdcL,Isec/n]`; `ImagDab=IdcL-Isec/n` is an identity, not an independently
decaying leakage state. The independent measured-voltage replay matches the
S8 cycle peaks within 0.122 A.

At the lock boundary, the C1 primary extraction target is 92.894502 kW.
Across the complete 195-point realizable SPS/EPS grid:

- three candidates pass both current screens;
- their maximum `Pprimary` is only 63.072650 kW;
- no candidate is both same-power and current-feasible;
- the `phi=2,delta=6` candidate gives 97.069953/96.943373 kW
  `Pprimary/Psecondary`, but 427.845353/428.121938 A primary/secondary peak.

The exact contradiction therefore remains: after the trajectory enters this
state, feasible-first current ranking can only choose actions that do not
extract enough C1 power, while power-recovery actions violate a current
screen. Selecting zero phase then accelerates Vpri growth. This is a general
constrained-action conflict, not a module-14 or time-window special case.

The corrected 10 ms backward diagnostic checks 201 recorded decisions from
0.416100 to 0.426100 s. It restricts every cycle to the same-primary-power
window, both current screens, and `Pprimary>=Pin` so C1 does not charge. No
one-cycle or four-cycle feasible start exists in that restricted subset. It
does not claim a globally latest intervention time.

## Disposition

S8 remains rejected and rolled back. No compensating controller is layered on
top of it. S6 remains a voltage-path near-pass, not an all-constraint baseline.
The corrected healthy S6 state does contain a promising isolated EPS action,
so the evidence supports a future isolated E1 build; this commit does not
implement it and does not change the golden SPS production route.

Committed evidence is limited to compact metrics, manifests, fixtures,
candidate grids, summaries, JSON, and plots. GB-scale checkpoints and full
switching traces remain excluded.
