# E29 no-MVDC full-task failure diagnosis

## Scope

`E29_no_mvdc_repaired_no_preview_full_720uF` is the first continuous
0--0.9 s full-task run after the no-MVDC no-load and 0.3 MW gates passed.
It uses no preview and keeps C0/C1/C2 at 1.8 mF, 720 uF, and 720 uF per
module. No second dynamic case is allowed until the completed E29 data and
the relevant controller paths have been audited.

## What passed

- Runtime: 5165.83 s.
- LVdc over the task window: 797.775--801.832 V, 4.057 V peak-to-peak.
- Raw six-arm peak including startup: 468.46 A at 0.45291 s.
- MVDC/C1 stack: 18.201--20.137 kV.
- Final physical-buffer energy slope: +46.8 W.
- Dedicated 4 mF MVDC capacitor and its control channel remain absent.

The failure is therefore not an LVdc-capacitance problem and is not evidence
that the removed 4 mF capacitor is still present in feedback.

## DAB root cause

Only module 2 collapses. The other 23 Vpri values remain approximately
768--914 V, while module 2 reaches -0.181 V at 0.646562 s. Its phase shift
alone rises to 0.87965 rad; all other modules remain at or below 0.37699 rad.
The first candidate-current violation occurs at 0.408939 s, module 2 first
exceeds phase level 3 at 0.409077 s, and its Vpri falls below 583 V by
0.410089 s.

The production DAB selector minimizes only the maximum current violation.
Once one unchanged module owns that maximum, additional violations in other
modules do not change the lexicographic hard score. Its secondary
`currentRecovery` value is another maximum peak that includes current already
incurred before the candidate can latch, so it is frequently identical for
all actions. The remaining LVdc cost can then keep increasing one module's
phase shift. The current predictor also omits the physical winding and switch
resistance, so it cannot represent passive current-offset decay.

This is a candidate-ranking and prediction-model defect, not slow DAB
dynamics and not insufficient LVdc capacitance.

## FBSM root cause

The minimum FBSM voltage is 894.282 V in AL module 17 at 0.680170 s. Total
FBSM energy at that instant remains approximately 143 kJ, so this is not a
common-energy deficit. Reconstructing the executed PWMAL4 insertion state and
integrating measured AL current from 0.22 s to the minimum gives module 17 an
insertion-correlated charge of -0.331 C, equivalent to about -184 V at
1.8 mF. Its transition count is 1384 versus an arm median near 1435, showing
that equalizing transition counts did not equalize capacitor charge.

`v003_transition_fair_candidates` currently selects the minimum transition
debt before capacitor-voltage priority. At high load, insertion timing
relative to arm-current sign dominates capacitor charge, so this ordering can
drive a single module outside the 0.9 pu bound even while switching counts
look fair. Voltage safety must be primary; transition debt may only break
ties among voltage-equivalent modules. The rapid boundary cache must obey the
same voltage guard.

## Metrics defect

The formal top-level `failure_class` is `AC truth assertion` because AC power
factor and current balance are evaluated in the final 20 ms, after the new
trace has returned to zero load. At only about 27 kW converter-loss power,
PF and negative-sequence ratios are not meaningful full-load quality metrics.
The loaded 2.4 MW platform and the post-task recovery need separate frozen
metric windows. This reporting defect does not erase the real Vpri and FBSM
violations above.

## Required repair before another long run

1. Add aggregate per-module current violation and action-sensitive recovery
   ranking to DAB FCS-MPC; include the physical DAB series resistance.
2. Add predicted per-module Vpri hard bounds before the soft balancing cost.
3. Restore capacitor-voltage priority for FBSM count transitions, using
   transition debt only inside the existing 0.2% voltage deadband.
4. Prevent the rapid boundary cache from overriding that voltage guard.
5. Evaluate AC/PF/current quality on a fixed loaded platform and energy drift
   on the separate final recovery window.
6. Prove the changes with pure unit tests, E29 offline replay, model sync, and
   compile checks before authorizing one additional dynamic case.

## Evidence paths

- `results/repaired_v003/E29_no_mvdc_repaired_no_preview_full_720uF/`
- `results/repaired_v003/E29_full_failure_audit/E29_failure_summary.csv`
- `results/repaired_v003/E29_full_failure_audit/E29_dab_module_summary.csv`
- `results/repaired_v003/E29_full_failure_audit/E29_AL_charge_summary.csv`
- `results/repaired_v003/E29_full_failure_audit/E29_full_failure_rootcause.png`
