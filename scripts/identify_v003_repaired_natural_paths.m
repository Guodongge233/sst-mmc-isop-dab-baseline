function result = identify_v003_repaired_natural_paths(caseId)
% Full-switching path calibration from one repaired continuous task trace.
% Dynamic power paths use ARX/FOPDT fits. Energy paths use finite-window
% conservation so switching ripple is not differentiated sample by sample.
if nargin < 1 || strlength(string(caseId)) == 0
    caseId = 'R0_absolute_arm_energy_fcs_no_preview_full_r3';
end
caseId = char(string(caseId));
noMvdcPlant = contains(string(caseId),"no_mvdc",'IgnoreCase',true);
repoRoot = fileparts(fileparts(mfilename('fullpath')));
caseDir = fullfile(repoRoot,'results','repaired_v003',caseId);
sourceFile = fullfile(caseDir,[caseId '.mat']);
assert(exist(sourceFile,'file') == 2,'V003:W8:MissingSource', ...
    'Continuous source result does not exist: %s',sourceFile);
saved = load(sourceFile,'data','result','manifest');
assert(saved.result.continuous_from_zero && ...
    ~saved.result.operating_point_used,'V003:W8:SourceContract', ...
    'W8 source must be a continuous t=0 result without an operating point.');

[t,x] = uniform_trace(saved.data.t,saved.data.dbg,0.220, ...
    saved.result.stop_time_s,100e-6);
Ts = median(diff(t));
smoothSamples = max(round(1.0e-3/Ts),1);
f = @(z) movmean(z,smoothSamples,'Endpoints','shrink');

uMmc = f(x(:,3));
pGrid = f(x(:,88));
pDabModel = f(x(:,40));
pDabPrimary = f(x(:,233));
pLoad = f(x(:,236));
pLoss = f(x(:,249));
wFbsm = f(x(:,221));
if noMvdcPlant
    wAuxiliary = f(x(:,226));
    auxiliaryPath = 'uMMC_to_W_Vpri';
    auxiliaryMethod = ...
        'FOPDT source followed by physical C1/Vpri energy allocation';
else
    wAuxiliary = f(x(:,225));
    auxiliaryPath = 'uMMC_to_W_MVDC';
    auxiliaryMethod = ...
        'FOPDT source followed by identified energy allocation';
end
iZCommon = f(mean(x(:,73:75),2));
vdc = f(x(:,243));

mmcFit = fit_fopdt(t,uMmc,pGrid,15e-3);
dabFit = fit_fopdt(t,pDabModel,pDabPrimary,5e-3);

netMmc = pGrid-pDabPrimary-pLoss;
[dWFbsm,netMmcWindow,tEnergy] = windowed_energy_rate( ...
    t,wFbsm,netMmc,5.0e-3);
[dWAuxiliary,~,~] = windowed_energy_rate( ...
    t,wAuxiliary,netMmc,5.0e-3);
fbsmRate = fit_static_gain(netMmcWindow,dWFbsm);
auxiliaryRate = fit_static_gain(netMmcWindow,dWAuxiliary);
lvValidation = identify_lv_cap_energy(repoRoot);
lvRate = lvValidation.fit;

phasePower = sum(f(x(:,84:86).*x(:,7:9)),2);
[dWFbsmIz,predictorsIz,~] = windowed_energy_rate( ...
    t,wFbsm,[phasePower,iZCommon],5.0e-3);
iZObservedFit = fit_two_static(predictorsIz(:,1), ...
    predictorsIz(:,2),dWFbsmIz);
iZPhysicalPrediction = predictorsIz(:,1)+ ...
    3.0*mean(vdc)*predictorsIz(:,2);
iZPhysicalResidual = dWFbsmIz-iZPhysicalPrediction;
iZRate = struct('offset',mean(iZPhysicalResidual), ...
    'gain',3.0*mean(vdc), ...
    'gain_ci_low',3.0*min(vdc), ...
    'gain_ci_high',3.0*max(vdc), ...
    'nrmse',1.0-norm(iZPhysicalResidual-mean(iZPhysicalResidual))/ ...
    max(norm(dWFbsmIz-mean(dWFbsmIz)),eps));

