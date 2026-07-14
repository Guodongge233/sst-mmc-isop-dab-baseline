function summary = analyze_v003_current_mapping(traceFile,outDir)
%ANALYZE_V003_CURRENT_MAPPING Find the unique Iabc/arm-current mapping.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
if nargin < 1 || strlength(string(traceFile)) == 0
    traceFile = fullfile(repoRoot,'results','repaired_v003', ...
        'W2_startup_ramp_35ms','W2_startup_ramp_35ms_startup_trace.csv');
end
if nargin < 2 || strlength(string(outDir)) == 0
    outDir = fullfile(repoRoot,'results','repaired_v003', ...
        'W3_current_mapping');
end
if ~exist(outDir,'dir')
    mkdir(outDir);
end

trace = readtable(traceFile);
use = trace.time_s >= 10.5e-3;
time = trace.time_s(use);
root = [trace.iA_A(use) trace.iB_A(use) trace.iC_A(use)];
arm = [trace.iAL_A(use)-trace.iAP_A(use) ...
    trace.iBL_A(use)-trace.iBP_A(use) ...
    trace.iCL_A(use)-trace.iCP_A(use)];
assert(numel(time) > 100,'V003:Mapping:Window', ...
    'The post-close mapping window is too short.');

phaseOrders = perms(1:3);
candidate = zeros(48,10);
row = 0;
for orderIndex = 1:size(phaseOrders,1)
    for signMask = 0:7
        row = row+1;
        signs = 2*bitget(signMask,1:3)-1;
        mapped = arm(:,phaseOrders(orderIndex,:)).*signs;
        delta = root-mapped;
        candidate(row,:) = [orderIndex signMask phaseOrders(orderIndex,:) ...
            signs rms_all(delta) mean_phase_correlation(root,mapped)];
    end
end
candidate = sortrows(candidate,9);
candidateTable = array2table(candidate,'VariableNames', ...
    {'order_index','sign_mask','phase_1','phase_2','phase_3', ...
    'sign_1','sign_2','sign_3','rms_error_A','mean_correlation'});
writetable(candidateTable,fullfile(outDir,'mapping_candidates.csv'));

bestOrder = candidate(1,3:5);
bestSigns = candidate(1,6:8);
bestMapped = arm(:,bestOrder).*bestSigns;
phaseRows = zeros(3,7);
for phase = 1:3
    [lagSamples,lagCorrelation] = best_lag(root(:,phase), ...
        bestMapped(:,phase),10);
    gain = bestMapped(:,phase)'*root(:,phase)/ ...
        max(bestMapped(:,phase)'*bestMapped(:,phase),eps);
    phaseRows(phase,:) = [phase correlation_value(root(:,phase), ...
        bestMapped(:,phase)) gain lagSamples ...
        lagSamples*median(diff(time)) sqrt(mean(root(:,phase).^2)) ...
        max(abs(root(:,phase)-bestMapped(:,phase)))];
    assert(lagCorrelation > 0.99,'V003:Mapping:Lag', ...
        'Best phase correlation is not unique/strong enough.');
end
phaseTable = array2table(phaseRows,'VariableNames', ...
    {'phase','correlation','gain','lag_samples','lag_s', ...
    'root_rms_A','max_abs_error_A'});
writetable(phaseTable,fullfile(outDir,'mapping_phase_metrics.csv'));

summary = struct();
summary.source_trace = strrep(char(traceFile),'\','/');
summary.window_start_s = time(1);
summary.window_end_s = time(end);
summary.sample_count = numel(time);
summary.phase_order = bestOrder;
summary.signs = bestSigns;
summary.rms_error_A = candidate(1,9);
summary.mean_correlation = candidate(1,10);
summary.second_best_rms_error_A = candidate(2,9);
summary.phase_metrics = table2struct(phaseTable);
summary.unique_identity_mapping = isequal(bestOrder,[1 2 3]) && ...
    isequal(bestSigns,[1 1 1]) && candidate(1,9) < 1e-6 && ...
    candidate(2,9) > 0.1;
write_json(fullfile(outDir,'mapping_summary.json'),summary);
assert(summary.unique_identity_mapping,'V003:Mapping:NotUnique', ...
    'The unique identity/+ mapping was not recovered.');
end

function value = rms_all(x)
value = sqrt(mean(x(:).*x(:)));
end

function value = mean_phase_correlation(a,b)
value = 0.0;
for phase = 1:3
    value = value+correlation_value(a(:,phase),b(:,phase))/3.0;
end
end

function value = correlation_value(a,b)
a = a-mean(a);
b = b-mean(b);
value = sum(a.*b)/max(sqrt(sum(a.*a)*sum(b.*b)),eps);
end

function [bestLag,bestCorrelation] = best_lag(reference,candidate,maxLag)
bestLag = 0;
bestCorrelation = -inf;
for lag = -maxLag:maxLag
    if lag < 0
        a = reference(1-lag:end);
        b = candidate(1:end+lag);
    elseif lag > 0
        a = reference(1:end-lag);
        b = candidate(1+lag:end);
    else
        a = reference;
        b = candidate;
    end
    value = correlation_value(a,b);
    if value > bestCorrelation
        bestCorrelation = value;
        bestLag = lag;
    end
end
end

function write_json(fileName,value)
fid = fopen(fileName,'wt');
assert(fid >= 0,'V003:Mapping:Write','Cannot write %s.',fileName);
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
end
