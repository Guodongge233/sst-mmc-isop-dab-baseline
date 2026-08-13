function cfg = v003_micro_dab_plant()
%V003_MICRO_DAB_PLANT Four-cell, 1 kW laboratory-scale ISOP-DAB design.

root = fileparts(fileparts(mfilename('fullpath')));
cfg.repoRoot = root;
cfg.sourceModelName = 'ISOP_DAB_24cell_v003_isolated';
cfg.sourceModelFile = fullfile(root,'models',[cfg.sourceModelName '.slx']);
cfg.modelName = 'ISOP_DAB_4cell_1kW_v003_micro';
cfg.modelFile = fullfile(root,'models',[cfg.modelName '.slx']);
cfg.controllerFile = fullfile(root,'controllers', ...
    'ISOP_DAB_Controller_v003_micro.m');
cfg.mvdcReferenceFile = fullfile(root,'loads', ...
    'MVDC_Ripple_Reference_v003.mat');

cfg.N = 4;
cfg.P_rated_W = 1.0e3;
cfg.P_module_W = cfg.P_rated_W/cfg.N;
cfg.Vmvdc_nom_V = 400.0;
cfg.Vpri_nom_V = cfg.Vmvdc_nom_V/cfg.N;
cfg.Vlv_ref_V = 48.0;
cfg.turns_ratio = cfg.Vpri_nom_V/cfg.Vlv_ref_V;
cfg.fs_Hz = 20.0e3;
cfg.Ts_control_s = 50e-6;
cfg.Ts_power_s = 1e-6;

% Preserve the full-scale stored-energy/power ratios.
cfg.Cpri_per_module_F = 125e-6;
cfg.Clv_per_module_F = 500e-6;
% Preserve the full-scale SPS power/phase law with L proportional to V^2/P.
cfg.Lexternal_H = 14.4e-6;
cfg.Lprimary_leakage_H = 30.528e-6;
cfg.Lsecondary_leakage_H = 7.2e-6;
cfg.Lsigma_H = cfg.Lexternal_H+cfg.Lprimary_leakage_H+ ...
    cfg.turns_ratio^2*cfg.Lsecondary_leakage_H;
cfg.Rprimary_Ohm = 28.8e-3;
cfg.Rsecondary_Ohm = 6.912e-3;
cfg.primary_peak_limit_A = 6.0;
cfg.secondary_peak_limit_A = 12.5;
cfg.pBalanceLimit_W = 0.45*cfg.P_module_W;
cfg.Pmax_W = (2.8/2.4)*cfg.P_rated_W;
cfg.stopTime_s = 0.18;
end
