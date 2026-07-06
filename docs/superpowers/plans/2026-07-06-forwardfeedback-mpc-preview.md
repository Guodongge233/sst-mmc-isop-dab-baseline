# ForwardFeedback MPC Preview Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build and verify the `ForwardFeedback` branch where long-horizon task prediction feeds the MMC, real-time load plus short preview feeds DAB voltage-oriented MPC, and all requested cases are compared against the no-feedforward baseline.

**Architecture:** Keep the Simulink topology stable and implement control changes in the MATLAB Function controller source, then sync that controller into the `.slx` model. Replace DAB's LVdc PI-to-power-reference path with a voltage-oriented phi-candidate MPC that directly scores candidate phase shifts by predicted LVdc voltage error; add separate preview hooks for MMC long-horizon task energy and DAB 1-3 ms short preview. Verification runs produce `.mat` metrics, CSV summary, and PNG plots that are committed and pushed with the updated code/model.

**Tech Stack:** MATLAB/Simulink, Stateflow MATLAB Function blocks, Git/GitHub CLI, local MATLAB simulation scripts using `Simulink.SimulationInput`.

---

## File Structure

- Modify: `controllers/MPC_PR_DAB_Controller_v001_stage3_candidate.m`
  - Main controller source for `ForwardFeedback`.
  - Add task trace inputs as workspace parameters where needed.
  - Add voltage-oriented DAB MPC functions.
  - Add MMC long-preview power/energy command path.
  - Add DAB short-preview path without LVdc PI.
  - Extend `DBG` channels from 50 to a larger fixed vector for comparison telemetry.

- Modify: `init/init_v001_stage3_candidate_defaults.m`
  - Add defaults for control mode flags, task trace profile, long preview horizon, short preview delay, preview gains, and voltage-MPC weights.
  - Keep no-feedforward mode available by setting the new flags to zero in baseline case overrides.

- Modify: `scripts/sync_v001_stage3_candidate_controller.m`
  - Resolve repository root correctly.
  - Read controller source from `controllers/`.
  - Read load source from `loads/`.
  - Add new Stateflow parameter declarations for preview flags and trace parameters.

- Create: `loads/CPL_Load_Current_Ref_v001_stage2.m`
  - Include the load MATLAB Function source required by the sync script.

- Create: `scripts/run_forwardfeedback_cases.m`
  - Run the requested staged cases:
    - `ff_step1_dab_voltage_mpc`: DAB voltage-oriented MPC only, no preview comparison required.
    - `ff_step2_mmc_task_preview`: MMC 50-100 ms prediction enabled, compared with no FF.
    - `ff_step3_dab_short_preview`: MMC long preview plus DAB 1-3 ms short preview enabled, compared with no FF and step 2.
  - Reuse existing no-FF results when a matching metrics file exists; otherwise run no-FF once.

- Create: `scripts/plot_forwardfeedback_results.m`
  - Produce LVdc voltage comparison, LVdc ripple zoom, output power comparison, MMC/DAB command comparison, phi statistics, and task trace/load plots.

- Create: `results/forwardfeedback/`
  - Store committed metrics CSV and PNG plots.
  - Do not commit full simulation `out.mat` files unless explicitly needed; `.gitignore` must continue excluding large `.mat` outputs.

- Modify: `README.md`
  - Document `ForwardFeedback` branch behavior, run commands, and result locations.

---

## Acceptance Criteria

- Step 1 DAB voltage-oriented MPC:
  - DAB no longer uses LVdc PI or LVdc PI integrator for active regulation.
  - It may use real-time measured load as a base feedforward term.
  - Candidate phase shift cost directly penalizes predicted LVdc voltage error.
  - Full-load steady-state LVdc mean stays within 800 V +/- 2%.
  - LVdc peak-to-peak over the analysis window stays below 32 V.

