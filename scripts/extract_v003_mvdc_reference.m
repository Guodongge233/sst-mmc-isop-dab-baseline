function result = extract_v003_mvdc_reference()
%EXTRACT_V003_MVDC_REFERENCE Save the measured full-SST MVDC ripple trace.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
sourceCase = 'E1_no_mvdc_cap_preview_full';
sourceFile = fullfile(repoRoot,'results','repaired_v003',sourceCase, ...
    [sourceCase '.mat']);
assert(exist(sourceFile,'file') == 2,'V003:IsolatedDab:MissingMvdcSource', ...
    'Historical full-SST result is missing: %s',sourceFile);

saved = load(sourceFile,'data','manifest');
tSource = saved.data.t(:);
vSource = saved.data.dbg(:,243);
windowStart = 0.220;
windowStop = 0.400;
use = tSource >= windowStart & tSource <= windowStop;
t = tSource(use)-windowStart;
v = vSource(use);
[t,uniqueIndex] = unique(t,'stable');
v = v(uniqueIndex);

% Match the precharged 20 kV stack at t=0 without suppressing measured ripple.
v = 20.0e3+(v-v(1));
blend = min(max(t/5.0e-3,0.0),1.0);
blend = blend.^2.*(3.0-2.0*blend);
v = 20.0e3+blend.*(v-20.0e3);
if t(end) < 0.18
    t(end+1,1) = 0.18;
    v(end+1,1) = v(end);
end

mvdcReference = struct();
mvdcReference.schema = 'v003_measured_mvdc_reference_v1';
mvdcReference.time_s = t;
mvdcReference.voltage_V = v;
mvdcReference.source_case = sourceCase;
mvdcReference.source_window_s = [windowStart windowStop];
mvdcReference.source_signal = 'data.dbg(:,243)';
mvdcReference.description = [ ...
    'Measured physical sum(Vpri) from the full switching SST; shifted only ' ...
    'to make the first sample exactly 20 kV and smoothly blended for 5 ms.'];
mvdcReference.min_V = min(v);
mvdcReference.max_V = max(v);
mvdcReference.pp_V = max(v)-min(v);
mvdcReference.mean_V = mean(v);
if isfield(saved,'manifest') && isfield(saved.manifest,'model_sha256')
    mvdcReference.source_model_sha256 = saved.manifest.model_sha256;
end

outputFile = fullfile(repoRoot,'loads','MVDC_Ripple_Reference_v003.mat');
save(outputFile,'mvdcReference','-v7');
result = mvdcReference;
result.output_file = outputFile;
disp(result);
end
