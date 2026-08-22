# Four-cell solver convergence diagnostic

## Scope

This asset is an isolated open-loop physical-reference diagnostic. It does
not modify or promote S6, E5, E6, or E7 control code. It replays the approved
E6 four-cell command at source time `0.498900 s`, including the module-14
transition from held `(phi level 3, delta level 2)` to selected
`(phi level 3, delta level 0)` and the following complete 50 us cycle.

The diagnostic is deliberately not a controller candidate. Its only purpose
is to determine how the measured `285.673881553207 A` E6 peak changes as the
same switched circuit is solved with progressively finer electrical steps
and a continuous stiff reference.

## Isolation and initialization

- Parent plant: `models/ISOP_DAB_4cell_v003_e6_tbe_switched.slx`
- Diagnostic plant: `models/ISOP_DAB_4cell_v003_solver_conv_openloop.slx`
- Fixed replay controller:
  `controllers/ISOP_DAB_Controller_v003_solver_openloop_4cell.m`
- Compact fixture:
  `tests/fixtures/v003_4cell_solver_convergence_fixture.mat`
- Human-readable fixture identity:
  `tests/fixtures/v003_4cell_solver_convergence_fixture.json`

Each solver starts independently. The runner closes and reloads the model,
disables `LoadInitialState`, `SaveFinalState`, and Fast Restart, and never
passes a SimState between configurations. Four C1 voltages, common LVdc,
the four external leakage-inductor currents, held waveform, and carrier
offsets come from the same E6 source snapshot at `0.480000 s`.

The fixture also contains the full-precision E6 target prestate at source
`0.498900 s`:

```text
Vlv  = 800.269887357309 V
Vpri = [819.814443333987, 847.842764473370,
        876.766843709564, 822.655938675124] V
IdcL = [122.275287844012, 115.712700555781,
         16.496069033792, -139.119811410446] A
Isec = [139.848853206802, 127.531435445898,
          2.873153228737, -154.228986882413] A
```

At that state, `Wc1=1021.10974791651 J`,
`Wlv=666.049168315315 J`, `Wmag=0.451181510556 J`, and
`Wstored=1687.61009774238 J`. The fixture stores the corresponding values
at the explicit start state as well.

The Linear Transformer block exposes no public winding-current or flux
initial-condition parameter. The diagnostic therefore does not inject an
unknown powergui state. All configurations use the same block-declared zero
transformer state and replay 18.9 ms (378 switching periods) before the
target decision. The runner treats C1, LVdc, and external IdcL as explicitly
assigned states. It records, but does not pretend to assign, the initial Isec
and derived magnetizing current.

Fairness has three simultaneous requirements: each solver's actual first
sample must reproduce the explicitly assigned C1, LVdc, and IdcL states;
each solver's target-decision prestate must reproduce the original E6
snapshot above; and all four target prestates must agree with one another.
If an SPS block ignores an assigned `InitialVoltage` or `InitialCurrent`,
the mismatch is detected from the first logged physical sample and the
diagnostic is invalid.

## Gate timing

The open-loop MATLAB Function block has `SystemSampleTime = 1e-6`. Commands
are updated at the common 50 us FCS instant and latched at each module's own
carrier boundary. The electrical solver may use 1, 0.5, 0.25, or 0.05 us
steps, but the controller output is held between integer 1 us instants.
Changing solver resolution therefore cannot move a gate edge.

## Fixed matrix

| ID | powergui | Electrical step | Simulink solver | Gate step |
|---|---|---:|---|---:|
| `tbe_1us` | Discrete TBE | 1 us | FixedStepDiscrete | 1 us |
| `tbe_0p5us` | Discrete TBE | 0.5 us | FixedStepDiscrete | 1 us |
| `tbe_0p25us` | Discrete TBE | 0.25 us | FixedStepDiscrete | 1 us |
| `continuous_ode23tb` | Continuous | max 0.05 us | ode23tb | 1 us |

The continuous maximum step is one twentieth of a gate quantum. This is
small enough to resolve both sides of a switch event while keeping the
19.01 ms four-cell run bounded. The nominal minimum step count is
approximately
19,010 + 38,020 + 76,040 + 380,200 = 513,270 electrical steps. Based on the
approved E6 four-cell runtime (11.36 s for 201 ms at 1 us), the discrete
cases should complete in seconds and the continuous case should remain a
short, minute-scale diagnostic rather than an SST-scale run.

The plan's memory field is a raw logged-payload estimate based on sample
count, 23 doubles per sample, and no container overhead. It is not a memory
upper bound.

## Fairness and outputs

The target-state tolerances are derived from the local coupled-state E6
peak sensitivity, not from percentages of rated current or voltage. For
`z=[IdcL,Isec,Vpri,Vlv]`, central differences of the approved target action
give `s=d(Ipk)/dz`. One quarter of the only available primary-current
margin (`285.673881553207-285.219541991212=0.454339561995 A`) is allocated
to target-state uncertainty, equally by peak contribution:

```text
tol_i = 0.25 * 0.454339561995 / (4 * abs(s_i))
Ustate = sum(abs(s_i) * abs(delta z_i))
```

Initial-state identity uses only floating-point serialization resolution
(`256*eps(scale)`). These are diagnostic validity tolerances, not new
controller constraints.

The physical peak interval includes target-state mismatch, target-time
interpolation, native-versus-common-grid sampling, and refined-solver
spread:

```text
Utotal = Ustate + Uinterp + Usampling + Usolver
Iphysical = 0.5*(Icontinuous+I0.25us) +/- Utotal
```

If `Utotal` cannot resolve the `0.454339561995 A` margin, the result is
`INDETERMINATE`; the runner does not force a physical pass/fail conclusion.

For every configuration the runner writes only a compact native-step window
from 10 us before the target decision, across the 23 us decision-to-latch
prefix, through one full candidate cycle plus 10 us, and an aligned 1 us
window. The summary contains:

- per-module native and common-grid IdcL/Isec peaks and times;
- global peak value, time, and module index;
- fixed module 3 (source module 14) peaks used for Richardson comparison;
- all four IdcL, Isec, and Vpri waveforms plus LVdc;
- C1, LVdc, and magnetic stored energy;
- primary input, secondary output, copper energy, and magnetic closure;
- raw adjacent-sample edge deltas with left/right times and each native
  `dt`, plus a separately defined common-1us increment;
- errors relative to the continuous reference;
- 1 to 0.5 to 0.25 us differences and Richardson order when monotonic;
- a runtime-computed `BELOW_LIMIT`, `ABOVE_LIMIT`, or `INDETERMINATE`
  assessment with its explicit uncertainty budget.

Raw timestamp duplicates are retained in the native window. A separate
right-continuous copy is made only for interpolation onto the common 1 us
grid. When Simulink supplies two states at one edge timestamp, both are used
for `adjacent_sample_delta`; when it supplies only one, the report marks that
limitation and compares only consistently defined adjacent samples.

No native full-run trace, MAT checkpoint, or SimState is written.

## Tester command

Run the complete fixed matrix with one command:

```matlab
cd('C:\Users\Curx\Documents\DataCenter SST\sst-v003');
addpath(genpath(pwd));
run_v003_4cell_solver_convergence
```

The runner is fail-fast. A configuration error creates a small status JSON
identifying the failed solver and stops the remaining sequence. This build
stage contains no switching result and makes no convergence conclusion.