- Step 2 MMC long preview:
  - 50-100 ms task prediction acts on MMC power/DC-bus energy command only.
  - DAB short preview remains disabled for this case.
  - Full-load steady-state LVdc mean stays within 800 V +/- 2%.
  - LVdc peak-to-peak stays below 32 V.
  - Comparison table and plots include no-FF vs MMC-preview.

- Step 3 DAB short preview:
  - Real-time measured load plus 1-3 ms short prediction acts on DAB voltage-oriented MPC.
  - LVdc PI remains disabled.
  - Full-load steady-state LVdc mean stays within 800 V +/- 2%.
  - LVdc peak-to-peak stays below 32 V.
  - Comparison table and plots include no-FF vs MMC-preview vs MMC+DAB-short-preview.

- GitHub:
  - Commit code, model, README, result CSV, and result plots.
  - Push branch `ForwardFeedback` to `Guodongge233/sst-mmc-isop-dab-baseline`.

---

### Task 1: Repository Repair And Baseline Sync

**Files:**
- Modify: `scripts/sync_v001_stage3_candidate_controller.m`
- Create: `loads/CPL_Load_Current_Ref_v001_stage2.m`
- Modify: `README.md`

- [ ] **Step 1: Copy missing load source into the repo**

Copy from the original MATLAB project:

```powershell
Copy-Item -LiteralPath "D:\Project\Matlab\SST\CPL_Load_Current_Ref_v001_stage2.m" -Destination "loads\CPL_Load_Current_Ref_v001_stage2.m" -Force
```

- [ ] **Step 2: Patch sync script path resolution**

Use this root-detection logic in `scripts/sync_v001_stage3_candidate_controller.m`:

```matlab
scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
if nargin < 3 || strlength(string(controllerFile)) == 0
    controllerFile = fullfile(repoRoot,'controllers','MPC_PR_DAB_Controller_v001_stage3_candidate.m');
end
loadFile = fullfile(repoRoot,'loads','CPL_Load_Current_Ref_v001_stage2.m');
```

- [ ] **Step 3: Verify sync reads from repo folders**

Run:

```powershell
rg -n "repoRoot|controllers|loads|CPL_Load" scripts\sync_v001_stage3_candidate_controller.m
```

Expected:

```text
repoRoot = fileparts(scriptDir);
controllers
loads
CPL_Load_Current_Ref_v001_stage2.m
```

- [ ] **Step 4: Commit repository repair**

```powershell
git add scripts\sync_v001_stage3_candidate_controller.m loads\CPL_Load_Current_Ref_v001_stage2.m README.md
git commit -m "fix: make v001 controller sync repo-local"
```

---

### Task 2: Add Control Flags And Trace Defaults

**Files:**
- Modify: `init/init_v001_stage3_candidate_defaults.m`
- Modify: `scripts/sync_v001_stage3_candidate_controller.m`
- Modify: `controllers/MPC_PR_DAB_Controller_v001_stage3_candidate.m`

- [ ] **Step 1: Add workspace defaults**

Add these defaults to `init/init_v001_stage3_candidate_defaults.m`:

```matlab
assignin('base','FF_EnableMmcLongPreview',0.0);
assignin('base','FF_EnableDabShortPreview',0.0);
assignin('base','FF_LongPreviewHorizon',0.075);
assignin('base','FF_ShortPreviewDelay',0.002);
assignin('base','FF_MmcPreviewGain',0.55);
assignin('base','FF_MmcPreviewPowerLimitPu',0.25);
assignin('base','FF_DabShortPreviewGain',0.35);
assignin('base','FF_DabShortPreviewLimitPu',0.12);
assignin('base','FF_TaskP0',0.30e6);
assignin('base','FF_TaskP1',2.40e6);
assignin('base','FF_TaskStart',0.25);
assignin('base','FF_TaskRamp',0.10);
assignin('base','FF_TaskStepTime',0.32);
assignin('base','FF_TaskStepWidth',0.04);
assignin('base','FF_TaskStepPower',0.60e6);
assignin('base','FF_VoltageMpcWeightV',1.0);
assignin('base','FF_VoltageMpcWeightP',0.08);
assignin('base','FF_VoltageMpcWeightPhi',0.002);
assignin('base','FF_VoltageMpcStep',0.018);
assignin('base','FF_LvCapEstimate',720e-6*24);
```

