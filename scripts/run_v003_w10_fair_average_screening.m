function result = run_v003_w10_fair_average_screening(mode)
%RUN_V003_W10_FAIR_AVERAGE_SCREENING W8-calibrated PI-free W10 screen.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
outDir = fullfile(repoRoot,'results','repaired_v003','W10_average_screening');
if ~exist(outDir,'dir')
    mkdir(outDir);
end
if nargin < 1
    mode = "run";
end
if string(mode) == "plot"
    stored = load(fullfile(outDir,'W10_average_screening.mat'));
    make_figure(outDir,stored.scenarios,stored.methods,stored.traces, ...
        stored.storageScales);
    make_storage_boundary_figure(outDir,stored.scenarios, ...
        stored.cmvdcMethods,stored.cmvdcOnlyTraces,stored.storageScales, ...
        stored.cmvdcOnlyGateSummary);
    make_ablation_figure(outDir,stored.rows);
    make_robustness_figure(outDir,stored.robustnessRows, ...
        stored.robustMethods);
    result = struct('output_directory',outDir,'plot_only',true);
    return;
end
cfg = average_config(repoRoot);

scenarios = [task_scenario('nominal_100ms',0.100,0.0); ...
    task_scenario('fast_5ms',0.005,0.0)];
methods = ["R0_no_preview","R1_realtime_mmc", ...
    "R2_direct_predicted_dab","R3_fixed_60kJ", ...
    "R4_deterministic_headroom","R5_robust_task_energy", ...
    "R6_oracle_upper_bound"];
storageScales = [1.0,0.75,0.50,0.25,0.20,0.15,0.10];
rows = table();
traces = cell(numel(scenarios),numel(methods),numel(storageScales));
for s = 1:numel(scenarios)
    for m = 1:numel(methods)
        for c = 1:numel(storageScales)
            scale = storageScales(c);
            traces{s,m,c} = simulate_case(cfg,scenarios(s),methods(m), ...
                scale,"uniform");
            row = summarize_case(cfg,scenarios(s),methods(m),scale, ...
                traces{s,m,c});
            rows = [rows;struct2table(row,'AsArray',true)]; %#ok<AGROW>
        end
    end
end

robustScenarios = robustness_scenarios();
robustMethods = ["R0_no_preview","R1_realtime_mmc", ...
    "R4_deterministic_headroom","R5_robust_task_energy", ...
    "R6_oracle_upper_bound"];
robustStorageScale = 0.20;
robustnessRows = table();
robustnessTraces = cell(numel(robustScenarios),numel(robustMethods));
for s = 1:numel(robustScenarios)
    for m = 1:numel(robustMethods)
        robustnessTraces{s,m} = simulate_case(cfg,robustScenarios(s), ...
            robustMethods(m),robustStorageScale,"uniform");
        row = summarize_case(cfg,robustScenarios(s),robustMethods(m), ...
            robustStorageScale,robustnessTraces{s,m});
        robustnessRows = [robustnessRows; ...
            struct2table(row,'AsArray',true)]; %#ok<AGROW>
    end
end

cmvdcMethods = ["R0_no_preview","R1_realtime_mmc", ...
    "R5_robust_task_energy"];
cmvdcOnlyRows = table();
cmvdcOnlyTraces = cell(numel(scenarios),numel(cmvdcMethods), ...
    numel(storageScales));
for s = 1:numel(scenarios)
    for m = 1:numel(cmvdcMethods)
        for c = 1:numel(storageScales)
            scale = storageScales(c);
            cmvdcOnlyTraces{s,m,c} = simulate_case(cfg,scenarios(s), ...
                cmvdcMethods(m),scale,"cmvdc_only");
            row = summarize_case(cfg,scenarios(s),cmvdcMethods(m), ...
                scale,cmvdcOnlyTraces{s,m,c});
            cmvdcOnlyRows = [cmvdcOnlyRows; ...
                struct2table(row,'AsArray',true)]; %#ok<AGROW>
        end
    end
end

comparison = fair_comparison(rows);
storagePassMap = storage_pass_map(rows);
gateSummary = storage_gate_summary(storagePassMap);
cmvdcOnlyPassMap = storage_pass_map(cmvdcOnlyRows);
cmvdcOnlyGateSummary = storage_gate_summary(cmvdcOnlyPassMap);
writetable(rows,fullfile(outDir,'W10_average_metrics.csv'));
writetable(comparison,fullfile(outDir,'W10_average_comparison.csv'));
writetable(storagePassMap,fullfile(outDir,'W10_storage_pass_map.csv'));
writetable(gateSummary,fullfile(outDir,'W10_storage_gate_summary.csv'));
writetable(cmvdcOnlyRows,fullfile(outDir,'W10_cmvdc_only_metrics.csv'));
writetable(cmvdcOnlyPassMap,fullfile(outDir, ...
    'W10_cmvdc_only_pass_map.csv'));
writetable(cmvdcOnlyGateSummary,fullfile(outDir, ...
    'W10_cmvdc_only_gate_summary.csv'));
writetable(robustnessRows,fullfile(outDir, ...
    'W10_forecast_robustness_metrics.csv'));
make_figure(outDir,scenarios,methods,traces,storageScales);
make_storage_boundary_figure(outDir,scenarios,cmvdcMethods, ...
    cmvdcOnlyTraces,storageScales,cmvdcOnlyGateSummary);