rows = [fopdt_row('uMMC_to_PgridTrue',mmcFit,'W','W', ...
        'natural-task ARX/FOPDT'); ...
    integrator_row('uMMC_to_W_FBSM',mmcFit,fbsmRate,'W','J', ...
        'FOPDT source followed by identified energy allocation'); ...
    integrator_row(auxiliaryPath,mmcFit,auxiliaryRate,'W','J', ...
        auxiliaryMethod); ...
    static_row('iZ_common_to_W_FBSM',iZRate,'A','J/s', ...
        'physical phase-energy equation with measured Vdc bounds'); ...
    fopdt_row('phi_to_P_dab_primary',dabFit,'Pmodel(phi,V)','W', ...
        'nonlinear SPS phi command normalized to model power'); ...
    static_row('P_dab_to_E_LV',lvRate,'W','J/s', ...
        '1 ms integrated 24-capacitor KCL from 5-7 us logs')];

operating = operating_point_table(t,x,pGrid,pDabPrimary,pLoad);
if noMvdcPlant
    outDir = fullfile(repoRoot,'results','repaired_v003', ...
        'no_mvdc_identification');
    filePrefix = 'E1_no_mvdc';
else
    outDir = fullfile(repoRoot,'results','repaired_v003','W8_identification');
    filePrefix = 'W8_natural';
end
if ~exist(outDir,'dir')
    mkdir(outDir);
end
pathFile = fullfile(outDir,[filePrefix '_path_identification.csv']);
opFile = fullfile(outDir,[filePrefix '_operating_points.csv']);
figureFile = fullfile(outDir,[filePrefix '_path_identification.png']);
manifestFile = fullfile(outDir,[filePrefix '_identification_manifest.json']);
lvValidationFile = fullfile(outDir,[filePrefix '_lv_cap_energy_validation.csv']);
writetable(rows,pathFile);
writetable(operating,opFile);
writetable(lvValidation.summary,lvValidationFile);
write_identification_figure(t,uMmc,pGrid,pDabModel,pDabPrimary, ...
    tEnergy,netMmcWindow,dWFbsm,fbsmRate,lvValidation,figureFile);

eLead = max([mmcFit.delay10_s+mmcFit.rise10_90_s, ...
    dabFit.delay10_s+dabFit.rise10_90_s]);
manifest = struct();
if noMvdcPlant
    manifest.schema = 'v003_no_mvdc_fullswitch_calibration_v1';
else
    manifest.schema = 'v003_w8_fullswitch_calibration_v2';
end
manifest.source_case = caseId;
manifest.source_model_sha256 = saved.manifest.model_sha256;
manifest.source_controller_sha256 = saved.manifest.controller_sha256;
manifest.continuous_from_zero = true;
manifest.excitation = 'continuous natural multi-level full-switching task trajectory';
manifest.status = 'historical_fullswitch_calibration_for_average_screening';
manifest.dedicated_mvdc_capacitor_present = ~noMvdcPlant;
manifest.auxiliary_energy_path = auxiliaryPath;
manifest.sample_time_s = Ts;
manifest.identified_energy_equivalent_lead_s = eLead;
manifest.energy_rate_window_s = 5.0e-3;
manifest.lv_capacitance_F = 24*720e-6;
manifest.lv_energy_window_s = lvValidation.window_s;
manifest.lv_energy_source_sample_time_max_s = ...
    max(lvValidation.summary.sample_time_s);
manifest.lv_energy_source_cases = cellstr(lvValidation.summary.source_case);
manifest.lv_energy_gain = lvRate.gain;
manifest.lv_energy_gain_ci95 = [lvRate.gain_ci_low,lvRate.gain_ci_high];
manifest.lv_energy_nrmse = lvRate.nrmse;
manifest.lv_downsample_alias_guard = ...
    'Long-run 46 us Iclv trace is excluded; switching period is 50 us.';
