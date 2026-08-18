# S7 DAB State-Prediction Failure And Rollback

## Scope

This audit uses only the saved S6/S7 traces and static controller sources. No
simulation was started. S7 is rejected under the stop-loss rule; no repair is
stacked on top of it.

Historical S7 implementation commits:

- `525286b`: measured-state DAB candidate-current predictor
- `b1cf3cb`: shortened isolated model name

Saved evidence remains untracked under:

```text
results/repaired_v003/S7_ac2_dab_state_prediction_0p52s_520uF_fixed_forecast
```

The 2.46 GB raw checkpoint is intentionally not committed.

## Verdict

S7 is a catastrophic controller regression, not evidence that the S6 plant
became physically unstable by itself. It reintroduced a deterministic
interleaving bias already documented in `docs/v003_dab_physical_design.md`:
instantaneous current sampled at one global control tick becomes a permanent
module-ranking bias when the control period equals the DAB switching period.

The failure is not repaired by changing weights, adding a hard gate, or adding
another controller. The complete S7 production route is removed.

## S6/S7 Evidence

Both cases use continuous start from zero, no operating-point reuse, zero DAB
preview, the same 520 uF/module LV capacitor, task trace, plant, and non-DAB
controller. Their only production-control difference is the S7 current-state
candidate predictor.

| Metric | S6 | S7 |
| --- | ---: | ---: |
| LVdc task range | 797.875--802.025 V | 785.674--802.346 V |
| Primary DAB peak | 287.792 A | 7342.351 A, module 14 |
| Secondary DAB peak | 289.093 A | 7541.517 A, module 14 |
| Raw arm peak | 1156.883 A | 1331.160 A |
| FBSM range | 1007.218--1159.208 V | 521.464--1345.981 V |
| Vpri range | 784.791--886.337 V | approximately 0--8882.534 V |

The traces have identical time grids. The first S6/S7 phase-command difference
appears at 0.103706 s on module 1, long before the final runaway. Module 14 first
differs at 0.165725 s. Its S7-minus-S6 Vpri error exceeds 50 V at 0.257795 s and
100 V at 0.424142 s. This is accumulated allocation bias, not a response to the
original module-4 peak at 0.456769 s.

The raw checkpoint places module 14's final `0.125664 -> 0` phase transition at
0.426473 s. Vpri14 crosses the 1.3-pu value of 1083.333 V at 0.426857 s. The
first primary threshold crossing is `-286.289 A` at 0.427073 s and the first
secondary crossing is `-319.261 A` at 0.427273 s. The original module-4 event
was not eliminated; it moved and later reached 307.012/335.482 A.

Module 14 then enters the positive-feedback region:

| Time | phi14 | Vpri14 | Offline state-predictor result |
| --- | ---: | ---: | --- |
| 0.426410 s | 0 | 1033.48 V | level 0: 239/253 A; level 1: 265/271 A |
| 0.426518 s | 0 | 1041.46 V | zero output power while series input still charges C1 |
| 0.426869 s | 0 | 1084.10 V | level 0: 271/269 A; level 1: 327/353 A |
| 0.427274 s | 0 | 1150.04 V | even level 0 predicts 337/330 A |

At 0.426869 s, changing module 14 from level 0 to level 1 adds approximately
`458.7` to the unchanged scalar overcurrent cost, while holding level 0 adds no
over-limit term. Both actions still charge C1 at this instant: level 0 gives
`Pin-Pout=96.45 kW` and `dV/dt=+123.56 kV/s`; level 1 reduces these to
`Pin-Pout=34.46 kW` and `dV/dt=+44.15 kV/s`. The necessary
recovery/increased-extraction action toward a later discharging level is
therefore rejected.

At 0.426518 s, the existing series-path energy equation gives approximately:

```text
Pdab,total       = 1.7106 MW
Iseries          = Pdab,total/sum(Vpri) = 86.73 A
Pin,14           = Vpri,14*Iseries      = 90.33 kW
Pout,14(phi=0)   = 0
dVpri,14/dt      = (Pin,14-Pout,14)/(C1*Vpri,14)
                  = +120.5 kV/s
measured slope   = approximately +92.5 kV/s
```

Thus the Vpri model has the correct sign and explicitly predicts that `phi=0`
charges module 14. The current term nevertheless makes the necessary
recovery/increased-extraction action toward a later discharging level more
expensive. This is the exact algorithmic contradiction.

## Static Root Cause

The rejected controller at commit `525286b` did the following:

1. Sampled signed `IdcL/Isec` once every 50 us.
2. Used a module-specific fixed carrier offset and predicted over the remaining
   latch delay plus one complete switching period.
3. Compared those absolute peaks in one scalar cost across all 24 modules.
4. Applied a maximum over-limit penalty with weight 80, while Vpri energy and
   balancing remained soft one-step costs.

Because `TsCtrl=50 us` and `fsDAB=20 kHz`, every module is sampled at the same
carrier phase on every decision. Instantaneous ripple and transient offset are
therefore converted into persistent module identities. The candidate-current
horizon is also module dependent (`latchDelay_j + 50 us`), while LVdc/Vpri
power benefit is evaluated on a common 50 us step and assumes candidate power
immediately. These quantities are not commensurate in one scalar ranking.

The secondary update

```text
Isec_next = Isec_now + n*DeltaIdcL
```

can amplify the penalty through its measured offset, but it is not the root
cause. Primary-current prediction alone rejects the level-1 recovery once
Vpri14 reaches 1084 V, and both physical currents subsequently diverge.

This reproduces the earlier modules-13/14 failure documented in
`docs/v003_dab_physical_design.md`, lines 174--205. That prior failure was fixed
by the phase-invariant SPS extrema used by S5/S6/F5. S7 therefore reversed an
established production design decision.

## Current-Limit Status

The limits originate in `configs/v003_ac2_minimal_plant.m`:

```text
Smodule             = 140 kVA
Vprimary            = 833 V
Vsecondary          = 800 V
Ipeak,primary       = 1.20*sqrt(2)*Smodule/Vprimary
                    = 285.219542 A
Ipeak,secondary     = 1.20*sqrt(2)*Smodule/Vsecondary
                    = 296.984848 A
```

The 10% RMS and 20% sinusoidal-peak factors are temporary engineering
screening margins. `docs/v003_dab_physical_design.md`, lines 70--73, explicitly
states that they are not semiconductor safe-operating-area limits. They remain
valid project acceptance thresholds, but must not be described as proven
device destruction limits without a selected transformer/switch datasheet and
thermal/SOA study.

## Decision

- Among the tested 720/620/520 uF cases, freeze 620 uF/module as the smallest
  case with a complete 0 to 0.9 s all-constraint PASS. This is not proof of a
  global physical minimum.
- Classify 520 uF/module as a voltage-path near-pass, not a fully validated
  baseline. In S6 the LVdc, MVDC, FBSM, Vpri, AC, and module-health paths
  remained healthy, but primary current exceeded the engineering screening
  threshold by 2.572251 A and the 20 ms endpoint cannot establish final energy
  drift.
- Stop lower-capacitance switching runs. S7 provides no basis for another
  expensive run.
- Do not create a follow-on candidate from S7. A future state-aware current
  controller would require a phase-normalized, cycle-consistent joint
  current/energy formulation and separate proof of module recoverability;
  that is a controller redesign, not a minimal equation correction.
