function summary = run_v003_op_resume_audit(forceRun,options)
%RUN_V003_OP_RESUME_AUDIT Compare continuous and operating-point resume paths.

if nargin < 1
    forceRun = false;
end
if nargin < 2
    options = struct();
end
scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
addpath(genpath(repoRoot));

modelName = 'TFFMMC_fullMMC_ISOPDAB_v003_acdiag_v001';
modelFile = fullfile(repoRoot,'models',[modelName '.slx']);
controllerFile = fullfile(repoRoot,'controllers', ...
    'MPC_PR_DAB_Controller_v003_acdiag_v001.m');
branchTime = option_value(options,'branchTime',0.12);
stopTime = option_value(options,'stopTime',0.20);
sampleTime = option_value(options,'sampleTime',2.0e-6);
branchWindow = option_value(options,'branchWindow',[0.119 0.125]);
outDirName = option_value(options,'outDirName','op_resume');
outDir = fullfile(repoRoot,'results','physical_baseline_v003',outDirName);
if ~exist(outDir,'dir')
    mkdir(outDir);
end

continuousCache = fullfile(outDir,'continuous_0_to_0p20_compact.mat');
preCache = fullfile(outDir,'segmented_0_to_0p12_op_compact.mat');
resumeCache = fullfile(outDir,'resume_0p12_to_0p20_compact.mat');

% This is the sole controller/model synchronization in this runner. No
% chart write or sync operation is permitted after the OP is captured.
syncInfo = sync_v003_acdiag_v001('diagnostic',false,modelName);
if strcmp(get_param(modelName,'Dirty'),'on')
    save_system(modelName);
    syncInfo.model_saved = true;
end
sourceHash = v003_sha256_file(controllerFile);
modelHash = v003_sha256_file(modelFile);
chartHashBefore = current_chart_hash(modelName);
assert(strcmp(syncInfo.controller_file_sha256,sourceHash));
assert(strcmp(syncInfo.chart_text_sha256_after,chartHashBefore));

values = init_v003_phase01_defaults();
values.FF_EnableMmcLongPreview = 0.0;
values.V003_AcVoltageMode = 2.0;
values.V003_ActualP0 = 0.0;
values.V003_ActualP1 = 0.0;
values.V003_ActualStepPower = 0.0;
values.V003_ActualPmax = 0.0;
checksumBefore = model_checksum_string(modelName,values);

if ~forceRun && cache_is_current(continuousCache,modelHash,sourceHash)
    saved = load(continuousCache,'runData','stageMeta');
    continuous = saved.runData;
    continuousMeta = saved.stageMeta;
    fprintf('Loaded cached continuous 0 -> 0.20 s case.\n');
else
    fprintf('Running continuous 0 -> 0.20 s case.\n');
    in = base_input(modelName,values,stopTime);
    in = in.setModelParameter('SaveFinalState','off', ...
        'LoadInitialState','off');
    runTic = tic;
    out = sim(in);
    elapsed = toc(runTic);
    continuous = extract_run(out,branchWindow);
    continuousMeta = stage_metadata('continuous',elapsed,modelHash, ...
        sourceHash,chartHashBefore,continuous);
    runData = continuous; %#ok<NASGU>
    stageMeta = continuousMeta; %#ok<NASGU>
    save(continuousCache,'runData','stageMeta','-v7.3');
    clear out runData stageMeta
end

if ~forceRun && cache_is_current(preCache,modelHash,sourceHash)
    saved = load(preCache,'runData','xFinal','stageMeta');
    segmentedPre = saved.runData;
    xFinal = saved.xFinal;
    preMeta = saved.stageMeta;
    fprintf('Loaded cached segmented 0 -> 0.12 s OP.\n');
else
    fprintf('Running segmented pre-branch 0 -> 0.12 s and capturing OP.\n');
    in = base_input(modelName,values,branchTime);
    in = in.setModelParameter('SaveFinalState','on', ...
        'FinalStateName','xFinal','SaveOperatingPoint','on', ...
        'LoadInitialState','off');
    runTic = tic;
    out = sim(in);
    elapsed = toc(runTic);
    xFinal = out.xFinal;
    assert(abs(xFinal.snapshotTime-branchTime) <= sampleTime/10, ...
        'V003:OPResume:SnapshotTime', ...
        'OP snapshot %.9f differs from branch time %.9f.', ...
        xFinal.snapshotTime,branchTime);
    segmentedPre = extract_run(out,branchWindow);
    preMeta = stage_metadata('segmented_pre',elapsed,modelHash, ...
        sourceHash,chartHashBefore,segmentedPre);
    preMeta.op_class = class(xFinal);
    preMeta.op_start_time_s = xFinal.startTime;
    preMeta.op_snapshot_time_s = xFinal.snapshotTime;
    runData = segmentedPre; %#ok<NASGU>
    stageMeta = preMeta; %#ok<NASGU>
    save(preCache,'runData','xFinal','stageMeta','-v7.3');
    clear out runData stageMeta
end

assert(strcmp(current_chart_hash(modelName),chartHashBefore), ...
    'V003:OPResume:ChartChangedAfterOP', ...
    'Controller chart changed after OP capture.');
assert(strcmp(v003_sha256_file(modelFile),modelHash), ...
    'V003:OPResume:ModelChangedAfterOP', ...
    'Model file changed after OP capture.');

