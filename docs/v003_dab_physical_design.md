# V003 DAB Physical Design Decision

## Model Evidence

The repaired model keeps the existing 24-module ISOP-DAB plant. The following
values come from `get_param` on the `Solid-state Transformer` mask and the first
physical DAB module, not from controller assumptions:

| Quantity | Model value |
| --- | ---: |
| Transformer nominal power per module | 140 kVA |
| Transformer design frequency | 20 kHz |
| Primary / secondary rated voltage | 833 / 800 V |
| External transfer inductance | 2.5 uH |
| Transformer primary leakage | 5.3 uH |
| Transformer secondary leakage | 5.0 uH |
| Turns ratio, primary / secondary | 25 / 24 |
| Magnetizing inductance | 0.50 mH |
| Primary / secondary winding resistance | 5.0 / 4.8 mOhm |
| C1 / C2 | 720 / 720 uF |

The repaired module now enforces the naming contract physically: `C1` is
connected across the DAB primary DC terminals and `C2` is connected across
the parallel LV output terminals. Both remain `720 uF`; this repair changes
the parameter semantics, not the requested capacitance values.

The external `Series RLC Branch` reports `Resistance=1` but is configured as
`BranchType=L`; Specialized Power Systems therefore treats it as a pure
inductor. The earlier controller ledger incorrectly interpreted the dormant
mask value as a physical `1 ohm` series resistance. The repaired ledger uses
only the transformer winding resistances `5.0 mOhm` and `4.8 mOhm`.

The controller and runner therefore use

```text
Lsigma = 2.5 + 5.3 + (25/24)^2*5.0 = 13.225347 uH
fs = 20 kHz
Ts_DAB = Ts_control = 50 us
```

The earlier `1.5 kHz` controller setting was inconsistent with the physical
transformer's `20 kHz` mask parameter and is retained only in forensic files.

## Rated Phase Shift And Current

For SPS operation,

```text
P = A*d*(1-d)
A = Vp*n*Vs/(2*fs*Lsigma)
d = abs(phi)/pi
```

At `Vp=833.33 V`, `Vs=800 V`, and `P=100 kW/module`:

```text
A = 1.3127 MW
d = 0.08305
phi = 0.2609 rad = 14.95 deg
I_leak_peak = Vp*d/(2*fs*Lsigma) = 130.8 A
I_leak_rms  = I_peak*sqrt(1-2*d/3) = 127.1 A
```

The square-wave magnetizing-current estimate is

```text
I_mag_peak = Vp/(4*fs*Lm) = 20.8 A.
```

The 140 kVA transformer gives `168.1 A` rated primary RMS current. The runner
uses a 10% RMS margin (`184.9 A`) and a 20% margin on rated sinusoidal peak
(`285.2 A`) as temporary simulation gates. These are engineering screening
limits, not a semiconductor SOA claim.

With the selected design range `Vpri=0.7..1.3 pu`, `Vlv=792..808 V`, and a
conservative `Lsigma=0.9..1.1 pu`, the 100 kW phase requirement remains below
the implemented `0.30*pi rad` limit. The worst low-voltage/high-inductance
corner is approximately `0.44 rad`.

## Controller Realizability

- All 24 bridges establish their interleaved carriers at `phi=0`.
- `phiNext` may be evaluated once per 50 us control interval.
- Each module copies `phiNext` to `phiActive` only at its own interleaved
  switching-period boundary.
- With the `1 us` production power-system step, the realizable edge-shift quantum is
  `2*pi*fs*Ts = 0.125664 rad`. Candidate phases are integer multiples of this
  quantum; fractional candidates are forbidden because the sampled bridge
  would realize them as a full one-step edge shift.
- The default optimizer changes the aggregate command by at most one module
  edge slot per 50 us update, and each module by at most one level. Its finite
  candidate set is hold, increment one selected module, or decrement one
  selected module. It never rebuilds the complete module assignment from a
  fresh sorting order.
- The FCS cost uses filtered measured primary and secondary bridge power,
  LVdc energy, all 24 Vpri energies, all 24 measured transfer-inductor
  currents, and previous active phase.
- Vpri balancing is a zero-sum power redistribution, so it cannot alter the
  requested total DAB power.

One positive slot transfers approximately `50.4 kW` at the nominal operating
point; two slots transfer approximately `96.6 kW`. Consequently the 24
interleaved modules provide the fine aggregate power resolution even though an
individual bridge cannot realize a small continuous phase angle at the model's
present time step.

The bridge-power observer integrates only strictly increasing simulation
timestamps. Simulink can evaluate the controller more than once at a single
timestamp during network solution; those repeated evaluations update the held
power sample but contribute zero elapsed energy. Treating every repeated call
as another `2 us` interval was measured to overstate cycle power by roughly
two to four times and is prohibited by the W6 regression test.

