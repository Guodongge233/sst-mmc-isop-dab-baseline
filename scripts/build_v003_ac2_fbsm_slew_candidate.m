function info = build_v003_ac2_fbsm_slew_candidate()
%BUILD_V003_AC2_FBSM_SLEW_CANDIDATE Embed the single ac2 repair candidate.

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
controllerFile = fullfile(repoRoot,'controllers', ...
    'SST_Controller_v003_ac2_fbsm_slew.m');
modelFile = fullfile(repoRoot,'models', ...
    'TFFMMC_fullMMC_ISOPDAB_v003_ac2_fbsm_slew_no_mvdc.slx');
[~,modelName] = fileparts(modelFile);
open_system(modelFile);
cleanup = onCleanup(@() close_system(modelName,0));

root = sfroot;
machine = root.find('-isa','Stateflow.Machine','Name',modelName);
assert(numel(machine) == 1,'V003:Ac2Candidate:Machine', ...
    'Expected one Stateflow machine in %s.',modelName);
charts = machine.find('-isa','Stateflow.EMChart');
controllerChart = [];
for k = 1:numel(charts)
    if contains(charts(k).Script,'PWMAP1') && ...
            contains(charts(k).Script,'DABPWM1')
        controllerChart = charts(k);
        break;
    end
end
assert(~isempty(controllerChart),'V003:Ac2Candidate:Chart', ...
    'Controller chart was not found in %s.',modelName);

controllerText = fileread(controllerFile);
controllerChart.Script = controllerText;
save_system(modelName,modelFile);

bufferBlocks = find_system(modelName,'LookUnderMasks','all', ...
    'FollowLinks','on','Name','MVDC_Buffer_Capacitor');
assert(isempty(bufferBlocks),'V003:Ac2Candidate:BufferPresent', ...
    'The candidate model contains a dedicated MVDC buffer capacitor.');

info = struct();
info.model_file = modelFile;
info.controller_file = controllerFile;
info.model_sha256 = v003_sha256_file(modelFile);
info.controller_sha256 = v003_sha256_file(controllerFile);
info.chart_text_sha256 = sha256_text(controllerChart.Script);
info.chart_matches_source = strcmp(info.controller_sha256, ...
    info.chart_text_sha256);
info.dedicated_mvdc_capacitor_present = false;
assert(info.chart_matches_source,'V003:Ac2Candidate:ChartHash', ...
    'Embedded chart text does not match candidate source.');
clear cleanup
end

function hash = sha256_text(value)
digest = java.security.MessageDigest.getInstance('SHA-256');
bytes = unicode2native(value,'UTF-8');
digest.update(typecast(bytes,'int8'));
hash = lower(reshape(dec2hex(typecast(digest.digest(),'uint8'),2).',1,[]));
end