make_ablation_figure(outDir,rows);
make_robustness_figure(outDir,robustnessRows,robustMethods);
save(fullfile(outDir,'W10_average_screening.mat'), ...
    'cfg','scenarios','methods','storageScales','rows','comparison', ...
    'storagePassMap','gateSummary', ...
    'cmvdcMethods','cmvdcOnlyRows','cmvdcOnlyTraces', ...
    'cmvdcOnlyPassMap','cmvdcOnlyGateSummary', ...
    'traces','robustScenarios','robustMethods','robustStorageScale', ...
    'robustnessRows','robustnessTraces','-v7.3');
result = struct('config',cfg,'metrics',rows,'comparison',comparison, ...
    'storage_pass_map',storagePassMap,'storage_gate_summary',gateSummary, ...
    'cmvdc_only_pass_map',cmvdcOnlyPassMap, ...
    'cmvdc_only_gate_summary',cmvdcOnlyGateSummary, ...
    'robustness_metrics',robustnessRows,'output_directory',outDir);
disp(comparison);
disp(gateSummary);
disp(cmvdcOnlyGateSummary);
disp(robustnessRows(:,{'scenario','method','Vlv_max_abs_error_V', ...
    'Vdc_min_V','Vdc_max_V','hard_pass'}));
end

function cfg = average_config(repoRoot)
paths = readtable(fullfile(repoRoot,'results','repaired_v003', ...
    'W8_identification','W8_natural_path_identification.csv'));
mmc = table2struct(paths(string(paths.path)=="uMMC_to_PgridTrue",:));
dab = table2struct(paths(string(paths.path)=="phi_to_P_dab_primary",:));
lv = table2struct(paths(string(paths.path)=="P_dab_to_E_LV",:));
fbsm = table2struct(paths(string(paths.path)=="uMMC_to_W_FBSM",:));
mvdc = table2struct(paths(string(paths.path)=="uMMC_to_W_MVDC",:));

cfg = struct();
cfg.Ts_s = 50e-6;
cfg.stop_s = 0.240;
cfg.event_s = 0.100;
cfg.fall_s = 0.180;
cfg.fall_ramp_s = 0.010;
cfg.P0_W = 1.20e6;
cfg.P1_W = 2.40e6;
cfg.Pfinal_W = 1.60e6;
cfg.Pmax_grid_W = 8.0e6;
cfg.Vll_rms_V = 10.0e3;
cfg.current_limit_A = 420.0;
cfg.Vdc_nom_V = 20.0e3;
cfg.Vcap_nom_V = 1097.0;
cfg.Vpri_nom_V = cfg.Vdc_nom_V/24.0;
cfg.Vlv_ref_V = 800.0;
cfg.Cmvdc_F = 4.0e-3;
cfg.Csm_F = 1.8e-3;
cfg.Cpri_F = 720e-6;
cfg.Clv_F = 24*720e-6;
cfg.Nfbsm = 132;
cfg.Ndab = 24;
cfg.fs_dab_Hz = 20e3;
cfg.Ldab_H = 13.225347e-6;
cfg.n_pri_sec = 25.0/24.0;
cfg.phi_limit_rad = 0.30*pi;
cfg.phi_quantum_rad = 2*pi*cfg.fs_dab_Hz*1e-6;
cfg.Pdab_limit_W = 2.80e6;
cfg.dab_efficiency = lv.gain;
cfg.mmc_gain = mmc.gain;
cfg.mmc_tau_s = mmc.rise10_90_s/log(9.0);
cfg.dab_gain = dab.gain;
cfg.dab_tau_s = dab.rise10_90_s/log(9.0);
cfg.fbsm_share = fbsm.gain/(fbsm.gain+mvdc.gain);
cfg.mvdc_share = 1.0-cfg.fbsm_share;
cfg.mmc_supervisor_s = 1e-3;
cfg.mmc_prediction_s = 5e-3;
cfg.mmc_power_step_W = 25e3;
cfg.dab_weight_v = 1.0;
cfg.dab_weight_p = 2.0;
cfg.dab_weight_phi = 0.002;
cfg.fullswitch_filtered_noff_max_error_V = 1.066558;
cfg.fullswitch_filtered_noff_event_energy_J = 1443.531868;
end

function s = task_scenario(name,rampTime,sigmaFraction)
s = struct('name',string(name),'ramp_s',rampTime, ...
    'sigma_fraction',sigmaFraction,'forecast_amplitude_scale',1.0, ...
    'forecast_timing_error_s',0.0,'forecast_valid',true, ...
    'dropout_s',inf,'cancel_s',inf,'actual_task',true);
end

function scenarios = robustness_scenarios()
scenarios = repmat(task_scenario("sigma10",0.005,0.10),8,1);
scenarios(1) = task_scenario("sigma10",0.005,0.10);
scenarios(2) = task_scenario("amplitude_plus20",0.005,0.05);
scenarios(2).forecast_amplitude_scale = 1.20;
scenarios(3) = task_scenario("amplitude_minus20",0.005,0.05);
scenarios(3).forecast_amplitude_scale = 0.80;
scenarios(4) = task_scenario("timing_late_10ms",0.005,0.05);
scenarios(4).forecast_timing_error_s = 10e-3;
scenarios(5) = task_scenario("timing_early_10ms",0.005,0.05);
scenarios(5).forecast_timing_error_s = -10e-3;
scenarios(6) = task_scenario("dropout_10ms_before",0.005,0.05);
scenarios(6).dropout_s = 0.090;
scenarios(7) = task_scenario("task_cancel_15ms_before",0.005,0.05);
scenarios(7).cancel_s = 0.085;
scenarios(7).actual_task = false;
scenarios(8) = task_scenario("unexpected_insertion",0.005,0.05);
scenarios(8).forecast_amplitude_scale = 0.0;
end