Each physical DAB module now has a second ideal current measurement between
the transformer secondary terminal and the secondary bridge. The production
interface exposes `IdcSec[1x24]`; secondary power is calculated from the
measured secondary bridge voltage and this current, rather than reusing the
primary transfer-inductor current. Magnetic stored energy includes the
external transfer inductance, both transformer leakage inductances, and the
magnetizing branch.

Primary and secondary DC-terminal current sensors are also placed between
each capacitor terminal and its bridge. The corresponding truth powers are

```text
Ppri_dc = sum(Vpri .* IpriDc)
Psec_dc = Vlv * sum(IsecDc).
```

All 24 output-capacitor branch currents are measured independently. In
`W6_M1_lv_cap_kcl_82ms_r13`, the direct LV-node residual

```text
sum(IsecDc) - ILoad - sum(I_C2)
```

had `6.30e-8 A` RMS and `5.03e-10` relative RMS error. This proves the LV
parallel net and DC-current sensor signs at solver precision. The same run
also exposed an invalid two-Multimeter arrangement: both output vectors were
identical, so its excitation-current channel is rejected.

`W6_M2_no_load_260ms` then exposed a second measurement-semantic defect. The
SPS Multimeter `sel` values index the global `mesurexmeter` list, not the list
of transformer blocks. The first 24 available entries are C2 branch currents;
each transformer then contributes three entries in `Iexc/Imag/Flux` order.
Production therefore uses one 48-channel Multimeter, explicitly selects
`Iexc` by `25+3*(lexicalIndex-1)`, selects C2 current by `lexicalIndex`, and
feeds a fixed `24+24` Demux. The internal available-measurement width is 96;
the 48-element selection vector determines the external output width. Both
groups are reordered to numeric module order.

The corrected `W6_M1_multimeter_semantics_82ms_r14` run confirms the runtime
semantics rather than only the saved selection table:

```text
LV KCL residual RMS          6.30e-8 A
LV KCL relative RMS          5.03e-10
Iexc RMS mean / maximum      18.62 / 25.03 A
model-to-primary NRMSE       3.16%
primary-secondary residual   10.49% (FAIL)
```

Thus the LV node, direct DC-current sensors, and model-to-primary power path
are validated, while primary-to-secondary loss/energy closure remains open.
The 82 ms case contains only 1.8 ms after DAB power enable and cannot certify
steady loss closure. It is retained as a measurement-semantic regression,
not as a W6 acceptance result.

The transformer mask is set to SI units. Its detailed SPS netlist resolves
the values as `R1=0.005 ohm`, `L1=0.0053 mH`, `R2=0.0048 ohm`,
`L2=0.0050 mH`, and `Lm=0.5 mH`; the dialog's legacy `(pu)` prompt therefore
does not imply that the supplied SI values were interpreted as per-unit.

## Voltage-Aware Candidate Repair

The first `W6_M3_0p3MW_320ms` run exposed a deterministic interleaving bias.
Modules 13 and 14 remained at `phi=0` throughout the final 20 ms, rose to
approximately `1235 V`, and carried approximately `396 A` peak leakage
current from the primary/secondary voltage mismatch alone. The old candidate
cost sampled instantaneous current at one global control tick and then added
one edge-current increment. Because every interleaved module is observed at a
fixed carrier phase, that cost permanently disadvantaged particular modules.

The repaired candidate uses the phase-invariant SPS extrema

```text
DeltaI_half = [Vp*pi + n*Vs*(2*delta-pi)]/(2*pi*fs*Lsigma)
i0          = -DeltaI_half/2
i_delta     = i0 + (Vp+n*Vs)*delta/(2*pi*fs*Lsigma)
Ipk         = max(abs(i0),abs(i_delta),edge-step floor)
```

and evaluates every module against the same primary/secondary current limits.
It also replaces the incorrect equal-input-power assumption with the actual
series-path relation

```text
Iseries_pred = Pdab_pred/sum(Vpri)
Pin_j_pred   = Vpri_j*Iseries_pred
Wpri_j_next  = Wpri_j + Ts*(Pin_j_pred-Pdab_j_pred).
```

In `W6_M1_voltage_aware_100ms_r15`, this reduced `Vpri` from the failed
`637..1245 V` range to `804..843 V`, module-mean standard deviation to
`6.58 V`, primary peak current from `395.8 A` to `262.1 A`, and secondary
peak current to `260.6 A`. LVdc remained within `797.97..803.38 V`. This is
a successful short physical regression; the loaded power/loss closure still
requires the subsequent 0.3 MW continuous case.

The same strictly-increasing-time rule is used by the LVdc, MMC-power, and AC
truth filters. A module-level current-transition cost estimates the one-edge
current excursion

```text
Delta I = (abs(Vpri)+abs(n*Vlv))*V003_PowerStep_s/Lsigma,
```

which is approximately `126 A` at the production `1 us` step. Candidates predicted to
exceed the temporary `285 A` module peak gate are strongly rejected. This
prevents a new phase slot from being assigned to a module that already has a
large positive leakage-current offset.

## Discretization And Numerical-Loss Repair

