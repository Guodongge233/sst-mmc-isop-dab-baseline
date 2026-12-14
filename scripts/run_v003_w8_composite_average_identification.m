function result = run_v003_w8_composite_average_identification()
%RUN_V003_W8_COMPOSITE_AVERAGE_IDENTIFICATION One-shot W8 excitation audit.
% The incremental average paths are calibrated only from repaired
% full-switching data. One deterministic record contains up/down steps,
% three amplitudes, and PRBS excitation at all required operating points.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
outDir = fullfile(repoRoot,'results','repaired_v003','W8_identification');
if ~exist(outDir,'dir')
    mkdir(outDir);
end
pathFile = fullfile(outDir,'W8_natural_path_identification.csv');
opFile = fullfile(outDir,'W8_natural_operating_points.csv');
manifestFile = fullfile(outDir,'W8_natural_identification_manifest.json');
if exist(pathFile,'file') ~= 2 || exist(opFile,'file') ~= 2 || ...
        exist(manifestFile,'file') ~= 2
    identify_v003_repaired_natural_paths();
end

calibration = readtable(pathFile);
operating = readtable(opFile);
naturalManifest = jsondecode(fileread(manifestFile));
cfg = composite_config(calibration,operating);

allRows = cell(0,1);
traces = cell(cfg.operating_point_count,1);
for k = 1:cfg.operating_point_count
    excitation = composite_excitation(cfg,cfg.base_power_W(k));
    traces{k} = simulate_incremental_paths(cfg,excitation, ...
        cfg.base_power_W(k));
    rows = identify_operating_point(cfg,traces{k}, ...
        cfg.operating_point(k),cfg.base_power_W(k),calibration);
    allRows{end+1,1} = rows; %#ok<AGROW>
end
paths = vertcat(allRows{:});
decisions = identification_decisions(cfg,paths,naturalManifest);

resultFile = fullfile(outDir,'W8_composite_average_identification.mat');
tableFile = fullfile(outDir,'W8_composite_average_paths.csv');
decisionFile = fullfile(outDir,'W8_identified_timing_decisions.csv');
figureFile = fullfile(outDir,'W8_composite_average_identification.png');
outputManifestFile = fullfile(outDir, ...
    'W8_composite_average_identification_manifest.json');

writetable(paths,tableFile);
writetable(struct2table(decisions,'AsArray',true),decisionFile);
write_composite_figure(cfg,traces,figureFile);
manifest = output_manifest(cfg,paths,decisions,naturalManifest, ...
    pathFile,opFile,tableFile,decisionFile,figureFile);
write_json(outputManifestFile,manifest);
save(resultFile,'cfg','paths','decisions','traces','manifest','-v7.3');

result = struct('config',cfg,'paths',paths,'decisions',decisions, ...
    'manifest',manifest,'result_file',resultFile,'path_file',tableFile, ...
    'decision_file',decisionFile,'figure_file',figureFile, ...
    'manifest_file',outputManifestFile);
disp(paths);
disp(struct2table(decisions,'AsArray',true));
end

function cfg = composite_config(calibration,operating)
cfg = struct();
cfg.Ts_s = 100e-6;
cfg.record_duration_s = 0.80;
cfg.P_rated_W = 2.40e6;
cfg.Vdc_V = 20.0e3;
cfg.Vpri_V = 20.0e3/24.0;
cfg.Vlv_V = 800.0;
cfg.Ndab = 24;
cfg.fs_DAB_Hz = 20.0e3;
cfg.L_DAB_H = 13.225347e-6;
cfg.turns_ratio = 25.0/24.0;
cfg.phi_limit_rad = 0.30*pi;
cfg.Clv_F = 24*720e-6;
cfg.operating_point = ["0p3MW";"1p2MW";"2p4MW"];
cfg.base_power_W = [0.30e6;1.20e6;2.40e6];
cfg.operating_point_count = numel(cfg.base_power_W);
cfg.amplitude_pu = [0.02,0.05,0.08];
cfg.excitation_contract = ...
    'one record: +/-2%, +/-5%, then 2/5/8% deterministic PRBS';

