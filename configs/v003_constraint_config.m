function c = v003_constraint_config()
%V003_CONSTRAINT_CONFIG Phase 0/1 hard metrics, fixed before case results.

c.Vlv_ref_V = 800.0;
c.Vlv_min_V = 792.0;
c.Vlv_max_V = 808.0;
c.Vcap_nom_V = 1097.0;
c.Vcap_min_V = 0.90*c.Vcap_nom_V;
c.Vcap_max_V = 1.10*c.Vcap_nom_V;
c.Vpri_nom_V = 20.0e3/24.0;
c.Vpri_min_V = 0.70*c.Vpri_nom_V;
c.Vpri_max_V = 1.30*c.Vpri_nom_V;
c.arm_current_raw_limit_A = 1200.0;
c.phi_saturation_ratio_max = 0.10;
c.power_command_saturation_ratio_max = 0.10;
c.normal_window_start_s = 0.25;
c.normal_window_end_s = 0.70;
c.raw_current_ignore_time_s = 0.0;
end
