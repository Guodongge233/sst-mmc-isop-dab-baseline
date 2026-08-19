# Isolated E1 Symmetric EPS Candidate

## Scope And Isolation

E1 is an isolated child of approved commit `fe609488`. It does not replace
the production controller or model and no switching simulation was run.

| Item | Path |
| --- | --- |
| production controller | `controllers/SST_Controller_v003_ac2_energy_trajectory.m` |
| E1 controller | `controllers/SST_Controller_v003_e1_eps.m` |
| E1 model | `models/TFFMMC_v003_e1_eps_no_mvdc.slx` |
| E1 plant config | `configs/v003_e1_eps_plant.m` |
| E1 case | `configs/v003_e1_eps_case.m` |
| runner route | `scripts/run_v003_ac2_minimal_case.m`, variant `e1_eps` |

The E1 case is otherwise deeply equal to S6: continuous 0--0.52 s future
validation, 520 uF/module C2, `FF_LvCapEstimate=24*C2=12.48 mF`, the same
forecast, no dedicated 4 mF MVDC capacitor, and zero DAB task preview. The
production controller/model remain byte-identical to `fe609488`.

## Measured States And Wiring

No sensor was added. The production plant already supplies both independent
DAB current states:

| Controller input | Port | Size | Unit | Positive direction |
| --- | ---: | ---: | --- | --- |
| `IdcL` | 20 | 1x24 | A | primary bridge toward transformer/external branch convention |
| `IdcSec` | 21 | 1x24 | A | transformer secondary toward secondary bridge |

`get_param`/Stateflow evidence shows `IdcSec` input 21 is connected to SST
output 17. In module 1, the linked
`spsCurrentMeasurementLib/Current Measurement` left terminal connects to the
linear transformer and its right terminal to the secondary bridge. The saved
checkpoint identity remains

```text
ImagDab = IdcL - Isec/n,  n = 833/800.
```

Thus E1 propagates `x=[IdcL; Isec/n]`; it does not propagate `ImagDab` as a
third independent state.

## EPS Gates

The existing `dab_sps_gates` remains in the isolated source for regression
comparison. E1 calls the independent `dab_eps_gates` implementation. For a
50-slot cycle, even `delta_level` and local slot `q`:

```text
gPA = 1, delta/2 <= q < 25 + delta/2
gPB = 1, 25 - delta/2 <= q < 50 - delta/2
sp  = gPA - gPB in {+1,0,-1}

ss = +1 if mod(q-phi_level,50) < 25, otherwise -1.
```

The plant complements each upper-leg command for its lower switch. Equal
primary leg commands therefore realize a valid zero-voltage state. Both
primary pulses have equal positive/negative volt-seconds. `delta=0` exactly
returns the production SPS truth table.

The physical-to-electrical phase mapping is

```text
phi_elec_level = round((phiBias + phaseSign*phi_phys_level*phiQuantum)
                       /phiQuantum)
                 - round(secondaryShift*50).
```

Production values `phaseSign=1`, `phiBias=0`, `secondaryShift=0` make the two
levels identical. Tests cover both positive and negative phase directions.
Each module still latches `(phi,delta)` only at its own interleaved cycle
boundary and holds it for the full cycle.

## Coupled Predictor

The approved T-equivalent is retained:

```text
x = [IdcL; Isec/n]
M = [Lext+Lp+Lm, -Lm; -Lm, n^2*Ls+Lm]
R = diag(Rp+2*Ron, n^2*(Rs+2*Ron))
M*dx/dt = -R*x + diag(1,-1)*[Vpri*sp; n*VlvElectrical*ss].
```

Model values obtained with `get_param` are `Lext=2.5 uH`, `Lp=5.3 uH`,
`Ls=5.0 uH`, `Lm=0.5 mH`, `Rp=5.0 mOhm`, `Rs=4.8 mOhm`,
`Ron=1.0 mOhm`, `n=833/800`, and `fs=20 kHz`. For each constant 1 us bridge
state, E1 uses precomputed exact matrices:

```text
x[k+1] = Phi*x[k] + Gamma*u[k]
integral(x) = J*x[k] + H*u[k].
```

There is no run-time `expm`, `ode45`, or variable-step integration. From the
measured decision state, the held waveform is propagated to that module's
next boundary. The candidate then propagates exactly 50 slots. The latch
command affects the electrical network over the following 1 us interval,
matching the approved checkpoint convention.

LVdc now has two explicit, non-interchangeable uses. `vLvElectrical` is the
unfiltered `vLvRaw` measurement and is used only for bridge voltage, coupled
state propagation, and predicted primary/secondary current and power.
`vLvControl` retains the production 1 ms filter and is used only by the LVdc
energy/control cost, including the existing filtered `Pload=ILoad*vLvControl`
term.

## Candidate Ranking

The unchanged production SPS FCS still identifies the one module whose phase
target changes. When it holds, a rotating 1--24 cursor updates one module, so
there is no fixed module identity. E1 evaluates the full realizable grid for
that module:

```text
phi_level = -7:-1,0,1:7
delta_level = 0,2,...,24
candidate count = 15*13 = 195.
```

Every current-feasible candidate is ranked by the existing LVdc-energy,
primary/secondary power, Vpri spread, zero-sum Vpri balance, movement, and
current-centering objective with unchanged weights. The fixed screens are

