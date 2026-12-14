# V003 Physical Power And Energy Ledger

## Measurement Contract

The repaired controller no longer labels `sum(VdcL.*IdcL)` as transferred
DAB power. The production fallback permitted by the taskbook uses measured
bridge gates, `Vpri`, `Vdc`, and `IdcL`:

```text
P_dab_primary   = sum((g1-g2) * Vpri * IdcL)
P_dab_secondary = sum(n * (g3-g4) * Vlv * IdcL)
```

`sum(VdcL.*IdcL)` is retained only as transfer-branch terminal power. The
physical 1 ohm branch resistance is separated from the inductor stored-energy
derivative.

The MMC DC terminal truth is formed from the measured six arm currents:

```text
I_mmc_dc = -0.5 * sum(iAP,iAL,iBP,iBL,iCP,iCL)
P_mmc_dc = sum(Vpri) * I_mmc_dc
```

The sign follows the audited arm-current directions and is checked against the
full energy balance. Positive `P_mmc_dc` means power delivered by the MMC to
the MVDC side.

## Stored Energy

DBG channels 212:245 record six arm energies, phase energies, upper/lower
differences, total FBSM energy, MVDC buffer energy, Vpri energy, LV energy,
arm-inductor energy, DAB-inductor energy, and their total. The runner averages
physical power over complete 1.5 kHz DAB periods before differentiating stored
energy.

## Accepted M0 Ledger

Result: `results/repaired_v003/W5_M0_dab_load_off_50ms_r5/`

| Metric | Value |
| --- | ---: |
| Raw whole-SST residual mean | 108.39 kW |
| Identified physical loss mean | 107.80 kW |
| Compensated whole-SST residual RMS | 22.37 kW |
| Compensated whole-SST residual mean | 0.60 kW |
| AC/MMC residual RMS / mean | 66.80 / -2.18 kW |
| MVDC/DAB residual RMS / mean | 59.26 / 2.47 kW |
| Ledger gate | PASS |

The loss estimate is updated from a causal 1 ms energy difference and held
between updates. It is not computed from the same instantaneous residual used
for acceptance; both raw and compensated residuals remain in the CSV.
