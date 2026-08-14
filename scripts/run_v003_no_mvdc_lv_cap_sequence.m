function summary = run_v003_no_mvdc_lv_cap_sequence(action)
%RUN_V003_NO_MVDC_LV_CAP_SEQUENCE Run exactly one C2 case per invocation.

if nargin < 1
    action = 'run';
end
plan = sequence_plan();
if strcmpi(char(string(action)),'plan')
    summary = plan;
    return;
end
assert(strcmpi(char(string(action)),'run'), ...
    'V003:LvCapSequence:Action','Action must be run or plan.');

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
statusFile = fullfile(repoRoot,'results','repaired_v003', ...
    'no_mvdc_lv_cap_sequence_status.json');
summaryFile = fullfile(repoRoot,'results','repaired_v003', ...
    'no_mvdc_lv_cap_sequence_metrics.csv');
plant = v003_repaired_plant();
controllerHash = v003_sha256_file(plant.controllerFile);
modelHash = v003_sha256_file(plant.modelFile);

baseline = load_verified_case(repoRoot,plan.baseline_case_id, ...
    plan.c2_per_module_uF(1),controllerHash,modelHash);
assert(logical(baseline.result.pass), ...
    'V003:LvCapSequence:BaselineFailed', ...
    'The 720 uF no-MVDC baseline has not passed the complete physical gate.');

rows = repmat(metric_row(baseline.result,plan.c2_per_module_uF(1)), ...
    numel(plan.c2_per_module_uF),1);
completedCount = 1;
firstMissingIndex = 0;
for caseIndex = 2:numel(plan.c2_per_module_uF)
    c2_uF = plan.c2_per_module_uF(caseIndex);
    caseId = sequence_case_id(caseIndex,c2_uF);
    cached = try_load_verified_case(repoRoot,caseId,c2_uF, ...
        controllerHash,modelHash);
    if isempty(cached)
        firstMissingIndex = caseIndex;
        break;
    end
    completedCount = caseIndex;
    rows(caseIndex) = metric_row(cached.result,c2_uF);
    if ~logical(cached.result.pass)
        summary = sequence_status(plan,controllerHash,modelHash);
        summary.state = 'stopped_on_first_failure';
        summary.completed_C2_per_module_uF = ...
            plan.c2_per_module_uF(1:completedCount);
        summary.last_case_pass = false;
        summary.last_failure_class = ...
            char(string(cached.result.failure_class));
        summary.smallest_full_gate_pass_C2_per_module_uF = ...
            smallest_pass(rows(1:completedCount));
        summary.first_failed_C2_per_module_uF = c2_uF;
        write_json(statusFile,summary);
        summary.metrics = struct2table(rows(1:completedCount));
        return;
    end
end

if firstMissingIndex == 0
    summary = sequence_status(plan,controllerHash,modelHash);
    summary.state = 'completed';
    summary.completed_C2_per_module_uF = plan.c2_per_module_uF;
    summary.smallest_full_gate_pass_C2_per_module_uF = ...
        smallest_pass(rows);
    write_json(statusFile,summary);
    summary.metrics = struct2table(rows);
    return;
end

status = sequence_status(plan,controllerHash,modelHash);
status.state = 'running';
status.started_utc = utc_now();
c2_uF = plan.c2_per_module_uF(firstMissingIndex);
caseId = sequence_case_id(firstMissingIndex,c2_uF);
status.current_case_id = caseId;
status.current_C2_per_module_uF = c2_uF;
status.completed_C2_per_module_uF = ...
    plan.c2_per_module_uF(1:completedCount);
write_json(statusFile,status);
cleanup = onCleanup(@() mark_interrupted_if_running(statusFile));

cfg = v003_repaired_cases(plan.baseline_case_id);
cfg.id = caseId;
cfg.label = sprintf(['No-MVDC task-preview full switching C2 ' ...
    'validation at %.0f uF/module'],c2_uF);
cfg.C2_F = c2_uF*1.0e-6;
[result,~,~] = run_v003_repaired_case(cfg);

completedCount = firstMissingIndex;
rows(firstMissingIndex) = metric_row(result,c2_uF);
writetable(struct2table(rows(1:completedCount)),summaryFile);
status.completed_C2_per_module_uF = ...
    plan.c2_per_module_uF(1:completedCount);
status.last_case_pass = logical(result.pass);
status.last_failure_class = char(string(result.failure_class));
status.completed_utc = utc_now();

status.smallest_full_gate_pass_C2_per_module_uF = ...
    smallest_pass(rows(1:completedCount));
if ~logical(result.pass)
    status.state = 'stopped_on_first_failure';
    status.first_failed_C2_per_module_uF = c2_uF;
elseif completedCount == numel(plan.c2_per_module_uF)
    status.state = 'completed';
    status.current_case_id = '';
    status.current_C2_per_module_uF = 0.0;
else
    status.state = 'ready_for_next_case';
    status.current_case_id = sequence_case_id(completedCount+1, ...
        plan.c2_per_module_uF(completedCount+1));
    status.current_C2_per_module_uF = ...
        plan.c2_per_module_uF(completedCount+1);
end
write_json(statusFile,status);
clear cleanup
summary = status;
summary.metrics = struct2table(rows(1:completedCount));
end