function tr = simulate_case(cfg,s,method,storageScale,storageMode)
clear v003_task_energy_manager_core
t = (0:cfg.Ts_s:cfg.stop_s)';
n = numel(t);
predTime = linspace(0.0,cfg.stop_s,128);
predPower = forecast_power(predTime,cfg,s);
predSigma = s.sigma_fraction*predPower;

Cmvdc = storageScale*cfg.Cmvdc_F;
if storageMode == "cmvdc_only"
    Csm = cfg.Csm_F;
    Cpri = cfg.Cpri_F;
else
    Csm = storageScale*cfg.Csm_F;
    Cpri = storageScale*cfg.Cpri_F;
end
wFbsmRef = 0.5*Csm*cfg.Nfbsm*cfg.Vcap_nom_V^2;
wMvdcRef = 0.5*Cmvdc*cfg.Vdc_nom_V^2;
wVpriRef = 0.5*Cpri*cfg.Ndab*cfg.Vpri_nom_V^2;
wLvRef = 0.5*cfg.Clv_F*cfg.Vlv_ref_V^2;
wFbsm = wFbsmRef;
wMvdc = wMvdcRef;
wVpri = wVpriRef;
wLv = wLvRef;
vLvFilt = cfg.Vlv_ref_V;

pLoad0 = actual_power(0.0,cfg,s);
levels = initial_dab_levels(pLoad0/cfg.dab_efficiency,cfg);
pMap = dab_map(levels,cfg.Vpri_nom_V,cfg.Vlv_ref_V,cfg);
pDab = pMap;
pLoss = mmc_loss(pDab);
pGrid = pDab+pLoss;
pHold = pGrid;

x = zeros(n,25);
for k = 1:n
    tk = t(k);
    pLoad = actual_power(tk,cfg,s);
    vdc = sqrt(max(2.0*wMvdc/max(Cmvdc,1e-9),1.0));
    vcap = sqrt(max(2.0*wFbsm/(Csm*cfg.Nfbsm),1.0));
    vpri = sqrt(max(2.0*wVpri/(Cpri*cfg.Ndab),1.0));
    vlv = sqrt(max(2.0*wLv/cfg.Clv_F,1.0));

    managerMethod = method == "R4_deterministic_headroom" || ...
        method == "R5_robust_task_energy" || ...
        method == "R6_oracle_upper_bound";
    enable = double(managerMethod);
    valid = double(s.forecast_valid && tk < s.dropout_s);
    cancel = double(tk >= s.cancel_s);
    managerPower = predPower;
    managerSigma = predSigma;
    if method == "R4_deterministic_headroom"
        managerSigma = zeros(size(predSigma));
    elseif method == "R6_oracle_upper_bound"
        managerPower = actual_power(predTime,cfg,s);
        managerSigma = zeros(size(predSigma));
        valid = 1.0;
        cancel = 0.0;
    end
    [reserve,eUp,eDown,dMvdc,dFbsm,dVpri,pReserveRate, ...
        infeasible,slack,~,~,~,forecastNow,forecastEnd,headroomUp, ...
        headroomDown] = v003_task_energy_manager_core( ...
        tk,enable,predTime,managerPower,managerSigma,128.0,valid,0.0, ...
        cancel,s.cancel_s,pLoad,pGrid,pDab,wMvdc,wFbsm,wVpri,vdc, ...
        vcap*ones(1,cfg.Nfbsm),vpri*ones(1,cfg.Ndab),Cmvdc, ...
        Csm,Cpri,cfg.Vcap_nom_V,cfg.Vpri_nom_V, ...
        cfg.Pmax_grid_W);
    if method == "R3_fixed_60kJ"
        [reserve,pReserveRate] = legacy_fixed_reserve(tk,cfg);
        eUp = max(reserve,0.0);
        eDown = max(-reserve,0.0);
        dMvdc = reserve;
        dFbsm = 0.0;
        dVpri = 0.0;
        forecastNow = forecast_lookup(predTime,predPower,tk,pLoad);
        forecastEnd = forecast_lookup(predTime,predPower,tk+24e-3,pLoad);
    end

    wTarget = wFbsmRef+wMvdcRef+wVpriRef+reserve;
    pDabForMmc = pDab;
    if method == "R1_realtime_mmc"
        pDabForMmc = pLoad/max(cfg.dab_efficiency,0.5);
    end
    if mod(k-1,round(cfg.mmc_supervisor_s/cfg.Ts_s)) == 0
        pHold = mmc_energy_fcs(pHold,pGrid,pDabForMmc, ...
            wFbsm+wMvdc+wVpri, ...
            wTarget,pReserveRate,vdc,vcap,cfg);
    end
    alphaMmc = 1.0-exp(-cfg.Ts_s/cfg.mmc_tau_s);
    pGrid = pGrid+alphaMmc*(cfg.mmc_gain*pHold-pGrid);

    alphaV = cfg.Ts_s/(1.0e-3+cfg.Ts_s);
    vLvFilt = vLvFilt+alphaV*(vlv-vLvFilt);
    pLoadForDab = pLoad;
    if method == "R2_direct_predicted_dab"
        pLoadForDab = forecast_lookup(predTime,predPower, ...
            tk+12.093e-3,pLoad);
    end
    levels = dab_voltage_fcs(levels,vpri,vlv,vLvFilt,pDab, ...
        pLoadForDab,cfg);
    pMap = dab_map(levels,vpri,vlv,cfg);
    alphaDab = 1.0-exp(-cfg.Ts_s/cfg.dab_tau_s);
    pDab = pDab+alphaDab*(cfg.dab_gain*pMap-pDab);
    pDabSecondary = cfg.dab_efficiency*pDab;

    pLoss = mmc_loss(pGrid);
    pNet = pGrid-pDab-pLoss;
    pFbsmTrack = limit_scalar((wFbsmRef+dFbsm-wFbsm)/10e-3, ...
        -1.5e6,1.5e6);
    wFbsm = wFbsm+cfg.Ts_s*(cfg.fbsm_share*pNet+pFbsmTrack);
    wMvdc = wMvdc+cfg.Ts_s*(cfg.mvdc_share*pNet-pFbsmTrack);
    vdcAfter = sqrt(max(2.0*wMvdc/max(Cmvdc,1e-9),1.0));
    wVpriEquilibrium = 0.5*Cpri*cfg.Ndab*(vdcAfter/24.0)^2;
    pVpriExchange = limit_scalar((wVpriEquilibrium-wVpri)/1e-3, ...
        -1.0e6,1.0e6);
    wVpri = wVpri+cfg.Ts_s*pVpriExchange;
    wMvdc = wMvdc-cfg.Ts_s*pVpriExchange;
    wLv = max(wLv+cfg.Ts_s*(pDabSecondary-pLoad), ...
        0.5*cfg.Clv_F*600.0^2);

    lineCurrent = abs(pGrid)/(sqrt(3.0)*cfg.Vll_rms_V);
    armProxy = 0.5*lineCurrent+abs(pDab)/(6.0*max(vdc,1.0));
    x(k,:) = [pLoad,pGrid,pHold,pDab,pDabSecondary,pMap,vlv,vdc, ...
        vcap,vpri,wFbsm+wMvdc+wVpri-(wFbsmRef+wMvdcRef+wVpriRef), ...
        reserve,dMvdc,dFbsm,dVpri,pReserveRate,eUp,eDown, ...
        forecastNow,forecastEnd,headroomUp,headroomDown,slack, ...
        infeasible,armProxy];