- [ ] **Step 2: Add Stateflow parameter declarations**

Add these names to `sync_v001_stage3_candidate_controller.m` with scalar size `'1'`:

```matlab
ensure_chart_parameter(chart,'FF_EnableMmcLongPreview','1');
ensure_chart_parameter(chart,'FF_EnableDabShortPreview','1');
ensure_chart_parameter(chart,'FF_LongPreviewHorizon','1');
ensure_chart_parameter(chart,'FF_ShortPreviewDelay','1');
ensure_chart_parameter(chart,'FF_MmcPreviewGain','1');
ensure_chart_parameter(chart,'FF_MmcPreviewPowerLimitPu','1');
ensure_chart_parameter(chart,'FF_DabShortPreviewGain','1');
ensure_chart_parameter(chart,'FF_DabShortPreviewLimitPu','1');
ensure_chart_parameter(chart,'FF_TaskP0','1');
ensure_chart_parameter(chart,'FF_TaskP1','1');
ensure_chart_parameter(chart,'FF_TaskStart','1');
ensure_chart_parameter(chart,'FF_TaskRamp','1');
ensure_chart_parameter(chart,'FF_TaskStepTime','1');
ensure_chart_parameter(chart,'FF_TaskStepWidth','1');
ensure_chart_parameter(chart,'FF_TaskStepPower','1');
ensure_chart_parameter(chart,'FF_VoltageMpcWeightV','1');
ensure_chart_parameter(chart,'FF_VoltageMpcWeightP','1');
ensure_chart_parameter(chart,'FF_VoltageMpcWeightPhi','1');
ensure_chart_parameter(chart,'FF_VoltageMpcStep','1');
ensure_chart_parameter(chart,'FF_LvCapEstimate','1');
```

- [ ] **Step 3: Extend controller signature**

Append the new scalar parameters at the end of the controller function signature in `controllers/MPC_PR_DAB_Controller_v001_stage3_candidate.m`. Keeping them at the end preserves existing parameter order for older model copies.

- [ ] **Step 4: Extend `DBG` from 50 to 80**

Change:

```matlab
DBG = zeros(50,1);
```

to:

```matlab
DBG = zeros(80,1);
```

Use channels:

```text
51 FF_EnableMmcLongPreview
52 FF_EnableDabShortPreview
53 task load now
54 task load long
55 task load short
56 MMC preview power command
57 MMC dynamic Vdc reference
58 DAB short preview power
59 voltage-MPC predicted LVdc mean
60 voltage-MPC best cost mean
61 DAB base load power
62 DAB voltage error
63 DAB mode marker
```

- [ ] **Step 5: Run syntax/static checks**

Run:

```powershell
rg -n "FF_Enable|FF_Task|DBG\\(80|DBG\\(5[1-9]|DBG\\(6[0-3]" controllers init scripts
```

Expected: all new parameters appear in init, sync, and controller.

- [ ] **Step 6: Commit control flag scaffolding**

```powershell
git add controllers\MPC_PR_DAB_Controller_v001_stage3_candidate.m init\init_v001_stage3_candidate_defaults.m scripts\sync_v001_stage3_candidate_controller.m
git commit -m "feat: add preview control parameters"
```

---

### Task 3: Implement DAB Voltage-Oriented MPC

**Files:**
- Modify: `controllers/MPC_PR_DAB_Controller_v001_stage3_candidate.m`
- Modify: `scripts/run_forwardfeedback_cases.m`

- [ ] **Step 1: Replace stage3 DAB call with voltage-oriented MPC**

Change the `DabControlMode >= 0.5` path to call:

