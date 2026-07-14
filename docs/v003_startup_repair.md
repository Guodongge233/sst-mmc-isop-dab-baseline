# v003 synchronized startup repair

## Scope

This record covers W2 only. All runs use the repaired production model and
controller, start continuously at `t=0`, and explicitly disable operating-point
loading. DAB transfer and load power are zero for these startup cases.

## Production changes

- Added a physical, externally commanded three-phase AC breaker between the
  line-line V-I measurement and the SST AC terminals.
- Added startup states S0 through S9, with controller prime, arm-voltage match,
  grid-phase synchronized close, and current-reference ramp.
- Added slew supervision for current reference, circulating-current reference,
  and arm-voltage reference.
- Replaced independent arm NLM decisions with an upper/lower pair FCS. The
  candidate pair is restricted to the two adjacent total insertion levels around
  the continuous reference. It predicts common current with the measured arm
  currents and the actual capacitor voltages selected by sorting.
- Logged state, breaker command, ramps, voltage mismatch, six arm references,
  six inserted voltages, six insertion counts, and all six raw arm currents.

## Repair loop

| Iteration | Continuous window | Raw arm peak | Finding |
|---|---:|---:|---|
| Active bypass during S0 | 0 to 0.2 ms | 142.39 kA at 52 us | Bypass shorted the internal DC path; rejected. |
| Independent one-level slew | 0 to 0.2 ms | 9.90 kA at 136 us | Both arms changed together across an approximately 6 uH effective leakage path; rejected. |
| Unbounded pair predictor | 0 to 0.2 ms | 21.97 kA at 186 us | Delayed decisions walked away from the requested total insertion level; rejected. |
| 5 kHz phase-shift PWM | 0 to 12 ms | 1.875 kA at 8.534 ms | Open-breaker common-current ripple exceeded the gate; rejected. |
| 10 kHz phase-shift PWM | 0 to 12 ms | 2.404 kA at 9.360 ms | Carrier phase changed the excursion but did not remove the common-mode random walk; rejected. |
| Bounded upper/lower pair FCS | 0 to 12 ms | 776.60 A at 0.300 ms | Passed synchronized-close and AC-truth gates. |
| Bounded upper/lower pair FCS | 0 to 35 ms | 776.60 A at 0.300 ms | Passed the complete current-reference ramp. |

The initial S0-to-S1 arming boundary changes from blocked gates to the matched
insertion state in one electrical sample. After `3 us`, every logged arm insertion
count changes by at most one level per sample. No samples, including the first
`2 ms`, are removed from the raw peak calculation.

## Accepted current-hash results

| Metric | 0 to 0.2 ms | 0 to 35 ms |
|---|---:|---:|
| Raw six-arm peak | 337.102 A | 776.602 A |
| Raw peak time | 0.156 ms | 0.300 ms |
| Breaker close time | open | 9.925 ms |
| Voltage mismatch at close | N/A | 487.682 V |
| Final startup state | S1 | S5 |
| Final current-reference ramp | 0% | 100% |
| Physical AC bound | low-power diagnostic only | pass |
| Independent P/Q agreement | pass | pass |
| Clarke power agreement | pass | pass |

The `0 to 0.2 ms` diagnostic passes the current gate at `337.10 A`, but its
open-breaker millampere-level numerical current makes the low-power `|P| <= S`
assertion ill-conditioned. It is not used as the accepted AC-power case; both
closed-breaker cases satisfy that assertion.

## Reproduction

```matlab
addpath(genpath(pwd));
sync_v003_repaired(true);
run_v003_repaired_case('W2_startup_200us');
run_v003_repaired_case('W2_startup_close_12ms');
run_v003_repaired_case('W2_startup_ramp_35ms');
runtests('tests/test_v003_repaired_w2.m');
```

## Result paths

- `results/repaired_v003/W2_startup_200us/`
- `results/repaired_v003/W2_startup_close_12ms/`
- `results/repaired_v003/W2_startup_ramp_35ms/`

## Open items

- The Specialized Power Systems network still emits two poor-conditioning
  warnings during initialization; accepted continuous traces remain finite.
- The separate MVDC buffer capacitor reports that its requested initial voltage
  is ignored by Specialized Power Systems. No operating point is used to hide
  this behavior.
- W3 must now validate the unique Iabc-to-arm-current mapping and replace the
  legacy per-phase current candidate controller with a joint alpha-beta MPC.
