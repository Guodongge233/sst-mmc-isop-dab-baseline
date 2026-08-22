# Four-cell solver convergence diagnostic

## Scope

This is an isolated open-loop physical-reference diagnostic. It does not
modify or promote S6, E5, E6, or E7 control code and does not change the
four-cell plant or solver matrix. It replays the approved E6 action at source
time `0.498900 s`: source module 14 (bench module 3) moves from held
`(phi=3, delta=2)` to selected `(phi=3, delta=0)` at its own carrier latch.

The previous attempt `D9_E6_0p498900_solver_convergence` remains in the local
results tree as invalid evidence. Its per-block initial values were not a
complete SPS centralized-network initialization: discrete runs began with
large C1/current errors and the continuous run began with LVdc at zero. Those
results must not be used for a solver-convergence conclusion.

The corrected attempt has the distinct default ID
`D10_E6_central_x0_0p498900_solver_convergence`.

## Authoritative SPS initialization API

R2024b local sources establish the supported path:

- `D:\Matlab2024b\toolbox\physmod\powersys\powersys\power_initstates.m`
  lines 26-34 call `power_analyze(model,'detailed')`, return the ordered
  independent state names and `x0`, and report the powergui `x0status`.
- The R2024b `powerStates.mlapp` source behind **Initial States Setting** sets
  accessible RLC states with `Setx0='on'` plus `InitialVoltage`, stores
  non-RLC named states in `powergui.UserData.BlockInitialState`, sets
  `x0status='blocks'`, and writes the updated UserData back to powergui.

The diagnostic follows that exact split. Because SPS chooses a different
independent representative for the common parallel LVdc capacitor in
continuous mode, it assigns the same physical Vlv to all four physically
parallel Branch1 capacitor masks. SPS ignores the three redundant values and
retains the value on the representative selected by that topology. The
readback is then mapped by exact state name; it does not assume DAB1 is always
the independent representative. It does not pass a SimState, reuse a
solver's hidden history, edit the SPS S-function, or inject an anonymous
numeric state vector. `v003_apply_powergui_central_initial_state` finishes by
calling `power_initstates`; state names and all 17 values must read back with
maximum error no greater than `1e-12` before a run can start.

## Seventeen-state map

`power_analyze(...,'detailed')` reports 17 independent and seven dependent
states. The B14 compact trace contains Vlv, four Vpri, four IdcL, and four
Isec signals. It has no separate Imag column, but the transformer KCL identity
uniquely reconstructs it with `n=833/800`:

```text
ImagDab = IdcL - Isec/n
```

The compiled output matrix independently confirms the signs: each primary
`Current Measurement` row is `+Il_winding_1`, while each
`Secondary Current Measurement` row is `-Il_winding_2`.

The table below is the discrete-TBE order stored in the compact fixture.
Continuous powergui contains the same physical state set but orders the four
transformer triples first, then Vpri(1:4), and uses
`Uc_.../DAB4/Series RLC Branch1` as state 17 for common LVdc. The initializer
maps by exact state name, not by index.

| x | SPS independent state | Unit | Physical value | Injection |
|---:|---|---|---|---|
| 1 | `Uc_ISOP_DAB_4/DAB1/Series RLC Branch1` | V | common LVdc | RLC `Setx0/InitialVoltage` |
| 2 | `Uc_ISOP_DAB_4/DAB1/Series RLC Branch2` | V | Vpri(1) | RLC `Setx0/InitialVoltage` |
| 3 | `Uc_ISOP_DAB_4/DAB2/Series RLC Branch2` | V | Vpri(2) | RLC `Setx0/InitialVoltage` |
| 4 | `Uc_ISOP_DAB_4/DAB3/Series RLC Branch2` | V | Vpri(3) | RLC `Setx0/InitialVoltage` |
| 5 | `Uc_ISOP_DAB_4/DAB4/Series RLC Branch2` | V | Vpri(4) | RLC `Setx0/InitialVoltage` |
| 6 | `Il_winding_1: ISOP_DAB_4/DAB1/Linear Transformer` | A | IdcL(1) | named powergui state |
| 7 | `Il_winding_2: ISOP_DAB_4/DAB1/Linear Transformer` | A | -Isec(1) | named powergui state |
| 8 | `Il_Lm: ISOP_DAB_4/DAB1/Linear Transformer` | A | IdcL(1)-Isec(1)/n | named powergui state |
| 9 | `Il_winding_1: ISOP_DAB_4/DAB2/Linear Transformer` | A | IdcL(2) | named powergui state |
| 10 | `Il_winding_2: ISOP_DAB_4/DAB2/Linear Transformer` | A | -Isec(2) | named powergui state |
| 11 | `Il_Lm: ISOP_DAB_4/DAB2/Linear Transformer` | A | IdcL(2)-Isec(2)/n | named powergui state |
| 12 | `Il_winding_1: ISOP_DAB_4/DAB3/Linear Transformer` | A | IdcL(3) | named powergui state |
| 13 | `Il_winding_2: ISOP_DAB_4/DAB3/Linear Transformer` | A | -Isec(3) | named powergui state |
| 14 | `Il_Lm: ISOP_DAB_4/DAB3/Linear Transformer` | A | IdcL(3)-Isec(3)/n | named powergui state |
| 15 | `Il_winding_1: ISOP_DAB_4/DAB4/Linear Transformer` | A | IdcL(4) | named powergui state |
| 16 | `Il_winding_2: ISOP_DAB_4/DAB4/Linear Transformer` | A | -Isec(4) | named powergui state |
| 17 | `Il_Lm: ISOP_DAB_4/DAB4/Linear Transformer` | A | IdcL(4)-Isec(4)/n | named powergui state |