```text
Ipk_primary   = 1.20*sqrt(2)*140 kVA/833 V = 285.219541991 A
Ipk_secondary = 1.20*sqrt(2)*140 kVA/800 V = 296.984848098 A.
```

The movement term remains in the production phase-slot unit:
`|phi-phi_plan| + |delta-delta_plan|/2`. The factor one-half is not a new
tuning weight; symmetric EPS moves each primary leg edge by `delta/2` slots.

Primary and secondary model corrections are also side-specific:

```text
biasPrimary   = PmeasuredPrimary   - sum(PpredPrimaryActive)
biasSecondary = PmeasuredSecondary - sum(PpredSecondaryActive).
```

The predicted secondary loss is therefore not subtracted a second time by
referencing the primary model.

If no candidate passes both screens, E1 uses one continuous normalized
residual rather than another guard or a large penalty:

```text
rho = sqrt(rIpri^2 + rIsec^2
           + 0.5*(rPpri^2 + rPsec^2)).
```

Here current residuals are normalized excesses and power residuals measure
failure to execute the same primary extraction and secondary delivery target.
The original physical cost breaks ties. Consequently, zero phase cannot win
solely by refusing the power/Vpri recovery action.

Before the 195-way search, all 24 modules are refreshed from their current
measured `IdcL`, `IdcSec`, `Vpri`, held `(phi,delta)`, and planned waveform.
This prevents stale or initialization-zero modules from corrupting total
power and current feasibility. The selected module's held-waveform prefix is
then evaluated once and shared by its candidates. Worst-case work is
`24*(49+50) + 49 + 195*50 = 12,175` fixed two-state steps per 50 us update,
plus 4,680 24-module cost accumulations. Gate generation remains 24
constant-time truth-table evaluations per 1 us plant step.

## Diagnostics

Production `DBG(1:256)` meanings are unchanged. E1 extends only its isolated
chart:

| DBG | E1 meaning |
| --- | --- |
| 113:136 | existing active phi, rad/module |
| 257:280 | active delta, rad/module |
| 281/282 | maximum selected predicted primary/secondary peak, A |
| 283 | selected current-feasible module fraction |
| 284 | maximum normalized selected current violation |
| 285 | held predicted primary power total, W |
| 286 | held predicted secondary power total, W |

## Offline Evidence

The compact replay is in
`results/repaired_v003/E1_ac2_eps_offline`. At the S6 module-4 latch state:

| Candidate | Pprimary / Psecondary | Ipk primary / secondary |
| --- | ---: | ---: |
| state-aware SPS, `(3,0)` | 142.736 / 141.995 kW | 300.167 / 292.912 A |
| E1 EPS, `(3,2)` | 139.808 / 139.289 kW | 234.587 / 227.101 A |

The old production steady-SPS estimate was 206.497 A while the switching
truth reached 287.792 A. The coupled SPS prediction is conservative at
300.167 A and marks that action unsafe; `(3,2)` reduces the predicted primary
peak by 65.580 A while its primary power is only 1.300 kW (0.921%) below the
approved 141.108 kW target.

At the historical S8 lock state, `(1,0)` predicts 63.073 kW and
279.327/265.988 A, so it is a current-feasible increased-extraction action and
beats zero phase when recovery power is requested. This does not claim that
the 92.895 kW lock-state target is fully feasible; approved evidence says it
is not. The test only proves that E1 ranking does not recreate the structural
zero-phase self-lock.

The voltage-split online regression deliberately keeps the control voltage
different from the electrical voltage. For S8, the pre-fix mixed-voltage path
used approximately 800.0056 V and produced 274.470/260.851 A. The repaired
selector uses the raw 797.273040 V electrical measurement while retaining the
same filtered control value and reproduces the approved 279.327242/265.988267
A replay exactly. S6 likewise reproduces 234.587341/227.101341 A with raw
799.637981 V and control 800 V. Both online-versus-replay errors are 0 A in
`E1_online_selector_regression.csv`.

The nonzero-loss bias fixture uses predicted primary/secondary totals of
2.40/2.28 MW and measured totals of 2.42/2.30 MW. The repaired biases are
+20/+20 kW; the old secondary-to-primary subtraction would produce -100 kW.

In the deliberately all-infeasible ordering fixture, the continuous fallback
selects nonzero `(phi,delta)=(4,14)`, transfers 113.399 kW primary power, and
reports normalized current violation 0.577513. It therefore reduces physical
violation without obtaining a false advantage by refusing transfer power.

## Verification Status

- 18 MATLAB unit tests pass: gates, SPS degeneration, exact coupled step,
  checkpoint prediction, 24-module real-time plan refresh, S6 selection, S8
  recovery, online electrical/control voltage separation, side-specific
  prediction bias, all-infeasible fallback, interleave/latch semantics,
  phase sign, ports, isolation, and chart sync.
- `checkcode` reports no findings in the new standalone EPS helpers/build and
  replay scripts; the copied monolithic controller retains its existing
  analyzer warnings.
- zero-time Simulink update compile passes with `DBG=[286 1]`, `IdcSec` port
  21 `[1 24]`, C2=520 uF/module, `FF_LvCapEstimate=12.48 mF`, and
  `FF_MvdcBufferCap=0`.
- no 0--0.52 s switching simulation was run.

Dynamic current containment, LVdc performance, module energy balance, and
execution time in the full switching plant remain to be validated by the
tester after review. E1 must be rolled back if it creates any module collapse,
zero-phase lock, loss of LVdc regulation, or a current result worse than S6.
