function result = run_v003_separated_average_response_audit_only(runRetiredModel)
%RUN_V003_SEPARATED_AVERAGE_RESPONSE_AUDIT_ONLY Retired v002 model audit.
% The switching plants are replaced by average state equations. Electrical
% inputs and parameters are retained only to expose legacy inconsistencies.
% This PI model is not admissible evidence for the v003 MPC method.
if nargin < 1
    runRetiredModel = false;
end

cfg = average_config();
cfg.status = 'retired_audit_only';
cfg.v002_incorrect_expression = '720e-5*24';
cfg.v003_correct_expression = '720e-6*24';
cfg.old_model_has_PI = true;
if ~runRetiredModel
    result = cfg;
    return;
end
error('V003:AverageModel:Retired', ...
    ['The v002 PI average model is disabled for v003. Phase 2 must ' ...
     'identify the current MPC power paths.']);

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
outDir = fullfile(repoRoot,'results','forwardfeedback','average_models');
if ~exist(outDir,'dir')
    mkdir(outDir);
end

mmcTask = simulate_mmc_average(cfg,cfg.taskStepPower);
mmcBase = simulate_mmc_average(cfg,0.0);
dabTask = simulate_dab_average(cfg,cfg.taskStepPower);
dabBase = simulate_dab_average(cfg,0.0);

mmcMetrics = identify_mmc_response(cfg,mmcTask,mmcBase);
dabMetrics = identify_dab_response(cfg,dabTask,dabBase);
metrics = [struct2table(mmcMetrics); struct2table(dabMetrics)];

matFile = fullfile(outDir,'separated_average_response.mat');
csvFile = fullfile(outDir,'separated_average_response_metrics.csv');
pngFile = fullfile(outDir,'separated_average_response.png');
save(matFile,'cfg','mmcTask','mmcBase','dabTask','dabBase', ...
    'mmcMetrics','dabMetrics','-v7.3');
writetable(metrics,csvFile);
plot_average_responses(cfg,mmcTask,mmcBase,dabTask,dabBase,pngFile);

result = struct();
result.config = cfg;
result.mmc = mmcMetrics;
result.dab = dabMetrics;
result.metrics = metrics;
result.matFile = matFile;
result.csvFile = csvFile;
result.pngFile = pngFile;

disp(metrics);
fprintf('Saved %s\n',matFile);
fprintf('Saved %s\n',csvFile);
fprintf('Saved %s\n',pngFile);
end

function cfg = average_config()
cfg.Ts = 50e-6;
cfg.stopTime = 0.45;
cfg.taskP0 = 0.0;
cfg.taskP1 = 1.60e6;
cfg.taskStart = 0.25;
cfg.taskRamp = 0.10;
cfg.taskStepTime = 0.30;
cfg.taskStepWidth = 0.20;
cfg.taskStepPower = 0.80e6;
cfg.taskPowerMax = 2.40e6;

cfg.VllRms = 10.0e3;
cfg.gridFrequency = 50.0;
cfg.VdcRef = 20.0e3;
cfg.Cmvdc = 4.0e-3;
cfg.Lac = 10.0e-3;
cfg.Rac = 0.25;
cfg.IgridMax = 420.0;
cfg.PgridMax = min(8.0e6,1.5*sqrt(2.0)*(cfg.VllRms/sqrt(3.0))*cfg.IgridMax);
cfg.KpVdc = 1200.0;
cfg.KiVdc = 15000.0;
cfg.mpcLeqScale = 1.0;
cfg.mpcCandidateStepPu = 0.20;

