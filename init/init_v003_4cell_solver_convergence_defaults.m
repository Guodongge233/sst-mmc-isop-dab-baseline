function values = init_v003_4cell_solver_convergence_defaults(assignBase)
%INIT_V003_4CELL_SOLVER_CONVERGENCE_DEFAULTS Load compact open-loop fixture.

if nargin < 1
    assignBase = true;
end
plant = v003_4cell_solver_convergence_plant();
assert(isfile(plant.fixtureFile),'V003:SolverConv:FixtureMissing', ...
    'Build the compact solver-convergence fixture first.');
loaded = load(plant.fixtureFile,'fixture');
fixture = loaded.fixture;

values = struct();
values.L1 = 2.5e-6;
values.TPn = 140e3;
values.Tf = plant.fs_Hz;
values.TV1 = 833.0;
values.TR1 = 5.0e-3;
values.TL1 = 5.3e-6;
values.TV2 = 800.0;
values.TR2 = 4.8e-3;
values.TL2 = 5.0e-6;
values.TMR = 1.0e9;
values.TML = 0.5e-3;
values.C1 = plant.C1_F;
values.V1 = fixture.initial.Vlv_V;
values.C2 = plant.C2_F;
values.V2 = plant.Vpri_nom_V;

values.V001_TimeOffset = plant.sourceStart_s;
values.V003_ActualProfileEnable = 0.0;
values.V003_ActualBreakCount = 0.0;
values.V003_ActualBreakTime = zeros(1,4);
values.V003_ActualBreakRamp = ones(1,4);
values.V003_ActualBreakPower = zeros(1,4);
values.V003_ActualP0 = 0.0;
values.V003_ActualP1 = 0.0;
values.V003_ActualStart = 1.0;
values.V003_ActualRamp = 0.1;
values.V003_ActualStepTime = 1.0e9;
values.V003_ActualStepWidth = 0.0;
values.V003_ActualStepPower = 0.0;
values.V003_ActualPmax = plant.P_rated_W;

values.E45TB_Mode = 0.0;
values.E45TB_ModeSwitchTime_s = -1.0;
values.E45TB_Cpri_F = plant.C1_F;
values.E45TB_ClvPerModule_F = plant.C2_F;
values.E45TB_TimeOffset_s = plant.sourceStart_s;
values.E45TB_LvInitial_V = fixture.initial.Vlv_V;
values.E45TB_LoadInitial_W = fixture.initial.Pload_W;
values.E45TB_LoadInitial_A = fixture.initial.Pload_W/ ...
    max(fixture.initial.Vlv_V,10.0);
values.E45TB_InitialPhiLevel = fixture.initial.phi_active_level;
values.E45TB_InitialDeltaLevel = fixture.initial.delta_active_level;
values.E45TB_CarrierOffsetSamples = fixture.carrier_offset_samples;
values.E45TB_InitialPprimaryFilter_W = 0.0;
values.E45TB_InitialPsecondaryFilter_W = 0.0;
values.E45TB_InitialControllerState = zeros(1,64);
values.E45TB_InitialControllerState(51) = plant.sourceStart_s;
values.E45TB_InitialControllerState(52) = 0.0;
values.E45TB_InitialControllerState(53:56) = ...
    fixture.initial.phi_active_level;
values.E45TB_InitialControllerState(57:60) = ...
    fixture.initial.delta_active_level;
values.E45TB_InitialControllerState(61:64) = ...
    fixture.carrier_offset_samples;

environmentTime = fixture.environment.time_s(:);
values.E45TB_MVDC_SOURCE = timeseries( ...
    fixture.environment.mvdc_source_V(:),environmentTime);
values.E45TB_LvTargetReplay = timeseries( ...
    fixture.environment.vlv_target_V(:),environmentTime);
values.E45TB_LoadPowerReplay_W = timeseries( ...
    fixture.environment.load_power_W(:),environmentTime);
values.E45TB_CommandReplay = timeseries( ...
    fixture.command.matrix,fixture.command.time_s(:));
values.E45TB_VirtualReplay = timeseries( ...
    zeros(numel(environmentTime),121),environmentTime);

values.SOLVER_CONV_INITIAL_VPRI_V = fixture.initial.Vpri_V;
values.SOLVER_CONV_INITIAL_IDCL_A = fixture.initial.IdcL_A;
values.SOLVER_CONV_RECORDED_ISEC_A = fixture.initial.Isec_A;
values.SOLVER_CONV_RECORDED_IMAG_A = fixture.initial.Imag_A;
values.SOLVER_CONV_INITIAL_ISEC_A = fixture.initial.Isec_A;
values.SOLVER_CONV_INITIAL_IMAG_A = fixture.initial.Imag_A;
values.SOLVER_CONV_CENTRAL_X0 = ...
    fixture.initial.central_state.state_values;

if assignBase
    names = fieldnames(values);
    for index = 1:numel(names)
        assignin('base',names{index},values.(names{index}));
    end
end
end
