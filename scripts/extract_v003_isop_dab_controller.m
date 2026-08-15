function result = extract_v003_isop_dab_controller()
%EXTRACT_V003_ISOP_DAB_CONTROLLER Reproducibly isolate the production DAB code.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
sourceFile = fullfile(repoRoot,'controllers','SST_Controller_v003_repaired.m');
outputFile = fullfile(repoRoot,'controllers', ...
    'ISOP_DAB_Controller_v003_isolated.m');
manifestFile = fullfile(repoRoot,'controllers', ...
    'ISOP_DAB_Controller_v003_isolated_manifest.json');

source = normalize_newlines(fileread(sourceFile));
functionNames = { ...
    'dab_lv_voltage_fcs_mpc'; ...
    'dab_lv_energy_candidate_cost'; ...
    'lvdc_control_voltage'; ...
    'dab_sps_gates'; ...
    'dab_carrier_cycle_index'; ...
    'dab_balanced_bridge_state'; ...
    'dab_power_sps'; ...
    'project_zero_sum_box'; ...
    'smooth01'; ...
    'vec_fixed'; ...
    'sum_abs'; ...
    'mean_abs'; ...
    'std_fixed'; ...
    'limit_scalar'};
helperFiles = { ...
    fullfile(repoRoot,'controllers','v003_dab_state_current_peak_core.m'); ...
    fullfile(repoRoot,'controllers','v003_dab_candidate_safety_core.m'); ...
    fullfile(repoRoot,'controllers','v003_dab_candidate_is_better.m')};

[starts,names] = function_boundaries(source);
blocks = cell(size(functionNames));
for k = 1:numel(functionNames)
    index = find(strcmp(names,functionNames{k}),1);
    assert(~isempty(index),'V003:DabExtract:MissingFunction', ...
        'Production function %s was not found.',functionNames{k});
    if index < numel(starts)
        stop = starts(index+1)-1;
    else
        stop = numel(source);
    end
    blocks{k} = strtrim(source(starts(index):stop));
end

blocks{1} = regexprep(blocks{1}, ...
    '\<dab_lv_voltage_fcs_mpc\>', ...
    'ISOP_DAB_Controller_v003_isolated','once');
helperBlocks = cell(size(helperFiles));
helperHashes = strings(size(helperFiles));
for k = 1:numel(helperFiles)
    helperBlocks{k} = strtrim(normalize_newlines(fileread(helperFiles{k})));
    helperHashes(k) = sha256_text(helperBlocks{k});
end
preamble = sprintf([ ...
    '%% ISOP_DAB_CONTROLLER_V003_ISOLATED Generated audit mirror.\n' ...
    '%% Source: controllers/SST_Controller_v003_repaired.m\n' ...
    '%% Run scripts/extract_v003_isop_dab_controller.m to regenerate.\n' ...
    '%% This file is not wired into the production Stateflow chart.\n\n']);
generated = [preamble strjoin([blocks;helperBlocks],[newline newline]) newline];

fid = fopen(outputFile,'w');
assert(fid >= 0,'V003:DabExtract:OpenFailed', ...
    'Cannot open generated controller file %s.',outputFile);
cleanup = onCleanup(@() fclose(fid));
fwrite(fid,generated,'char');
clear cleanup

manifest = struct();
manifest.schema = 'v003_isop_dab_isolated_controller_v1';
manifest.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
manifest.source_file = relative_path(sourceFile,repoRoot);
manifest.output_file = relative_path(outputFile,repoRoot);
manifest.source_sha256 = sha256_text(source);
manifest.generated_sha256 = sha256_text(generated);
manifest.function_names = functionNames;
manifest.helper_files = cellfun(@(path) relative_path(path,repoRoot), ...
    helperFiles,'UniformOutput',false);
manifest.helper_sha256 = cellstr(helperHashes);
manifest.production_wiring_changed = false;
manifest.note = ['Generated audit mirror only; production Stateflow keeps ' ...
    'the same embedded controller body.'];
write_json(manifestFile,manifest);

result = struct('pass',true,'output_file',outputFile, ...
    'manifest_file',manifestFile,'manifest',manifest);
disp(result);
end

function [starts,names] = function_boundaries(source)
[starts,~] = regexp(source,'(?m)^function\s+','start','end');
assert(~isempty(starts),'V003:DabExtract:NoFunctions', ...
    'No MATLAB function boundaries were found.');
names = cell(size(starts));
for k = 1:numel(starts)
    if k < numel(starts)
        stop = starts(k+1)-1;
    else
        stop = numel(source);
    end
    declaration = source(starts(k):min(stop,starts(k)+4095));
    declaration = regexprep(declaration,'\.\.\.\s*\n',' ');
    token = regexp(declaration, ...
        ['^function\s+(?:\[[^\]]*\]|[A-Za-z]\w*)\s*=\s*' ...
        '([A-Za-z]\w*)\s*\('],'tokens','once');
    if isempty(token)
        token = regexp(declaration, ...
            '^function\s+([A-Za-z]\w*)\s*\(','tokens','once');
    end
    assert(~isempty(token),'V003:DabExtract:BadDeclaration', ...
        'Cannot parse a function declaration at character %d.',starts(k));
    names{k} = token{1};
end
end

function value = normalize_newlines(value)
value = strrep(value,[char(13) newline],newline);
value = strrep(value,char(13),newline);
end

function value = relative_path(path,root)
value = strrep(path,[root filesep],'');
value = strrep(value,'\','/');
end

function hash = sha256_text(value)
digest = java.security.MessageDigest.getInstance('SHA-256');
digest.update(typecast(uint8(unicode2native(value,'UTF-8')),'int8'));
hash = lower(reshape(dec2hex(typecast(digest.digest(),'uint8'),2).',1,[]));
end

function write_json(path,value)
text = jsonencode(value,'PrettyPrint',true);
fid = fopen(path,'w');
assert(fid >= 0,'V003:DabExtract:JsonOpen','Cannot open %s.',path);
cleanup = onCleanup(@() fclose(fid));
fwrite(fid,text,'char');
clear cleanup
end