cfg.Ndab = 24;
cfg.VpriModule = 833.0;
cfg.VlvRef = 800.0;
cfg.Clv = 720e-6*24;
cfg.fsDab = 1.5e3;
cfg.Ldab = 13.22e-6;
cfg.nPriSec = 25.0/24.0;
cfg.PdabMax = 2.8e6;
cfg.phiMax = 0.30*pi;
cfg.KpLv = 12000.0;
cfg.KiLv = 20000.0;
cfg.Kfast = 26000.0;
cfg.fastLimit = 0.20*cfg.PdabMax;
cfg.dabStart = 0.20;
cfg.dabRamp = 0.01;
cfg.mpcWeightV = 1.0;
cfg.mpcWeightP = 0.04;
cfg.mpcWeightPhi = 0.005;
cfg.mpcPhiStep = 0.00075;
cfg.dabAverageTau = 0.5/cfg.fsDab;
end

function out = simulate_mmc_average(cfg,stepPower)
t = (0:cfg.Ts:cfg.stopTime).';
n = numel(t);
iabc = zeros(3,1);
eInt = 0.0;
vdc = cfg.VdcRef;

out.t = t;
out.Pload = zeros(n,1);
out.Pcmd = zeros(n,1);
out.Pgrid = zeros(n,1);
out.Vdc = zeros(n,1);
out.Irms = zeros(n,1);

vacPk = sqrt(2.0)*(cfg.VllRms/sqrt(3.0));
w = 2.0*pi*cfg.gridFrequency;
vHalf = 0.5*cfg.VdcRef;

for k = 1:n
    tk = t(k);
    eabc = [sin(w*tk); sin(w*tk - 2*pi/3); sin(w*tk + 2*pi/3)]*vacPk;
    pLoad = task_power(tk,cfg,stepPower);

    err = cfg.VdcRef - vdc;
    pFeedbackRaw = cfg.KpVdc*err + cfg.KiVdc*eInt;
    pSat = limit_scalar(pFeedbackRaw,-cfg.PgridMax,cfg.PgridMax);
    backCalc = 30.0*(pSat - pFeedbackRaw)/max(cfg.KpVdc,1.0);
    eInt = limit_scalar(eInt + (err + backCalc)*cfg.Ts, ...
        -cfg.PgridMax/max(cfg.KiVdc,1.0),cfg.PgridMax/max(cfg.KiVdc,1.0));
    pCmd = limit_scalar(cfg.KpVdc*err + cfg.KiVdc*eInt, ...
        -cfg.PgridMax,cfg.PgridMax);

    iRef = current_reference(eabc,pCmd,cfg.IgridMax);
    vCmd = average_mmc_predictive_voltage(eabc,iabc,iRef,cfg,vHalf);
    iabc = iabc + (cfg.Ts/cfg.Lac)*(eabc - vCmd - cfg.Rac*iabc);
    iabc = iabc - mean(iabc);
    pGrid = dot(eabc,iabc);
    vdc = max(vdc + cfg.Ts*(pGrid - pLoad)/max(cfg.Cmvdc*vdc,1.0),1000.0);

    out.Pload(k) = pLoad;
    out.Pcmd(k) = pCmd;
    out.Pgrid(k) = pGrid;
    out.Vdc(k) = vdc;
    out.Irms(k) = sqrt(mean(iabc.^2));
end
end

function iRef = current_reference(eabc,pref,imax)
den = dot(eabc,eabc);
if den < 10.0
    iRef = zeros(3,1);
else
    iRef = (pref/den)*eabc;
end
iRef = min(max(iRef,-imax),imax);
iRef = iRef - mean(iRef);
end

