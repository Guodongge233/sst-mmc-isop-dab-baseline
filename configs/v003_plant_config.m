function cfg = v003_plant_config()
%V003_PLANT_CONFIG Single source of truth for Phase 0/1 plant parameters.

root = fileparts(fileparts(mfilename('fullpath')));
cfg.repoRoot = root;
cfg.modelName = 'TFFMMC_fullMMC_ISOPDAB_v003_phase01_baseline';
cfg.modelFile = fullfile(root,'models',[cfg.modelName '.slx']);
cfg.controllerFile = fullfile(root,'controllers', ...
    'MPC_PR_DAB_Controller_v003_phase01_v002_baseline.m');
cfg.loadFile = fullfile(root,'loads','Actual_Load_Trace_v003_phase01.m');
cfg.commonOpFile = fullfile(root,'results','paper_v003','manifests', ...
    'common_op.mat');
cfg.commonOpHashFile = fullfile(root,'results','paper_v003','manifests', ...
    'common_op_hash.txt');

cfg.Nmmc = 22;
cfg.Ndab = 24;
cfg.C0_F = 1.8e-3;
cfg.C1_F = 720e-6;
cfg.C2_F = 720e-6;
cfg.Clv_eq_F = cfg.Ndab*cfg.C2_F;
cfg.Cmvdc_F = 4.0e-3;
cfg.Vlv_ref_V = 800.0;
cfg.Vcap_nom_V = 1097.0;
cfg.Vpri_nom_V = 20.0e3/cfg.Ndab;
cfg.Vdc_bus_ref_V = 20.0e3;
cfg.Ts_ctrl_s = 50e-6;
cfg.powergui_Ts_s = 2e-6;
cfg.fs_DAB_Hz = 1.5e3;
cfg.L_DAB_H = 13.22e-6;
cfg.turns_ratio_pri_sec = 25.0/24.0;
cfg.phi_max_rad = 0.30*pi;
cfg.DAB_start_s = 0.20;
cfg.DAB_ramp_s = 0.05;
cfg.branch_time_s = 0.12;
cfg.stop_time_s = 0.70;
end