if ~forceRun && cache_is_current(resumeCache,modelHash,sourceHash)
    saved = load(resumeCache,'runData','stageMeta');
    resumed = saved.runData;
    resumeMeta = saved.stageMeta;
    fprintf('Loaded cached resume 0.12 -> 0.20 s case.\n');
else
    fprintf('Running OP resume 0.12 -> 0.20 s without controller resync.\n');
    in = base_input(modelName,values,stopTime);
    in = in.setVariable('v003ResumeState',xFinal);
    in = in.setModelParameter('SaveFinalState','off', ...
        'LoadInitialState','on','InitialState','v003ResumeState');
    runTic = tic;
    out = sim(in);
    elapsed = toc(runTic);
    resumed = extract_run(out,branchWindow);
    assert(resumed.time_start_s >= branchTime-sampleTime/10, ...
        'V003:OPResume:ResumeStart', ...
        'Resume output starts at %.9f instead of the OP time.', ...
        resumed.time_start_s);
    resumeMeta = stage_metadata('resume',elapsed,modelHash, ...
        sourceHash,chartHashBefore,resumed);
    runData = resumed; %#ok<NASGU>
    stageMeta = resumeMeta; %#ok<NASGU>
    save(resumeCache,'runData','stageMeta','-v7.3');
    clear out runData stageMeta
end

chartHashAfter = current_chart_hash(modelName);
checksumAfter = model_checksum_string(modelName,values);
assert(strcmp(chartHashAfter,chartHashBefore), ...
    'V003:OPResume:ChartHash','Controller chart hash changed during runs.');
assert(strcmp(checksumAfter,checksumBefore), ...
    'V003:OPResume:Checksum','Model checksum changed during runs.');

[summary,pwmTable,stateTable,boundaryTable,trajectoryTable] = ...
    analyze_runs(continuous,segmentedPre,resumed,branchTime,sampleTime);
summary.model_sha256 = string(modelHash);
summary.controller_sha256 = string(sourceHash);
summary.chart_sha256 = string(chartHashAfter);
summary.model_checksum = string(checksumAfter);
summary.controller_resync_after_op = false;
summary.continuous_runtime_s = continuousMeta.runtime_s;
summary.segmented_pre_runtime_s = preMeta.runtime_s;
summary.resume_runtime_s = resumeMeta.runtime_s;

summaryTable = struct2table(summary,'AsArray',true);
writetable(summaryTable,fullfile(outDir,'op_resume_summary.csv'));
writetable(pwmTable,fullfile(outDir,'pwm_hamming_v001.csv'));
writetable(stateTable,fullfile(outDir,'state_boundary_v001.csv'));
writetable(boundaryTable,fullfile(outDir,'six_arm_boundary_v001.csv'));
writetable(trajectoryTable,fullfile(outDir,'trajectory_equivalence_v001.csv'));
writetable(branch_table(continuous,'continuous'), ...
    fullfile(outDir,'continuous_branch_window.csv'));
writetable(branch_table(segmentedPre,'segmented_pre'), ...
    fullfile(outDir,'segmented_pre_branch_window.csv'));
writetable(branch_table(resumed,'resume'), ...
    fullfile(outDir,'resume_branch_window.csv'));

manifest = struct();
manifest.schema = 'v003_op_resume_audit_v1';
manifest.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
manifest.case = 'preview-off, DAB-off, load-off, AC mode A2';
manifest.branch_time_s = branchTime;
manifest.stop_time_s = stopTime;
manifest.sample_time_s = sampleTime;
manifest.branch_window_s = branchWindow;
manifest.sync_before_runs = syncInfo;
manifest.no_sync_after_op = true;
manifest.model_sha256 = modelHash;
manifest.controller_sha256 = sourceHash;
manifest.chart_sha256_before = chartHashBefore;
manifest.chart_sha256_after = chartHashAfter;
manifest.model_checksum_before = checksumBefore;
manifest.model_checksum_after = checksumAfter;
manifest.stage_metadata = struct('continuous',continuousMeta, ...
    'segmented_pre',preMeta,'resume',resumeMeta);
manifest.summary = summary;
manifest.outputs = struct( ...
    'summary_csv','op_resume_summary.csv', ...
    'pwm_hamming_csv','pwm_hamming_v001.csv', ...
    'state_boundary_csv','state_boundary_v001.csv', ...
    'six_arm_boundary_csv','six_arm_boundary_v001.csv', ...
    'trajectory_csv','trajectory_equivalence_v001.csv', ...
    'figure','op_resume_comparison.png');
write_json(fullfile(outDir,'op_resume_manifest.json'),manifest);
plot_audit(continuous,segmentedPre,resumed,pwmTable,summary, ...
    fullfile(outDir,'op_resume_comparison.png'),branchTime);

disp(summaryTable(:,{'continuous_raw_arm_peak_A', ...
    'continuous_raw_arm_peak_time_s','resume_first_step_time_s', ...
    'resume_first_step_arm_envelope_A','continuous_same_time_arm_envelope_A', ...
    'resume_window_peak_A','continuous_same_window_peak_A', ...
    'resume_extra_peak_pct','pwm_resume_total_hamming', ...
    'trajectory_max_ripple_ratio','op_resume_equivalence_pass'}));
if bdIsLoaded(modelName)
    close_system(modelName,0);
end
end

function in = base_input(modelName,values,stopTime)
in = Simulink.SimulationInput(modelName);
names = fieldnames(values);
for k = 1:numel(names)
    in = in.setVariable(names{k},values.(names{k}));
