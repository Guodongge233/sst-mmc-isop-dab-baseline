function results = run_v003_phase01_static_tests()
%RUN_V003_PHASE01_STATIC_TESTS Run tests that do not require full cases.
results.parameterConsistency = test_v003_parameter_consistency();
results.portDimensions = test_v003_port_dimensions();
results.forecastSeparation = test_v003_forecast_separation();
results.constraintMetrics = test_v003_constraint_metrics();
results.runnerContract = test_v003_runner_contract();
if exist(v003_plant_config().commonOpFile,'file')
    results.commonInitialState = test_v003_common_initial_state();
end
disp('V003 Phase 0/1 static tests: PASS');
end
