function cases = v003_4cell_solver_convergence_cases()
%V003_4CELL_SOLVER_CONVERGENCE_CASES Fixed four-point solver matrix.

plant = v003_4cell_solver_convergence_plant();
ids = ["tbe_1us" "tbe_0p5us" "tbe_0p25us" "continuous_ode23tb"];
electricalStep = [1.0e-6 0.5e-6 0.25e-6 0.05e-6];
powerguiMode = ["Discrete" "Discrete" "Discrete" "Continuous"];
modelSolverType = ["Fixed-step" "Fixed-step" "Fixed-step" ...
    "Variable-step"];
modelSolver = ["FixedStepDiscrete" "FixedStepDiscrete" ...
    "FixedStepDiscrete" "ode23tb"];
cases = repmat(struct(),1,numel(ids));
for index = 1:numel(ids)
    cases(index).id = ids(index);
    cases(index).powergui_mode = powerguiMode(index);
    cases(index).powergui_solver = "Tustin/Backward Euler (TBE)";
    cases(index).powergui_sample_time_s = electricalStep(index);
    cases(index).model_solver_type = modelSolverType(index);
    cases(index).model_solver = modelSolver(index);
    cases(index).fixed_step_s = electricalStep(index);
    cases(index).max_step_s = electricalStep(index);
    cases(index).relative_tolerance = 1.0e-6;
    cases(index).gate_step_s = plant.Ts_power_s;
    cases(index).nominal_minimum_steps = ceil( ...
        plant.stopTime_s/electricalStep(index));
    cases(index).raw_logged_payload_estimate_MiB = ...
        cases(index).nominal_minimum_steps*23*8/1024^2;
end
end