manifest.iZ_observed_multivariable_gain_W_per_A = iZObservedFit.gain2;
manifest.iZ_observed_multivariable_gain_ci95 = [ ...
    iZObservedFit.gain2_ci_low,iZObservedFit.gain2_ci_high];
manifest.iZ_physical_gain_W_per_A = iZRate.gain;
manifest.path_table = strrep(pathFile,'\','/');
manifest.operating_point_table = strrep(opFile,'\','/');
manifest.lv_energy_validation_table = strrep(lvValidationFile,'\','/');
write_json(manifestFile,manifest);

result = struct('paths',rows,'operating_points',operating, ...
    'manifest',manifest,'path_file',pathFile,'operating_point_file',opFile, ...
    'figure_file',figureFile,'manifest_file',manifestFile, ...
    'lv_energy_validation_file',lvValidationFile);
disp(rows);
disp(operating);
end

function validation = identify_lv_cap_energy(repoRoot)
sourceCases = ["W6_M1_multimeter_semantics_82ms_r14"; ...
    "W6_M3_0p3MW_1us_120ms_r5"];
window = 1.0e-3;
clv = 24*720e-6;
allInputEnergy = zeros(0,1);
allMeasuredEnergy = zeros(0,1);
allIndex = zeros(0,1);
summaryRows = cell(numel(sourceCases),9);
sampleOffset = 0;
for q = 1:numel(sourceCases)
    caseId = char(sourceCases(q));
    traceFile = fullfile(repoRoot,'results','repaired_v003',caseId, ...
        [caseId '_dab_trace.csv']);
    assert(exist(traceFile,'file') == 2,'V003:W8:LvTraceMissing', ...
        'High-resolution LV-capacitor trace is missing: %s',traceFile);
    trace = readtable(traceFile);
    capNames = startsWith(trace.Properties.VariableNames,'Iclv_');
    assert(nnz(capNames) == 24,'V003:W8:LvCapChannels', ...
        'Expected 24 independent LV capacitor-current channels.');
    t = trace.time_s;
    sampleTime = median(diff(t));
    assert(sampleTime <= 10e-6,'V003:W8:LvTraceAliased', ...
        'LV-capacitor source must be sampled at 10 us or faster.');
    v = trace.Vlv_V;
    pCap = v.*sum(trace{:,capNames},2);
    wCap = 0.5*clv*v.^2;
    integratedPower = cumtrapz(t,pCap);
    shift = max(round(window/sampleTime),1);
    deltaMeasured = wCap(shift+1:end)-wCap(1:end-shift);
    deltaInput = integratedPower(shift+1:end)- ...
        integratedPower(1:end-shift);
    finite = isfinite(deltaMeasured) & isfinite(deltaInput);
    active = abs(deltaInput) > 0.10*sqrt(mean(deltaInput(finite).^2));
    use = finite & active;
    inputUse = deltaInput(use);
    measuredUse = deltaMeasured(use);
    fitCase = fit_static_gain(inputUse,measuredUse);
    correlation = centered_correlation(inputUse,measuredUse);
    sampleIndex = sampleOffset+(1:nnz(use)).';
    sampleOffset = sampleIndex(end);
    allInputEnergy = [allInputEnergy; inputUse]; %#ok<AGROW>
    allMeasuredEnergy = [allMeasuredEnergy; measuredUse]; %#ok<AGROW>
    allIndex = [allIndex; sampleIndex]; %#ok<AGROW>
    summaryRows(q,:) = {string(caseId),sampleTime,window,nnz(use), ...
        fitCase.gain,fitCase.gain_ci_low,fitCase.gain_ci_high, ...
        fitCase.nrmse,correlation};
end
fit = fit_static_gain(allInputEnergy,allMeasuredEnergy);
validation = struct();
validation.fit = fit;
validation.window_s = window;
validation.sample_index = allIndex;
validation.integrated_current_energy_J = allInputEnergy;
validation.measured_cap_energy_delta_J = allMeasuredEnergy;
validation.summary = cell2table(summaryRows,'VariableNames', ...
    {'source_case','sample_time_s','energy_window_s','sample_count', ...
    'gain','gain_ci95_low','gain_ci95_high','NRMSE','correlation'});
end

function value = centered_correlation(a,b)
ac = a-mean(a);
bc = b-mean(b);
value = (ac.'*bc)/max(sqrt((ac.'*ac)*(bc.'*bc)),eps);
end

function [tq,xq] = uniform_trace(t,x,t0,t1,Ts)
tq = (ceil(t0/Ts)*Ts:Ts:floor(t1/Ts)*Ts).';
assert(numel(tq) >= 100,'V003:W8:UniformTrace','Trace is too short.');
xq = interp1(t,x,tq,'linear');
assert(all(isfinite(xq),'all'),'V003:W8:FiniteTrace', ...
    'Uniform trace contains nonfinite values.');
end

function fit = fit_fopdt(t,u,y,maxDelay)
Ts = median(diff(t));
uScale = max(std(u),1.0);
yScale = max(std(y),1.0);
un = (u-mean(u))/uScale;
yn = (y-mean(y))/yScale;
maxDelaySamples = max(round(maxDelay/Ts),0);
bestSse = inf;
best = struct();
for delay = 0:maxDelaySamples
    idx = (max(delay+1,2):numel(t)).';
    design = [yn(idx-1),un(idx-delay),ones(numel(idx),1)];
    target = yn(idx);
    beta = design\target;
    a = beta(1);
    b = beta(2);
    if ~(a > 0.0 && a < 0.99999 && b > 0.0)
        continue;
    end
    residual = target-design*beta;
    sse = sum(residual.^2);
    if sse < bestSse
        bestSse = sse;
        best.delay = delay;
        best.beta = beta;
        best.design = design;
        best.target = target;
        best.residual = residual;
        best.idx = idx;
    end
end
assert(isfield(best,'beta'),'V003:W8:FopdtFit', ...
    'No stable positive-gain FOPDT candidate was identified.');

a = best.beta(1);
b = best.beta(2);
gainNormalized = b/(1.0-a);
gain = gainNormalized*yScale/uScale;
tau = -Ts/log(a);
delay = best.delay*Ts;
yHat = zeros(size(yn));
yHat(1:max(best.delay+1,1)) = yn(1:max(best.delay+1,1));
for k = max(best.delay+2,2):numel(yn)
    yHat(k) = a*yHat(k-1)+b*un(k-best.delay)+best.beta(3);
end
use = max(best.delay+2,2):numel(yn);
nrmse = 1.0-norm(yn(use)-yHat(use))/ ...
    max(norm(yn(use)-mean(yn(use))),eps);

dof = max(numel(best.target)-size(best.design,2),1);
sigma2 = sum(best.residual.^2)/dof;
covBeta = sigma2*pinv(best.design.'*best.design);
gradientGain = [b/(1.0-a)^2,1.0/(1.0-a),0.0];
gainSeNormalized = sqrt(max(gradientGain*covBeta*gradientGain.',0.0));
gainSe = gainSeNormalized*yScale/uScale;
fit = struct();
fit.delay_s = delay;
fit.tau_s = tau;
fit.delay10_s = delay-tau*log(0.9);
fit.rise10_90_s = tau*log(9.0);
fit.settling_2pct_s = delay-tau*log(0.02);
fit.gain = gain;
fit.gain_ci_low = gain-1.96*gainSe;
fit.gain_ci_high = gain+1.96*gainSe;
fit.nrmse = nrmse;
fit.energy_equivalent_lead_s = fit.delay10_s+fit.rise10_90_s;
end

function fit = fit_static_gain(u,y)
uScale = max(std(u),1.0);
design = [ones(numel(u),1),u/uScale];
beta = design\y;
yHat = design*beta;
residual = y-yHat;
dof = max(numel(y)-2,1);
sigma2 = sum(residual.^2)/dof;
covBeta = sigma2*pinv(design.'*design);
gain = beta(2)/uScale;
gainSe = sqrt(max(covBeta(2,2),0.0))/uScale;
fit = struct('offset',beta(1),'gain',gain, ...
    'gain_ci_low',gain-1.96*gainSe, ...
    'gain_ci_high',gain+1.96*gainSe, ...
    'nrmse',1.0-norm(residual)/max(norm(y-mean(y)),eps));
end

function fit = fit_two_static(u1,u2,y)
scales = max(std([u1,u2],0,1),1.0);
design = [ones(numel(y),1),u1/scales(1),u2/scales(2)];
beta = design\y;
yHat = design*beta;
residual = y-yHat;
dof = max(numel(y)-3,1);
sigma2 = sum(residual.^2)/dof;
covBeta = sigma2*pinv(design.'*design);
gain1 = beta(2)/scales(1);
gain2 = beta(3)/scales(2);
gain1Se = sqrt(max(covBeta(2,2),0.0))/scales(1);
gain2Se = sqrt(max(covBeta(3,3),0.0))/scales(2);
fit = struct('offset',beta(1),'gain1',gain1,'gain2',gain2, ...
    'gain1_ci_low',gain1-1.96*gain1Se, ...
    'gain1_ci_high',gain1+1.96*gain1Se, ...
    'gain2_ci_low',gain2-1.96*gain2Se, ...
    'gain2_ci_high',gain2+1.96*gain2Se, ...
    'nrmse',1.0-norm(residual)/max(norm(y-mean(y)),eps));
end

function [rate,inputAverage,tRate] = windowed_energy_rate(t,w,u,window)
Ts = median(diff(t));
shift = max(round(window/Ts),1);
assert(numel(t) > 2*shift,'V003:W8:EnergyWindow', ...
    'Energy trace is too short for the requested finite window.');
rate = (w(shift+1:end)-w(1:end-shift))./ ...
    (t(shift+1:end)-t(1:end-shift));
inputFiltered = movmean(u,[shift-1 0],1,'Endpoints','shrink');
inputAverage = inputFiltered(shift+1:end,:);
tRate = t(shift+1:end);
end

function row = fopdt_row(path,fit,inputUnit,outputUnit,method)
row = table(string(path),string(inputUnit),string(outputUnit), ...
    fit.delay10_s,fit.rise10_90_s,fit.settling_2pct_s,fit.gain, ...
    fit.gain_ci_low,fit.gain_ci_high,fit.nrmse, ...
    fit.energy_equivalent_lead_s,string(method), ...
    'VariableNames',{'path','input_unit','output_unit','delay10_s', ...
    'rise10_90_s','settling_2pct_s','gain','gain_ci95_low', ...
    'gain_ci95_high','NRMSE','energy_equivalent_lead_s','method'});
end

function row = integrator_row(path,dynamicFit,rateFit,inputUnit,outputUnit,method)
row = table(string(path),string(inputUnit),string(outputUnit), ...
    dynamicFit.delay10_s,dynamicFit.rise10_90_s,NaN,rateFit.gain, ...
    rateFit.gain_ci_low,rateFit.gain_ci_high,rateFit.nrmse, ...
    dynamicFit.energy_equivalent_lead_s,string(method), ...
    'VariableNames',{'path','input_unit','output_unit','delay10_s', ...
    'rise10_90_s','settling_2pct_s','gain','gain_ci95_low', ...
    'gain_ci95_high','NRMSE','energy_equivalent_lead_s','method'});
end

function row = static_row(path,fit,inputUnit,outputUnit,method)
row = table(string(path),string(inputUnit),string(outputUnit), ...
    0.0,0.0,NaN,fit.gain,fit.gain_ci_low,fit.gain_ci_high,fit.nrmse, ...
    0.0,string(method), ...
    'VariableNames',{'path','input_unit','output_unit','delay10_s', ...
    'rise10_90_s','settling_2pct_s','gain','gain_ci95_low', ...
    'gain_ci95_high','NRMSE','energy_equivalent_lead_s','method'});
end

function operating = operating_point_table(t,x,pGrid,pDab,pLoad)
labels = ["0p3MW";"1p2MW";"2p4MW";"1p6MW_recovery"];
starts = [0.260;0.340;0.540;0.780];
ends = [0.290;0.370;0.650;0.880];
n = numel(labels);
loadMean = zeros(n,1); gridMean = zeros(n,1); dabMean = zeros(n,1);
phiMean = zeros(n,1); phiMax = zeros(n,1); vLvMean = zeros(n,1);
vMvdcMean = zeros(n,1); armProxy = zeros(n,1);
for k = 1:n
    use = t >= starts(k) & t <= min(ends(k),t(end));
    assert(nnz(use) >= 10,'V003:W8:OperatingPoint', ...
        'Missing operating-point interval %s.',labels(k));
    loadMean(k) = mean(pLoad(use));
    gridMean(k) = mean(pGrid(use));
    dabMean(k) = mean(pDab(use));
    phiMean(k) = mean(abs(x(use,34)));
    phiMax(k) = max(abs(x(use,34)));
    vLvMean(k) = mean(x(use,14));
    vMvdcMean(k) = mean(x(use,243));
    armProxy(k) = max(abs(x(use,73:75)),[],'all');
end
operating = table(labels,starts,ends,loadMean,gridMean,dabMean, ...
    phiMean,phiMax,dabMean./max(phiMean,1e-9),vLvMean,vMvdcMean,armProxy, ...
    'VariableNames',{'operating_point','start_s','end_s','Pload_mean_W', ...
    'Pgrid_true_mean_W','Pdab_primary_mean_W','phi_abs_mean_rad', ...
    'phi_abs_max_rad','Pdab_per_phi_W_per_rad','Vlv_mean_V', ...
    'Vmvdc_mean_V','iCirc_abs_peak_A'});
end

function write_identification_figure(t,uMmc,pGrid,pDabModel,pDab, ...
    tEnergy,netMmc,dWFbsm,fbsmFit,lvValidation,fileName)
fig = figure('Visible','off','Color','w','Position',[80 80 1240 850]);
layout = tiledlayout(fig,4,1,'TileSpacing','compact','Padding','compact');
nexttile(layout);
plot(t,uMmc/1e6,'--','LineWidth',1.0); hold on;
plot(t,pGrid/1e6,'LineWidth',1.0); grid on; ylabel('Power (MW)');
legend('uMMC','Pgrid true','Location','northwest','NumColumns',2);
nexttile(layout);
plot(t,pDabModel/1e6,'--','LineWidth',1.0); hold on;
plot(t,pDab/1e6,'LineWidth',1.0); grid on; ylabel('Power (MW)');
legend('SPS model from phi','DAB primary true','Location','northwest', ...
    'NumColumns',2);
nexttile(layout);
plot(tEnergy,dWFbsm/1e6,'LineWidth',0.9); hold on;
plot(tEnergy,(fbsmFit.offset+fbsmFit.gain*netMmc)/1e6, ...
    '--','LineWidth',1.0);
grid on; ylabel('dW_FBSM/dt (MW)');
legend('Measured','Structured fit','Location','northwest','NumColumns',2);
nexttile(layout);
plot(lvValidation.sample_index,lvValidation.measured_cap_energy_delta_J, ...
    'LineWidth',0.8); hold on;
plot(lvValidation.sample_index,lvValidation.fit.offset+ ...
    lvValidation.fit.gain*lvValidation.integrated_current_energy_J, ...
    '--','LineWidth',0.9);
grid on; ylabel('\Delta E_{LV} (J)'); xlabel('Validation sample');
legend('Measured from C_{LV}V^2/2','Integrated V\SigmaI_C fit', ...
    'Location','northwest','NumColumns',2);
title(layout,'W8 full-switching path calibration');
exportgraphics(fig,fileName,'Resolution',180);
close(fig);
end

function write_json(fileName,value)
fid = fopen(fileName,'wt');
assert(fid >= 0,'V003:W8:Write','Cannot write %s.',fileName);
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
end