function vCmd = average_mmc_predictive_voltage(eabc,iabc,iRef,cfg,vHalf)
Luse = limit_scalar(cfg.Lac*cfg.mpcLeqScale,0.5*cfg.Lac,2.5*cfg.Lac);
vLim = 0.92*vHalf;
step = limit_scalar(cfg.mpcCandidateStepPu*vHalf,0.04*vHalf,0.30*vHalf);
vBase = eabc - cfg.Rac*iabc - Luse*(iRef - iabc)/cfg.Ts;
vCmd = zeros(3,1);
for phase = 1:3
    best = limit_scalar(vBase(phase),-vLim,vLim);
    bestCost = mmc_predictive_cost(eabc(phase),iabc(phase),iRef(phase), ...
        best,Luse,cfg.Rac,cfg.Ts);
    for q = -3:3
        candidate = limit_scalar(vBase(phase) + q*step,-vLim,vLim);
        cost = mmc_predictive_cost(eabc(phase),iabc(phase),iRef(phase), ...
            candidate,Luse,cfg.Rac,cfg.Ts);
        if cost < bestCost
            best = candidate;
            bestCost = cost;
        end
    end
    vCmd(phase) = best;
end
vCmd = vCmd - mean(vCmd);
vCmd = min(max(vCmd,-vLim),vLim);
end

function cost = mmc_predictive_cost(e,i,iRef,v,L,R,Ts)
cost = 0.0;
scales = [0.7 1.0 1.3];
for m = 1:numel(scales)
    Lt = scales(m)*L;
    iPred = i + (Ts/max(Lt,1e-6))*(e - v - R*i);
    cost = max(cost,(iPred - iRef)^2);
end
end

function out = simulate_dab_average(cfg,stepPower)
t = (0:cfg.Ts:cfg.stopTime).';
n = numel(t);
vLv = cfg.VlvRef;
vFilt = vLv;
errFastLp = 0.0;
pInt = 0.0;
pOperating = 0.0;
pApplied = 0.0;

out.t = t;
out.Pload = zeros(n,1);
out.Pref = zeros(n,1);
out.Pmodel = zeros(n,1);
out.Pactual = zeros(n,1);
out.Vlv = zeros(n,1);
out.Phi = zeros(n,1);
out.Vpred = zeros(n,1);

for k = 1:n
    tk = t(k);
    pLoad = task_power(tk,cfg,stepPower);
    alphaV = cfg.Ts/(0.50e-3 + cfg.Ts);
    vFilt = vFilt + alphaV*(vLv - vFilt);
    err = cfg.VlvRef - vFilt;

    pwmStage = smooth01((tk - cfg.dabStart)/cfg.dabRamp);
    if pwmStage <= 0.0
        pInt = 0.0;
        pOperating = 0.0;
        pModel = 0.0;
        phiBest = 0.0;
        vPredBest = cfg.VlvRef;
    else
        pInt = limit_scalar(pInt + cfg.KiLv*err*cfg.Ts, ...
            -0.25*cfg.PdabMax,0.25*cfg.PdabMax);
        alphaFast = cfg.Ts/(1.0e-3 + cfg.Ts);
        errFastLp = errFastLp + alphaFast*(err - errFastLp);
        pFast = limit_scalar(cfg.Kfast*(err - errFastLp), ...
            -cfg.fastLimit,cfg.fastLimit);
        pRef = limit_scalar(pOperating + cfg.KpLv*err + pInt + pFast, ...
            0.0,cfg.PdabMax*pwmStage);

        pModule = pRef/cfg.Ndab;
        phiCenter = dab_phi_from_power(pModule,cfg.VpriModule,vLv,cfg);
        pCenter = cfg.Ndab*dab_power(phiCenter,cfg.VpriModule,vLv,cfg);
        [bestCost,vPredBest] = dab_voltage_cost(pCenter,pRef,pLoad,vLv,0.0,cfg);
        pModel = pCenter;
        phiBest = phiCenter;
        for q = -5:5
            phiCandidate = limit_scalar(phiCenter + q*cfg.mpcPhiStep,0.0,cfg.phiMax);
            pCandidate = cfg.Ndab*dab_power(phiCandidate,cfg.VpriModule,vLv,cfg);
            [candidateCost,vPredCandidate] = dab_voltage_cost( ...
                pCandidate,pRef,pLoad,vLv,q*cfg.mpcPhiStep,cfg);
            if candidateCost < bestCost
                bestCost = candidateCost;
                vPredBest = vPredCandidate;
                pModel = pCandidate;
                phiBest = phiCandidate;
            end
        end
        pOperating = limit_scalar(pModel,0.0,cfg.PdabMax);
    end

    alphaPower = cfg.Ts/(cfg.dabAverageTau + cfg.Ts);
    pApplied = pApplied + alphaPower*(pModel - pApplied);
    vLv = max(vLv + cfg.Ts*(pApplied - pLoad)/max(cfg.Clv*vLv,1.0),100.0);

    out.Pload(k) = pLoad;
    out.Pref(k) = pOperating;
    out.Pmodel(k) = pModel;
    out.Pactual(k) = pApplied;
    out.Vlv(k) = vLv;
    out.Phi(k) = phiBest;
    out.Vpred(k) = vPredBest;
