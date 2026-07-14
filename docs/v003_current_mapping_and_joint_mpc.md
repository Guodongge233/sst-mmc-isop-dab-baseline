# v003 current mapping and joint alpha-beta MPC

## Scope

This record covers the W3 current-path repair. The accepted physical case starts
continuously at `t=0`; it does not load an operating point. DAB transfer and load
power remain zero so that current mapping and modulation behavior are isolated.

## Current mapping

The top-level current measurement was compared against all 48 combinations of
six phase permutations and eight sign combinations formed from:

```matlab
iA_from_arms = iAL-iAP;
iB_from_arms = iBL-iBP;
iC_from_arms = iCL-iCP;
```

The unique result over `10.5 to 35 ms` is:

| Quantity | Result |
|---|---:|
| Phase order | `[A B C]` |
| Signs | `[+ + +]` |
| Mean correlation | 1.00000000 |
| RMS mapping error | 1.1283e-8 A |
| Maximum phase sample error | 4.5390e-8 A |
| Lag | 0 samples |
| Second-best RMS error | 0.58827 A |

The controller therefore always uses top-level `Iabc`; the previous magnitude-
dependent switch between `Iabc` and arm-derived current has been removed. The
arm-derived values are retained only as independent diagnostics.

## Joint controller

- P/Q current references are generated from reconstructed phase voltages and are
  vector-limited without independent phase clipping.
- The legacy three independent phase candidate searches were removed.
- One alpha-beta candidate set is evaluated jointly with minimax inductance cases
  `0.7/1.0/1.3 Lest`, vector-preserving voltage saturation, tracking error,
  negative-sequence state, command movement, and voltage headroom.
- The physical AC inductance inferred from `e-v-Ri=L di/dt` is
  `13.087/13.043/12.935 mH`; the modulation predictor uses `13 mH`.
- The upper/lower arm-pair FCS predicts both common current and line current and
  constrains each post-arming insertion-count change to one level.
- A symmetric running-RMS priority removes modulation-level phase bias. It has no
  hard-coded A/B/C correction.
- A one-cycle negative-sequence observer first averages all electrical samples
  within each 50 us MPC period, avoiding aliasing of the 2 us arm switching.
  Its D/Q result modifies only the modulation line-current candidate target.

## Repair loop

| Iteration | Raw arm peak | RMS mismatch | Negative sequence | Result |
|---|---:|---:|---:|---|
| Joint alpha-beta MPC, continuous voltage path | 951.65 A | 4.715% | 5.289% | Failed current balance. |
| 2 us current MPC and fast arm slew | 2.143 kA | 82.86% | 72.08% | Rejected actuator/controller bandwidth mismatch. |
| Line-current-aware arm-pair FCS | 1.084 kA | 2.386% | 2.538% | Near gate, failed. |
| Symmetric RMS priority, gain 8 | 757.71 A | 1.488% | 2.032% | Near gate, failed. |
| RMS-only gain 10 | 757.71 A | 0.418% | 5.926% | Rejected because equal RMS hid phase-sequence error. |
| Instantaneous 50 us observer | 757.71 A | 1.050% | 4.193% | Rejected due switching alias. |
| Period-averaged one-cycle observer | 757.71 A | 0.242% | 1.280% | Passed. |

## Accepted continuous result

Case: `W3_joint_no_load_50ms`, final metric window `30 to 50 ms`.

| Metric | Value |
|---|---:|
| Iabc RMS | `[0.10622, 0.10596, 0.10608] A` |
| Iref RMS | `[0, 0, 0] A` |
| Phase RMS mismatch | 0.24236% |
| Positive-sequence RMS | 0.042578 A |
| Negative-sequence RMS | 0.000545 A |
| Negative-sequence ratio | 1.2804% |
| Maximum `sum(Iabc)` | 5.55e-17 A |
| Maximum arm mapping residual | 5.40e-8 A |
| Raw six-arm peak | 757.709 A at 0.262 ms |
| AC physical/PQ/Clarke truth checks | pass |

PF is not used as a no-load control gate because real power is approximately
`52 W`; PF remains a required loaded-case gate.

## Reproduction

```matlab
addpath(genpath(pwd));
analyze_v003_current_mapping();
sync_v003_repaired(true);
run_v003_repaired_case('W3_joint_no_load_50ms');
runtests('tests/test_v003_repaired_w3.m');
```

## Result paths

- `results/repaired_v003/W3_current_mapping/`
- `results/repaired_v003/W3_joint_no_load_50ms/`

## Open items

- Loaded 0.3/1.2/2.4 MW current gates depend on restoring correct MMC DC power
  flow and FBSM energy in W4/W5. They must be run before W3 is considered
  complete across the full operating range.
- Initialization still reports the documented Specialized Power Systems
  conditioning warnings; accepted traces remain finite and continuous.
