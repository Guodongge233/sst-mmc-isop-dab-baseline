function info = sync_v003_ac2_energy_trajectory_readonly()
%SYNC_V003_AC2_ENERGY_TRAJECTORY_READONLY Verify route-repair candidate.

info = sync_v003_ac2_minimal_readonly( ...
    v003_ac2_energy_trajectory_plant());
end
