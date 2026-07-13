function env = capture_v003_environment()
%CAPTURE_V003_ENVIRONMENT Record the immutable v002 reference environment.

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
addpath(fullfile(repoRoot,'models'));
outDir = fullfile(repoRoot,'results','paper_v003','manifests');
if ~exist(outDir,'dir')
    mkdir(outDir);
end

mdl = 'TFFMMC_fullMMC_ISOPDAB_v002_all_MPC';
modelFile = fullfile(repoRoot,'models',[mdl '.slx']);
controllerFile = fullfile(repoRoot,'controllers', ...
    'MPC_PR_DAB_Controller_v002_all_mpc.m');
initFile = fullfile(repoRoot,'init','init_v002_all_mpc_defaults.m');
runnerFile = fullfile(repoRoot,'scripts','run_v002_all_mpc_ff.m');

load_system(modelFile);
cleanup = onCleanup(@() close_system(mdl,0));
powergui = find_system(mdl,'SearchDepth',1,'LookUnderMasks','all', ...
    'FollowLinks','on','Name','powergui');
if numel(powergui) ~= 1
    error('V003:Environment:PowerguiCount', ...
        'Expected exactly one powergui block; found %d.',numel(powergui));
end

env = struct();
env.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
env.repository = git_output(repoRoot,'rev-parse --show-toplevel');
env.v002_commit_sha = git_output(repoRoot,'rev-parse HEAD');
env.v002_freeze_tag = 'v002-pr1-reference';
env.branch = git_output(repoRoot,'branch --show-current');
matlabInfo = ver('MATLAB');
simulinkInfo = ver('Simulink');
env.matlab_release = version('-release');
env.matlab_version = matlabInfo.Version;
env.simulink_version = simulinkInfo.Version;
env.operating_system = system_dependent('getos');
env.computer_architecture = computer('arch');
env.cpu_identifier = getenv('PROCESSOR_IDENTIFIER');
env.logical_processor_count = str2double(getenv('NUMBER_OF_PROCESSORS'));
env.model = normalize_path(modelFile);
env.model_sha256 = sha256_file(modelFile);
env.controller = normalize_path(controllerFile);
env.controller_sha256 = sha256_file(controllerFile);
env.initializer = normalize_path(initFile);
env.initializer_sha256 = sha256_file(initFile);
env.runner = normalize_path(runnerFile);
env.runner_sha256 = sha256_file(runnerFile);
env.solver = get_param(mdl,'Solver');
env.solver_type = get_param(mdl,'SolverType');
env.fixed_step = get_param(mdl,'FixedStep');
env.powergui_block = powergui{1};
env.powergui_simulation_mode = get_param(powergui{1},'SimulationMode');
env.powergui_sample_time_s = str2double(get_param(powergui{1},'SampleTime'));

historyFile = fullfile(repoRoot,'results','forwardfeedback','all_mpc', ...
    'ff_all_mpc_metrics_stop0p350.csv');
history = readtable(historyFile,'TextType','string');
env.archived_v002_preview_elapsed_s = history.elapsed_sec(1);
env.archived_v002_runtime_source = normalize_path(historyFile);
env.archived_runtime_is_not_a_fair_v003_result = true;

jsonFile = fullfile(outDir,'environment.json');
write_text(jsonFile,jsonencode(env,'PrettyPrint',true));
fprintf('Wrote %s\n',jsonFile);
end

function value = git_output(repoRoot,args)
[status,value] = system(sprintf('git -C "%s" %s',repoRoot,args));
if status ~= 0
    error('V003:Environment:Git','git %s failed: %s',args,value);
end
value = strtrim(value);
end

function hash = sha256_file(fileName)
md = java.security.MessageDigest.getInstance('SHA-256');
fid = fopen(fileName,'rb');
if fid < 0
    error('V003:Environment:Read','Cannot read %s.',fileName);
end
cleanup = onCleanup(@() fclose(fid));
while true
    bytes = fread(fid,1024*1024,'*uint8');
    if isempty(bytes)
        break;
    end
    md.update(typecast(bytes,'int8'));
end
digest = typecast(md.digest(),'uint8');
hash = lower(reshape(dec2hex(digest,2).',1,[]));
end

function write_text(fileName,value)
fid = fopen(fileName,'wt');
if fid < 0
    error('V003:Environment:Write','Cannot write %s.',fileName);
end
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',value);
end

function value = normalize_path(value)
value = strrep(value,'\','/');
end
