function parameters = v003_dab_physical_parameters_from_model(modelFile)
%V003_DAB_PHYSICAL_PARAMETERS_FROM_MODEL Read DAB physics with get_param.
% This function is offline-only and does not alter or compile the model.

if nargin < 1 || strlength(string(modelFile)) == 0
    cfg = v003_ac2_energy_trajectory_plant();
    modelFile = cfg.modelFile;
else
    modelFile = char(string(modelFile));
end
[~,modelName] = fileparts(modelFile);
wasLoaded = bdIsLoaded(modelName);
load_system(modelFile);
cleanup = onCleanup(@() close_if_needed(modelName,wasLoaded));

sst = [modelName '/Solid-state Transformer'];
module = [sst '/DAB1/DAB1'];
externalBranch = [module '/Series RLC Branch'];
transformer = [module '/Linear Transformer'];
switches = find_system(module,'SearchDepth',1,'LookUnderMasks','all', ...
    'FollowLinks','on','MaskType','IGBT/Diode');

externalBranchType = get_param(externalBranch,'BranchType');
externalInductanceExpression = get_param(externalBranch,'Inductance');
assert(strcmp(externalBranchType,'L'), ...
    'V003:DabEps:ExternalBranchType', ...
    'The physical external transfer branch is not an inductor.');
assert(strcmp(externalInductanceExpression,'L1'), ...
    'V003:DabEps:ExternalInductanceSource', ...
    'The external branch no longer resolves from the SST L1 mask value.');
assert(numel(switches) == 8,'V003:DabEps:SwitchCount', ...
    'The first physical DAB module does not contain eight IGBT/Diode blocks.');

ron = zeros(numel(switches),1);
for index = 1:numel(switches)
    ron(index) = numeric_mask_value(get_param(switches{index},'Ron'));
end
assert(max(ron)-min(ron) <= 1.0e-15,'V003:DabEps:SwitchRon', ...
    'The first DAB module does not use a common switch Ron.');

Lexternal = numeric_mask_value(get_param(sst,'L1'));
fs = numeric_mask_value(get_param(sst,'Tf'));
VprimaryRated = numeric_mask_value(get_param(sst,'TV1'));
VsecondaryRated = numeric_mask_value(get_param(sst,'TV2'));
Rprimary = numeric_mask_value(get_param(sst,'TR1'));
Rsecondary = numeric_mask_value(get_param(sst,'TR2'));
Lprimary = numeric_mask_value(get_param(sst,'TL1'));
Lsecondary = numeric_mask_value(get_param(sst,'TL2'));
Lmagnetizing = numeric_mask_value(get_param(sst,'TML'));
Rmagnetizing = numeric_mask_value(get_param(sst,'TMR'));
moduleRated = numeric_mask_value(get_param(sst,'TPn'));
C1 = numeric_mask_value(get_param(sst,'C1'));
C2 = numeric_mask_value(get_param(sst,'C2'));
n = VprimaryRated/VsecondaryRated;

parameters = struct();
parameters.schema = 'v003_dab_physical_parameters_get_param_v2';
parameters.model_file = normalize_path(modelFile);
parameters.model_name = modelName;
parameters.sst_path = sst;
parameters.module_path = module;
parameters.external_branch_path = externalBranch;
parameters.transformer_path = transformer;
parameters.switch_paths = switches;
parameters.fs_Hz = fs;
parameters.time_step_s = 1.0e-6;
parameters.samples_per_period = round(1.0/(fs*parameters.time_step_s));
parameters.n_primary_secondary = n;
parameters.L_external_H = Lexternal;
parameters.L_primary_leakage_H = Lprimary;
parameters.L_secondary_leakage_H = Lsecondary;
parameters.L_primary_series_H = Lexternal+Lprimary;
parameters.L_secondary_referred_H = n^2*Lsecondary;
parameters.L_primary_referred_H = Lexternal+Lprimary+n^2*Lsecondary;
parameters.R_primary_winding_Ohm = Rprimary;
parameters.R_secondary_winding_Ohm = Rsecondary;
parameters.switch_Ron_Ohm = ron(1);
parameters.R_primary_path_Ohm = Rprimary+2.0*ron(1);
parameters.R_secondary_referred_Ohm = n^2*(Rsecondary+2.0*ron(1));
parameters.R_primary_referred_Ohm = parameters.R_primary_path_Ohm+ ...
    parameters.R_secondary_referred_Ohm;
parameters.L_magnetizing_H = Lmagnetizing;
parameters.R_magnetizing_Ohm = Rmagnetizing;
parameters.primary_rated_V = VprimaryRated;
parameters.secondary_rated_V = VsecondaryRated;
parameters.module_rated_VA = moduleRated;
parameters.primary_peak_screen_A = ...
    1.20*sqrt(2.0)*moduleRated/VprimaryRated;
parameters.secondary_peak_screen_A = ...
    1.20*sqrt(2.0)*moduleRated/VsecondaryRated;
parameters.C1_per_module_F = C1;
parameters.C2_model_default_per_module_F = C2;
parameters.external_branch_type = externalBranchType;
parameters.external_inductance_expression = externalInductanceExpression;
parameters.transformer_units = get_param(transformer,'UNITS');
operatingVoltageBound = 1.30*VprimaryRated;
parameters.Rm_parallel_omitted = true;
parameters.Rm_voltage_bound_V = operatingVoltageBound;
parameters.Rm_identity_error_upper_A = operatingVoltageBound/Rmagnetizing;
parameters.Rm_loss_upper_W = operatingVoltageBound^2/Rmagnetizing;
coupled = v003_dab_coupled_matrices(parameters);
parameters.coupled_state_definition = coupled.state_definition;
parameters.coupled_equation = coupled.equation;
parameters.coupled_M_H = coupled.M_H;
parameters.coupled_A_per_s = coupled.A_per_s;
parameters.coupled_B_A_per_Vs = coupled.B_A_per_Vs;
parameters.get_param_evidence = parameter_evidence(sst,externalBranch, ...
    transformer,switches{1});
clear cleanup
end

function evidence = parameter_evidence(sst,externalBranch,transformer,switchBlock)
block = [repmat(string(sst),12,1); string(externalBranch); ...
    string(externalBranch); repmat(string(transformer),5,1); ...
    string(switchBlock)];
parameter = ["L1";"Tf";"TV1";"TR1";"TL1";"TV2";"TR2";"TL2"; ...
    "TML";"TMR";"TPn";"C1";"BranchType";"Inductance";"UNITS"; ...
    "winding1";"winding2";"RmLm";"NominalPower";"Ron"];
rawValue = strings(numel(parameter),1);
for index = 1:numel(parameter)
    rawValue(index) = string(get_param(char(block(index)), ...
        char(parameter(index))));
end
evidence = table2struct(table(block,parameter,rawValue));
end

function value = numeric_mask_value(raw)
value = str2double(raw);
assert(isfinite(value),'V003:DabEps:NumericMaskValue', ...
    'Expected a finite numeric mask value, received %s.',raw);
end

function close_if_needed(modelName,wasLoaded)
if ~wasLoaded && bdIsLoaded(modelName)
    close_system(modelName,0);
end
end

function value = normalize_path(value)
value = strrep(value,'\','/');
end
