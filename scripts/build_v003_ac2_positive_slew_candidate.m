function info = build_v003_ac2_positive_slew_candidate()
%BUILD_V003_AC2_POSITIVE_SLEW_CANDIDATE Embed candidate C in golden model.

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
addpath(genpath(repoRoot));
plant = v003_ac2_positive_slew_plant();
assert(isfile(plant.modelFile),'V003:Ac2Positive:ModelMissing', ...
    'Candidate model must first be copied from the golden model.');

open_system(plant.modelFile);
cleanup = onCleanup(@() close_system(plant.modelName,0));
root = sfroot;
machine = root.find('-isa','Stateflow.Machine','Name',plant.modelName);
assert(isscalar(machine),'V003:Ac2Positive:Machine', ...
    'Expected one Stateflow machine.');
charts = machine.find('-isa','Stateflow.EMChart');
controllerChart = find_chart(charts,'PWMAP1','DABPWM1');
loadChart = find_chart(charts,'V003_ActualP0','V003_ActualBreakPower');

sourceText = fileread(plant.controllerFile);
goldenText = fileread(plant.goldenControllerFile);
loadText = fileread(plant.loadFile);
chartBefore = controllerChart.Script;
assert(strcmp(sha256_text(chartBefore),sha256_text(goldenText)) || ...
    strcmp(sha256_text(chartBefore),sha256_text(sourceText)), ...
    'V003:Ac2Positive:UnexpectedChart', ...
    'Candidate chart is neither golden nor candidate-C source.');
assert(strcmp(sha256_text(loadChart.Script),sha256_text(loadText)), ...
    'V003:Ac2Positive:LoadChart', ...
    'Physical load chart differs from the golden embedded source.');

controllerChart.Script = sourceText;
save_system(plant.modelName,plant.modelFile);
chartAfter = controllerChart.Script;
assert(strcmp(sha256_text(chartAfter),sha256_text(sourceText)), ...
    'V003:Ac2Positive:ControllerHash', ...
    'Candidate-C chart did not retain the source exactly.');

info = struct();
info.schema = 'v003_ac2_positive_slew_build_v1';
info.model_file = strrep(plant.modelFile,'\','/');
info.model_sha256 = v003_sha256_file(plant.modelFile);
info.controller_sha256 = v003_sha256_file(plant.controllerFile);
info.chart_before_sha256 = sha256_text(chartBefore);
info.chart_after_sha256 = sha256_text(chartAfter);
info.golden_chart_sha256 = sha256_text(goldenText);
info.load_chart_unchanged = true;
disp(info);
clear cleanup
end

function chart = find_chart(charts,tokenA,tokenB)
chart = [];
for k = 1:numel(charts)
    if contains(charts(k).Script,tokenA) && contains(charts(k).Script,tokenB)
        chart = charts(k);
        return;
    end
end
assert(false,'V003:Ac2Positive:Chart','Required chart was not found.');
end

function hash = sha256_text(value)
digest = java.security.MessageDigest.getInstance('SHA-256');
bytes = unicode2native(value,'UTF-8');
digest.update(typecast(bytes,'int8'));
hash = lower(reshape(dec2hex(typecast(digest.digest(),'uint8'),2).',1,[]));
end
