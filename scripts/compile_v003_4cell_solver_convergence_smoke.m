function report = compile_v003_4cell_solver_convergence_smoke()
%COMPILE_V003_4CELL_SOLVER_CONVERGENCE_SMOKE Update all four solver modes.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
plant = v003_4cell_solver_convergence_plant();
loaded = load(plant.fixtureFile,'fixture');
fixture = loaded.fixture;
values = init_v003_4cell_solver_convergence_defaults(true);
cases = v003_4cell_solver_convergence_cases();
entries = cell(1,numel(cases));
for index = 1:numel(cases)
    if bdIsLoaded(plant.modelName)
        close_system(plant.modelName,0);
    end
    load_system(plant.modelFile);
    cleanup = onCleanup(@() close_if_loaded(plant.modelName));
    audit = v003_apply_4cell_solver_configuration( ...
        plant.modelName,cases(index),plant,fixture);
    set_param(plant.modelName,'SimulationCommand','update');
    readback = power_initstates(plant.modelName);
    expected = v003_4cell_powergui_state_map( ...
        fixture.initial,readback.States);
    audit.post_update_state_names_match = ...
        isequal(reshape(readback.States,[],1),expected.state_names);
    audit.post_update_readback_max_error = max(abs( ...
        readback.x0-expected.state_values));
    assert(audit.post_update_state_names_match && ...
        audit.post_update_readback_max_error <= 1.0e-12, ...
        'V003:SolverConv:PostUpdateStateReadback', ...
        'Compiled SPS initial state differs from the fixture.');
    audit.update_compile_pass = true;
    audit.dynamic_simulation_run = false;
    audit.sim_called = false;
    entries{index} = audit;
    clear cleanup
end
entries = [entries{:}];
report = struct('schema','v003_4cell_solver_convergence_compile_v1', ...
    'pass',all([entries.update_compile_pass]), ...
    'dynamic_simulation_run',false,'sim_called',false, ...
    'model',plant.modelName,'configurations',entries, ...
    'fixture_initial_Vpri_V',fixture.initial.Vpri_V, ...
    'fixture_initial_IdcL_A',fixture.initial.IdcL_A, ...
    'fixture_initial_Isec_A',fixture.initial.Isec_A, ...
    'fixture_initial_Imag_A',fixture.initial.Imag_A, ...
    'assigned_variable_count',numel(fieldnames(values)));
disp(report);
end

function close_if_loaded(modelName)
if bdIsLoaded(modelName)
    close_system(modelName,0);
end
end
