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

The Linear Transformer block exposes no public winding-current or flux
initial-condition parameter. The diagnostic therefore does not inject an
unknown powergui state. All configurations use the same block-declared zero
transformer state and replay 18.9 ms (378 switching periods) before the
target decision. The runner treats C1, LVdc, and external IdcL as explicitly
assigned states. It records, but does not pretend to assign, the initial Isec
and derived magnetizing current. All four trajectories must agree in IdcL,
Isec, Vpri, and LVdc immediately before the target action; otherwise the
runner labels the comparison invalid and suppresses the physical-band
conclusion.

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
19.01 ms four-cell run bounded. The static upper bound is approximately
19,010 + 38,020 + 76,040 + 380,200 = 513,270 electrical steps. Based on the
approved E6 four-cell runtime (11.36 s for 201 ms at 1 us), the discrete
cases should complete in seconds and the continuous case should remain a
short, minute-scale diagnostic rather than an SST-scale run.

## Fairness and outputs

The runner first checks the requested and observed initial states, then
compares all four physical states one microsecond before the target decision.
The pre-target tolerances are diagnostic resolution criteria: 1% of each
current screening limit and 0.1% of nominal Vpri/LVdc. They are not new
controller constraints.

For every configuration the runner writes only a compact native-step window
from 10 us before the target latch through one full cycle plus 10 us, and an
aligned 1 us window. The summary contains:

- native and common-grid IdcL/Isec peaks and times;
- all four IdcL, Isec, and Vpri waveforms plus LVdc;
- C1, LVdc, and magnetic stored energy;
- primary input, secondary output, copper energy, and magnetic closure;
- target-edge state jump and gate-grid error;
- errors relative to the continuous reference;
- 1 to 0.5 to 0.25 us differences and Richardson order when monotonic;
- a runtime-computed answer on whether `285.673881553207 A` lies inside the
  refined physical interval.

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
