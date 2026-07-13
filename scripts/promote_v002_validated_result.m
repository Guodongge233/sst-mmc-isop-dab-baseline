function [results,data] = promote_v002_validated_result(sourceFile)
%PROMOTE_V002_VALIDATED_RESULT Promote the matching validated switching run.
scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
outDir = fullfile(repoRoot,'results','forwardfeedback','all_mpc');
if nargin < 1 || strlength(string(sourceFile)) == 0
    sourceFile = fullfile(outDir, ...
        'ff_all_mpc_stop0p350_c1_720uF_bidirectional_no_stagger.mat');
end
sourceFile = char(string(sourceFile));
raw = load(sourceFile,'results','data');
results = raw.results;
data = raw.data;

idxLoad = data.tVlv >= 0.25;
results.Vlv_mean_load_window = mean(data.Vlv(idxLoad));
results.Vlv_pp_load_window = max(data.Vlv(idxLoad)) - min(data.Vlv(idxLoad));
results.Vlv_min_load_window = min(data.Vlv(idxLoad));
results.Vlv_max_load_window = max(data.Vlv(idxLoad));
results.Preview_enable = 1.0;
idxFull = data.t >= 0.20;
results.FBSM_full_window_min = min(data.VcapMin(idxFull));
results.FBSM_full_window_max = max(data.VcapMax(idxFull));
results.validation_source = ...
    'results/forwardfeedback/all_mpc/ff_all_mpc_stop0p350_c1_720uF_bidirectional_no_stagger.mat';
results.validation_note = ...
    'C1=720uF; no PI; regulated load passes; DAB switching-start and FBSM precharge transients reported separately';

targetFile = fullfile(outDir,'ff_all_mpc_stop0p350.mat');
save(targetFile,'results','data','-v7.3');
[results,data] = run_v002_all_mpc_ff(false,0.35,false);
save(targetFile,'results','data','-v7.3');
end