```matlab
dab_stage3_voltage_mpc(tAbs,vpri,vlv,ILoad,DabStartTime,DabRampTime, ...
    fsDab,LdabEq,nPriSec,VlvRef,PdabMaxTotal,KpriBal,PpriBalLimit,phiMax, ...
    DAB_PHASE_SIGN,DAB_SECONDARY_SHIFT,DAB_PHI_BIAS,FF_EnableDabShortPreview, ...
    FF_ShortPreviewDelay,FF_DabShortPreviewGain,FF_DabShortPreviewLimitPu, ...
    FF_TaskP0,FF_TaskP1,FF_TaskStart,FF_TaskRamp,FF_TaskStepTime, ...
    FF_TaskStepWidth,FF_TaskStepPower,FF_VoltageMpcWeightV, ...
    FF_VoltageMpcWeightP,FF_VoltageMpcWeightPhi,FF_VoltageMpcStep, ...
    FF_LvCapEstimate)
```

- [ ] **Step 2: Add task load helper**

Implement:

```matlab
function p = ff_task_power(t,p0,p1,tStart,tRamp,tStep,tWidth,pStep)
ramp = smooth01((t - tStart)/max(tRamp,1e-6));
p = p0 + (p1 - p0)*ramp;
if t >= tStep && t <= tStep + tWidth
    p = p + pStep;
end
p = max(p,0.0);
end
```

- [ ] **Step 3: Implement voltage-oriented DAB MPC**

Core behavior:

```matlab
errV = VlvRef - vLv;
pLoadBase = max(real(ILoad),0.0)*max(vLv,10.0);
pShort = 0.0;
if shortPreviewEnable >= 0.5
    pNow = ff_task_power(t,...);
    pSoon = ff_task_power(t + shortDelay,...);
    pShort = shortGain*(pSoon - pNow);
    pShort = limit_scalar(pShort,-shortLimitPu*PmaxTotal,shortLimitPu*PmaxTotal);
end
pBase = limit_scalar(pLoadBase + pShort, -0.5*PmaxTotal, PmaxTotal);
```

Do not call `dab_lv_integrator`. Do not call `lvdc_fast_damping`.

- [ ] **Step 4: Score candidates by predicted voltage**

For each module candidate phi:

```matlab
pPred = dab_power_sps(phiCand,Vpri,Vlv,nps,Lsigma,fs);
pTotalCand = pOtherModules + pPred;
vNext = vLv + (pTotalCand - pBaseLoad)/max(FF_LvCapEstimate*max(vLv,100.0),1.0)*TsCtrl;
vErrPu = (VlvRef - vNext)/max(VlvRef,1.0);
pErrPu = (pTotalCand - pBase)/max(PmaxTotal,1.0);
phiPu = phiCand/max(phiLim,1e-6);
cost = wV*vErrPu*vErrPu + wP*pErrPu*pErrPu + wPhi*phiPu*phiPu + satPenalty - balanceReward;
```

Use a fixed candidate set around the previous SPS-equivalent estimate:

```matlab
for q = -4:4
    phiCand = limit_scalar(phiCenter + double(q)*dphi,-phiAbsLim,phiAbsLim);
end
```

- [ ] **Step 5: Disable LVdc PI evidence**

Set returned `pFast` and `pFastSat` to zero for voltage-MPC mode. Put `DBG(63)=3.0` for voltage-MPC.

- [ ] **Step 6: Create step-1 run case**

In `scripts/run_forwardfeedback_cases.m`, create a case with:

```matlab
caseName = 'ff_step1_dab_voltage_mpc';
varOverride.FF_EnableMmcLongPreview = 0.0;
varOverride.FF_EnableDabShortPreview = 0.0;
varOverride.V001_MmcLoadFf = 0.0;
varOverride.V001_KpLv = 0.0;
varOverride.V001_KiLv = 0.0;
```

- [ ] **Step 7: Run step-1 simulation**

Run:

```matlab
setup_baseline_paths
results = run_forwardfeedback_cases("step1");
```

Expected:

