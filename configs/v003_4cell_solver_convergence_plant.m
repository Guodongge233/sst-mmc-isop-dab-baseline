function cfg = v003_4cell_solver_convergence_plant()
%V003_4CELL_SOLVER_CONVERGENCE_PLANT Isolated open-loop E6 replay bench.

cfg = v003_e6_4cell_switched_plant();
cfg.parentModelFile = cfg.modelFile;
cfg.modelName = 'ISOP_DAB_4cell_v003_solver_conv_openloop';
cfg.modelFile = fullfile(cfg.repoRoot,'models',[cfg.modelName '.slx']);
cfg.controllerFile = fullfile(cfg.repoRoot,'controllers', ...
    'ISOP_DAB_Controller_v003_solver_openloop_4cell.m');
cfg.fixtureFile = fullfile(cfg.repoRoot,'tests','fixtures', ...
    'v003_4cell_solver_convergence_fixture.mat');
cfg.fixtureManifestFile = fullfile(cfg.repoRoot,'tests','fixtures', ...
    'v003_4cell_solver_convergence_fixture.json');
cfg.fixtureCommandFile = fullfile(cfg.repoRoot,'tests','fixtures', ...
    'v003_4cell_solver_convergence_commands.csv');

cfg.sourceStart_s = 0.480000;
cfg.sourceTargetDecision_s = 0.498900;
cfg.sourceTargetModule = 14;
cfg.benchTargetModule = 3;
cfg.targetStepsToBoundary = 23;
cfg.sourceTargetLatch_s = cfg.sourceTargetDecision_s+ ...
    cfg.targetStepsToBoundary*cfg.Ts_power_s;
cfg.sourceStop_s = 0.499010;
cfg.targetDecision_s = cfg.sourceTargetDecision_s-cfg.sourceStart_s;
cfg.targetLatch_s = cfg.sourceTargetLatch_s-cfg.sourceStart_s;
cfg.stopTime_s = cfg.sourceStop_s-cfg.sourceStart_s;
cfg.preTargetTime_s = cfg.targetDecision_s-cfg.Ts_power_s;
cfg.targetWindowStart_s = cfg.targetLatch_s-10.0e-6;
cfg.targetWindowEnd_s = cfg.targetLatch_s+cfg.Ts_control_s+10.0e-6;

% Diagnostic-validity tolerances are normalized physical-resolution tests,
% not production controller limits or acceptance gates.
cfg.preTargetPrimaryTolerance_A = 0.01*cfg.primary_limit_A;
cfg.preTargetSecondaryTolerance_A = 0.01*cfg.secondary_limit_A;
cfg.preTargetVpriTolerance_V = 0.001*cfg.Vpri_nom_V;
cfg.preTargetVlvTolerance_V = 0.001*cfg.Vlv_ref_V;
cfg.initialVoltageTolerance_V = 1.0e-6;
cfg.initialCurrentCrossSolverTolerance_A = 1.0e-6;
cfg.referencePeak_A = 285.673881553207;
end
