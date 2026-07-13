function metadata = make_v003_common_operating_point(branchTime,forceRun)
%MAKE_V003_COMMON_OPERATING_POINT Create one preview-off branch state.
if nargin < 1 || isempty(branchTime)
    branchTime = 0.12;
end
if nargin < 2 || isempty(forceRun)
    forceRun = false;
end

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
addpath(genpath(repoRoot));
plant = v003_plant_config();
initCfg = init_v003_phase01_defaults();
previewStart = initCfg.FF_TaskStart-initCfg.FF_LongPreviewHorizon;
if branchTime >= previewStart
    error('V003:CommonOP:LateBranch', ...
        'branchTime %.6f must be earlier than preview start %.6f.', ...
        branchTime,previewStart);
end

opFile = plant.commonOpFile;
hashFile = plant.commonOpHashFile;
manifestFile = fullfile(fileparts(opFile),'common_op_manifest.json');
if ~forceRun && exist(opFile,'file') && exist(hashFile,'file')
    expectedHash = strtrim(fileread(hashFile));
    actualHash = v003_sha256_file(opFile);
    if ~strcmp(expectedHash,actualHash)
        error('V003:CommonOP:HashMismatch', ...
            'Existing common operating point hash does not match.');
    end
    raw = load(opFile,'metadata');
    metadata = raw.metadata;
    return;
end

audit = audit_v003_parameters();
if ~audit.pass
    error('V003:CommonOP:Audit','Parameter audit failed.');
end
sync_v003_phase01_baseline(false,plant.modelName,plant.controllerFile);
in = Simulink.SimulationInput(plant.modelName);
in = set_struct_variables(in,initCfg);
in = in.setVariable('FF_EnableMmcLongPreview',0.0);
in = in.setModelParameter('StopTime',num2str(branchTime,'%.16g'), ...
    'SimulationMode','normal','ReturnWorkspaceOutputs','on', ...
    'SaveFinalState','on','FinalStateName','xFinal', ...
    'SaveOperatingPoint','on');

simTic = tic;
out = sim(in);
elapsed = toc(simTic);
xFinal = out.xFinal;
startupSummary = extract_startup_summary(out,branchTime);

[~,gitSha] = system(sprintf('git -C "%s" rev-parse HEAD',repoRoot));
metadata = struct();
metadata.schema = 'v003_common_op_v1';
metadata.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
metadata.git_sha = strtrim(gitSha);
metadata.model = plant.modelName;
metadata.model_sha256 = v003_sha256_file(plant.modelFile);
metadata.controller_sha256 = v003_sha256_file(plant.controllerFile);
metadata.branch_time_s = branchTime;
metadata.preview_start_s = previewStart;
metadata.preview_enable = 0.0;
metadata.snapshot_start_time_s = xFinal.startTime;
metadata.snapshot_time_s = xFinal.snapshotTime;
metadata.xFinal_class = class(xFinal);
metadata.elapsed_s = elapsed;
metadata.startup = startupSummary;

if ~exist(fileparts(opFile),'dir')
    mkdir(fileparts(opFile));
end
save(opFile,'xFinal','metadata','startupSummary','-v7.3');
opHash = v003_sha256_file(opFile);
metadata.common_op_sha256 = opHash;
write_text(hashFile,opHash);
write_text(manifestFile,jsonencode(metadata,'PrettyPrint',true));
fprintf('Common OP: %s\nSHA256: %s\n',opFile,opHash);
end

function summary = extract_startup_summary(out,branchTime)
[tDbg,dbg] = v003_logged_signal(out,'log_DBG');
[tVlv,vlv] = v003_logged_signal(out,'log_Vlv');
armNames = {'log_iAP','log_iAL','log_iBP','log_iBL','log_iCP','log_iCL'};
arm = zeros(0,numel(armNames));
tArm = [];
for k = 1:numel(armNames)
    [tk,ik] = v003_logged_signal(out,armNames{k});
    if k == 1
        tArm = tk;
        arm = zeros(numel(tArm),numel(armNames));
    else
        assert(isequal(tArm,tk),'Arm-current log time bases differ.');
    end
    arm(:,k) = ik;
end
[rawPeak,row] = max(max(abs(arm),[],2));

summary = struct();
summary.window_s = [0 branchTime];
summary.raw_arm_current_peak_A = rawPeak;
summary.raw_arm_current_peak_time_s = tArm(row);
summary.raw_arm_current_peak_in_first_2ms_A = ...
    max(abs(arm(tArm <= 0.002,:)),[],'all');
summary.FBSM_min_V = min(dbg(:,11));
summary.FBSM_max_V = max(dbg(:,10));
summary.Vlv_min_V = min(vlv);
summary.Vlv_max_V = max(vlv);
summary.Vlv_pp_V = max(vlv)-min(vlv);
summary.preview_enable_max = max(abs(dbg(:,51)));
summary.preview_diagnostic_power_max_W = max(abs(dbg(:,56)));
summary.last_dbg_time_s = tDbg(end);
end

function in = set_struct_variables(in,values)
names = fieldnames(values);
for k = 1:numel(names)
    in = in.setVariable(names{k},values.(names{k}));
end
end

function write_text(fileName,value)
fid = fopen(fileName,'wt');
if fid < 0
    error('V003:CommonOP:Write','Cannot write %s.',fileName);
end
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',value);
end