end
tr = array2table([t x],'VariableNames',{'time_s','Pload_W','Pgrid_W', ...
    'Pgrid_command_W','Pdab_primary_W','Pdab_secondary_W','Pdab_map_W', ...
    'Vlv_V','Vdc_V','Vcap_V','Vpri_V','buffer_energy_deviation_J', ...
    'reserve_reference_J','reserve_mvdc_J','reserve_fbsm_J', ...
    'reserve_vpri_J','reserve_rate_W','required_up_J','required_down_J', ...
    'forecast_now_W','forecast_end_W','headroom_up_J','headroom_down_J', ...
    'slack_J','infeasible','arm_current_proxy_A'});
end

function pBest = mmc_energy_fcs(pPrevious,pGrid,pDab,wNow,wTarget, ...
    pReserveRate,vdc,vcap,cfg)
pLoss = mmc_loss(pGrid);
pBest = pPrevious;
costBest = inf;
for q = -8:8
    pCand = limit_scalar(pPrevious+double(q)*cfg.mmc_power_step_W, ...
        -0.10*cfg.Pmax_grid_W,cfg.Pmax_grid_W);
    wPred = wNow+cfg.mmc_prediction_s*(pCand-pDab-pLoss);
    energyError = (wPred-wTarget)/25e3;
    powerTrajectory = (pCand-pDab-pLoss-pReserveRate)/cfg.Pmax_grid_W;
    movement = (pCand-pPrevious)/(8.0*cfg.mmc_power_step_W);
    vdcOver = max((vdc-21e3)/1e3,0.0);
    vdcUnder = max((19e3-vdc)/1e3,0.0);
    vcapOver = max((vcap-1.10*cfg.Vcap_nom_V)/(0.10*cfg.Vcap_nom_V),0.0);
    vcapUnder = max((0.90*cfg.Vcap_nom_V-vcap)/(0.10*cfg.Vcap_nom_V),0.0);
    current = abs(pCand)/(sqrt(3.0)*cfg.Vll_rms_V);
    currentOver = max((current-cfg.current_limit_A)/cfg.current_limit_A,0.0);
    cost = energyError^2+0.10*powerTrajectory^2+0.05*movement^2+ ...
        25.0*(vdcOver^2+vdcUnder^2+vcapOver^2+vcapUnder^2)+ ...
        100.0*currentOver^2;
    if cost < costBest
        costBest = cost;
        pBest = pCand;
    end
end
end

function levelsBest = dab_voltage_fcs(levels,vpri,vlv,vLvFilt,pDelayed, ...
    pLoad,cfg)
maxLevel = floor(cfg.phi_limit_rad/cfg.phi_quantum_rad+1e-9);
levelsBest = levels;
[costBest,~] = dab_candidate_cost(levels,vpri,vlv,vLvFilt,pDelayed, ...
    pLoad,0.0,cfg);
