function result = run_v001_stage3_make_operating_point(stopTime, saveTag, dabControlMode, loadMode, powerguiSampleTime)
%RUN_V001_STAGE3_MAKE_OPERATING_POINT Save a fresh ModelOperatingPoint.
if nargin < 1 || isempty(stopTime)
    stopTime = 0.20;
end
if nargin < 2 || isempty(saveTag)
    saveTag = char("v001_stage3_dabmode1_op_" + strrep(sprintf('%.3f',stopTime),'.','p'));
end
if nargin < 3 || isempty(dabControlMode)
    dabControlMode = 1.0;
end
if nargin < 4 || isempty(loadMode)
    loadMode = 'full';
end
if nargin < 5
    powerguiSampleTime = [];
end

projectDir = fileparts(mfilename('fullpath'));
mdl = 'TFFMMC_fullMMC_ISOPDAB_v001_stage3_candidate';

sync_v001_stage3_candidate_controller(true);
init_v001_stage3_candidate_defaults(loadMode);
assignin('base','V001_MmcInnerMode',1.0);
assignin('base','V001_MpcLeqScale',1.0);
assignin('base','V001_MpcCandidateStepPu',0.20);
assignin('base','V001_DabControlMode',dabControlMode);
assignin('base','V001_TimeOffset',0.0);

simTic = tic;
in = Simulink.SimulationInput(mdl);
in = in.setModelParameter( ...
    'StopTime',num2str(stopTime), ...
    'SimulationMode','normal', ...
    'ReturnWorkspaceOutputs','on', ...
    'SaveFinalState','on', ...
    'FinalStateName','xFinal', ...
    'SaveOperatingPoint','on');
if ~isempty(powerguiSampleTime)
    pg = find_system(mdl,'LookUnderMasks','all','FollowLinks','on','Name','powergui');
    if isempty(pg)
        error('V001:OperatingPoint:MissingPowergui','Could not find powergui block.');
    end
    in = in.setBlockParameter(pg{1},'SampleTime',sprintf('%.12g',double(powerguiSampleTime(1))));
end
out = sim(in);
elapsed = toc(simTic);
xFinal = out.xFinal;

result = struct();
result.case = saveTag;
result.model = mdl;
result.stopTime = stopTime;
result.DabControlMode = dabControlMode;
result.loadMode = char(loadMode);
result.elapsed_sec = elapsed;
result.xFinal_class = class(xFinal);
result.startTime = xFinal.startTime;
result.snapshotTime = xFinal.snapshotTime;
result.description = xFinal.description;
if isempty(powerguiSampleTime)
    result.PowerguiSampleTime = NaN;
else
    result.PowerguiSampleTime = double(powerguiSampleTime(1));
end

savePath = fullfile(projectDir,[saveTag '.mat']);
save(savePath,'xFinal','elapsed','result');
result.file = savePath;
save(savePath,'xFinal','elapsed','result');

fprintf('\ncase=%s\n',result.case);
fprintf('StopTime=%.6f s, DabControlMode=%.1f, loadMode=%s, elapsed=%.3f s\n', ...
    result.stopTime,result.DabControlMode,result.loadMode,result.elapsed_sec);
fprintf('xFinal class=%s, startTime=%.9f, snapshotTime=%.9f\n', ...
    result.xFinal_class,result.startTime,result.snapshotTime);
fprintf('saved=%s\n\n',result.file);
end
