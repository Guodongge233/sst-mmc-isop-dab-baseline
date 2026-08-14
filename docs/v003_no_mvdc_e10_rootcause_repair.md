# v003 no-MVDC E10 root-cause repair

## Result

E10 was the only long case run after E8. It completed in 2821.789 s and
failed the LVdc gate. No subsequent long simulation has been launched.

| Metric | E10 |
|---|---:|
| Raw arm-current peak | 1012.61 A at 0.346033 s |
| Per-step arm-state Hamming maximum | 1 |
| Task LVdc min/max | -0.167 / 801.819 V |
| Task FBSM min/max | 0 / 1393.14 V |
| Task Vpri min/max | -0.889 / 889.56 V |
| IdcL raw peak | 787.37 A |
| Isec raw peak | 838.56 A |
| DAB candidate peak/violation | 910.46 / 613.46 A |

## Causal chronology

| Event | First time |
|---|---:|
| FBSM maximum exceeds 1.10 pu | 0.005381 s |
| FBSM minimum falls below 800 V | 0.210541 s |
| Controller-sampled arm current exceeds 960 A | 0.259620 s |
| DAB candidate current first violates its limit | 0.354337 s |
| MVDC falls below 18 kV | 0.358339 s |
| Mean Vpri falls below 700 V | 0.364181 s |
| LVdc falls below 792 V | 0.391965 s |
| LVdc falls below 1 V | 0.400751 s |

FBSM imbalance therefore precedes both the DAB-current violation and LVdc
collapse. The DAB and LVdc failures are downstream consequences in E10,
not evidence that C2 is too small.

## Root cause

The E8 repair constrained every arm transition to one bit. That removed
the old global re-sort spike, but it also made the selected set immutable
whenever insertion count stayed constant. The only remaining balancing
opportunities were count increments/decrements. Under the startup and
normal modulation sequence, this repeatedly reused a subset of FBSMs and
drove individual capacitors apart even though aggregate energy control was
still active.

## Corrected selector

The next selector exposes exactly three physically executable states to the
final arm-pair MPC:

- `n(k)-1`: remove one worst-priority inserted module, Hamming <= 1;
- `n(k)`: optionally exchange one inserted and one bypassed module,
  Hamming <= 2;
- `n(k)+1`: add one best-priority bypassed module, Hamming <= 1.

The constant-count swap is enabled only below 480 A, requires more than
0.2% voltage-priority improvement, and limits the inserted-voltage change
to 35% of mean module voltage. Candidate current and energy prediction use
the exact voltage sum of each of these three states; there is no hidden
post-selection re-sort.

Offline tests prove the Hamming bounds, exact candidate voltage sums,
high-current swap inhibition, and convergence from the worst four-module
set to the globally preferred set through four successive two-bit swaps.

## Diagnostics

Future case MAT files retain compact individual traces for all 132 FBSM
capacitor voltages, including every channel extremum and the complete first
2 ms. This closes the observability gap exposed by E10.

Reproducible E10 chronology and plots are under
`results/repaired_v003/no_mvdc_e10_rootcause/`.

The bounded-swap structure alone was necessary but not sufficient. E11 then
identified a one-plant-step chart-to-switch sorting delay, which was repaired
by interval-average arm-current prediction and passed the E13 startup gate.
See `docs/v003_no_mvdc_e11_e13_sorting_repair.md` for the measured timing
evidence and the E11/E12/E13 comparison.