end
in = in.setModelParameter('StopTime',num2str(stopTime,'%.16g'), ...
    'SimulationMode','normal','ReturnWorkspaceOutputs','on');
end

function runData = extract_run(out,window)
[tDbg,dbg] = v003_logged_signal(out,'log_DBG');
assert(size(dbg,2) >= 183,'V003:OPResume:DBGSize', ...
    'Expected at least 183 DBG channels, found %d.',size(dbg,2));
mask = tDbg >= window(1)-1e-12 & tDbg <= window(2)+1e-12;
assert(any(mask),'V003:OPResume:Window','Requested branch window is empty.');
tBranch = tDbg(mask);

armNames = {'log_iAP','log_iAL','log_iBP','log_iBL','log_iCP','log_iCL'};
arm = zeros(numel(tBranch),6);
rawPeak = 0.0;
rawPeakTime = NaN;
first2msPeak = 0.0;
startupAt2us = zeros(1,6);
for k = 1:6
    [tk,xk] = v003_logged_signal(out,armNames{k});
    xk = xk(:,1);
    [phasePeak,row] = max(abs(xk));
    if phasePeak > rawPeak
        rawPeak = phasePeak;
        rawPeakTime = tk(row);
    end
    firstMask = tk <= 0.002+1e-12;
    if any(firstMask)
        first2msPeak = max(first2msPeak,max(abs(xk(firstMask))));
    end
    if tk(1) <= 2e-6 && tk(end) >= 2e-6
        startupAt2us(k) = aligned(tk,xk,2e-6);
    else
        startupAt2us(k) = NaN;
    end
    arm(:,k) = aligned(tk,xk,tBranch);
end

[tI,iabc] = v003_logged_signal(out,'log_Iabc_raw');
iabc = aligned(tI,iabc,tBranch);
[tVpri,vpri] = v003_logged_signal(out,'log_Vpri');
vpri = aligned(tVpri,vpri,tBranch);
[tVdc,vdc] = v003_logged_signal(out,'log_Vdc');
vdc = aligned(tVdc,vdc,tBranch);
[tVlv,vlv] = v003_logged_signal(out,'log_Vlv');
vlv = aligned(tVlv,vlv,tBranch);

capNames = {'log_VaP','log_VaL','log_VbP','log_VbL','log_VcP','log_VcL'};
caps = zeros(numel(tBranch),132);
capOffset = 0;
fullCapMin = inf;
fullCapMax = -inf;
for k = 1:6
    [tk,xk] = v003_logged_signal(out,capNames{k});
    fullCapMin = min(fullCapMin,min(xk,[],'all'));
    fullCapMax = max(fullCapMax,max(xk,[],'all'));
    caps(:,capOffset+(1:22)) = aligned(tk,xk,tBranch);
    capOffset = capOffset+22;
end

runData = struct();
runData.time_start_s = tDbg(1);
runData.time_end_s = tDbg(end);
runData.raw_arm_peak_A = rawPeak;
runData.raw_arm_peak_time_s = rawPeakTime;
runData.first_2ms_arm_peak_A = first2msPeak;
runData.arm_at_2us_A = startupAt2us;
runData.FBSM_full_min_V = fullCapMin;
runData.FBSM_full_max_V = fullCapMax;
runData.branch = struct();
runData.branch.t = tBranch;
runData.branch.dbg = dbg(mask,:);
runData.branch.arm = arm;
runData.branch.iabc = iabc;
runData.branch.vpri = vpri;
runData.branch.vdc = vdc;
runData.branch.vlv = vlv(:,1);
runData.branch.caps = caps;
runData.branch.fbsm_energy_J = 0.5*1.8e-3*sum(caps.^2,2);
runData.branch.fbsm_min_V = min(caps,[],2);
runData.branch.fbsm_max_V = max(caps,[],2);
end

function [summary,pwmTable,stateTable,boundaryTable,trajectoryTable] = ...
        analyze_runs(continuous,pre,resumed,branchTime,sampleTime)
tol = sampleTime/10;
cBefore = find(continuous.branch.t <= branchTime+tol,1,'last');
cAfter = find(continuous.branch.t > branchTime+tol,1,'first');
sBefore = find(pre.branch.t <= branchTime+tol,1,'last');
rInitial = find(abs(resumed.branch.t-branchTime) <= tol,1,'first');
rAfter = find(resumed.branch.t > branchTime+tol,1,'first');
assert(~isempty(cBefore) && ~isempty(cAfter) && ~isempty(sBefore) && ...
    ~isempty(rInitial) && ~isempty(rAfter),'V003:OPResume:BoundarySamples', ...
    'Could not locate all boundary samples.');

resumeTime = resumed.branch.t(rAfter);
[~,cMatch] = min(abs(continuous.branch.t-resumeTime));
assert(abs(continuous.branch.t(cMatch)-resumeTime) <= tol, ...
    'V003:OPResume:TimeMatch','Continuous run lacks resume-time sample.');
twoMicrosecondTime = branchTime+2.0e-6;
[~,rPlus2us] = min(abs(resumed.branch.t-twoMicrosecondTime));
[~,cPlus2us] = min(abs(continuous.branch.t-twoMicrosecondTime));
assert(abs(resumed.branch.t(rPlus2us)-twoMicrosecondTime) <= tol && ...
    abs(continuous.branch.t(cPlus2us)-twoMicrosecondTime) <= tol, ...
    'V003:OPResume:TwoMicrosecondSample', ...
    'The exact branch + 2 us samples are missing.');