The original repaired model used a `2 us` powergui step at `20 kHz`, only 25
electrical samples per switching period. A controlled solver-only diagnostic
proved that the remaining DAB power discrepancy was mostly numerical:

| Case | Solver / step | Model-primary NRMSE | Primary-secondary residual | Raw arm peak |
| --- | --- | ---: | ---: | ---: |
| `W6_M3_0p3MW_numerical_120ms_r4` | TBE / 2 us | 6.93% raw, 3.47% with 200 us causal observer | 9.61% raw, 0.660% after module-event TBE accounting | 547.2 A |
| `W6_M1_tustin_100ms_r16` | Tustin / 2 us | 3.50% | 2.73% | 4.82 kA at 4 us (reject) |
| `W6_M3_0p3MW_1us_120ms_r5` | TBE / 1 us | 4.05% raw, 2.21% observed | 4.58% raw, 0.261% corrected | 302.3 A |

These are discretization diagnostics, not substitutes for the formal W6
continuous operating case. In particular, the `1 us` case passes every DAB
sub-gate but its compressed 120 ms trajectory does not provide the settled AC
and MMC-energy window required for an overall W6 pass. The formal gate is run
separately from `t=0` with the normal precharge and load timing.

Pure Tustin is not accepted for the full converter because the present ideal
switch network has no finite RC commutation snubbers and produces a common
six-arm numerical initialization impulse. The production model therefore
keeps TBE and reduces the step to `1 us`. This halves the realizable DAB phase
quantum from `0.251327 rad` to `0.125664 rad` and the nominal one-edge current
increment from about `252 A` to `126 A`.

For auditability, the runner reports the Backward-Euler discrete energy loss
at each module switching event,

```text
E_num,j = 0.5*L*(Delta i_j)^2.
```

The `2 us` loaded case produced `32.67 kW` by this module-event calculation,
against a measured unexplained mean of `31.54 kW`. The all-network event
estimate (`59.61 kW`) is retained as a rejected upper bound because it counts
unchanged modules whenever any other interleaved module commutates. Both raw
and corrected residuals remain in the result files; numerical loss is never
reported as a physical transformer or semiconductor loss.

A causal observer-horizon scan gave model-primary NRMSE of `6.93%, 5.38%,
4.43%, 3.47%` for `50, 100, 150, 200 us`. Production uses `200 us` to cover
phase latching, one-cycle power measurement, and finite transfer-current
settling while remaining much faster than the LVdc energy dynamics.

## Formal W6 Continuous Acceptance

`W6_M3_0p3MW_320ms_1us_r6` ran continuously from `t=0` to `0.32 s` with
normal precharge, DAB enable, and a `0.3 MW` load ramp beginning at `0.22 s`.
It completed in `14611.98 s` and passed the AC truth, current balance, MMC
energy, full power ledger, and every DAB control gate.

| Metric | Result |
| --- | ---: |
| LVdc mean / min / max / peak-to-peak | `799.870 / 798.620 / 801.041 / 2.421 V` |
| Raw six-arm current peak | `300.712 A at 0.269786 s` |
| Phase-current RMS A / B / C | `24.570 / 24.572 / 24.569 A` |
| Phase RMS mismatch / negative sequence | `0.01094% / 0.00759%` |
| FBSM energy slope | `+4.972 kW` |
| FBSM capacitor min / max | `1074.441 / 1089.486 V` |
| Vpri mean / min / max | `834.869 / 795.884 / 869.287 V` |
| Vpri time-mean std / module-mean std | `14.467 / 2.431 V` |
| DAB primary / secondary measured power | `312.688 / 297.787 kW` |
| DAB model-primary raw / observed NRMSE | `3.998% / 2.153%` |
| Primary-secondary raw / corrected residual | `4.565% / 0.2745%` |
| Raw primary / secondary DAB current peak | `160.307 / 143.784 A` |
| phi absolute max / saturation ratio | `0.125664 rad / 0%` |

The compact evidence is stored in
`results/repaired_v003/W6_M3_0p3MW_320ms_1us_r6/`; the full MAT and dense
waveform CSV files remain local generated artifacts.

MathWorks documents that TBE combines Tustin and Backward Euler, and notes
that accurate non-interpolated PWM simulation commonly needs substantially
more samples per switching period than the original configuration:
<https://www.mathworks.com/help/sps/powersys/ref/powergui.html>.

## Hardware Evidence Boundary

The SPS Linear Transformer has no core geometry, turns count, saturation,
device `Coss`, dead time, or thermal model. Consequently this repository can
verify electrical power, current, voltage, and loss closure, but it cannot yet
claim a hardware `Bmax`, ZVS range, switching loss, or junction-temperature
margin. For a chosen flux limit, the missing magnetics requirement is

```text
Np*Ae >= Vp/(4*fs*Bmax).
```

For example, `Bmax=0.20 T` requires `Np*Ae >= 0.0521 m^2-turn`. A hardware
design review must supply the core and device data before those claims are
closed.