for module = 1:cfg.Ndab
    for direction = [-1 1]
        candidate = levels;
        candidate(module) = candidate(module)+direction;
        if candidate(module) < 0 || candidate(module) > maxLevel
            continue;
        end
        [cost,~] = dab_candidate_cost(candidate,vpri,vlv,vLvFilt, ...
            pDelayed,pLoad,1.0,cfg);
        if cost < costBest
            costBest = cost;
            levelsBest = candidate;
        end
    end
end
end

function [cost,vPred] = dab_candidate_cost(levels,vpri,vlv,vLvFilt, ...
    pDelayed,pLoad,move,cfg)
[pPredPrimary,pModules] = dab_map(levels,vpri,vlv,cfg);
pPredSecondary = cfg.dab_efficiency*pPredPrimary;
eNow = 0.5*cfg.Clv_F*max(vLvFilt,10.0)^2;
ePred = max(eNow+cfg.Ts_s*(cfg.dab_efficiency*pDelayed-pLoad)+ ...
    3.0*cfg.Ts_s*(pPredSecondary-pLoad),0.0);
vPred = sqrt(2.0*ePred/cfg.Clv_F);
vErr = (vPred-cfg.Vlv_ref_V)/(0.005*cfg.Vlv_ref_V);
pMismatchOut = (pPredSecondary-pLoad)/cfg.Pdab_limit_W;
pLoss = pPredPrimary-pPredSecondary;
pMismatchIn = (pPredPrimary-pLoad-pLoss)/cfg.Pdab_limit_W;
pOver = max((max(abs(pPredPrimary),abs(pPredSecondary))- ...
    cfg.Pdab_limit_W)/cfg.Pdab_limit_W,0.0);
moduleMean = mean(pModules);
balanceCost = mean(((pModules-moduleMean)/max(abs(moduleMean),1e3)).^2);
cost = cfg.dab_weight_v*vErr^2+cfg.dab_weight_p*0.5* ...
    (pMismatchOut^2+pMismatchIn^2)+cfg.dab_weight_phi*move^2+ ...
    0.50*balanceCost+100.0*pOver^2;
end

function levels = initial_dab_levels(power,cfg)
levels = zeros(1,cfg.Ndab);
bestError = abs(power);
maxLevel = floor(cfg.phi_limit_rad/cfg.phi_quantum_rad+1e-9);
while true
    nextLevels = levels;
    nextError = bestError;
    for module = 1:cfg.Ndab
        if levels(module) >= maxLevel
            continue;
        end
        candidate = levels;
        candidate(module) = candidate(module)+1;
        p = dab_map(candidate,cfg.Vpri_nom_V,cfg.Vlv_ref_V,cfg);
        error = abs(power-p);
        if error < nextError
            nextError = error;
            nextLevels = candidate;
        end
    end
    if isequal(nextLevels,levels)
        break;
    end
    levels = nextLevels;
    bestError = nextError;
end
end

function [power,pModule] = dab_map(levels,vpri,vlv,cfg)
phi = levels*cfg.phi_quantum_rad;
d = min(max(phi/pi,0.0),0.499);
a = vpri*(cfg.n_pri_sec*vlv)/(2.0*cfg.fs_dab_Hz*cfg.Ldab_H);
pModule = a*d.*(1.0-d);
power = sum(pModule);
end

function [reserve,rate] = legacy_fixed_reserve(t,cfg)
chargeStart = cfg.event_s-30e-3;
chargeTime = 24e-3;
restoreStart = cfg.fall_s-24e-3;
restoreTime = 40e-3;
charge = smooth01((t-chargeStart)/chargeTime);
restore = smooth01((t-restoreStart)/restoreTime);
reserve = 60e3*charge*(1.0-restore);
dt = 0.5e-3;
chargeBefore = smooth01((t-dt-chargeStart)/chargeTime);
restoreBefore = smooth01((t-dt-restoreStart)/restoreTime);
chargeAfter = smooth01((t+dt-chargeStart)/chargeTime);
restoreAfter = smooth01((t+dt-restoreStart)/restoreTime);
rate = ((60e3*chargeAfter*(1.0-restoreAfter))- ...
    (60e3*chargeBefore*(1.0-restoreBefore)))/(2.0*dt);
rate = limit_scalar(rate,-350e3,350e3);
end

function value = forecast_lookup(time,power,query,fallback)
if query <= time(1)
    value = power(1);
elseif query >= time(end)
    value = power(end);
else
    value = interp1(time,power,query,'linear');
end
if ~isfinite(value)
    value = fallback;
end
end

function p = actual_power(t,cfg,s)
xRise = smooth01((t-cfg.event_s)/s.ramp_s);
xFall = smooth01((t-cfg.fall_s)/cfg.fall_ramp_s);
if ~s.actual_task
    xRise = zeros(size(xRise));
    xFall = zeros(size(xFall));
end
p = cfg.P0_W+(cfg.P1_W-cfg.P0_W)*xRise+ ...
    (cfg.Pfinal_W-cfg.P1_W)*xFall;
end

function p = forecast_power(t,cfg,s)
event = cfg.event_s+s.forecast_timing_error_s;
xRise = smooth01((t-event)/s.ramp_s);
xFall = smooth01((t-cfg.fall_s)/cfg.fall_ramp_s);
p1 = cfg.P0_W+s.forecast_amplitude_scale*(cfg.P1_W-cfg.P0_W);
p = cfg.P0_W+(p1-cfg.P0_W).*xRise+(cfg.Pfinal_W-p1).*xFall;
end