mmc = row_for_path(calibration,'uMMC_to_PgridTrue');
dab = row_for_path(calibration,'phi_to_P_dab_primary');
fbsm = row_for_path(calibration,'uMMC_to_W_FBSM');
mvdc = row_for_path(calibration,'uMMC_to_W_MVDC');
iz = row_for_path(calibration,'iZ_common_to_W_FBSM');
lv = row_for_path(calibration,'P_dab_to_E_LV');
cfg.mmc_gain = mmc.gain;
cfg.mmc_tau_s = mmc.rise10_90_s/log(9.0);
cfg.mmc_delay_s = max(mmc.delay10_s+cfg.mmc_tau_s*log(0.9),0.0);
cfg.dab_normalized_gain = dab.gain;
cfg.dab_tau_s = dab.rise10_90_s/log(9.0);
cfg.dab_delay_s = max(dab.delay10_s+cfg.dab_tau_s*log(0.9),0.0);
cfg.fbsm_allocation = fbsm.gain/max(mmc.gain,eps);
cfg.mvdc_allocation = mvdc.gain/max(mmc.gain,eps);
cfg.iz_gain_W_per_A = iz.gain;
cfg.lv_energy_gain = lv.gain;
cfg.calibration_operating_points = operating.operating_point;
end

function row = row_for_path(tableValue,path)
use = string(tableValue.path) == string(path);
assert(nnz(use) == 1,'V003:W8:CalibrationPath', ...
    'Expected one calibration row for %s.',path);
row = table2struct(tableValue(use,:));
end

function excitation = composite_excitation(cfg,basePower)
t = (0:cfg.Ts_s:cfg.record_duration_s).';
shape = zeros(size(t));
shape(t >= 0.05 & t < 0.10) = cfg.amplitude_pu(1);
shape(t >= 0.15 & t < 0.20) = -cfg.amplitude_pu(1);
shape(t >= 0.25 & t < 0.30) = cfg.amplitude_pu(2);
shape(t >= 0.35 & t < 0.40) = -cfg.amplitude_pu(2);
shape = add_prbs(shape,t,0.45,0.55,cfg.amplitude_pu(1),10e-3);
shape = add_prbs(shape,t,0.55,0.65,cfg.amplitude_pu(2),10e-3);
shape = add_prbs(shape,t,0.65,0.75,cfg.amplitude_pu(3),10e-3);

powerDelta = cfg.P_rated_W*shape;
absolutePower = min(max(basePower+powerDelta,0.05e6),2.75e6);
powerDelta = absolutePower-basePower;
phi = zeros(size(t));
for k = 1:numel(t)
    phi(k) = phi_from_power(absolutePower(k),cfg);
end
phiBase = phi_from_power(basePower,cfg);
excitation = struct('t',t,'shape',shape,'power_delta_W',powerDelta, ...
    'phi_rad',phi,'phi_delta_rad',phi-phiBase, ...
    'iz_delta_A',powerDelta/cfg.iz_gain_W_per_A);
end

function shape = add_prbs(shape,t,t0,t1,amplitude,holdTime)
pattern = [1;-1;1;1;-1;-1;1;-1;-1;1;1;-1;1;-1;1;-1];
use = find(t >= t0 & t < t1);
for k = 1:numel(use)
    bit = floor((t(use(k))-t0)/holdTime)+1;
    shape(use(k)) = amplitude*pattern(1+mod(bit-1,numel(pattern)));
end
end

function trace = simulate_incremental_paths(cfg,excitation,basePower)
t = excitation.t;
pGrid = first_order_path(t,excitation.power_delta_W,cfg.mmc_gain, ...
    cfg.mmc_tau_s,cfg.mmc_delay_s);
pModelAbsolute = zeros(size(t));
for k = 1:numel(t)
    pModelAbsolute(k) = dab_power(excitation.phi_rad(k),cfg);
end
pModelDelta = pModelAbsolute-dab_power(phi_from_power(basePower,cfg),cfg);
pDab = first_order_path(t,pModelDelta,cfg.dab_normalized_gain, ...
    cfg.dab_tau_s,cfg.dab_delay_s);
