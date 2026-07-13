function results = run_forwardfeedback_cases(whichCases, stopTime, forceRun, saveOut)
%RUN_FORWARDFEEDBACK_CASES Run ForwardFeedback validation cases.
% whichCases: "step1", "step2", "step3", or "all".
if nargin < 1 || strlength(string(whichCases)) == 0
    whichCases = "all";
end
whichCases = lower(string(whichCases));
if nargin < 2 || isempty(stopTime)
    stopTime = 0.45;
end
if nargin < 3 || isempty(forceRun)
    forceRun = false;
end
if nargin < 4 || isempty(saveOut)
    saveOut = false;
end

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
addpath(genpath(repoRoot));
resultsDir = fullfile(repoRoot,'results','forwardfeedback');
if ~exist(resultsDir,'dir')
    mkdir(resultsDir);
end
initialStateFile = find_v001_initial_state(repoRoot);

base = no_ff_overrides();
if strlength(string(initialStateFile)) > 0
    base.V001_TimeOffset = 0.20;
end
caseList = strings(0,1);
if whichCases == "step1"
    caseList = "ff_step1_dab_voltage_mpc";
elseif whichCases == "step2"
    caseList = ["noff_voltage_mpc"; "ff_step2_mmc_task_preview"];
elseif whichCases == "step3"
    caseList = ["noff_voltage_mpc"; "ff_step2_mmc_task_preview"; "ff_step3_dab_short_preview"];
elseif whichCases == "all"
    caseList = ["ff_step1_dab_voltage_mpc"; "noff_voltage_mpc"; "ff_step2_mmc_task_preview"; "ff_step3_dab_short_preview"];
else
    error('ForwardFeedback:UnknownCaseSet','Unknown case set: %s',whichCases);
end

results = struct([]);
for k = 1:numel(caseList)
    name = caseList(k);
    ov = base;
    if name == "ff_step2_mmc_task_preview"
        ov.FF_EnableMmcLongPreview = 1.0;
    elseif name == "ff_step3_dab_short_preview"
        ov.FF_EnableMmcLongPreview = 1.0;
        ov.FF_EnableDabShortPreview = 1.0;
    end
    r = run_or_load_case(name,stopTime,forceRun,saveOut,ov,resultsDir,initialStateFile);
    if isempty(results)
        results = r;
    else
        results(k,1) = r;
    end
end

summaryPath = fullfile(resultsDir,'forwardfeedback_summary.csv');
write_forwardfeedback_summary(results,summaryPath);
fprintf('ForwardFeedback summary written to %s\n',summaryPath);
end

function ov = no_ff_overrides()
ov = struct();
ov.V001_MmcLoadFf = 1.15;
ov.V001_KpLv = 0.0;
ov.V001_KiLv = 0.0;
ov.V001_LvdcFastDampingEnable = 0.0;
ov.V001_KlvFastDamping = 0.0;
ov.V001_LvdcFastDampingLimitPu = 0.0;
ov.FF_EnableMmcLongPreview = 0.0;
ov.FF_EnableDabShortPreview = 0.0;
ov.FF_LongPreviewHorizon = 0.075;
ov.FF_ShortPreviewDelay = 0.002;
ov.FF_MmcPreviewGain = 0.55;
ov.FF_MmcPreviewPowerLimitPu = 0.25;
ov.FF_DabShortPreviewGain = 0.35;
ov.FF_DabShortPreviewLimitPu = 0.12;
ov.FF_TaskP0 = 0.30e6;
ov.FF_TaskP1 = 2.40e6;
ov.FF_TaskStart = 0.25;
ov.FF_TaskRamp = 0.10;
ov.FF_TaskStepTime = 0.32;
ov.FF_TaskStepWidth = 0.04;
ov.FF_TaskStepPower = 0.60e6;
ov.FF_VoltageMpcWeightV = 1.0;
ov.FF_VoltageMpcWeightP = 0.08;
ov.FF_VoltageMpcWeightPhi = 0.002;
ov.FF_VoltageMpcStep = 0.018;
ov.FF_LvCapEstimate = 720e-6*24;
end

function initialStateFile = find_v001_initial_state(repoRoot)
localCandidate = fullfile(repoRoot,'results','forwardfeedback','v001_stage3_dabmode1_timeoffset_op_0p20.mat');
if exist(localCandidate,'file')
    initialStateFile = localCandidate;
else
    initialStateFile = '';
end
if strlength(string(initialStateFile)) > 0
    fprintf('Using initial state %s\n',initialStateFile);
else
    fprintf('No v001 0.20 s initial state found; running from t=0.\n');
end
end

function r = run_or_load_case(caseName,stopTime,forceRun,saveOut,varOverride,resultsDir,initialStateFile)
metricsPath = fullfile(resultsDir,caseName + "_metrics.mat");
if ~forceRun && exist(metricsPath,'file')
    raw = load(metricsPath,'results');
    r = normalize_forwardfeedback_result(raw.results,caseName);
    fprintf('Reused %s\n',metricsPath);
    return;
end

saveTag = fullfile('..','results','forwardfeedback',char(caseName));
r = run_v001_stage3_candidate_revalidation('stage2',stopTime,saveTag,saveOut,1.0,initialStateFile,[],varOverride);
r = normalize_forwardfeedback_result(r,caseName);
results = r; %#ok<NASGU>
save(metricsPath,'results');
end

function r = normalize_forwardfeedback_result(r,caseName)
r.case = char(caseName);
r.ForwardFeedbackCase = char(caseName);
r.LVdc_2pct_pass = isfinite(r.Vlv_mean) && abs(r.Vlv_mean - 800.0) <= 16.0 && r.Vlv_pp <= 32.0;
end

function write_forwardfeedback_summary(results,summaryPath)
fields = {
    'case','DAB','VdcBus_mean','VdcBus_pp','Vlv_mean','Vlv_pp', ...
    'iA_rms','iA_peak','iB_rms','iB_peak','iC_rms','iC_peak', ...
    'arm_current_peak','FBSM_cap_min','FBSM_cap_max','FBSM_cap_std', ...
    'Vpri_min','Vpri_max','Vpri_std','Pload','P_DAB_ref', ...
    'P_DAB_actual_model','P_LV_inferred','phi_min','phi_max', ...
    'phi_saturation_ratio','Pcmd_sat_ratio','LVdc_2pct_pass','failure_class'};
n = numel(results);
data = cell(n,numel(fields));
for i = 1:n
    for j = 1:numel(fields)
        f = fields{j};
        if isfield(results(i),f)
            data{i,j} = results(i).(f);
        else
            data{i,j} = missing_value_for_field(f);
        end
    end
end
T = cell2table(data,'VariableNames',fields);
writetable(T,summaryPath);
end

function v = missing_value_for_field(fieldName)
if any(strcmp(fieldName,{'case','DAB','failure_class'}))
    v = "";
else
    v = NaN;
end
end