function y = smooth01(x)
x = min(max(x,0.0),1.0);
y = x.*x.*(3.0-2.0*x);
end

function p = mmc_loss(power)
p = 30e3+0.04*abs(power);
end

function row = summarize_case(cfg,s,method,storageScale,tr)
use = tr.time_s >= cfg.event_s-0.025 & tr.time_s <= cfg.fall_s+0.040;
error = tr.Vlv_V(use)-cfg.Vlv_ref_V;
row = struct();
row.scenario = s.name;
row.method = method;
row.storage_scale = storageScale;
row.Vlv_mean_V = mean(tr.Vlv_V(use));
row.Vlv_min_V = min(tr.Vlv_V(use));
row.Vlv_max_V = max(tr.Vlv_V(use));
row.Vlv_pp_V = max(tr.Vlv_V(use))-min(tr.Vlv_V(use));
row.Vlv_rms_error_V = rms(error);
row.Vlv_iae_Vs = trapz(tr.time_s(use),abs(error));
row.Vlv_max_abs_error_V = max(abs(error));
row.Vdc_min_V = min(tr.Vdc_V(use));
row.Vdc_max_V = max(tr.Vdc_V(use));
row.Vpri_min_V = min(tr.Vpri_V(use));
row.Vpri_max_V = max(tr.Vpri_V(use));
row.Vcap_min_V = min(tr.Vcap_V(use));
row.Vcap_max_V = max(tr.Vcap_V(use));
row.Pgrid_peak_W = max(tr.Pgrid_W(use));
row.arm_proxy_rms_A = rms(tr.arm_current_proxy_A(use));
row.arm_proxy_peak_A = max(tr.arm_current_proxy_A(use));
row.reserve_reference_peak_J = max(tr.reserve_reference_J(use));
row.reserve_actual_peak_J = max(tr.buffer_energy_deviation_J(use));
row.buffer_energy_min_J = min(tr.buffer_energy_deviation_J(use));
row.buffer_energy_max_J = max(tr.buffer_energy_deviation_J(use));
row.slack_max_J = max(tr.slack_J(use));
row.infeasible_ratio = mean(tr.infeasible(use)>=0.5);
row.loss_energy_J = trapz(tr.time_s(use),mmc_loss(tr.Pgrid_W(use)));
row.hard_pass = row.Vlv_min_V >= 792.0 && row.Vlv_max_V <= 808.0 && ...
    row.Vdc_min_V >= 19e3 && row.Vdc_max_V <= 21e3 && ...
    row.Vcap_min_V >= 0.90*cfg.Vcap_nom_V && ...
    row.Vcap_max_V <= 1.10*cfg.Vcap_nom_V && ...
    row.Vpri_min_V >= 0.70*cfg.Vpri_nom_V && ...
    row.Vpri_max_V <= 1.30*cfg.Vpri_nom_V && ...
    row.arm_proxy_peak_A <= cfg.current_limit_A;
end

function comparison = fair_comparison(rows)
scenarios = unique(rows.scenario,'stable');
storageScales = unique(rows.storage_scale,'stable');
comparison = table();
for k = 1:numel(scenarios)
    for c = 1:numel(storageScales)
        r0 = rows(rows.scenario==scenarios(k) & ...
            rows.storage_scale==storageScales(c) & ...
            rows.method=="R0_no_preview",:);
        r1 = rows(rows.scenario==scenarios(k) & ...
            rows.storage_scale==storageScales(c) & ...
            rows.method=="R1_realtime_mmc",:);
        r5 = rows(rows.scenario==scenarios(k) & ...
            rows.storage_scale==storageScales(c) & ...
            rows.method=="R5_robust_task_energy",:);
        scoreR1 = r1.Vlv_rms_error_V/max(r0.Vlv_rms_error_V,1e-12)+ ...
            r1.Vlv_iae_Vs/max(r0.Vlv_iae_Vs,1e-12)+ ...
            r1.Vlv_max_abs_error_V/max(r0.Vlv_max_abs_error_V,1e-12);
        baseline = r0;
        if scoreR1 < 3.0
            baseline = r1;
        end
        row = table(scenarios(k),storageScales(c),baseline.method, ...
            improvement(baseline.Vlv_rms_error_V,r5.Vlv_rms_error_V), ...
            improvement(baseline.Vlv_iae_Vs,r5.Vlv_iae_Vs), ...
            improvement(baseline.Vlv_max_abs_error_V,r5.Vlv_max_abs_error_V), ...
            increase(baseline.arm_proxy_rms_A,r5.arm_proxy_rms_A), ...
            increase(baseline.arm_proxy_peak_A,r5.arm_proxy_peak_A), ...
            increase(baseline.loss_energy_J,r5.loss_energy_J), ...
            baseline.hard_pass,r5.hard_pass,'VariableNames',{'scenario', ...
            'storage_scale','baseline_method','Vlv_rms_improvement','Vlv_iae_improvement', ...
            'Vlv_max_error_improvement','arm_rms_increase', ...
            'arm_peak_increase','loss_increase','baseline_hard_pass', ...
            'R5_hard_pass'});
        comparison = [comparison;row]; %#ok<AGROW>
    end
end
end

function passMap = storage_pass_map(rows)
scenarioNames = unique(rows.scenario,'stable');
methodNames = ["R0_no_preview","R1_realtime_mmc", ...
    "R5_robust_task_energy"];
