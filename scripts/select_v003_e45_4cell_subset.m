function selection = select_v003_e45_4cell_subset()
%SELECT_V003_E45_4CELL_SUBSET Select a power-representative S6 fixture.
% The four-cell bench contains S6's peak module 4 and E4's failing module
% 14. The other two modules are chosen from the healthy S6 checkpoint by
% minimizing the
% cycle-average secondary-power mismatch to one sixth of all 24 modules.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
caseId = 'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast';
checkpoint = fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '_raw_checkpoint.mat']);
assert(isfile(checkpoint),'V003:E45Subset:Checkpoint', ...
    'Missing S6 checkpoint: %s',checkpoint);

loaded = load(checkpoint,'out');
out = loaded.out;
[tIsec,iSecDc] = ts_matrix(out.log_IsecDcDab);
[tVlv,vLv] = ts_matrix(out.log_Vlv);
[tVpri,vPri] = ts_matrix(out.log_Vpri);
[tIpri,iPriDc] = ts_matrix(out.log_IpriDcDab);
vLvAtCurrent = interp1(tVlv,vLv(:,1),tIsec,'linear');
vPriAtCurrent = interp1(tVpri,vPri,tIsec,'linear');
iPriAtCurrent = interp1(tIpri,iPriDc,tIsec,'linear');
pSecondary = iSecDc.*vLvAtCurrent;
pPrimary = vPriAtCurrent.*iPriAtCurrent;

windowStart = 0.300000;
windowEnd = 0.485000;
period = 50.0e-6;
window = tIsec >= windowStart-0.5e-6 & ...
    tIsec < windowEnd-0.5e-6;
[pSecCycle,cycleTime] = cycle_average( ...
    tIsec(window),pSecondary(window,:),windowStart,period);
[pPriCycle,~] = cycle_average( ...
    tIsec(window),pPrimary(window,:),windowStart,period);
targetSecondary = sum(pSecCycle,2)/6.0;
targetPrimary = sum(pPriCycle,2)/6.0;

requiredModules = [4 14];
others = setdiff(1:24,requiredModules);
pairs = nchoosek(others,2);
candidateCount = size(pairs,1);
records = repmat(struct('rank',0,'module_1',0,'module_2',0, ...
    'module_3',0,'module_4',0,'secondary_rms_error_W',0, ...
    'secondary_normalized_rms',0,'secondary_mean_error_W',0, ...
    'secondary_max_abs_error_W',0,'primary_rms_error_W',0, ...
    'primary_normalized_rms',0),candidateCount,1);
secondaryScale = max(mean(abs(targetSecondary)),1.0);
primaryScale = max(mean(abs(targetPrimary)),1.0);
for index = 1:candidateCount
    modules = sort([requiredModules pairs(index,:)]);
    secError = sum(pSecCycle(:,modules),2)-targetSecondary;
    priError = sum(pPriCycle(:,modules),2)-targetPrimary;
    records(index).module_1 = modules(1);
    records(index).module_2 = modules(2);
    records(index).module_3 = modules(3);
    records(index).module_4 = modules(4);
    records(index).secondary_rms_error_W = ...
        sqrt(mean(secError.^2));
    records(index).secondary_normalized_rms = ...
        records(index).secondary_rms_error_W/secondaryScale;
    records(index).secondary_mean_error_W = mean(secError);
    records(index).secondary_max_abs_error_W = max(abs(secError));
    records(index).primary_rms_error_W = sqrt(mean(priError.^2));
    records(index).primary_normalized_rms = ...
        records(index).primary_rms_error_W/primaryScale;
end
ranking = struct2table(records);
ranking = sortrows(ranking,{'secondary_normalized_rms', ...
    'primary_normalized_rms','secondary_max_abs_error_W'}, ...
    {'ascend','ascend','ascend'});
ranking.rank = (1:height(ranking)).';
best = ranking(1,:);
selectedModules = best{1,{'module_1','module_2','module_3','module_4'}};

selection = struct();
selection.schema = 'v003_e45_s6_power_representative_subset_v1';
selection.source_case = caseId;
selection.source_checkpoint = relative_path(checkpoint,repoRoot);
selection.window_start_s = windowStart;
selection.window_end_s = windowEnd;
selection.cycle_period_s = period;
selection.cycle_count = numel(cycleTime);
selection.required_failure_modules = requiredModules;
selection.source_module_indices = selectedModules;
selection.source_carrier_offset_samples = ...
    round((selectedModules-1)*50.0/24.0);
selection.secondary_target_mean_W = mean(targetSecondary);
selection.primary_target_mean_W = mean(targetPrimary);
selection.secondary_rms_error_W = best.secondary_rms_error_W;
selection.secondary_normalized_rms = best.secondary_normalized_rms;
selection.secondary_mean_error_W = best.secondary_mean_error_W;
selection.secondary_max_abs_error_W = best.secondary_max_abs_error_W;
selection.primary_rms_error_W = best.primary_rms_error_W;
selection.primary_normalized_rms = best.primary_normalized_rms;
selection.candidate_subset_count = candidateCount;
selection.selection_rule = [ ...
    'Require modules 4 and 14; lexicographically minimize S6 cycle-average ' ...
    'secondary normalized RMS error to all-24/6, then primary ' ...
    'normalized RMS error, then secondary maximum absolute error.'];

outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'E4_dynamic_rootcause_offline');
if ~exist(outDir,'dir')
    mkdir(outDir);
end
writetable(ranking(1:min(20,height(ranking)),:),fullfile(outDir, ...
    'E45_s6_power_representative_subset_top20.csv'));
write_json(fullfile(outDir, ...
    'E45_s6_power_representative_subset.json'),selection);

fprintf(['Selected S6 four-cell subset [%s]: secondary RMS error ' ...
    '%.3f W (%.4f%%), primary RMS error %.3f W (%.4f%%).\n'], ...
    sprintf('%d ',selectedModules),selection.secondary_rms_error_W, ...
    100.0*selection.secondary_normalized_rms, ...
    selection.primary_rms_error_W, ...
    100.0*selection.primary_normalized_rms);
end

function [averaged,cycleTime] = cycle_average(time,data,startTime,period)
cycle = floor((time-startTime+0.25e-6)/period);
valid = cycle >= 0;
cycle = cycle(valid);
data = data(valid,:);
uniqueCycle = unique(cycle,'stable');
averaged = zeros(numel(uniqueCycle),size(data,2));
cycleTime = startTime+(double(uniqueCycle)+0.5)*period;
for index = 1:numel(uniqueCycle)
    averaged(index,:) = mean(data(cycle == uniqueCycle(index),:),1);
end
end

function [t,data] = ts_matrix(signal)
t = signal.Time(:);
data = signal.Data;
if ndims(data) == 3 && size(data,3) == numel(t)
    data = squeeze(data(:,1,:)).';
elseif isvector(data)
    data = data(:);
else
    data = reshape(data,numel(t),[]);
end
end

function value = relative_path(path,root)
value = strrep(path,[root filesep],'');
value = strrep(value,'\','/');
end

function write_json(path,value)
textValue = jsonencode(value,'PrettyPrint',true);
fid = fopen(path,'w');
assert(fid >= 0,'V003:E45Subset:JsonOpen','Cannot write %s.',path);
cleanup = onCleanup(@() fclose(fid));
fwrite(fid,textValue,'char');
clear cleanup
end
