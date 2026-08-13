function [result,data,manifest] = run_v003_no_mvdc_baseline_validation()
%RUN_V003_NO_MVDC_BASELINE_VALIDATION Run the single required E7 baseline case.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
caseId = 'E7_no_mvdc_repaired_baseline_full_720uF';
statusFile = fullfile(repoRoot,'results','repaired_v003', ...
    'no_mvdc_baseline_validation_status.json');

status = base_status(caseId);
status.state = 'running';
status.started_utc = utc_now();
status.pid = feature('getpid');
status.controller_sha256 = v003_sha256_file(fullfile(repoRoot, ...
    'controllers','SST_Controller_v003_repaired.m'));
status.model_sha256 = v003_sha256_file(fullfile(repoRoot,'models', ...
    'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap.slx'));
write_json(statusFile,status);

cleanup = onCleanup(@() mark_interrupted_if_running(statusFile));
try
    [result,data,manifest] = run_v003_repaired_case(caseId);
    status.state = 'completed';
    status.completed_utc = utc_now();
    status.pass = logical(result.pass);
    status.failure_class = char(string(result.failure_class));
    status.elapsed_s = result.elapsed_s;
    status.metrics_csv = strrep(fullfile(repoRoot,'results', ...
        'repaired_v003',caseId,[caseId '_metrics.csv']),'\','/');
    status.manifest_json = strrep(fullfile(repoRoot,'results', ...
        'repaired_v003',caseId,[caseId '_manifest.json']),'\','/');
    write_json(statusFile,status);
    clear cleanup
catch errorObject
    status.state = 'failed';
    status.completed_utc = utc_now();
    status.failure_class = errorObject.identifier;
    status.failure_message = errorObject.message;
    write_json(statusFile,status);
    clear cleanup
    rethrow(errorObject);
end
end

function status = base_status(caseId)
status = struct('schema','v003_no_mvdc_baseline_run_status_v1', ...
    'case_id',caseId,'state','not_started','started_utc','', ...
    'completed_utc','','pid',0,'pass',false,'failure_class','', ...
    'failure_message','','elapsed_s',0.0,'metrics_csv','', ...
    'manifest_json','','controller_sha256','','model_sha256','');
end

function mark_interrupted_if_running(fileName)
if exist(fileName,'file') ~= 2
    return;
end
status = jsondecode(fileread(fileName));
if strcmp(char(string(status.state)),'running')
    status.state = 'interrupted';
    status.completed_utc = utc_now();
    status.failure_class = 'MATLAB process ended before case completion';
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
assert(fid >= 0,'V003:NoMvdcBaseline:StatusWrite', ...
    'Cannot write %s.',fileName);
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
end