passMap = table();
for s = 1:numel(scenarioNames)
    for m = 1:numel(methodNames)
        selected = rows(rows.scenario==scenarioNames(s) & ...
            rows.method==methodNames(m) & rows.hard_pass,:);
        minimum = nan;
        if ~isempty(selected)
            minimum = min(selected.storage_scale);
        end
        row = table(scenarioNames(s),methodNames(m),minimum, ...
            'VariableNames',{'scenario','method', ...
            'minimum_tested_pass_scale'});
        passMap = [passMap;row]; %#ok<AGROW>
    end
end
end

function summary = storage_gate_summary(passMap)
scenarioNames = unique(passMap.scenario,'stable');
summary = table();
for s = 1:numel(scenarioNames)
    selected = passMap(passMap.scenario==scenarioNames(s),:);
    r0 = selected.minimum_tested_pass_scale( ...
        selected.method=="R0_no_preview");
    r1 = selected.minimum_tested_pass_scale( ...
        selected.method=="R1_realtime_mmc");
    r5 = selected.minimum_tested_pass_scale( ...
        selected.method=="R5_robust_task_energy");
    baseline = min([r0,r1]);
    reduction = (baseline-r5)/max(baseline,1e-12);
    row = table(scenarioNames(s),baseline,r5,reduction, ...
        reduction>=0.25,'VariableNames',{'scenario', ...
        'best_deployable_minimum_tested_scale', ...
        'R5_minimum_tested_scale','storage_reduction_lower_bound', ...
        'path_B_gate_pass'});
    summary = [summary;row]; %#ok<AGROW>
end
end

function value = improvement(baseline,proposed)
value = (baseline-proposed)/max(abs(baseline),1e-12);
end

function value = increase(baseline,proposed)
value = (proposed-baseline)/max(abs(baseline),1e-12);
end

function make_figure(outDir,scenarios,methods,traces,storageScales)
fig = figure('Visible','off','Color','w','Position',[80 80 1320 840]);
layout = tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
colors = [0.00 0.45 0.74;0.85 0.33 0.10];
fullScale = find(storageScales==1.0,1);
plotMethods = ["R0_no_preview","R5_robust_task_energy"];
plotIndices = [find(methods==plotMethods(1),1), ...
    find(methods==plotMethods(2),1)];
for s = 1:numel(scenarios)
    ax = nexttile(layout,s); hold(ax,'on');
    for p = 1:numel(plotIndices)
        m = plotIndices(p);
        plot(ax,traces{s,m,fullScale}.time_s,traces{s,m,fullScale}.Vlv_V, ...
            'LineWidth',1.2,'Color',colors(p,:));
    end
    yline(ax,792,'k:'); yline(ax,808,'k:'); grid(ax,'on');
    xlabel(ax,'Time (s)'); ylabel(ax,'LVdc (V)');
    title(ax,char(scenarios(s).name),'Interpreter','none');
    legend(ax,cellstr(plotMethods),'Location','best','Interpreter','none');
end
ax = nexttile(layout,3); hold(ax,'on');
for p = 1:numel(plotIndices)
    m = plotIndices(p);
    plot(ax,traces{2,m,fullScale}.time_s, ...
        traces{2,m,fullScale}.buffer_energy_deviation_J/1e3, ...
        'LineWidth',1.2,'Color',colors(p,:));
end
plot(ax,traces{2,plotIndices(2),fullScale}.time_s, ...
    traces{2,plotIndices(2),fullScale}.reserve_reference_J/1e3, ...
    'k--','LineWidth',1.1);
grid(ax,'on'); xlabel(ax,'Time (s)'); ylabel(ax,'Energy (kJ)');
title(ax,'Fast-ramp measured buffer energy and R5 reference');
legend(ax,{char(plotMethods(1)),char(plotMethods(2)),'R5 reserve ref.'}, ...
    'Location','best','Interpreter','none');

ax = nexttile(layout,4); hold(ax,'on');
for p = 1:numel(plotIndices)
    m = plotIndices(p);
    plot(ax,traces{2,m,fullScale}.time_s,traces{2,m,fullScale}.Pgrid_W/1e6, ...
        'LineWidth',1.2,'Color',colors(p,:));
end
plot(ax,traces{2,plotIndices(1),fullScale}.time_s, ...
    traces{2,plotIndices(1),fullScale}.Pload_W/1e6,'k--','LineWidth',1.0);
grid(ax,'on'); xlabel(ax,'Time (s)'); ylabel(ax,'Power (MW)');
title(ax,'Fast-ramp grid input and actual load');
legend(ax,{char(plotMethods(1)),char(plotMethods(2)),'actual load'}, ...
    'Location','best','Interpreter','none');
exportgraphics(fig,fullfile(outDir,'W10_average_R0_R5.png'),'Resolution',180);
close(fig);
end

function make_storage_boundary_figure(outDir,scenarios,methods,traces, ...
    storageScales,gateSummary)
fast = find([scenarios.name]=="fast_5ms",1);
scale = find(storageScales==0.10,1);
r1 = find(methods=="R1_realtime_mmc",1);
r5 = find(methods=="R5_robust_task_energy",1);
indices = [r1,r5];
labels = ["R1 real-time MMC","R5 robust task energy"];
colors = [0.00 0.45 0.74;0.85 0.33 0.10];
fig = figure('Visible','off','Color','w','Position',[90 90 1320 840]);
layout = tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
ax = nexttile(layout,1); hold(ax,'on');
for k = 1:2
    tr = traces{fast,indices(k),scale};
    plot(ax,tr.time_s,tr.Vlv_V,'LineWidth',1.2,'Color',colors(k,:));
