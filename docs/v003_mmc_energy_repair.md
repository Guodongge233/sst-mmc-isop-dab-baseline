# V003 MMC Energy And Circulating-Current Repair

## Production Structure

The old voltage-error phase-balancing reference and 100 Hz PR path were
removed. The repaired hierarchy is:

```text
physical total-energy FCS-MPC -> grid active-power reference
measured DAB primary power / Vmvdc -> common DC iZ feedforward
FBSM total-energy candidate -> bounded common iZ correction
zero-sum phase energies -> phase iZ corrections
upper/lower predicted arm energies -> arm-pair candidate cost
joint predictive iZ voltage -> vCircA/B/C
```

The supervisor uses the measured balance
`W(k+1)=W(k)+Ts*(Pgrid-Pdab-primary-Ploss)` over a five-step, 5 ms horizon.
The legacy 37 ms lag, 0.72 path gain, and `0.80*energyDelta` allocation are not
used.

## Repair Loop Evidence

| Iteration | Main finding |
| --- | --- |
| initial W4 | 177 A raw common ripple; FBSM -15.6 kW; no loss replacement |
| r1 | 2 us loss derivative rectified switching noise; B-phase iZ unstable |
| r2 | startup/current/energy recovered; raw ripple isolated at 71.4 kHz |
| r3/r4 | aliased inductance estimates rejected by 2 us raw-current evidence |
| r5 | bounded common-energy action and causal loss observer accepted |

## Accepted M0 Metrics

Result: `results/repaired_v003/W5_M0_dab_load_off_50ms_r5/`

| Metric | Value |
| --- | ---: |
| Raw six-arm peak, including startup | 546.71 A |
| Phase RMS mismatch | 0.175% |
| Negative-sequence ratio | 0.101% |
| FBSM energy slope | +14.05 kW |
| Phase energy spread | 72.28 J |
| Maximum upper/lower energy difference | 115.35 J |
| FBSM voltage range | 1088.1 to 1095.5 V |
| Raw common-current RMS maximum | 177.44 A |
| 50 us control-band common-current RMS maximum | 14.95 A |
| AC truth / power ledger / energy gate | PASS / PASS / PASS |

The raw 177 A value is not discarded: it is reported with the raw arm peak and
loss ledger. Its dominant component is the 71.4 kHz NLM voltage-quantization
ripple. The 50 us value is separately reported only to assess the DC and
low-frequency circulating-current controller.