```text
ff_step1_dab_voltage_mpc Vlv_pp <= 32 V
abs(Vlv_mean - 800) <= 16 V
```

- [ ] **Step 8: Commit voltage-oriented DAB MPC**

```powershell
git add controllers scripts init models
git commit -m "feat: add voltage-oriented DAB MPC"
```

---

### Task 4: Implement MMC Long-Horizon Task Preview

**Files:**
- Modify: `controllers/MPC_PR_DAB_Controller_v001_stage3_candidate.m`
- Modify: `scripts/run_forwardfeedback_cases.m`

- [ ] **Step 1: Add MMC preview power command**

After `pGridVdcCtrl` is computed, add:

```matlab
pTaskNow = ff_task_power(tAbs,FF_TaskP0,FF_TaskP1,FF_TaskStart,FF_TaskRamp,FF_TaskStepTime,FF_TaskStepWidth,FF_TaskStepPower);
pTaskLong = ff_task_power(tAbs + FF_LongPreviewHorizon,FF_TaskP0,FF_TaskP1,FF_TaskStart,FF_TaskRamp,FF_TaskStepTime,FF_TaskStepWidth,FF_TaskStepPower);
pMmcPreview = FF_EnableMmcLongPreview * FF_MmcPreviewGain * (pTaskLong - pTaskNow);
pMmcPreview = limit_scalar(pMmcPreview,-FF_MmcPreviewPowerLimitPu*Pmax,FF_MmcPreviewPowerLimitPu*Pmax);
```

- [ ] **Step 2: Feed preview to MMC only**

Change:

```matlab
pGridToMmc = limit_scalar(pGridVdcCtrl + pGridLoadFf, -Pmax, Pmax);
```

to:

```matlab
pGridToMmc = limit_scalar(pGridVdcCtrl + pGridLoadFf + pMmcPreview, -Pmax, Pmax);
```

Keep `FF_EnableDabShortPreview = 0.0` in step 2.

- [ ] **Step 3: Add debug channels**

Write:

```matlab
DBG(53) = pTaskNow;
DBG(54) = pTaskLong;
DBG(56) = pMmcPreview;
DBG(57) = VdcRef;
```

- [ ] **Step 4: Add no-FF reuse**

In `run_forwardfeedback_cases.m`, load an existing matching no-FF metrics file if present:

```matlab
existing = dir(fullfile(resultsDir,'noff_stage2_metrics.mat'));
if ~isempty(existing)
    raw = load(fullfile(existing(1).folder,existing(1).name),'results');
    noff = raw.results;
else
    noff = run_v001_stage3_candidate_revalidation('stage2',0.45,'noff_stage2',false,1.0,'',[],noffOverride);
end
```

- [ ] **Step 5: Run step-2 comparison**

Run:

```matlab
setup_baseline_paths
results = run_forwardfeedback_cases("step2");
```

Expected:

```text
noff and ff_step2_mmc_task_preview both produce metrics
ff_step2_mmc_task_preview Vlv_pp <= 32 V
comparison CSV has noff and step2 rows
```

- [ ] **Step 6: Commit MMC preview**

```powershell
git add controllers scripts results README.md
git commit -m "feat: add MMC task preview"
```

---

### Task 5: Implement DAB Short Preview Into Voltage-MPC

**Files:**
- Modify: `controllers/MPC_PR_DAB_Controller_v001_stage3_candidate.m`
- Modify: `scripts/run_forwardfeedback_cases.m`

- [ ] **Step 1: Enable short preview only inside voltage-MPC base term**

Set:

```matlab
pTaskShort = ff_task_power(t + FF_ShortPreviewDelay,...);
pShortPreview = FF_DabShortPreviewGain*(pTaskShort - pTaskNow);
pShortPreview = limit_scalar(pShortPreview,-FF_DabShortPreviewLimitPu*PmaxTotal,FF_DabShortPreviewLimitPu*PmaxTotal);
pBase = pLoadMeasured + FF_EnableDabShortPreview*pShortPreview;
```