end
end

function [cost,vPred] = dab_voltage_cost(pPred,pRef,pLoad,vLv,dphi,cfg)
vPred = vLv + cfg.Ts*(pPred - pLoad)/max(cfg.Clv*max(vLv,100.0),1.0);
vErr = (cfg.VlvRef - vPred)/max(0.005*cfg.VlvRef,1.0);
pErr = (pPred - pRef)/cfg.PdabMax;
phiMove = dphi/cfg.phiMax;
cost = cfg.mpcWeightV*vErr^2 + cfg.mpcWeightP*pErr^2 + ...
    cfg.mpcWeightPhi*phiMove^2;
end

function phi = dab_phi_from_power(pCmd,vPri,vLv,cfg)
A = max(abs(vPri),10.0)*max(abs(cfg.nPriSec*vLv),10.0)/(2*cfg.fsDab*cfg.Ldab);
dMax = min(cfg.phiMax/pi,0.499);
pMax = A*dMax*(1.0-dMax);
p = limit_scalar(pCmd,0.0,pMax);
y = min(p/max(A,1.0),0.249999);
d = 0.5*(1.0 - sqrt(max(1.0 - 4.0*y,0.0)));
phi = limit_scalar(pi*d,0.0,cfg.phiMax);
end

function p = dab_power(phi,vPri,vLv,cfg)
A = max(abs(vPri),10.0)*max(abs(cfg.nPriSec*vLv),10.0)/(2*cfg.fsDab*cfg.Ldab);
d = min(abs(phi)/pi,0.499);
p = sign(phi)*A*d*(1.0-d);
end

function metrics = identify_mmc_response(cfg,task,base)
dLoad = task.Pload - base.Pload;
dCmd = task.Pcmd - base.Pcmd;
dSource = task.Pgrid - base.Pgrid;
cmdResp = response_metrics(task.t,dCmd,cfg.taskStepTime,cfg.taskStepPower);
sourceResp = response_metrics(task.t,dSource,cfg.taskStepTime,cfg.taskStepPower);
idx = task.t >= cfg.taskStepTime & task.t <= 0.44;
energyTrace = cumtrapz(task.t(idx),dLoad(idx) - dSource(idx));
energyDeficit = max([0.0; energyTrace]);

metrics = common_metrics('MMC',cmdResp,sourceResp,energyDeficit,cfg.taskStepPower);
metrics.command_to_power_delay_ms = max(0.0,sourceResp.delay10_ms - cmdResp.delay10_ms);
metrics.voltage_min = min(task.Vdc(task.t >= cfg.taskStart));
metrics.voltage_max = max(task.Vdc(task.t >= cfg.taskStart));
metrics.voltage_pp = metrics.voltage_max - metrics.voltage_min;
metrics.power_final_gain = sourceResp.finalValue/max(cfg.taskStepPower,1.0);
end

