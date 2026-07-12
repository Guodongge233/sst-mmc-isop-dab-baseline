function result = run_v002_all_mpc_make_operating_point(forceRun,stopTime)
%RUN_V002_ALL_MPC_MAKE_OPERATING_POINT Save a reusable all-MPC startup state.
if nargin < 1 || isempty(forceRun)
    forceRun = false;
end
if nargin < 2 || isempty(stopTime)
    stopTime = 0.20;
end

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
addpath(genpath(repoRoot));
outDir = fullfile(repoRoot,'results','forwardfeedback','all_mpc');
if ~exist(outDir,'dir')
    mkdir(outDir);
end
mdl = 'TFFMMC_fullMMC_ISOPDAB_v002_all_MPC';
stopTag = strrep(sprintf('%.3f',stopTime),'.','p');
savePath = fullfile(outDir,['v002_all_mpc_op_' stopTag '.mat']);
if ~forceRun && exist(savePath,'file')
    raw = load(savePath,'result');
    result = raw.result;
    return;
end

init_v002_all_mpc_defaults('full');
sync_v002_all_mpc_controller(true,mdl);
in = Simulink.SimulationInput(mdl);
in = in.setVariable('FF_EnableMmcLongPreview',1.0);
in = in.setVariable('V001_TimeOffset',0.0);
in = in.setModelParameter('StopTime',num2str(stopTime), ...
    'SimulationMode','normal','ReturnWorkspaceOutputs','on', ...
    'SaveFinalState','on','FinalStateName','xFinal','SaveOperatingPoint','on');

simTic = tic;
out = sim(in);
elapsed = toc(simTic);
xFinal = out.xFinal;
result = struct('case','v002_all_mpc_startup_op','model',mdl, ...
    'stopTime',stopTime,'elapsed_sec',elapsed,'file',savePath, ...
    'xFinal_class',class(xFinal),'startTime',xFinal.startTime, ...
    'snapshotTime',xFinal.snapshotTime);
save(savePath,'xFinal','elapsed','result');
disp(struct2table(result));
end