pwmNames = ["PWMAP1","PWMAP2","PWMAP3","PWMAP4", ...
    "PWMAL1","PWMAL2","PWMAL3","PWMAL4", ...
    "PWMBP1","PWMBP2","PWMBP3","PWMBP4", ...
    "PWMBL1","PWMBL2","PWMBL3","PWMBL4", ...
    "PWMCP1","PWMCP2","PWMCP3","PWMCP4", ...
    "PWMCL1","PWMCL2","PWMCL3","PWMCL4", ...
    "DABPWM1","DABPWM2","DABPWM3","DABPWM4"].';
width = [22*ones(24,1);24*ones(4,1)];
cols = 142:169;
cCodeBefore = continuous.branch.dbg(cBefore,cols).';
cCodeAfter = continuous.branch.dbg(cAfter,cols).';
sCodeBefore = pre.branch.dbg(sBefore,cols).';
rCodeInitial = resumed.branch.dbg(rInitial,cols).';
rCodeAfter = resumed.branch.dbg(rAfter,cols).';
rCodePlus2us = resumed.branch.dbg(rPlus2us,cols).';
cCodePlus2us = continuous.branch.dbg(cPlus2us,cols).';
cTransition = hamming_vector(cCodeBefore,cCodeAfter,width);
rInitialTransition = hamming_vector(sCodeBefore,rCodeInitial,width);
rInitialVersusContinuous = hamming_vector(rCodeInitial,cCodeBefore,width);
rTransition = hamming_vector(sCodeBefore,rCodeAfter,width);
rVersusContinuous = hamming_vector(rCodeAfter,cCodeAfter,width);
rVersusContinuousPlus2us = hamming_vector(rCodePlus2us,cCodePlus2us,width);
pwmTable = table(pwmNames,width,sCodeBefore,rCodeInitial,rInitialTransition, ...
    rInitialVersusContinuous,rCodeAfter,rTransition, ...
    cCodeBefore,cCodeAfter,cTransition,rVersusContinuous, ...
    rCodePlus2us,cCodePlus2us,rVersusContinuousPlus2us, ...
    'VariableNames',{'pwm_vector','width_bits','segmented_before_code', ...
    'resume_initial_code','resume_initial_transition_hamming', ...
    'resume_initial_vs_continuous_hamming', ...
    'resume_after_code','resume_transition_hamming', ...
    'continuous_before_code','continuous_after_code', ...
    'continuous_transition_hamming','resume_vs_continuous_after_hamming', ...
    'resume_plus_2us_code','continuous_plus_2us_code', ...
    'resume_vs_continuous_plus_2us_hamming'});

[stateNames,stateChannels] = state_map();
stateTable = table(stateNames,stateChannels, ...
    pre.branch.dbg(sBefore,stateChannels).', ...
    resumed.branch.dbg(rAfter,stateChannels).', ...
    continuous.branch.dbg(cBefore,stateChannels).', ...
    continuous.branch.dbg(cAfter,stateChannels).', ...
    'VariableNames',{'state','dbg_channel','segmented_before', ...
    'resume_after','continuous_before','continuous_after'});
stateTable.resume_transition_delta = ...
    stateTable.resume_after-stateTable.segmented_before;
stateTable.continuous_transition_delta = ...
    stateTable.continuous_after-stateTable.continuous_before;
stateTable.resume_vs_continuous_after_delta = ...
    stateTable.resume_after-stateTable.continuous_after;
stateTable.resume_initial = resumed.branch.dbg(rInitial,stateChannels).';
stateTable.resume_initial_vs_segmented_delta = ...
    stateTable.resume_initial-stateTable.segmented_before;
stateTable.resume_initial_vs_continuous_delta = ...
    stateTable.resume_initial-stateTable.continuous_before;
stateTable.resume_plus_2us = resumed.branch.dbg(rPlus2us,stateChannels).';
stateTable.continuous_plus_2us = ...
    continuous.branch.dbg(cPlus2us,stateChannels).';
stateTable.resume_vs_continuous_plus_2us_delta = ...
    stateTable.resume_plus_2us-stateTable.continuous_plus_2us;

labels = ["continuous_before";"continuous_after"; ...
    "segmented_before";"resume_initial";"resume_after"; ...
    "continuous_plus_2us";"resume_plus_2us"];
times = [continuous.branch.t(cBefore);continuous.branch.t(cAfter); ...
    pre.branch.t(sBefore);resumed.branch.t(rInitial);resumed.branch.t(rAfter); ...
    continuous.branch.t(cPlus2us);resumed.branch.t(rPlus2us)];
armValues = [continuous.branch.arm(cBefore,:);continuous.branch.arm(cAfter,:); ...
    pre.branch.arm(sBefore,:);resumed.branch.arm(rInitial,:); ...
    resumed.branch.arm(rAfter,:); ...
    continuous.branch.arm(cPlus2us,:);resumed.branch.arm(rPlus2us,:)];
iValues = [continuous.branch.iabc(cBefore,:);continuous.branch.iabc(cAfter,:); ...
    pre.branch.iabc(sBefore,:);resumed.branch.iabc(rInitial,:); ...
    resumed.branch.iabc(rAfter,:); ...
    continuous.branch.iabc(cPlus2us,:);resumed.branch.iabc(rPlus2us,:)];