function metrics = identify_dab_response(cfg,task,base)
dLoad = task.Pload - base.Pload;
dCmd = task.Pmodel - base.Pmodel;
dSource = task.Pactual - base.Pactual;
cmdResp = response_metrics(task.t,dCmd,cfg.taskStepTime,cfg.taskStepPower);
sourceResp = response_metrics(task.t,dSource,cfg.taskStepTime,cfg.taskStepPower);
idx = task.t >= cfg.taskStepTime & task.t <= 0.44;
energyTrace = cumtrapz(task.t(idx),dLoad(idx) - dSource(idx));
energyDeficit = max([0.0; energyTrace]);

metrics = common_metrics('DAB',cmdResp,sourceResp,energyDeficit,cfg.taskStepPower);
metrics.command_to_power_delay_ms = max(0.0,sourceResp.delay10_ms - cmdResp.delay10_ms);
metrics.voltage_min = min(task.Vlv(task.t >= cfg.taskStart));
metrics.voltage_max = max(task.Vlv(task.t >= cfg.taskStart));
metrics.voltage_pp = metrics.voltage_max - metrics.voltage_min;
metrics.power_final_gain = sourceResp.finalValue/max(cfg.taskStepPower,1.0);
end

function metrics = common_metrics(stage,cmdResp,sourceResp,energyDeficit,stepPower)
metrics = struct();
metrics.stage = string(stage);
metrics.command_delay10_ms = cmdResp.delay10_ms;
metrics.command_rise10_90_ms = cmdResp.rise10_90_ms;
metrics.source_delay10_ms = sourceResp.delay10_ms;
metrics.source_rise10_90_ms = sourceResp.rise10_90_ms;
metrics.command_to_power_delay_ms = NaN;
metrics.energy_deficit_J = energyDeficit;
metrics.energy_equivalent_lead_ms = 1e3*energyDeficit/max(stepPower,1.0);
metrics.voltage_min = NaN;
metrics.voltage_max = NaN;
metrics.voltage_pp = NaN;
metrics.power_final_gain = NaN;
end

function response = response_metrics(t,y,t0,referenceAmplitude)
finalIdx = t >= 0.42 & t <= 0.44;
finalValue = median(y(finalIdx));
if abs(finalValue) < 0.05*abs(referenceAmplitude)
    finalValue = y(end);
end
direction = sign(finalValue);
if direction == 0
    direction = 1.0;
end
yDirected = direction*y;
amplitude = max(abs(finalValue),0.05*abs(referenceAmplitude));
idx0 = find(t >= t0,1,'first');
k10 = find(yDirected(idx0:end) >= 0.10*amplitude,1,'first');
k90 = find(yDirected(idx0:end) >= 0.90*amplitude,1,'first');
if isempty(k10)
    delay10 = NaN;
else
    delay10 = t(idx0 + k10 - 1) - t0;
end
if isempty(k10) || isempty(k90)
    rise = NaN;
else
    rise = t(idx0 + k90 - 1) - t(idx0 + k10 - 1);
end
response.delay10_ms = 1e3*delay10;
response.rise10_90_ms = 1e3*rise;
response.finalValue = finalValue;
end

function plot_average_responses(cfg,mmcTask,mmcBase,dabTask,dabBase,pngFile)
fig = figure('Visible','off','Color','w','Position',[80 80 1500 980]);
tl = tiledlayout(fig,3,2,'TileSpacing','compact','Padding','compact');
title(tl,'Separated average-model response identification');

nexttile;
plot(mmcTask.t,mmcTask.Pload/1e6,'k','LineWidth',1.2); hold on;
plot(mmcTask.t,mmcTask.Pcmd/1e6,'Color',[0.85 0.33 0.10],'LineWidth',1.0);
plot(mmcTask.t,mmcTask.Pgrid/1e6,'Color',[0 0.45 0.74],'LineWidth',1.0);
xline(cfg.taskStepTime,':'); grid on;
ylabel('Power (MW)'); title('MMC average model: task and grid power');
legend('Task load','MMC command','Grid power','Location','northwest');

