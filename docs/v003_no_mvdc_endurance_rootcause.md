# V003 no-MVDC endurance root-cause repair

## Scope

This repair keeps the dedicated 4 mF MVDC capacitor removed and keeps
`C0 = 1.8 mF/module`, `C1 = 720 uF/module`, and
`C2 = 720 uF/module`. It does not change an MPC weight or any capacitor.

The completed E26 run is a continuous `0 -> 0.12 s` no-load endurance case
with the DAB carrier enabled at 80 ms. It uses the queued-gate compensation
from E25, but predates the two control-model repairs documented below.

## E26 completion and evidence

- Runtime: 433.4466 s.
- Raw six-arm peak including startup: 130.155 A at 0.206 ms.
- Post-startup raw six-arm peak, 50--120 ms: 9.932 A.
- FBSM voltage, 50--120 ms: 1094.24--1097.10 V.
- LVdc, 100--120 ms: 798.873--800.562 V, 1.689 V peak-to-peak.
- Phase-energy spread maximum, 50--120 ms: 20.844 J.
- Upper/lower-energy error maximum, 50--120 ms: 27.470 J.
- Maximum within-arm module-voltage standard deviation, 50--120 ms:
  0.207 V.
- Candidate current and energy violations: zero; maximum gate Hamming
  distance: one.

The arm allocation repair is therefore retained over the longer interval.
The total-energy path is not yet acceptable:

- FBSM energy change, 50--120 ms: -556.42 J.
- FBSM energy slope, 100--120 ms: -10.97 kW.
- MMC buffer energy error at 120 ms: -758.26 J.
- MMC AC active-power command, 100--120 ms: 0 W.
- Measured DAB/physical-loss demand is approximately 8--11 kW.
- Common circulating-current reference, 100--120 ms: 3.091 A mean.
- Causal 1 ms circulating-current state, 100--120 ms: -0.140 A mean.
- Reference tracking RMS, 100--120 ms: 3.288 A.

The runner's `pass = 0` is only the no-load PF assertion. The values above
show a separate real defect: all six FBSM arms remain balanced but jointly
lose energy.

## Root cause 1: omitted C1 terminal offset

The production arm references are

```text
vU = Vhalf - vAc + vCirc
vL = Vhalf + vAc + vCirc
```

so the physical common-current model is

```text
(Lself - M) diCirc/dt = 0.5 (Vdc - 2 Vhalf) - vCirc - R iCirc.
```

The old circulating-current MPC used only

```text
(Lself - M) diCirc/dt = -vCirc - R iCirc.
```

That equation silently assumed that a stiff removed capacitor held
`Vdc = 2 Vhalf`. E26 has `Vdc = 19.713 kV` in the final window while
`2 Vhalf = 20 kV`, so the omitted common-mode term is approximately
`-143.5 V`. The final arm-insertion FCS had to reject the invalid command to
keep raw current safe, which explains why its current stayed near zero while
the supervisory reference rose above 3 A.

Repair: `v003_joint_circulating_voltage_candidate_core` now includes the
measured C1 stack voltage in every robust candidate prediction. This is a C1
terminal equation, not feedback from a dedicated MVDC capacitor.

## Root cause 2: artificial MMC power dead zone

The MMC energy supervisor used a minimum lattice step of 25 kW and normalized
movement by only `8*dP = 200 kW`. A first 25 kW action therefore incurred

```text
0.05 * (25 kW / 200 kW)^2 = 7.8125e-4
```

of cost. With a 5 ms horizon and 25 kJ energy normalization, this penalty is
not overcome until the buffer error is approximately 2.02 kJ. If held mainly
in the 132 FBSM capacitors, that corresponds to roughly 7.7 V of common
capacitor-voltage error. Consequently an 8--11 kW physical loss demand was
cheaper than the smallest executable candidate and the controller held 0 W.