nValues = [continuous.branch.dbg(cBefore,97:102); ...
    continuous.branch.dbg(cAfter,97:102);pre.branch.dbg(sBefore,97:102); ...
    resumed.branch.dbg(rInitial,97:102);resumed.branch.dbg(rAfter,97:102); ...
    continuous.branch.dbg(cPlus2us,97:102); ...
    resumed.branch.dbg(rPlus2us,97:102)];
boundaryTable = table(labels,times,armValues(:,1),armValues(:,2), ...
    armValues(:,3),armValues(:,4),armValues(:,5),armValues(:,6), ...
    iValues(:,1),iValues(:,2),iValues(:,3),nValues(:,1),nValues(:,2), ...
    nValues(:,3),nValues(:,4),nValues(:,5),nValues(:,6), ...
    'VariableNames',{'location','time_s','iAP_A','iAL_A','iBP_A','iBL_A', ...
    'iCP_A','iCL_A','iA_A','iB_A','iC_A','nAP','nAL','nBP','nBL','nCP','nCL'});

postMask = resumed.branch.t > branchTime+tol;
tPost = resumed.branch.t(postMask);
cArm = aligned(continuous.branch.t,continuous.branch.arm,tPost);
cIabc = aligned(continuous.branch.t,continuous.branch.iabc,tPost);
cCaps = aligned(continuous.branch.t,continuous.branch.caps,tPost);
cVpri = aligned(continuous.branch.t,continuous.branch.vpri,tPost);
cVlv = aligned(continuous.branch.t,continuous.branch.vlv,tPost);
cMvdc = aligned(continuous.branch.t,continuous.branch.dbg(:,1),tPost);
cEnergy = aligned(continuous.branch.t,continuous.branch.fbsm_energy_J,tPost);
rArm = resumed.branch.arm(postMask,:);
rIabc = resumed.branch.iabc(postMask,:);
rCaps = resumed.branch.caps(postMask,:);
rVpri = resumed.branch.vpri(postMask,:);
rVlv = resumed.branch.vlv(postMask);
rMvdc = resumed.branch.dbg(postMask,1);
rEnergy = resumed.branch.fbsm_energy_J(postMask);

signalName = ["six_arm_current";"Iabc";"all_FBSM_voltage"; ...
    "all_Vpri_voltage";"LVdc";"Vpri_sum_MVDC_estimate";"FBSM_energy"];
maxAbsDifference = [max(abs(rArm-cArm),[],'all'); ...
    max(abs(rIabc-cIabc),[],'all');max(abs(rCaps-cCaps),[],'all'); ...
    max(abs(rVpri-cVpri),[],'all');max(abs(rVlv-cVlv)); ...
    max(abs(rMvdc-cMvdc));max(abs(rEnergy-cEnergy))];
continuousRipple = [max(span_columns(cArm));max(span_columns(cIabc)); ...
    max(span_columns(cCaps));max(span_columns(cVpri));span(cVlv); ...
    span(cMvdc);span(cEnergy)];
rippleRatio = maxAbsDifference./max(continuousRipple,1e-12);
pass = rippleRatio < 0.01;
trajectoryTable = table(signalName,maxAbsDifference,continuousRipple, ...
    rippleRatio,pass,'VariableNames',{'signal','max_abs_difference', ...
    'continuous_normal_ripple','difference_to_ripple_ratio','pass_lt_1pct'});

resumePeakMask = resumed.branch.t > branchTime+tol & ...
    resumed.branch.t <= branchTime+0.002+tol;
continuousPeakMask = continuous.branch.t > branchTime+tol & ...
    continuous.branch.t <= branchTime+0.002+tol;
resumeEnvelope = max(abs(resumed.branch.arm),[],2);
continuousEnvelope = max(abs(continuous.branch.arm),[],2);
resumeWindowPeak = max(resumeEnvelope(resumePeakMask));
continuousWindowPeak = max(continuousEnvelope(continuousPeakMask));

summary = struct();
summary.schema = "v003_op_resume_summary_v1";
summary.case = "preview-off_DAB-off_load-off_A2";
summary.branch_time_s = branchTime;
summary.continuous_raw_arm_peak_A = continuous.raw_arm_peak_A;
summary.continuous_raw_arm_peak_time_s = continuous.raw_arm_peak_time_s;
summary.continuous_first_2ms_arm_peak_A = continuous.first_2ms_arm_peak_A;
summary.continuous_arm_envelope_at_2us_A = max(abs(continuous.arm_at_2us_A));
summary.resume_raw_arm_peak_A = resumed.raw_arm_peak_A;
summary.resume_raw_arm_peak_time_s = resumed.raw_arm_peak_time_s;
summary.resume_first_step_time_s = resumeTime;
summary.resume_first_step_arm_envelope_A = ...
    max(abs(resumed.branch.arm(rAfter,:)));
summary.continuous_same_time_arm_envelope_A = ...
    max(abs(continuous.branch.arm(cMatch,:)));
summary.resume_first_step_arm_max_abs_difference_A = ...
    max(abs(resumed.branch.arm(rAfter,:)-continuous.branch.arm(cMatch,:)));
summary.resume_plus_2us_time_s = resumed.branch.t(rPlus2us);
summary.resume_plus_2us_arm_envelope_A = ...
    max(abs(resumed.branch.arm(rPlus2us,:)));
summary.continuous_plus_2us_arm_envelope_A = ...
    max(abs(continuous.branch.arm(cPlus2us,:)));
