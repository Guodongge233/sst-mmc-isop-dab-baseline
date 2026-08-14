# v003 E7 no-MVDC root-cause repair

## Run status

`E7_no_mvdc_repaired_baseline_full_720uF` did not hang. It completed the
continuous 0 to 0.9 s switching simulation on 2026-08-14 after 49,328.38 s
(13.70 h). The old cleanup callback then overwrote the run-status JSON with
`interrupted`; the authoritative MAT file, metrics CSV, failure JSON, and
manifest were all written successfully. The status JSON has been corrected to
`completed`, `pass=false`.

The run is not a valid baseline and is not paper-ready.

## E7 result

| Metric | E7 result | Gate |
| --- | ---: | ---: |
| LVdc task min / max | 798.265 / 802.295 V | 792 / 808 V |
| LVdc task peak-to-peak | 4.030 V | <= 16 V |
| C1-stack MVDC min / max | 19.168 / 20.924 kV | 18 / 22 kV |
| FBSM capacitor min / max | 834.845 / 1311.200 V | 987.3 / 1206.7 V |
| Raw arm-current peak | 875.503 A at 0.597044 s | <= 1200 A |
| Phase-current RMS mismatch | 2.1790% | < 2% |
| Negative-sequence ratio | 0.9259% | < 2% |
| Current tracking RMS | 9.459 A | diagnostic |
| DAB primary current peak | 291.489 A | approximately 285 A configured gate |
| Phi / power saturation | 0 / 0 | < 10% / < 10% |

The first task-window FBSM low-voltage crossing was at 0.35857 s. The first
high-voltage crossing was at 0.36009 s. At the global low-voltage event
(0.55292 s), total FBSM energy was 142.37 kJ against a 142.96 kJ nominal
target, while the largest upper/lower arm-energy difference was 19.71 kJ.
Therefore, the failure was not a shortage of total FBSM energy. It was an
internal upper/lower and phase energy-distribution failure.

## Root cause

The earlier E6 instability and the E7 energy-distribution failure are separate
problems:

1. E6 centered both arm references on measured `sum(Vpri)/2`. This canceled
   the C1-stack terminal-voltage restoring action. Restoring the command center
   to 10 kV fixed the C1-stack collapse in E7.
2. The physical coupled-reactor correction changed the common-drive model from
   historical 6/15 uH assumptions to `2*(L-M)=4 uH`. The final insertion
   selector then reduced task-window common-drive RMS error, but did so by
   sacrificing differential-voltage execution and arm-energy action.
3. Through 0.52 s, E4 differential-voltage execution RMS error was 1.050 kV,
   common-drive RMS error was 0.518 kV, and the arm-energy hard constraint was
   active for 5.27% of samples. For E7 over the same interval these became
   1.531 kV, 0.328 kV, and 37.43%, respectively.
4. Over the complete E7 task interval, differential-voltage execution RMS
   error reached 1.713 kV and the upstream six-arm energy predictor reported a
   hard violation for 71.79% of samples. Its requested correction was not
   protected by a matching hard constraint in the final integer insertion
   selector.
5. The 960 A robust-current preference was too conservative when used as a
   lexicographically dominant objective. It was not the sole cause: E4 already
   used that guard and retained FBSM voltage bounds through 0.52 s. The failure
   came from its interaction with the corrected 4 uH common-drive model and the
   missing final-layer arm-energy constraint.

## Dedicated 4 mF audit

The current production path contains no active dependency on the removed
dedicated MVDC capacitor:

- Physical `MVDC_Buffer_Capacitor` blocks: 0.
- Retired Stateflow parameters: 0.
- Active source hits for `FF_MvdcBufferCap`, `Cmvdc`, `wMvdc`, `dEMvdc`,
  `VdcRefTask`, and `pGridVdcCtrl`: 0.
- `DBG(64)` and `DBG(225)` remain zero-valued compatibility tombstones only.

`vdcEst=sum(abs(Vpri))` and `wVpri=sum(0.5*C1*Vpri_j^2)` remain active because
they are the measured voltage and energy of the real 24-module C1 series
terminal. They are not states of the removed 4 mF capacitor.

## Implemented repair

The final phase-arm candidate selector now applies this hierarchy:

1. Keep robust predicted arm current below a 1176 A numerical guard, leaving
   2% margin to the 1200 A plant limit.
2. Minimize predicted violation of the FBSM arm-energy limits corresponding to
   0.9 and 1.1 per-unit capacitor voltage.
3. Only after both hard constraints are tied, minimize current tracking,
   circulating-current tracking, upper/lower energy spread, voltage execution,
   and movement cost.

No MPC weight sweep, capacitance change, PI controller, resistor, or dedicated
MVDC energy state was added.

DBG was expanded from 256 to 265 channels. A future switching run now records
all three circulating-current references, all three zero-sum energy-distribution
commands, candidate current violation, candidate robust current peak, and
candidate arm-energy violation. The legacy E7 log cannot reconstruct the three
reference signs; its offline replay is explicitly marked invalid rather than
being used as evidence.

## Verification completed

- Pure candidate-controller tests: 5 passed, 0 failed.
- No-MVDC audit and key regression suite: 34 passed, 0 failed.
- 250 us continuous compile smoke: passed in 49.89 s.
- Smoke raw arm-current peak: 183.94 A.
- Smoke candidate current violation: 0 A.
- Smoke candidate energy violation: 0 J.
- Stateflow controller body matches the production source after model sync.

## Remaining gate

The structural repair has not yet been validated over 0 to 0.9 s. One full
720 uF-per-module E7 rerun is required. It must resolve all of the following
before the no-4 mF model can be frozen and pushed as the new baseline:

- FBSM capacitor voltage 987.3 to 1206.7 V over the task interval.
- Phase-current RMS mismatch below 2%.
- Raw arm-current peak at or below 1.2 kA, with no ignored startup samples.
- DAB current gate or a separately justified physical rating correction.
- Existing LVdc, C1-stack MVDC, Vpri, power-ledger, drift, and saturation gates.

Only after that run passes may the one-case-at-a-time C2 sequence start at
620 uF per module, then 520, 420, and 320 uF, stopping at the first failure.

## Evidence paths

- `results/repaired_v003/E7_no_mvdc_repaired_baseline_full_720uF/`
- `results/repaired_v003/E7_no_mvdc_repaired_baseline_full_720uF/E7_no_mvdc_repaired_baseline_full_720uF_fbsm_failure.png`
- `results/repaired_v003/no_mvdc_controller_audit/`
- `results/repaired_v003/E5_no_mvdc_static_repair_compile_smoke_250us/`
- `scripts/analyze_v003_e7_circulating_reference_replay.m`
