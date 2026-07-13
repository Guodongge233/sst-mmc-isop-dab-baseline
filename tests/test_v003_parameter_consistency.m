function result = test_v003_parameter_consistency()
%TEST_V003_PARAMETER_CONSISTENCY Execute the fail-fast parameter audit.
audit = audit_v003_parameters();
assert(audit.pass,'V003 parameter audit did not pass.');
assert(audit.rowCount >= 100,'Parameter dump is unexpectedly incomplete.');
result = audit;
end