summary.resume_plus_2us_arm_max_abs_difference_A = max(abs( ...
    resumed.branch.arm(rPlus2us,:)-continuous.branch.arm(cPlus2us,:)));
summary.resume_plus_2us_extra_pct = 100.0*( ...
    summary.resume_plus_2us_arm_envelope_A- ...
    summary.continuous_plus_2us_arm_envelope_A)/ ...
    max(summary.continuous_plus_2us_arm_envelope_A,1.0);
summary.resume_window_peak_A = resumeWindowPeak;
summary.continuous_same_window_peak_A = continuousWindowPeak;
summary.resume_extra_peak_pct = 100.0* ...
    (resumeWindowPeak-continuousWindowPeak)/max(continuousWindowPeak,1.0);
summary.resume_only_gt10pct_extra_peak = ...
    resumeWindowPeak > 1.10*continuousWindowPeak;
continuousInclusiveMask = continuous.branch.t >= branchTime-tol & ...
    continuous.branch.t <= branchTime+0.002+tol;
continuousInclusivePeak = max(continuousEnvelope(continuousInclusiveMask));
summary.resume_boundary_inclusive_peak_A = resumed.raw_arm_peak_A;
summary.continuous_boundary_inclusive_peak_A = continuousInclusivePeak;
summary.resume_boundary_inclusive_extra_pct = 100.0* ...
    (resumed.raw_arm_peak_A-continuousInclusivePeak)/ ...
    max(continuousInclusivePeak,1.0);
summary.resume_any_gt10pct_extra_peak = ...
    resumed.raw_arm_peak_A > 1.10*continuousInclusivePeak;
summary.pwm_resume_total_hamming = sum(rTransition);
summary.pwm_resume_initial_total_hamming = sum(rInitialTransition);
summary.pwm_resume_initial_vs_continuous_total_hamming = ...
    sum(rInitialVersusContinuous);
summary.pwm_continuous_total_hamming = sum(cTransition);
summary.pwm_resume_vs_continuous_total_hamming = sum(rVersusContinuous);
summary.pwm_resume_vs_continuous_plus_2us_total_hamming = ...
    sum(rVersusContinuousPlus2us);
summary.pwm_resume_max_vector_hamming = max(rTransition);
summary.pwm_resume_initial_max_vector_hamming = max(rInitialTransition);
summary.pwm_resume_vs_continuous_max_vector_hamming = ...
    max(rVersusContinuous);
summary.pwm_resume_vs_continuous_plus_2us_max_vector_hamming = ...
    max(rVersusContinuousPlus2us);
summary.insertion_resume_max_abs_delta = max(abs( ...
    resumed.branch.dbg(rAfter,97:102)-pre.branch.dbg(sBefore,97:102)));
summary.insertion_resume_initial_max_abs_delta = max(abs( ...
    resumed.branch.dbg(rInitial,97:102)-pre.branch.dbg(sBefore,97:102)));
summary.insertion_resume_vs_continuous_max_abs_delta = max(abs( ...
    resumed.branch.dbg(rAfter,97:102)-continuous.branch.dbg(cAfter,97:102)));
summary.arm_ref_resume_max_abs_delta_V = max(abs( ...
    resumed.branch.dbg(rAfter,103:108)-pre.branch.dbg(sBefore,103:108)));
summary.arm_ref_resume_initial_max_abs_delta_V = max(abs( ...
    resumed.branch.dbg(rInitial,103:108)-pre.branch.dbg(sBefore,103:108)));
summary.arm_ref_resume_vs_continuous_max_abs_delta_V = max(abs( ...
    resumed.branch.dbg(rAfter,103:108)-continuous.branch.dbg(cAfter,103:108)));
summary.pHold_resume_delta_W = resumed.branch.dbg(rAfter,109)- ...
    pre.branch.dbg(sBefore,109);
summary.pHold_resume_vs_continuous_delta_W = ...
    resumed.branch.dbg(rAfter,109)-continuous.branch.dbg(cAfter,109);
summary.phiHold_resume_max_abs_delta_rad = max(abs( ...
    resumed.branch.dbg(rAfter,113:136)-pre.branch.dbg(sBefore,113:136)));
summary.phiHold_resume_vs_continuous_max_abs_delta_rad = max(abs( ...
    resumed.branch.dbg(rAfter,113:136)-continuous.branch.dbg(cAfter,113:136)));
summary.filter_timestamp_resume_max_abs_delta_s = max(abs( ...
    resumed.branch.dbg(rAfter,[112 137 139 140 141])- ...
    pre.branch.dbg(sBefore,[112 137 139 140 141])));
summary.controller_state_resume_vs_continuous_max_abs_delta = ...
    max(abs(stateTable.resume_vs_continuous_after_delta));
summary.trajectory_max_ripple_ratio = max(rippleRatio);
summary.trajectory_all_lt_1pct_ripple = all(pass);
summary.carrier_phase_applicable = false;
summary.carrier_phase_note = "MMC uses NLM without a carrier; packed gate vectors are compared exactly";
summary.continuous_FBSM_full_min_V = continuous.FBSM_full_min_V;
summary.continuous_FBSM_full_max_V = continuous.FBSM_full_max_V;
summary.raw_startup_1p2kA_gate_pass = continuous.raw_arm_peak_A <= 1200.0;
summary.op_resume_equivalence_pass = all(pass) && ...
    ~summary.resume_only_gt10pct_extra_peak && ...
    ~summary.resume_any_gt10pct_extra_peak && ...
    summary.pwm_resume_initial_vs_continuous_total_hamming == 0 && ...
    summary.pwm_resume_vs_continuous_total_hamming == 0 && ...
    summary.pwm_resume_vs_continuous_plus_2us_total_hamming == 0;