end
yline(ax,792,'k:'); yline(ax,808,'k:'); grid(ax,'on');
xlabel(ax,'Time (s)'); ylabel(ax,'LVdc (V)');
title(ax,'Fast task at 0.10 pu upstream storage');
legend(ax,cellstr(labels),'Location','best');

ax = nexttile(layout,2); hold(ax,'on');
for k = 1:2
    tr = traces{fast,indices(k),scale};
    plot(ax,tr.time_s,tr.Vdc_V/1e3,'LineWidth',1.2,'Color',colors(k,:));
end
yline(ax,19,'k:'); yline(ax,21,'k:'); grid(ax,'on');
xlabel(ax,'Time (s)'); ylabel(ax,'MVDC (kV)');
title(ax,'20 kV buffer constraint');

ax = nexttile(layout,3); hold(ax,'on');
for k = 1:2
    tr = traces{fast,indices(k),scale};
    plot(ax,tr.time_s,tr.buffer_energy_deviation_J/1e3, ...
        'LineWidth',1.2,'Color',colors(k,:));
end
grid(ax,'on'); xlabel(ax,'Time (s)'); ylabel(ax,'Buffer energy (kJ)');
title(ax,'Measured upstream energy deviation');

ax = nexttile(layout,4);
fastGate = gateSummary(gateSummary.scenario=="fast_5ms",:);
bar(ax,[fastGate.best_deployable_minimum_tested_scale, ...
    fastGate.R5_minimum_tested_scale],0.55,'FaceColor','flat', ...
    'CData',colors);
xticks(ax,1:2); xticklabels(ax,{'best R0/R1','R5'});
ylabel(ax,'Minimum tested storage scale (pu)'); ylim(ax,[0 0.25]);
grid(ax,'on'); title(ax,sprintf('Tested reduction: %.0f%%', ...
    100*fastGate.storage_reduction_lower_bound));
exportgraphics(fig,fullfile(outDir,'W10_storage_boundary.png'), ...
    'Resolution',180);
close(fig);
end

function make_ablation_figure(outDir,rows)
selected = rows(rows.scenario=="fast_5ms" & rows.storage_scale==1.0,:);
[~,order] = sort(selected.method);
selected = selected(order,:);
labels = extractBefore(selected.method,"_");
fig = figure('Visible','off','Color','w','Position',[100 100 1220 520]);
layout = tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
ax = nexttile(layout,1);
bar(ax,selected.Vlv_pp_V,0.65,'FaceColor',[0.20 0.55 0.75]);
xticks(ax,1:height(selected)); xticklabels(ax,cellstr(labels));
ylabel(ax,'LVdc peak-to-peak (V)'); grid(ax,'on');
title(ax,'R0-R6 fast-task ablation');
ax = nexttile(layout,2);
bar(ax,selected.arm_proxy_peak_A,0.65,'FaceColor',[0.85 0.45 0.20]);
xticks(ax,1:height(selected)); xticklabels(ax,cellstr(labels));
ylabel(ax,'Arm-current proxy peak (A)'); grid(ax,'on');
title(ax,'Current cost under identical limits');
exportgraphics(fig,fullfile(outDir,'W10_R0_R6_ablation.png'), ...
    'Resolution',180);
close(fig);
end

function make_robustness_figure(outDir,rows,methods)
scenarioNames = unique(rows.scenario,'stable');
errorMatrix = nan(numel(scenarioNames),numel(methods));
passMatrix = zeros(numel(scenarioNames),numel(methods));
for s = 1:numel(scenarioNames)
    for m = 1:numel(methods)
        selected = rows(rows.scenario==scenarioNames(s) & ...
            rows.method==methods(m),:);
        errorMatrix(s,m) = selected.Vlv_max_abs_error_V;
        passMatrix(s,m) = selected.hard_pass;
    end
end
fig = figure('Visible','off','Color','w','Position',[110 110 1320 660]);
layout = tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
ax = nexttile(layout,1);
imagesc(ax,errorMatrix); colorbar(ax); colormap(ax,'parula');
xticks(ax,1:numel(methods)); xticklabels(ax,cellstr(extractBefore(methods,"_")));
yticks(ax,1:numel(scenarioNames)); yticklabels(ax,cellstr(scenarioNames));
ax.TickLabelInterpreter = 'none';
xlabel(ax,'Method'); title(ax,'Maximum |LVdc-800| (V)');
ax = nexttile(layout,2);
imagesc(ax,passMatrix,[0 1]);
colormap(ax,[0.80 0.20 0.20;0.20 0.65 0.35]);
xticks(ax,1:numel(methods)); xticklabels(ax,cellstr(extractBefore(methods,"_")));
yticks(ax,1:numel(scenarioNames)); yticklabels(ax,cellstr(scenarioNames));
ax.TickLabelInterpreter = 'none';
xlabel(ax,'Method'); title(ax,'Hard-constraint pass map');
exportgraphics(fig,fullfile(outDir,'W10_forecast_robustness.png'), ...
    'Resolution',180);
close(fig);
end

function value = limit_scalar(value,lo,hi)
value = min(max(value,lo),hi);
end