The seven dependent states are the other three parallel LVdc capacitor
voltages and the four external IdcL branch currents. SPS reconstructs them
algebraically from the independent vector; they are not separate initial
conditions.

## Short physical initialization

All four solvers now start from the same B14 source sample at `0.498800 s`,
exactly two 50 us switching periods before the target decision:

```text
Vlv  = 799.640851032172 V
Vpri = [820.315363619167, 848.392977023942,
        878.904405049227, 823.182816740596] V
IdcL = [120.796273955024, 114.919867374964,
        -21.741826317367, -140.039091850241] A
Isec = [138.304657399650, 126.707456769118,
        -39.910957494725, -155.190508855957] A
Imag = [-12.029327389178, -6.767966256842,
         16.588024818023, 9.003413653679] A
```

At this state, `Wc1=1023.40470320824 J`,
`Wlv=665.002510265035 J`, `Wmag=0.475573051344 J`, and
`Wstored=1688.88278652462 J`.

The target-prestate fixture at `0.498900 s` remains unchanged:

```text
Vlv  = 800.269887357309 V
Vpri = [819.814443333987, 847.842764473370,
        876.766843709564, 822.655938675124] V
IdcL = [122.275287844012, 115.712700555781,
         16.496069033792, -139.119811410446] A
Isec = [139.848853206802, 127.531435445898,
          2.873153228737, -154.228986882413] A
```

Its energies are `Wc1=1021.10974791651 J`,
`Wlv=666.049168315315 J`, `Wmag=0.451181510556 J`, and
`Wstored=1687.61009774238 J`.

Two complete periods are long enough for each solver to establish its own
companion history after receiving the same physical state, while avoiding
the 18.9 ms trajectory divergence that invalidated D9. The duration is fixed
by switching-period semantics, not adjusted against the target peak. Every
solver is loaded cold, receives the same named physical vector, and never
reuses another solver's SimState or powergui history.

Fairness still requires all three conditions:

1. The actual first sample reproduces Vlv, all Vpri, IdcL, Isec, and Imag.
2. The decision-prestate reproduces the original B14 target snapshot.
3. The four solver decision-prestates agree with one another.

Failure of any condition marks the diagnostic invalid; solver agreement alone
cannot substitute for agreement with the physical event fixture.

## Gate timing and solver matrix

The open-loop controller executes on a fixed 1 us grid. Solver substeps do not
move gate edges. Commands update at the common 50 us FCS instant and each
module latches at its own carrier boundary.

| ID | powergui | Electrical step | Simulink solver | Gate step |
|---|---|---:|---|---:|
| `tbe_1us` | Discrete TBE | 1 us | FixedStepDiscrete | 1 us |
| `tbe_0p5us` | Discrete TBE | 0.5 us | FixedStepDiscrete | 1 us |
| `tbe_0p25us` | Discrete TBE | 0.25 us | FixedStepDiscrete | 1 us |
| `continuous_ode23tb` | Continuous | max 0.05 us | ode23tb | 1 us |

The corrected run spans only `210 us`. Nominal minimum step counts are 210,
420, 840, and 4200, respectively, for 5670 total steps. The raw logged-payload
estimate is about 1 MiB before container overhead. These are planning values,
not termination gates or memory upper bounds.

## Error budget and outputs

The only primary-current margin remains
`285.673881553207-285.219541991212=0.454339561995 A`. Target-state
sensitivity, sampling/interpolation uncertainty, and refined-solver spread
all remain in the explicit uncertainty budget. The threshold is not relaxed:
if the total uncertainty cannot resolve 0.454340 A, the result is
`INDETERMINATE`.

The runner preserves native event samples and also reports a common 1 us grid,
per-module and global peaks, fixed bench-module-3 convergence, Vpri/LVdc and
stored energy, power closure, edge-adjacent increments, Richardson behavior,
and the complete t0/target/cross-solver fairness audit. It writes no full native
trace, MAT checkpoint, or SimState.

## Build and tester command

The build stage may call `power_initstates`, `power_analyze`, unit tests,
`checkcode`, and four `SimulationCommand='update'` compiles. It does not call
`sim` and contains no switching result.

After reviewer approval, the tester runs the fixed matrix once:

```matlab
cd('C:\Users\Curx\Documents\DataCenter SST\sst-v003');
addpath(genpath(pwd));
run_v003_4cell_solver_convergence
```

The distinct D10 output directory preserves D9 as failed initialization
evidence instead of overwriting it.