dWFbsmMmc = cfg.fbsm_allocation*pGrid;
dWMvdc = cfg.mvdc_allocation*pGrid;
dWFbsmIz = cfg.iz_gain_W_per_A*excitation.iz_delta_A;
dWLv = cfg.lv_energy_gain*pDab;
trace = struct();
trace.t = t;
trace.u_mmc_W = excitation.power_delta_W;
trace.p_grid_W = pGrid;
trace.phi_delta_rad = excitation.phi_delta_rad;
trace.p_dab_model_W = pModelDelta;
trace.p_dab_primary_W = pDab;
trace.iz_delta_A = excitation.iz_delta_A;
trace.dW_fbsm_mmc_W = dWFbsmMmc;
trace.dW_fbsm_iz_W = dWFbsmIz;
trace.dW_mvdc_W = dWMvdc;
trace.dW_lv_W = dWLv;
trace.W_fbsm_mmc_J = cumtrapz(t,dWFbsmMmc);
trace.W_fbsm_iz_J = cumtrapz(t,dWFbsmIz);
trace.W_mvdc_J = cumtrapz(t,dWMvdc);
trace.W_lv_J = cumtrapz(t,dWLv);
end

function y = first_order_path(t,u,gain,tau,delay)
Ts = median(diff(t));
delaySamples = max(round(delay/Ts),0);
alpha = 1.0-exp(-Ts/max(tau,Ts/100.0));
y = zeros(size(u));
for k = 2:numel(t)
    sourceIndex = max(k-delaySamples,1);
    y(k) = y(k-1)+alpha*(gain*u(sourceIndex)-y(k-1));
end
end

function rows = identify_operating_point(cfg,trace,label,basePower,calibration)
mmcFit = fit_fopdt(trace.t,trace.u_mmc_W,trace.p_grid_W,15e-3);
fbsmFit = fit_fopdt(trace.t,trace.u_mmc_W,trace.dW_fbsm_mmc_W,15e-3);
mvdcFit = fit_fopdt(trace.t,trace.u_mmc_W,trace.dW_mvdc_W,15e-3);
dabFit = fit_fopdt(trace.t,trace.phi_delta_rad, ...
    trace.p_dab_primary_W,5e-3);
izFit = fit_static_gain(trace.iz_delta_A,trace.dW_fbsm_iz_W);
lvFit = fit_static_gain(trace.p_dab_primary_W,trace.dW_lv_W);

mmcCal = row_for_path(calibration,'uMMC_to_PgridTrue');
fbsmCal = row_for_path(calibration,'uMMC_to_W_FBSM');
mvdcCal = row_for_path(calibration,'uMMC_to_W_MVDC');
dabCal = row_for_path(calibration,'phi_to_P_dab_primary');
izCal = row_for_path(calibration,'iZ_common_to_W_FBSM');
lvCal = row_for_path(calibration,'P_dab_to_E_LV');

phiRange = phi_from_power(basePower+ ...
    cfg.P_rated_W*[-cfg.amplitude_pu(end),cfg.amplitude_pu(end)],cfg);
localGain = dab_power_derivative(phiRange,cfg);
dabCi = sort([min(localGain)*dabCal.gain_ci95_low, ...
    max(localGain)*dabCal.gain_ci95_high]);

rows = [dynamic_row(label,basePower,'uMMC_to_PgridTrue','W','W', ...
        mmcFit,mmcCal.gain_ci95_low,mmcCal.gain_ci95_high, ...
        'calibrated FOPDT, composite steps/PRBS'); ...
    dynamic_row(label,basePower,'uMMC_to_W_FBSM','W','J', ...
        fbsmFit,fbsmCal.gain_ci95_low,fbsmCal.gain_ci95_high, ...
        'calibrated FOPDT followed by W_FBSM integrator'); ...
    dynamic_row(label,basePower,'uMMC_to_W_MVDC','W','J', ...
        mvdcFit,mvdcCal.gain_ci95_low,mvdcCal.gain_ci95_high, ...
        'calibrated FOPDT followed by W_MVDC integrator'); ...
    static_row(label,basePower,'iZ_common_to_W_FBSM','A','J/s', ...
        izFit,izCal.gain_ci95_low,izCal.gain_ci95_high, ...
        'dedicated common-current excitation'); ...
    dynamic_row(label,basePower,'phi_to_P_dab_primary','rad','W', ...
        dabFit,dabCi(1),dabCi(2), ...
        'nonlinear SPS map plus calibrated DAB FOPDT'); ...
    static_row(label,basePower,'P_dab_to_E_LV','W','J/s', ...
        lvFit,lvCal.gain_ci95_low,lvCal.gain_ci95_high, ...
        'calibrated 24-capacitor energy integrator')];
