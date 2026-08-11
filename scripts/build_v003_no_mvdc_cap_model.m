function info = build_v003_no_mvdc_cap_model()
%BUILD_V003_NO_MVDC_CAP_MODEL Build an experimental plant without Cmvdc.

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
sourceName = 'TFFMMC_fullMMC_ISOPDAB_v003_repaired';
targetName = 'TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap';
sourceFile = fullfile(repoRoot,'models',[sourceName '.slx']);
targetFile = fullfile(repoRoot,'models',[targetName '.slx']);

if bdIsLoaded(targetName)
    close_system(targetName,0);
end
copyfile(sourceFile,targetFile,'f');
load_system(targetFile);
cleanup = onCleanup(@() close_system(targetName,0));

sst = find_system(targetName,'SearchDepth',1,'Name', ...
    'Solid-state Transformer');
assert(isscalar(sst),'V003:NoMvdcCap:SSTCount', ...
    'Expected one Solid-state Transformer subsystem.');
buffer = find_system(sst{1},'SearchDepth',1,'LookUnderMasks','all', ...
    'FollowLinks','on','Name','MVDC_Buffer_Capacitor');
assert(isscalar(buffer),'V003:NoMvdcCap:BufferCount', ...
    'Expected one dedicated MVDC capacitor in the source model.');

originalCapacitance = str2double(get_param(buffer{1},'Capacitance'));
assert(abs(originalCapacitance-4.0e-3) <= 1.0e-12, ...
    'V003:NoMvdcCap:UnexpectedCapacitance', ...
    'Expected the dedicated source-model capacitor to be 4 mF.');
delete_block(buffer{1});
save_system(targetName,targetFile);
syncInfo = sync_v003_repaired(true,targetName);

remaining = find_system(sst{1},'SearchDepth',1,'LookUnderMasks','all', ...
    'FollowLinks','on','Name','MVDC_Buffer_Capacitor');
assert(isempty(remaining),'V003:NoMvdcCap:DeleteFailed', ...
    'Dedicated MVDC capacitor remains in the experimental model.');

info = struct();
info.source_model = sourceName;
info.target_model = targetName;
info.removed_block = 'Solid-state Transformer/MVDC_Buffer_Capacitor';
info.removed_capacitance_F = originalCapacitance;
info.remaining_buffer_count = numel(remaining);
info.controller_chart_body_sha256 = syncInfo.chart_body_sha256_after;
info.target_file = targetFile;
disp(info);
end
