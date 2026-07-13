function result = test_v003_reproducibility()
%TEST_V003_REPRODUCIBILITY Verify B0/B3 state and configuration identity.
summary = build_v003_phase01_comparison();
assert(summary.identical_common_op);
assert(summary.identical_model);
assert(summary.identical_controller);
assert(summary.identical_initializer);
assert(summary.identical_actual_trace);
assert(summary.identical_forecast_trace);
assert(summary.initial_FBSM_min_difference_V == 0.0);
assert(summary.initial_FBSM_max_difference_V == 0.0);
assert(summary.pre_action_max_Vlv_difference_V < 1e-9);
assert(summary.pre_action_max_VdcBus_difference_V < 1e-9);
assert(summary.pre_action_max_arm_envelope_difference_A < 1e-9);
result = struct('pass',true,'commonOpHash',summary.common_op_sha256, ...
    'onlyMethodVariable',summary.only_method_variable);
end
