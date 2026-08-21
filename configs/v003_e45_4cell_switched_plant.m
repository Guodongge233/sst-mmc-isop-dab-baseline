function cfg = v003_e45_4cell_switched_plant()
%V003_E45_4CELL_SWITCHED_PLANT Full-scale four-module switched DAB bench.

root = fileparts(fileparts(mfilename('fullpath')));
cfg.repoRoot = root;
cfg.sourceModelName = 'ISOP_DAB_24cell_v003_isolated';
cfg.sourceModelFile = fullfile(root,'models',[cfg.sourceModelName '.slx']);
cfg.modelName = 'ISOP_DAB_4cell_v003_e45_switched';
cfg.modelFile = fullfile(root,'models',[cfg.modelName '.slx']);
cfg.controllerFile = fullfile(root,'controllers', ...
    'ISOP_DAB_Controller_v003_e45_4cell.m');
cfg.fixtureFile = fullfile(root,'results','repaired_v003', ...
    'E4_dynamic_rootcause_offline','E45_4cell_bench_fixture.json');
cfg.environmentFile = fullfile(root,'results','repaired_v003', ...
    'E4_dynamic_rootcause_offline', ...
    'E4_4cell_environment_0p300_0p520.csv');
cfg.virtualReplayS6File = fullfile(root,'results','repaired_v003', ...
    'E4_dynamic_rootcause_offline', ...
    ['S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast' ...
    '_4cell_virtual_replay.csv']);
cfg.virtualReplayE4File = fullfile(root,'results','repaired_v003', ...
    'E4_dynamic_rootcause_offline', ...
    ['E4_ac2_eps_allocator_0p52s_520uF_fixed_forecast' ...
    '_4cell_virtual_replay.csv']);
cfg.commandReplayS6File = strrep(cfg.virtualReplayS6File, ...
    '_virtual_replay.csv','_command_replay.csv');
cfg.commandReplayE4File = strrep(cfg.virtualReplayE4File, ...
    '_virtual_replay.csv','_command_replay.csv');
cfg.environmentCurrentS6File = strrep(cfg.virtualReplayS6File, ...
    '_virtual_replay.csv','_environment_current_replay.csv');
cfg.environmentCurrentE4File = strrep(cfg.virtualReplayE4File, ...
    '_virtual_replay.csv','_environment_current_replay.csv');
assert(isfile(cfg.fixtureFile),'V003:E45Bench:Fixture', ...
    'Run extract_v003_e4_4cell_fixture before configuring the bench.');
fixture = jsondecode(fileread(cfg.fixtureFile));
moduleTable = fixture.module_table;
cfg.N = 4;
cfg.P_rated_W = 2.4e6*cfg.N/24.0;
cfg.Pmax_W = 2.8e6*cfg.N/24.0;
cfg.Vpri_nom_V = 833.0;
% Four checkpoint-backed production carrier phases. The source identity is
% fixture provenance only; the controller receives an ordinary vector.
cfg.source_module_indices = row_field(moduleTable,'module');
cfg.initial_Vpri_V = row_field(moduleTable,'Vpri_V');
cfg.initial_IdcL_A = row_field(moduleTable,'IdcL_A');
cfg.initial_Isec_A = row_field(moduleTable,'Isec_A');
cfg.initial_Imag_A = row_field(moduleTable,'Imag_A');
cfg.initial_phi_level = row_field(moduleTable,'phi_active_level');
cfg.initial_delta_level = row_field(moduleTable,'delta_active_level');
cfg.initial_phi_level_24 = reshape(fixture.full_phi_active_level,1,[]);
cfg.initial_delta_level_24 = reshape(fixture.full_delta_active_level,1,[]);
cfg.carrier_offset_samples = ...
    row_field(moduleTable,'source_carrier_offset_sample');
cfg.source_time_s = fixture.source_time_s;
cfg.initial_Vlv_V = fixture.Vlv_V;
cfg.initial_Pload_W = fixture.scaled_Pload_W;
cfg.initial_Pmodel_W = fixture.Pmodel_scaled_W*24.0/cfg.N;
cfg.initial_Pprimary_filter_W = ...
    fixture.Pprimary_filter_scaled_W*24.0/cfg.N;
cfg.initial_Psecondary_filter_W = ...
    fixture.Psecondary_filter_scaled_W*24.0/cfg.N;
cfg.Vmvdc_nom_V = sum(cfg.initial_Vpri_V);
cfg.Vlv_ref_V = 800.0;
cfg.C1_F = 720.0e-6;
cfg.C2_F = 520.0e-6;
cfg.Clv_eq_F = cfg.N*cfg.C2_F;
cfg.fs_Hz = 20.0e3;
cfg.Ts_control_s = 50.0e-6;
cfg.Ts_power_s = 1.0e-6;
cfg.warmupTime_s = 0.001000;
cfg.replayDuration_s = 0.200;
cfg.stopTime_s = cfg.warmupTime_s+cfg.replayDuration_s;
cfg.primary_limit_A = 1.20*sqrt(2.0)*140.0e3/833.0;
cfg.secondary_limit_A = 1.20*sqrt(2.0)*140.0e3/800.0;
end

function values = row_field(records,name)
values = zeros(1,numel(records));
for index = 1:numel(records)
    values(index) = records(index).(name);
end
end