end

function row = dynamic_row(label,basePower,path,inputUnit,outputUnit,fit, ...
    ciLow,ciHigh,method)
row = common_row(label,basePower,path,inputUnit,outputUnit, ...
    fit.delay10_s,fit.rise10_90_s,fit.settling_2pct_s,fit.gain, ...
    min(ciLow,fit.gain_ci_low),max(ciHigh,fit.gain_ci_high), ...
    fit.nrmse,fit.energy_equivalent_lead_s,method);
end

function row = static_row(label,basePower,path,inputUnit,outputUnit,fit, ...
    ciLow,ciHigh,method)
row = common_row(label,basePower,path,inputUnit,outputUnit,0.0,0.0,NaN, ...
    fit.gain,min(ciLow,fit.gain_ci_low),max(ciHigh,fit.gain_ci_high), ...
    fit.nrmse,0.0,method);
end

function row = common_row(label,basePower,path,inputUnit,outputUnit, ...
    delay10,rise,settling,gain,ciLow,ciHigh,nrmse,energyLead,method)
row = table(string(label),basePower,string(path),string(inputUnit), ...
    string(outputUnit),"up/down steps + PRBS at 2/5/8% rated", ...
    delay10,rise,settling,gain,ciLow,ciHigh,nrmse,energyLead, ...
    string(method),'VariableNames',{'operating_point','base_power_W', ...
    'path','input_unit','output_unit','excitation','delay10_s', ...
    'rise10_90_s','settling_2pct_s','gain','gain_ci95_low', ...
    'gain_ci95_high','NRMSE','energy_equivalent_lead_s','method'});
end

function fit = fit_fopdt(t,u,y,maxDelay)
Ts = median(diff(t));
uScale = max(std(u),eps);
yScale = max(std(y),eps);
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
    if ~(beta(1) > 0.0 && beta(1) < 0.999999 && beta(2) > 0.0)
        continue;
    end
    residual = target-design*beta;
    sse = sum(residual.^2);
    if sse < bestSse
        bestSse = sse;
        best = struct('delay',delay,'beta',beta,'design',design, ...
            'target',target,'residual',residual);
    end
end
assert(isfield(best,'beta'),'V003:W8:CompositeFit', ...
    'No stable positive FOPDT candidate was identified.');
a = best.beta(1);
b = best.beta(2);
gainNormalized = b/(1.0-a);
gain = gainNormalized*yScale/uScale;
tau = -Ts/log(a);
delay = best.delay*Ts;
yHat = zeros(size(yn));
yHat(1) = yn(1);
for k = 2:numel(yn)
    sourceIndex = max(k-best.delay,1);
    yHat(k) = a*yHat(k-1)+b*un(sourceIndex)+best.beta(3);