- [ ] **Step 2: Keep LVdc PI disabled**

Search:

```powershell
rg -n "dab_lv_integrator|lvdc_fast_damping|Kp\\*err|Ki" controllers\MPC_PR_DAB_Controller_v001_stage3_candidate.m
```

Expected:

```text
old SPS helper may still contain PI, voltage-MPC helper does not call it
```

- [ ] **Step 3: Run step-3 comparison**

Run:

```matlab
setup_baseline_paths
results = run_forwardfeedback_cases("step3");
```

Expected:

```text
ff_step3_dab_short_preview Vlv_pp <= 32 V
comparison CSV has noff, step2, and step3 rows
```

- [ ] **Step 4: Commit DAB short preview**

```powershell
git add controllers scripts results README.md
git commit -m "feat: add DAB short preview"
```

---

### Task 6: Plot Results And Push

**Files:**
- Create/Modify: `scripts/plot_forwardfeedback_results.m`
- Create: `results/forwardfeedback/*.png`
- Create: `results/forwardfeedback/forwardfeedback_summary.csv`
- Modify: `README.md`

- [ ] **Step 1: Generate comparison plots**

Generate these PNG files:

```text
results/forwardfeedback/lvdc_voltage_compare.png
results/forwardfeedback/lvdc_ripple_zoom.png
results/forwardfeedback/output_power_compare.png
results/forwardfeedback/mmc_dab_command_compare.png
results/forwardfeedback/task_load_trace.png
results/forwardfeedback/phi_compare.png
```

- [ ] **Step 2: Generate summary CSV**

CSV columns:

```text
case,DAB_on,VdcBus_mean,VdcBus_pp,Vlv_mean,Vlv_pp,iA_rms,iA_peak,iB_rms,iB_peak,iC_rms,iC_peak,arm_current_peak,FBSM_cap_min,FBSM_cap_max,FBSM_cap_std,Vpri_min,Vpri_max,Vpri_std,Pload,P_DAB_ref,P_DAB_actual_model,P_LV_inferred,phi_min,phi_max,phi_saturation_ratio,Pcmd_sat_ratio,failure_class
```

- [ ] **Step 3: Update README**

Add:

```markdown
## ForwardFeedback Results

Run:

```matlab
setup_baseline_paths
results = run_forwardfeedback_cases("all");
plot_forwardfeedback_results
```

Acceptance target: LVdc mean within 800 V +/- 2%, LVdc peak-to-peak below 32 V.
```

- [ ] **Step 4: Commit result artifacts**

```powershell
git add README.md controllers init scripts loads results models
git status -sb
git commit -m "docs: add ForwardFeedback validation results"
```

- [ ] **Step 5: Push**

Use token-backed push:

```powershell
git push origin ForwardFeedback
```

- [ ] **Step 6: Verify remote branch**

Run:

```powershell
gh repo view Guodongge233/sst-mmc-isop-dab-baseline --json nameWithOwner,url,defaultBranchRef
git status -sb
git log --oneline --decorate -5
```

Expected:

```text
ForwardFeedback tracks origin/ForwardFeedback
working tree clean
latest commit contains ForwardFeedback validation
```

---

## Self-Review

- Spec coverage:
  - DAB voltage-oriented MPC without LVdc PI is covered by Task 3.
  - MMC 50-100 ms task prediction is covered by Task 4.
  - DAB real-time load plus 1-3 ms short prediction is covered by Task 5.
  - No-FF comparison and result reuse are covered by Task 4.
  - Plots, tables, code/model files, and GitHub push are covered by Task 6.

- Placeholder scan:
  - No task uses TBD/TODO/implement-later wording.
  - Every verification task has concrete commands and expected evidence.

- Type consistency:
  - Preview flags use scalar workspace variables.
  - Controller `DBG` channels are fixed-size numeric outputs.
  - Simulation scripts pass overrides through the existing `varOverride` mechanism.
