function info = normalize_v003_result_schema(caseId)
% Normalize legacy result keys that differ only by letter case.
repoRoot = fileparts(fileparts(mfilename('fullpath')));
caseId = char(string(caseId));
outDir = fullfile(repoRoot,'results','repaired_v003',caseId);
matFile = fullfile(outDir,[caseId '.mat']);
metricsFile = fullfile(outDir,[caseId '_metrics.csv']);
manifestFile = fullfile(outDir,[caseId '_manifest.json']);

loaded = load(matFile,'result','manifest');
result = loaded.result;
if isfield(result,'P_dab_primary_mean_W')
    result.ledger_P_dab_primary_mean_W = result.P_dab_primary_mean_W;
    result = rmfield(result,'P_dab_primary_mean_W');
end
if isfield(result,'P_dab_secondary_mean_W')
    result.ledger_P_dab_secondary_mean_W = result.P_dab_secondary_mean_W;
    result = rmfield(result,'P_dab_secondary_mean_W');
end

names = string(fieldnames(result));
assert(numel(unique(lower(names))) == numel(names), ...
    'V003:ResultSchema:DuplicateCaseInsensitiveKey', ...
    'Result contains keys that collide in case-insensitive readers.');

manifest = loaded.manifest;
manifest.result = result;
save(matFile,'result','manifest','-append');
writetable(struct2table(result,'AsArray',true),metricsFile);
jsonText = jsonencode(manifest,'PrettyPrint',true);
fileId = fopen(manifestFile,'w');
assert(fileId >= 0,'V003:ResultSchema:ManifestOpen', ...
    'Unable to open %s.',manifestFile);
cleanup = onCleanup(@() fclose(fileId));
fwrite(fileId,jsonText,'char');
fwrite(fileId,newline,'char');

info = struct('case_id',caseId,'metrics_file',metricsFile, ...
    'manifest_file',manifestFile,'field_count',numel(names));
end