end

function T = branch_table(runData,segment)
b = runData.branch;
n = numel(b.t);
T = table(repmat(string(segment),n,1),b.t,b.arm(:,1),b.arm(:,2), ...
    b.arm(:,3),b.arm(:,4),b.arm(:,5),b.arm(:,6),b.iabc(:,1), ...
    b.iabc(:,2),b.iabc(:,3),b.vlv,max(b.vdc,[],2)-min(b.vdc,[],2), ...
    b.dbg(:,1),b.fbsm_energy_J,b.fbsm_min_V,b.fbsm_max_V, ...
    b.dbg(:,97),b.dbg(:,98),b.dbg(:,99),b.dbg(:,100), ...
    b.dbg(:,101),b.dbg(:,102),b.dbg(:,109),b.dbg(:,110), ...
    b.dbg(:,111),b.dbg(:,112),b.dbg(:,137),b.dbg(:,138), ...
    b.dbg(:,139),b.dbg(:,140),b.dbg(:,141), ...
    'VariableNames',{'segment','time_s','iAP_A','iAL_A','iBP_A','iBL_A', ...
    'iCP_A','iCL_A','iA_A','iB_A','iC_A','LVdc_V','Vdc_vector_spread_V', ...
    'Vpri_sum_MVDC_estimate_V','FBSM_energy_J','FBSM_min_V','FBSM_max_V', ...
    'nAP','nAL','nBP','nBL','nCP','nCL','pHold_W','pGridFilt_W', ...
    'mmc_control_time_s','mmc_filter_time_s','dab_control_time_s', ...
    'lv_filter_state_V','lv_filter_time_s','circ_filter_time_s', ...
    'ac_filter_time_s'});

T = [T array2table(b.vpri,'VariableNames',indexed_names('Vpri',24))];
T = [T array2table(b.caps,'VariableNames',cap_names())];
T = [T array2table(b.dbg(:,113:136), ...
    'VariableNames',indexed_names('phiHold',24))];
T = [T array2table(b.dbg(:,142:169), ...
    'VariableNames',indexed_names('PWMpacked',28))];
T = [T array2table(b.dbg(:,173:178), ...
    'VariableNames',indexed_names('circState',6))];
T = [T array2table(b.dbg(:,179:183), ...
    'VariableNames',indexed_names('acFilterState',5))];
end

function names = indexed_names(prefix,n)
names = strings(1,n);
for k = 1:n
    names(k) = sprintf('%s_%02d',prefix,k);
end
end

function names = cap_names()
arms = {'VaP','VaL','VbP','VbL','VcP','VcL'};
names = strings(1,132);
offset = 0;
for arm = 1:6
    for cellIndex = 1:22
        names(offset+cellIndex) = sprintf('%s_%02d',arms{arm},cellIndex);
    end
    offset = offset+22;
end
end

function [names,channels] = state_map()
names = ["nAP","nAL","nBP","nBL","nCP","nCL", ...
    "vArmRefAP","vArmRefAL","vArmRefBP","vArmRefBL", ...
    "vArmRefCP","vArmRefCL","pHold","pGridFilt", ...
    "mmcControlTime","mmcFilterTime"].';
channels = (97:112).';
phiNames = indexed_names('phiHold',24).';
names = [names;phiNames;"dabControlTime";"lvFilterState"; ...
    "lvFilterTime";"circFilterTime";"acFilterTime"];
channels = [channels;(113:136).';(137:141).'];
circNames = indexed_names('circState',6).';
acNames = indexed_names('acFilterState',5).';
names = [names;circNames;acNames];
channels = [channels;(173:178).';(179:183).'];
end

function d = hamming_vector(a,b,width)
d = zeros(numel(a),1);
for k = 1:numel(a)
    changed = bitxor(uint32(round(a(k))),uint32(round(b(k))));
    d(k) = sum(bitget(changed,1:width(k)));
end
end

function y = aligned(t,x,target)
t = t(:);
targetShape = size(target);
target = target(:);
[tu,indices] = unique(t,'last');
xu = x(indices,:);
if numel(tu) == 1
    y = repmat(xu,numel(target),1);
else
    y = interp1(tu,xu,target,'linear','extrap');
end
if isvector(x) && isscalar(targetShape)
    y = y(:);
end
end

function values = span_columns(x)
values = max(x,[],1)-min(x,[],1);
end

function value = span(x)
value = max(x)-min(x);
end

function meta = stage_metadata(id,runtime,modelHash,controllerHash,chartHash,runData)
meta = struct();
meta.stage = id;
meta.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
meta.runtime_s = runtime;
meta.model_sha256 = modelHash;
meta.controller_sha256 = controllerHash;
meta.chart_sha256 = chartHash;
meta.time_start_s = runData.time_start_s;
meta.time_end_s = runData.time_end_s;
meta.raw_arm_peak_A = runData.raw_arm_peak_A;
meta.raw_arm_peak_time_s = runData.raw_arm_peak_time_s;
end

function tf = cache_is_current(fileName,modelHash,controllerHash)
tf = false;
if exist(fileName,'file') ~= 2
    return;
