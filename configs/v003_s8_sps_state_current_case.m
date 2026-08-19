function cfg = v003_s8_sps_state_current_case()
%V003_S8_SPS_STATE_CURRENT_CASE S6-identical isolated S8 configuration.

cfg = v003_ac2_minimal_cases( ...
    'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast');
cfg.id = 'S8_ac2_sps_state_current_0p52s_520uF';
cfg.label = ['ac2 isolated boundary-normalized SPS state-current ' ...
    'candidate, 520 uF LVdc capacitance'];
cfg.candidateVariant = 's8_sps_state_current';
end
