function moduleMetrics = analyze_v003_dab_modules(caseId,windowStart)
%ANALYZE_V003_DAB_MODULES Summarize per-module DAB behavior.

if nargin < 1
    caseId = 'W6_M3_0p3MW_320ms';
end
if nargin < 2
    windowStart = 0.30;
end
repoRoot = fileparts(fileparts(mfilename('fullpath')));
resultFile = fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '.mat']);
saved = load(resultFile,'data');
trace = saved.data.dabTrace;
use = trace.time_s >= windowStart;

vpri = columns_with_prefix(trace,'Vpri_');
phi = columns_with_prefix(trace,'phi_');
pModel = columns_with_prefix(trace,'Pmodel_');
iPrimary = columns_with_prefix(trace,'IdcL_');
iSecondary = columns_with_prefix(trace,'Isec_');
iPrimaryDc = columns_with_prefix(trace,'IpriDc_');
iSecondaryDc = columns_with_prefix(trace,'IsecDc_');
vLv = trace.Vlv_V;

module = (1:size(vpri,2)).';
VpriMean_V = mean(vpri(use,:),1).';
VpriMin_V = min(vpri(use,:),[],1).';
VpriMax_V = max(vpri(use,:),[],1).';
phiMean_rad = mean(phi(use,:),1).';
phiActiveRatio = mean(abs(phi(use,:)) > 1e-12,1).';
PmodelMean_W = mean(pModel(use,:),1).';
PprimaryMean_W = mean(vpri(use,:).*iPrimaryDc(use,:),1).';
PsecondaryMean_W = mean(vLv(use).*iSecondaryDc(use,:),1).';
IprimaryRms_A = sqrt(mean(iPrimary(use,:).^2,1)).';
IprimaryPeak_A = max(abs(iPrimary(use,:)),[],1).';
IsecondaryRms_A = sqrt(mean(iSecondary(use,:).^2,1)).';
IsecondaryPeak_A = max(abs(iSecondary(use,:)),[],1).';

moduleMetrics = table(module,VpriMean_V,VpriMin_V,VpriMax_V, ...
    phiMean_rad,phiActiveRatio,PmodelMean_W,PprimaryMean_W, ...
    PsecondaryMean_W,IprimaryRms_A,IprimaryPeak_A, ...
    IsecondaryRms_A,IsecondaryPeak_A);
[~,order] = sort(moduleMetrics.VpriMean_V,'descend');
disp(moduleMetrics(order,:));
writetable(moduleMetrics,fullfile(repoRoot,'results','repaired_v003', ...
    caseId,[caseId '_module_metrics.csv']));
end

function values = columns_with_prefix(trace,prefix)
names = trace.Properties.VariableNames;
values = trace{:,startsWith(names,prefix)};
end