Repair: `v003_mmc_energy_candidate_core` adds measured disturbance-balance,
energy-closure, and midpoint candidates. Movement is normalized by the
physical power range, while the 25 kW value remains only the lattice
resolution. No PI or manually injected feedforward is introduced.

## Removed-capacitor dependency audit

`audit_v003_no_mvdc_controller(false)` passed after checking the production
controller, task manager, both new candidate cores, init, plant configuration,
and metric runner:

- Dedicated `MVDC_Buffer_Capacitor` blocks: 0.
- Retired Stateflow parameters: 0.
- Active hits for `FF_MvdcBufferCap`, `Cmvdc`, `wMvdc`, `dEMvdc`,
  `VdcRefTask`, and `pGridVdcCtrl`: 0.
- Controller source/chart body SHA-256:
  `9e02bde0ae98289fc1a3f97cfe1f2f3e8881cbf94a56424b9f2b760d38009083`.

`vdcCapEst` remains only as DBG(16), calculated from the real FBSM arm
capacitors. It is not read by any control law. `vdcEst = sum(Vpri)` is the
measured physical C1 series-terminal voltage and must remain in the plant and
control equations.

## Dynamic verification

E27 repeats the exact E26 continuous `0 -> 0.12 s` plant, load, C2, and
no-preview configuration. The only controller difference is the two
structural repairs above.

| Metric, common 100--120 ms window | E26 before | E27 after |
| --- | ---: | ---: |
| Raw arm peak, complete 0--120 ms | 130.155 A | 130.155 A |
| Raw arm peak, 50--120 ms | 9.932 A | 12.888 A |
| FBSM energy slope | -10,971 W | -49.1 W |
| Whole physical buffer energy slope | -11,366 W | -2.16 W |
| FBSM voltage range | 1094.24--1096.13 V | 1096.50--1098.31 V |
| True grid active power | 121 W | 11,814 W |
| Common-current tracking RMS | 3.288 A | 0.569 A |
| C1 stack voltage peak-to-peak | 19.284 V | 8.477 V |
| LVdc peak-to-peak | 1.689 V | 1.662 V |
| Hard constraints | pass | pass |

The FBSM slope magnitude improves by 99.55%, total-buffer drift is reduced
to 2.16 W, and common-current tracking error improves by 82.69%. The
post-startup raw-arm peak rises by 2.96 A but remains only 1.07% of the
1.2 kA gate; the complete startup peak is unchanged. E27 therefore closes
the no-load, no-MVDC energy-path gate.

The formal runner still returns `pass = 0` because its no-load PF assertion
requires a loaded operating point. E27 independently passes AC power bounds,
P/Q block and Clarke agreement, current balance, startup current, MMC energy
stability, DAB control, all task hard constraints, and the whole-SST power
ledger.

## Verification

- MATLAB `checkcode`: pass for both new candidate cores, the E26 endurance
  analysis, and the new unit test.
- Related pure unit tests: 49/49 pass.
- Simulink model update/compile after controller synchronization: pass.
- Embedded controller body equals the production source body: pass.
- E27 continuous dynamic no-load validation: pass on physical gates.

The next allowed dynamic action is one 0.3 MW small-load gate under the same
controller and `C2 = 720 uF/module`. No LVdc capacitance reduction or preview
tuning is allowed until that loaded physical-power gate passes.

## Result paths

- `results/repaired_v003/E26_no_mvdc_delay_comp_no_load_0p12s/`
- `results/repaired_v003/E27_no_mvdc_energy_path_repair_no_load_0p12s/`
- `results/repaired_v003/no_mvdc_endurance_audit/E26_endurance_summary.csv`
- `results/repaired_v003/no_mvdc_endurance_audit/E27_endurance_summary.csv`
- `results/repaired_v003/no_mvdc_endurance_audit/E26_endurance_audit.png`
- `results/repaired_v003/no_mvdc_energy_path_repair_comparison/`
- `results/repaired_v003/no_mvdc_controller_audit/`
