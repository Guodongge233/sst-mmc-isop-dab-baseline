function audit = audit_v003_dab_multimeter_semantics()
%AUDIT_V003_DAB_MULTIMETER_SEMANTICS Verify SPS measurement-name mapping.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
init_v003_repaired_defaults();
plant = v003_repaired_plant();
syncInfo = sync_v003_repaired(true,plant.modelName);

% power_analyze terminates a noninteractive R2024b batch process for this
% SPS model. The probe below is the saved detailed netlist from the same
% measurement structure; Multimeter selection changes do not alter its
% available mesurexmeter list.
probeFile = fullfile(repoRoot,'results','repaired_v003', ...
    'w6_sps_single_multimeter_probe.mat');
assert(exist(probeFile,'file') == 2, ...
    'V003:DABMeasurement:MissingSpsProbe', ...
    'The detailed SPS measurement-list probe is missing.');
probe = load(probeFile,'sps');
multimeter = [plant.modelName '/DAB Magnetizing Current Multimeter'];
selection = str2num(get_param(multimeter,'sel')); %#ok<ST2NM>
selectedNames = string(probe.sps.mesurexmeter(selection));

expectedNames = strings(2*plant.Ndab,1);
for module = 1:plant.Ndab
    expectedNames(module) = string(sprintf( ...
        'Iexc: Solid-state Transformer/DAB1/DAB%d/Linear Transformer', ...
        module));
    expectedNames(plant.Ndab+module) = string(sprintf( ...
        ['Ib: Solid-state Transformer/DAB1/DAB%d/' ...
        'Series RLC Branch1'],module));
end
assert(isequal(selectedNames(:),expectedNames), ...
    'V003:DABMeasurement:MultimeterSemantics', ...
    'The SPS Multimeter output order does not match Iexc[1:24], I_C2[1:24].');

outputIndex = (1:(2*plant.Ndab)).';
group = [repmat("Iexc",plant.Ndab,1); ...
    repmat("C2 branch current",plant.Ndab,1)];
audit = table(outputIndex,selection(:),group,selectedNames(:), ...
    'VariableNames',{'output_index','sps_selection_index','group', ...
    'measurement_name'});

outDir = fullfile(repoRoot,'results','repaired_v003');
if ~exist(outDir,'dir')
    mkdir(outDir);
end
writetable(audit,fullfile(outDir, ...
    'w6_sps_multimeter_semantics_r14.csv'));
save(fullfile(outDir,'w6_sps_multimeter_semantics_r14.mat'), ...
    'audit','selection','selectedNames','expectedNames','syncInfo','probeFile');
disp(audit([1 plant.Ndab plant.Ndab+1 2*plant.Ndab],:));
end