end
try
    saved = load(fileName,'stageMeta');
    tf = strcmp(saved.stageMeta.model_sha256,modelHash) && ...
        strcmp(saved.stageMeta.controller_sha256,controllerHash);
catch
    tf = false;
end
end

function hash = current_chart_hash(modelName)
load_system(modelName);
rt = sfroot;
chart = find(rt,'-isa','Stateflow.EMChart', ...
    'Path',[modelName '/MPC_PR_SPS_Controller']);
assert(numel(chart) == 1,'V003:OPResume:ChartCount', ...
    'Expected exactly one controller chart.');
hash = sha256_text(chart.Script);
end

function hash = sha256_text(value)
value = strrep(value,sprintf('\r\n'),sprintf('\n'));
value = strrep(value,sprintf('\r'),sprintf('\n'));
md = java.security.MessageDigest.getInstance('SHA-256');
bytes = unicode2native(value,'UTF-8');
md.update(typecast(uint8(bytes),'int8'));
digest = typecast(md.digest(),'uint8');
hash = lower(reshape(dec2hex(digest,2).',1,[]));
end

function value = model_checksum_string(modelName,values)
names = fieldnames(values);
existed = false(numel(names),1);
oldValues = cell(numel(names),1);
for k = 1:numel(names)
    existed(k) = evalin('base',sprintf('exist(''%s'',''var'') == 1',names{k}));
    if existed(k)
        oldValues{k} = evalin('base',names{k});
    end
    assignin('base',names{k},values.(names{k}));
end
cleanup = onCleanup(@() restore_base_variables(names,existed,oldValues)); %#ok<NASGU>
checksum = Simulink.BlockDiagram.getChecksum(modelName);
if isstruct(checksum) && isfield(checksum,'Value')
    rawValue = checksum.Value;
elseif isnumeric(checksum)
    rawValue = checksum;
else
    rawValue = [];
end
if isempty(rawValue)
    value = char(join(string(checksum),''));
else
    value = lower(sprintf('%08x',uint32(rawValue(:).')));
end
end

function restore_base_variables(names,existed,oldValues)
for k = 1:numel(names)
    if existed(k)
        assignin('base',names{k},oldValues{k});
    else
        evalin('base',sprintf('clear(''%s'')',names{k}));
    end
end
end

function plot_audit(continuous,pre,resumed,pwmTable,summary,fileName,branchTime)
fig = figure('Visible','off','Color','w','Position',[100 100 1500 950]);
tiledlayout(fig,2,2,'Padding','compact','TileSpacing','compact');
nexttile; hold on; grid on;
cEnvelope = max(abs(continuous.branch.arm),[],2);
rEnvelope = max(abs(resumed.branch.arm),[],2);
plot(continuous.branch.t,cEnvelope,'Color',[0.15 0.45 0.75], ...
    'DisplayName','continuous');
plot(resumed.branch.t,rEnvelope,'Color',[0.80 0.20 0.15], ...
    'DisplayName','OP resume');
xline(branchTime,'k--','branch');
xlim([branchTime-2e-4 branchTime+8e-4]);
xlabel('Time (s)'); ylabel('Six-arm envelope (A)');
legend('Location','best');
title(sprintf('Resume peak %.1f A, continuous %.1f A', ...
    summary.resume_window_peak_A,summary.continuous_same_window_peak_A));

nexttile; hold on; grid on;
for k = 1:6
    plot(resumed.branch.t,resumed.branch.arm(:,k));
end
xline(branchTime,'k--');
xlim([branchTime-2e-5 branchTime+2e-4]);
xlabel('Time (s)'); ylabel('Resume arm currents (A)');
title('All six arm currents at OP boundary');

nexttile; grid on;
bar(categorical(pwmTable.pwm_vector), ...
    [pwmTable.continuous_transition_hamming ...
    pwmTable.resume_transition_hamming ...
    pwmTable.resume_vs_continuous_after_hamming]);
ylabel('Changed bits'); xlabel('Packed gate vector');
legend('continuous transition','resume transition', ...
    'resume vs continuous','Location','best');
title('PWM Hamming distance');

nexttile; hold on; grid on;
cEnergy = continuous.branch.fbsm_energy_J;
rEnergy = resumed.branch.fbsm_energy_J;
pEnergy = pre.branch.fbsm_energy_J;
plot(continuous.branch.t,cEnergy/1e3,'Color',[0.15 0.45 0.75], ...
    'DisplayName','continuous');
plot(pre.branch.t,pEnergy/1e3,'Color',[0.35 0.35 0.35], ...
    'DisplayName','segmented pre');
plot(resumed.branch.t,rEnergy/1e3,'Color',[0.80 0.20 0.15], ...
    'DisplayName','OP resume');
xline(branchTime,'k--'); xlim([branchTime-5e-4 branchTime+2e-3]);
xlabel('Time (s)'); ylabel('FBSM energy (kJ)');
legend('Location','best');
title(sprintf('Trajectory max difference/ripple %.3g', ...
    summary.trajectory_max_ripple_ratio));
exportgraphics(fig,fileName,'Resolution',180);
close(fig);
end

function write_json(fileName,value)
fid = fopen(fileName,'wt');
if fid < 0
    error('V003:OPResume:Write','Cannot write %s.',fileName);
end
cleanup = onCleanup(@() fclose(fid)); %#ok<NASGU>
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
end

function value = option_value(options,name,defaultValue)
if isfield(options,name)
    value = options.(name);
else
    value = defaultValue;
end
end