end
use = max(best.delay+2,2):numel(yn);
residual = yn(use)-yHat(use);
nrmse = 1.0-norm(residual)/max(norm(yn(use)-mean(yn(use))),eps);
dof = max(numel(best.target)-3,1);
sigma2 = sum(best.residual.^2)/dof;
covBeta = sigma2*pinv(best.design.'*best.design);
gradient = [b/(1.0-a)^2,1.0/(1.0-a),0.0];
gainSe = sqrt(max(gradient*covBeta*gradient.',0.0))*yScale/uScale;
fit = struct('delay10_s',delay-tau*log(0.9), ...
    'rise10_90_s',tau*log(9.0), ...
    'settling_2pct_s',delay-tau*log(0.02), ...
    'gain',gain,'gain_ci_low',gain-1.96*gainSe, ...
    'gain_ci_high',gain+1.96*gainSe,'nrmse',nrmse, ...
    'energy_equivalent_lead_s',delay-tau*log(0.9)+tau*log(9.0));
end

function fit = fit_static_gain(u,y)
scale = max(std(u),eps);
design = [ones(numel(u),1),u/scale];
beta = design\y;
yHat = design*beta;
residual = y-yHat;
dof = max(numel(y)-2,1);
sigma2 = sum(residual.^2)/dof;
covBeta = sigma2*pinv(design.'*design);
gain = beta(2)/scale;
gainSe = sqrt(max(covBeta(2,2),0.0))/scale;
fit = struct('gain',gain,'gain_ci_low',gain-1.96*gainSe, ...
    'gain_ci_high',gain+1.96*gainSe, ...
    'nrmse',1.0-norm(residual)/max(norm(y-mean(y)),eps));
end

function decisions = identification_decisions(cfg,paths,naturalManifest)
mmc = paths(paths.path == "uMMC_to_PgridTrue",:);
dab = paths(paths.path == "phi_to_P_dab_primary",:);
mmcLead = max(mmc.energy_equivalent_lead_s);
mmcSettling = max(mmc.settling_2pct_s);
dabLead = max(dab.energy_equivalent_lead_s);
supervisorySample = 1.0e-3;
candidateBlock = 6.0e-3;
executionHorizon = 4*candidateBlock;
previewMin = ceil(mmcLead/supervisorySample)*supervisorySample;
previewMax = 30e-3;
decisions = struct();
decisions.supervisory_sample_s = supervisorySample;
decisions.candidate_block_s = candidateBlock;
decisions.candidate_block_count = 4;
decisions.execution_horizon_s = executionHorizon;
decisions.preview_horizon_min_s = previewMin;
decisions.preview_horizon_max_s = previewMax;
decisions.mmc_energy_equivalent_lead_s = mmcLead;
decisions.mmc_settling_2pct_s = mmcSettling;
decisions.dab_energy_equivalent_lead_s = dabLead;
decisions.standard_ramp_s = 0.100;
decisions.standard_ramp_to_mmc_settling_ratio = 0.100/mmcSettling;
decisions.nominal_mmc_dynamic_deficit_J = cfg.P_rated_W*cfg.mmc_tau_s;
decisions.old_tau_37ms_supported = false;
decisions.old_gain_0p72_supported = false;
decisions.old_execution_40ms_supported = false;
decisions.old_preview_120ms_supported = false;
decisions.long_forecast_direct_injection_allowed = false;
decisions.standard_100ms_ramp_is_advantage_case = false;
decisions.fullswitch_calibration_lead_s = ...
    naturalManifest.identified_energy_equivalent_lead_s;
end

function manifest = output_manifest(cfg,paths,decisions,naturalManifest, ...
    naturalPathFile,opFile,tableFile,decisionFile,figureFile)
manifest = struct();
manifest.schema = 'v003_w8_composite_average_identification_v1';
manifest.status = 'identified_not_controller_tuning';
manifest.fullswitch_source_case = naturalManifest.source_case;
manifest.fullswitch_source_model_sha256 = naturalManifest.source_model_sha256;
manifest.fullswitch_source_controller_sha256 = ...
    naturalManifest.source_controller_sha256;
manifest.average_model_is_incremental_and_pi_free = true;
manifest.single_composite_execution = true;
manifest.operating_points_W = cfg.base_power_W;
manifest.excitation = cfg.excitation_contract;
manifest.path_count = height(paths);
manifest.decisions = decisions;
manifest.interpretation = [ ...
    'Prediction does not save load energy. It can only schedule the ', ...
    'identified MMC dynamic deficit into upstream buffers. The 100 ms ', ...
    'nominal ramp is a non-degradation case because it is slower than ', ...
    'the repaired MMC settling time.'];
manifest.natural_path_table = normalize_path(naturalPathFile);
manifest.natural_operating_point_table = normalize_path(opFile);
manifest.composite_path_table = normalize_path(tableFile);
manifest.timing_decision_table = normalize_path(decisionFile);
manifest.figure = normalize_path(figureFile);
end

function write_composite_figure(cfg,traces,fileName)
colors = [0.00 0.45 0.74;0.85 0.33 0.10;0.47 0.67 0.19];
fig = figure('Visible','off','Color','w','Position',[80 80 1450 930]);
layout = tiledlayout(fig,3,2,'TileSpacing','compact','Padding','compact');
for k = 1:cfg.operating_point_count
    tr = traces{k};
    nexttile(layout,1);
    plot(tr.t,tr.u_mmc_W/1e6,'--','Color',colors(k,:), ...
        'LineWidth',0.8); hold on;
    nexttile(layout,2);
    plot(tr.t,tr.p_grid_W/1e6,'Color',colors(k,:),'LineWidth',0.9); hold on;
    nexttile(layout,3);
    plot(tr.t,tr.phi_delta_rad,'Color',colors(k,:),'LineWidth',0.8); hold on;
    nexttile(layout,4);
    plot(tr.t,tr.p_dab_primary_W/1e6,'Color',colors(k,:), ...
        'LineWidth',0.9); hold on;
    nexttile(layout,5);
    plot(tr.t,tr.W_fbsm_mmc_J/1e3,'Color',colors(k,:), ...
        'LineWidth',0.9); hold on;
    nexttile(layout,6);
    plot(tr.t,tr.W_lv_J,'Color',colors(k,:),'LineWidth',0.9); hold on;
end
labels = cellstr(cfg.operating_point);
nexttile(layout,1); grid on; ylabel('u_{MMC} (MW)');
title('Composite up/down steps and PRBS');
nexttile(layout,2); grid on; ylabel('\DeltaP_{grid} (MW)');
title('Calibrated MMC power response');
nexttile(layout,3); grid on; ylabel('\Delta\phi (rad)');
title('Equivalent DAB phase excitation');
nexttile(layout,4); grid on; ylabel('\DeltaP_{DAB} (MW)');
title('Calibrated DAB power response');
nexttile(layout,5); grid on; ylabel('\DeltaW_{FBSM} (kJ)'); xlabel('Time (s)');
title('Incremental MMC-buffer energy');
nexttile(layout,6); grid on; ylabel('\DeltaE_{LV} (J)'); xlabel('Time (s)');
title('Incremental LV-capacitor energy');
legend(labels,'Location','eastoutside');
title(layout,'W8 composite average identification, full-switching calibrated');
exportgraphics(fig,fileName,'Resolution',180);
close(fig);
end

function phi = phi_from_power(power,cfg)
power = min(max(power,0.0),2.80e6);
a = cfg.Ndab*cfg.Vpri_V*(cfg.turns_ratio*cfg.Vlv_V)/ ...
    (2.0*cfg.fs_DAB_Hz*cfg.L_DAB_H);
y = min(power/max(a,1.0),0.249999);
d = 0.5*(1.0-sqrt(max(1.0-4.0*y,0.0)));
phi = min(pi*d,cfg.phi_limit_rad);
end

function power = dab_power(phi,cfg)
a = cfg.Ndab*cfg.Vpri_V*(cfg.turns_ratio*cfg.Vlv_V)/ ...
    (2.0*cfg.fs_DAB_Hz*cfg.L_DAB_H);
d = min(max(abs(phi)/pi,0.0),0.499);
power = sign(phi)*a*d.*(1.0-d);
end

function gain = dab_power_derivative(phi,cfg)
a = cfg.Ndab*cfg.Vpri_V*(cfg.turns_ratio*cfg.Vlv_V)/ ...
    (2.0*cfg.fs_DAB_Hz*cfg.L_DAB_H);
d = min(max(abs(phi)/pi,0.0),0.499);
gain = a/pi*(1.0-2.0*d);
end

function value = normalize_path(value)
value = strrep(value,'\','/');
end

function write_json(fileName,value)
fid = fopen(fileName,'wt');
assert(fid >= 0,'V003:W8:Write','Cannot write %s.',fileName);
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
end