function plan = sequence_plan()
plan = struct();
plan.schema = 'v003_no_mvdc_lv_cap_sequence_plan_v2';
plan.baseline_case_id = 'E30_no_mvdc_repaired_preview_full_720uF';
plan.model_name = 'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
plan.c2_per_module_uF = [720 620 520 420 320 220 120 20];
plan.lvdc_band_V = [792 808];
plan.one_case_at_a_time = true;
plan.max_cases_per_invocation = 1;
plan.stop_on_first_failure = true;
plan.continuous_from_zero = true;
plan.operating_point_used = false;
end

function caseId = sequence_case_id(caseIndex,c2_uF)
caseId = sprintf('E%d_no_mvdc_preview_C2_%03duF_full', ...
    29+caseIndex,round(c2_uF));
end

function value = try_load_verified_case(repoRoot,caseId,c2_uF,controllerHash,modelHash)
manifestFile = fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '_manifest.json']);
if exist(manifestFile,'file') ~= 2
    value = [];
    return;
end
value = load_verified_case(repoRoot,caseId,c2_uF,controllerHash,modelHash);
end

function value = load_verified_case(repoRoot,caseId,c2_uF,controllerHash,modelHash)
manifestFile = fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '_manifest.json']);
assert(exist(manifestFile,'file') == 2, ...
    'V003:LvCapSequence:ManifestMissing','Missing %s.',manifestFile);
manifest = jsondecode(fileread(manifestFile));
assert(strcmpi(manifest.controller_sha256,controllerHash), ...
    'V003:LvCapSequence:ControllerHash','Stale controller result for %s.',caseId);
assert(strcmpi(manifest.model_sha256,modelHash), ...
    'V003:LvCapSequence:ModelHash','Stale model result for %s.',caseId);
assert(~logical(manifest.plant_capacitance.dedicated_mvdc_capacitor_present), ...
    'V003:LvCapSequence:MvdcCap','Case %s contains a dedicated MVDC capacitor.',caseId);
expectedC2 = c2_uF*1.0e-6;
assert(abs(manifest.plant_capacitance.C2_per_module_F-expectedC2) <= 1.0e-15, ...
    'V003:LvCapSequence:C2Mismatch','Wrong physical C2 in case %s.',caseId);
assert(abs(manifest.controller_lv_cap_estimate_F-24.0*expectedC2) <= 1.0e-12, ...
    'V003:LvCapSequence:ControllerC2Mismatch', ...
    'Controller and physical LV capacitance differ in case %s.',caseId);
assert(logical(manifest.start_time_s == 0.0) && ...
    ~logical(manifest.operating_point_used), ...
    'V003:LvCapSequence:InitialState','Case %s is not continuous from zero.',caseId);
value = struct('result',manifest.result,'manifest',manifest);
end

function row = metric_row(result,c2_uF)
row = struct();
row.case_id = string(result.case_id);
row.C2_per_module_uF = c2_uF;
row.Clv_equivalent_mF = 24.0*c2_uF/1000.0;
row.full_gate_pass = logical(result.pass);
row.failure_class = string(result.failure_class);
row.LVdc_min_V = result.task_vlv_min_V;
row.LVdc_max_V = result.task_vlv_max_V;
row.LVdc_pp_V = result.task_vlv_pp_V;
row.LVdc_max_abs_error_V = result.task_vlv_max_abs_error_V;
row.LVdc_1pct_pass = logical(result.task_strict_vlv_constraint_pass);
row.raw_arm_current_peak_A = result.arm_current_raw_peak_A;
row.Vpri_min_V = result.task_vpri_min_V;
row.Vpri_max_V = result.task_vpri_max_V;
row.Vpri_std_max_V = result.task_vpri_std_max_V;
row.phi_saturation_ratio = result.task_phi_saturation_mean;
row.Pcmd_saturation_ratio = result.task_power_command_saturation_mean;
end

function value = smallest_pass(rows)
passed = [rows.full_gate_pass];
if any(passed)
    c2 = [rows(passed).C2_per_module_uF];
    value = min(c2);
else
    value = NaN;
end
end

function status = sequence_status(plan,controllerHash,modelHash)
status = struct('schema','v003_no_mvdc_lv_cap_sequence_status_v2', ...
    'state','not_started','started_utc','','completed_utc','', ...
    'current_case_id','','current_C2_per_module_uF',0.0, ...
    'completed_C2_per_module_uF',zeros(1,0), ...
    'last_case_pass',false,'last_failure_class','', ...
    'smallest_full_gate_pass_C2_per_module_uF',NaN, ...
    'first_failed_C2_per_module_uF',NaN, ...
    'controller_sha256',controllerHash,'model_sha256',modelHash, ...
    'plan',plan);
end

function mark_interrupted_if_running(fileName)
if exist(fileName,'file') ~= 2
    return;
end
status = jsondecode(fileread(fileName));
if strcmp(char(string(status.state)),'running')
    status.state = 'interrupted';
    status.completed_utc = utc_now();
    status.last_failure_class = 'MATLAB process ended during capacitance sequence';
    write_json(fileName,status);
end
end

function value = utc_now()
value = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
end

function write_json(fileName,value)
folder = fileparts(fileName);
if ~exist(folder,'dir')
    mkdir(folder);
end
fid = fopen(fileName,'wt');
assert(fid >= 0,'V003:LvCapSequence:StatusWrite','Cannot write %s.',fileName);
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
end
