function c = v003_repaired_constraints()
%V003_REPAIRED_CONSTRAINTS Hard limits shared by no-preview and preview.

c.Vlv_ref_V = 800.0;
c.Vlv_min_V = 792.0;
c.Vlv_max_V = 808.0;
c.Vcap_nom_V = 1097.0;
c.Vcap_min_V = 0.90*c.Vcap_nom_V;
c.Vcap_max_V = 1.10*c.Vcap_nom_V;
c.Vpri_nom_V = 20.0e3/24.0;
c.Vpri_min_V = 0.70*c.Vpri_nom_V;
c.Vpri_max_V = 1.30*c.Vpri_nom_V;
c.Vdc_bus_min_V = 0.90*20.0e3;
c.Vdc_bus_max_V = 1.10*20.0e3;
c.arm_current_raw_limit_A = 1200.0;
c.phase_rms_mismatch_max = 0.02;
c.negative_sequence_max = 0.02;
c.PF_min = 0.99;
c.power_balance_rms_max_W = 0.03*2.4e6;
c.power_balance_mean_max_W = 0.02*2.4e6;
c.phi_saturation_ratio_max = 0.10;
c.power_command_saturation_ratio_max = 0.10;
c.final_buffer_energy_slope_max_W = 0.02*2.4e6;
c.final_total_energy_slope_max_W = 0.03*2.4e6;
c.raw_current_ignore_time_s = 0.0;
end
