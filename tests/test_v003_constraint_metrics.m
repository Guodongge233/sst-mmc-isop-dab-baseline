function result = test_v003_constraint_metrics()
%TEST_V003_CONSTRAINT_METRICS Lock the normal LVdc band to +/-1 percent.
c = v003_constraint_config();
assert(c.Vlv_min_V == 792.0);
assert(c.Vlv_max_V == 808.0);
assert(c.raw_current_ignore_time_s == 0.0);
result = struct('pass',true,'VlvBand_V',[c.Vlv_min_V c.Vlv_max_V], ...
    'rawCurrentIgnoreTime_s',c.raw_current_ignore_time_s);
end