nexttile;
plot(mmcTask.t,mmcTask.Vdc/1e3,'Color',[0 0.45 0.74],'LineWidth',1.1); hold on;
yline(cfg.VdcRef/1e3,'k--'); xline(cfg.taskStepTime,':'); grid on;
ylabel('MVDC (kV)'); title('MMC average model: 20 kV energy buffer');

nexttile;
plot(mmcTask.t,(mmcTask.Pcmd-mmcBase.Pcmd)/1e6,'Color',[0.85 0.33 0.10],'LineWidth',1.1); hold on;
plot(mmcTask.t,(mmcTask.Pgrid-mmcBase.Pgrid)/1e6,'Color',[0 0.45 0.74],'LineWidth',1.1);
plot(mmcTask.t,(mmcTask.Pload-mmcBase.Pload)/1e6,'k--','LineWidth',1.0);
xline(cfg.taskStepTime,':'); xlim([0.285 0.44]); grid on;
ylabel('Increment (MW)'); title('MMC incremental response to the 0.8 MW task step');
legend('Command','Actual grid power','Load step','Location','southeast');

nexttile;
plot(dabTask.t,dabTask.Pload/1e6,'k','LineWidth',1.2); hold on;
plot(dabTask.t,dabTask.Pmodel/1e6,'Color',[0.85 0.33 0.10],'LineWidth',1.0);
plot(dabTask.t,dabTask.Pactual/1e6,'Color',[0.47 0.67 0.19],'LineWidth',1.0);
xline(cfg.taskStepTime,':'); grid on;
ylabel('Power (MW)'); title('DAB average model: task and transferred power');
legend('Task load','MPC model power','Average actual power','Location','northwest');

nexttile;
plot(dabTask.t,dabTask.Vlv,'Color',[0.47 0.67 0.19],'LineWidth',1.1); hold on;
yline(cfg.VlvRef,'k--'); yline(0.98*cfg.VlvRef,'r:'); yline(1.02*cfg.VlvRef,'r:');
xline(cfg.taskStepTime,':'); grid on;
ylabel('LVdc (V)'); xlabel('Time (s)'); title('DAB average model: LVdc');

nexttile;
plot(dabTask.t,(dabTask.Pmodel-dabBase.Pmodel)/1e6,'Color',[0.85 0.33 0.10],'LineWidth',1.1); hold on;
plot(dabTask.t,(dabTask.Pactual-dabBase.Pactual)/1e6,'Color',[0.47 0.67 0.19],'LineWidth',1.1);
plot(dabTask.t,(dabTask.Pload-dabBase.Pload)/1e6,'k--','LineWidth',1.0);
xline(cfg.taskStepTime,':'); xlim([0.295 0.34]); grid on;
ylabel('Increment (MW)'); xlabel('Time (s)');
title('DAB incremental response to the 0.8 MW task step');
legend('MPC model','Average actual power','Load step','Location','southeast');

exportgraphics(fig,pngFile,'Resolution',180);
close(fig);
end

function p = task_power(t,cfg,stepPower)
p = cfg.taskP0 + (cfg.taskP1 - cfg.taskP0)* ...
    smooth01((t - cfg.taskStart)/max(cfg.taskRamp,1e-6));
stepEnd = cfg.taskStepTime + cfg.taskStepWidth;
edge = 2e-3;
if t >= cfg.taskStepTime && t <= stepEnd
    p = p + stepPower*smooth01((t - cfg.taskStepTime)/edge);
elseif t > stepEnd && t < stepEnd + edge
    p = p + stepPower*(1.0 - smooth01((t - stepEnd)/edge));
end
p = limit_scalar(p,0.0,cfg.taskPowerMax);
end

function y = smooth01(x)
if x <= 0.0
    y = 0.0;
elseif x >= 1.0
    y = 1.0;
else
    y = x*x*(3.0 - 2.0*x);
end
end

function y = limit_scalar(x,lo,hi)
y = min(max(x,lo),hi);
end
