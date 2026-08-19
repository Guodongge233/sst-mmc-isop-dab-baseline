function [candidates,detail] = ...
    v003_dab_sps_candidate_replay_core(snapshot,parameters)
%V003_DAB_SPS_CANDIDATE_REPLAY_CORE Pure replay of production DAB candidates.

vp = double(snapshot.Vpri_V(:).');
iPrimary = double(snapshot.IdcL_A(:).');
iSecondary = double(snapshot.Isec_A(:).');
phiActive = double(snapshot.phiActive_rad(:).');
phiNext = double(snapshot.phiNext_rad(:).');
N = numel(vp);
phiQuantum = 2.0*pi*parameters.fs_Hz*parameters.gateTimeStep_s;
maxLevelPhysical = max(floor(abs(parameters.phiLimit_rad)/phiQuantum + ...
    1.0e-9),1.0);
levelLimit = 1.0+floor((maxLevelPhysical-1.0)*parameters.pwmStage);
levelLimit = clamp(levelLimit,1.0,maxLevelPhysical);
levelCurrent = round(phiNext/phiQuantum);
vLv = double(snapshot.Vlv_V);
pLoad = max(double(snapshot.ILoad_A),0.0)*max(vLv,10.0);

pActiveModel = 0.0;
for module = 1:N
    pActiveModel = pActiveModel+sps_power(phiActive(module),vp(module), ...
        vLv,parameters.nPriSec,parameters.Lsigma_H,parameters.fs_Hz);
end
modelBiasPrimary = clamp(snapshot.pMeasuredPrimary_W-pActiveModel, ...
    -0.25*parameters.PmaxTotal_W,0.25*parameters.PmaxTotal_W);
modelBiasSecondary = clamp(snapshot.pMeasuredSecondary_W-pActiveModel, ...
    -0.25*parameters.PmaxTotal_W,0.25*parameters.PmaxTotal_W);
measuredLoss = clamp(snapshot.pMeasuredPrimary_W- ...
    snapshot.pMeasuredSecondary_W,0.0,0.10*parameters.PmaxTotal_W);

wPri = 0.5*parameters.C1_F*vp.^2;
wPriAvg = sum(wPri)/double(N);
pBal = zeros(1,N);
for module = 1:N
    pBal(module) = clamp(parameters.Kbal*(wPri(module)-wPriAvg), ...
        -parameters.pBalLimit_W,parameters.pBalLimit_W);
end
pBal = pBal-sum(pBal)/double(N);
balanceScale = max(abs(sps_power(phiQuantum,mean_abs(vp),vLv, ...
    parameters.nPriSec,parameters.Lsigma_H,parameters.fs_Hz)),1.0e3);

candidateCount = 2*N+1;
time_s = repmat(double(snapshot.time_s),candidateCount,1);
moduleCol = zeros(candidateCount,1);
Vpri_V = nan(candidateCount,1);
Vlv_V = repmat(vLv,candidateCount,1);
IdcL_A = nan(candidateCount,1);
Isec_A = nan(candidateCount,1);
phiActive_rad = nan(candidateCount,1);
phiNextHeld_rad = nan(candidateCount,1);
currentLevel = nan(candidateCount,1);
candidateAction = strings(candidateCount,1);
candidateLevel = nan(candidateCount,1);
candidatePhi_rad = nan(candidateCount,1);
Pmodule_W = nan(candidateCount,1);
Ptotal_W = nan(candidateCount,1);
IpkSteady_A = nan(candidateCount,1);
IpkSteadyMax_A = nan(candidateCount,1);
IsecPkSteady_A = nan(candidateCount,1);
IsecPkSteadyMax_A = nan(candidateCount,1);
IpkStateCorrected_A = nan(candidateCount,1);
stateCorrectedStatus = repmat("not_available",candidateCount,1);
costLvVoltage = inf(candidateCount,1);
costPower = inf(candidateCount,1);
costMove = inf(candidateCount,1);
costPowerOver = inf(candidateCount,1);
costVpri = inf(candidateCount,1);
costBalance = inf(candidateCount,1);
costPrimaryCenter = inf(candidateCount,1);
costSecondaryCenter = inf(candidateCount,1);
costHardOver = inf(candidateCount,1);
totalCost = inf(candidateCount,1);
valid = false(candidateCount,1);
phiByCandidate = zeros(candidateCount,N);

for action = 0:(2*N)
    row = action+1;
    levelCandidate = levelCurrent;
    changedModule = 0;
    moveMetric = 0.0;
    candidateAction(row) = "hold";
    if action > 0
        changedModule = ceil(double(action)/2.0);
        if mod(action,2) == 1
            deltaLevel = 1.0;
            candidateAction(row) = "increase";
        else
            deltaLevel = -1.0;
            candidateAction(row) = "decrease";
        end
        levelCandidate(changedModule) = ...
            levelCandidate(changedModule)+deltaLevel;
        moveMetric = sum(abs(levelCandidate-levelCurrent));
    end
    isValid = all(levelCandidate >= 0.0) && ...
        all(levelCandidate <= levelLimit) && moveMetric <= 1.0;
    moduleCol(row) = changedModule;
    if changedModule > 0
        Vpri_V(row) = vp(changedModule);
        IdcL_A(row) = iPrimary(changedModule);
        Isec_A(row) = iSecondary(changedModule);
        phiActive_rad(row) = phiActive(changedModule);
        phiNextHeld_rad(row) = phiNext(changedModule);
        currentLevel(row) = levelCurrent(changedModule);
        candidateLevel(row) = levelCandidate(changedModule);
        candidatePhi_rad(row) = levelCandidate(changedModule)*phiQuantum;
    end
    if ~isValid
        continue;
    end
    valid(row) = true;
    phiCandidate = levelCandidate*phiQuantum;
    phiByCandidate(row,:) = phiCandidate;
    pModule = zeros(1,N);
    predictedPrimaryPeak = zeros(1,N);
    pCandidate = 0.0;
    for module = 1:N
        pModule(module) = sps_power(phiCandidate(module),vp(module), ...
            vLv,parameters.nPriSec,parameters.Lsigma_H,parameters.fs_Hz);
        pCandidate = pCandidate+pModule(module);
        predictedPrimaryPeak(module) = sps_current_peak( ...
            phiCandidate(module),vp(module),vLv,parameters.nPriSec, ...
            parameters.Lsigma_H,parameters.fs_Hz);
        if levelCandidate(module) > 0.5
            edgeStepPeak = (abs(vp(module))+ ...
                abs(parameters.nPriSec*vLv))*parameters.gateTimeStep_s/ ...
                max(parameters.Lsigma_H,1.0e-9);
            predictedPrimaryPeak(module) = max( ...
                predictedPrimaryPeak(module),edgeStepPeak);
        end
    end
    predictedSecondaryPeak = parameters.nPriSec*predictedPrimaryPeak;
    pPredPrimary = pCandidate+modelBiasPrimary;
    pPredSecondary = pCandidate+modelBiasSecondary;
    [vCost,pCost,moveCost,pOverCost] = energy_cost_parts( ...
        pPredSecondary,pPredPrimary,snapshot.pMeasuredSecondary_W, ...
        pLoad,measuredLoss,vLv,parameters.VlvRef_V,moveMetric,parameters);

    vpriPred = zeros(1,N);
    pInputModule = zeros(1,N);
    iSeriesPred = pCandidate/max(sum(abs(vp)),100.0);
    for module = 1:N
        pInputModule(module) = vp(module)*iSeriesPred;
        vpriPred(module) = 0.5*parameters.C1_F*vp(module)^2+ ...
            parameters.Ts_s*(pInputModule(module)-pModule(module));
    end
    vpriMetric = std_fixed(vpriPred)/max(0.02*wPriAvg,1.0);
    balanceMetric = 0.0;
    for module = 1:N
        balanceError = (pModule(module)-pInputModule(module)- ...
            pBal(module))/balanceScale;
        balanceMetric = balanceMetric+balanceError^2;
    end
    balanceMetric = balanceMetric/double(N);
    primaryCenterMetric = sum((predictedPrimaryPeak/ ...
        parameters.primaryCenter_A).^2)/double(N);
    secondaryCenterMetric = sum((predictedSecondaryPeak/ ...
        parameters.secondaryCenter_A).^2)/double(N);
    primaryPeakOver = max(max((predictedPrimaryPeak- ...
        parameters.primaryCenter_A)/parameters.primaryOverScale_A,0.0));
    secondaryPeakOver = max(max((predictedSecondaryPeak- ...
        parameters.secondaryCenter_A)/parameters.secondaryOverScale_A,0.0));

    Ptotal_W(row) = pCandidate;
    IpkSteadyMax_A(row) = max(predictedPrimaryPeak);
    IsecPkSteadyMax_A(row) = max(predictedSecondaryPeak);
    if changedModule > 0
        Pmodule_W(row) = pModule(changedModule);
        IpkSteady_A(row) = predictedPrimaryPeak(changedModule);
        IsecPkSteady_A(row) = predictedSecondaryPeak(changedModule);
    end
    costLvVoltage(row) = vCost;
    costPower(row) = pCost;
    costMove(row) = moveCost;
    costPowerOver(row) = pOverCost;
    costVpri(row) = 0.10*vpriMetric^2;
    costBalance(row) = 0.50*balanceMetric;
    costPrimaryCenter(row) = 0.02*primaryCenterMetric;
    costSecondaryCenter(row) = 0.02*secondaryCenterMetric;
    costHardOver(row) = 80.0*(primaryPeakOver^2+secondaryPeakOver^2);
    totalCost(row) = costLvVoltage(row)+costPower(row)+costMove(row)+ ...
        costPowerOver(row)+costVpri(row)+costBalance(row)+ ...
        costPrimaryCenter(row)+costSecondaryCenter(row)+costHardOver(row);
end

[~,chosenRow] = min(totalCost);
chosen = false(candidateCount,1);
chosen(chosenRow) = true;
candidates = table(time_s,moduleCol,Vpri_V,Vlv_V,IdcL_A,Isec_A, ...
    phiActive_rad,phiNextHeld_rad,currentLevel,candidateAction, ...
    candidateLevel,candidatePhi_rad,Pmodule_W,Ptotal_W,IpkSteady_A, ...
    IpkSteadyMax_A,IsecPkSteady_A,IsecPkSteadyMax_A, ...
    IpkStateCorrected_A,stateCorrectedStatus,costLvVoltage,costPower, ...
    costMove,costPowerOver,costVpri,costBalance,costPrimaryCenter, ...
    costSecondaryCenter,costHardOver,totalCost,valid,chosen, ...
    'VariableNames',{'time_s','module','Vpri_V','Vlv_V','IdcL_A', ...
    'Isec_A','phiActive_rad','phiNextHeld_rad','current_level', ...
    'candidate_action','candidate_level','candidate_phi_rad','Pmodule_W', ...
    'Ptotal_W','Ipk_steady_A','Ipk_steady_max_A', ...
    'Isec_pk_steady_A','Isec_pk_steady_max_A', ...
    'Ipk_state_corrected_A','state_corrected_status', ...
    'cost_lv_voltage','cost_power','cost_move','cost_power_over', ...
    'cost_vpri','cost_balance','cost_primary_center', ...
    'cost_secondary_center','cost_hard_over','total_cost','valid','chosen'});

detail = struct();
detail.phi_quantum_rad = phiQuantum;
detail.level_limit = levelLimit;
detail.level_current = levelCurrent;
detail.phi_selected_rad = phiByCandidate(chosenRow,:);
detail.chosen_row = chosenRow;
detail.chosen_module = moduleCol(chosenRow);
detail.chosen_action = char(candidateAction(chosenRow));
detail.chosen_cost = totalCost(chosenRow);
detail.p_load_W = pLoad;
detail.p_active_model_W = pActiveModel;
detail.model_bias_primary_W = modelBiasPrimary;
detail.model_bias_secondary_W = modelBiasSecondary;
detail.measured_loss_W = measuredLoss;
end

function [costV,costP,costMove,costOver] = energy_cost_parts( ...
    pSecondary,pPrimary,pDelayed,pLoad,pLoss,vLv,vRef,move,parameters)
ceq = max(abs(parameters.lvCapEstimate_F),1.0e-6);
eNow = 0.5*ceq*max(abs(vLv),10.0)^2;
ePred = max(eNow+parameters.Ts_s*(pDelayed-pLoad)+ ...
    3.0*parameters.Ts_s*(pSecondary-pLoad),0.0);
vPred = sqrt(2.0*ePred/ceq);
vError = (vPred-vRef)/max(0.005*abs(vRef),1.0);
pMismatchOut = (pSecondary-pLoad)/max(abs(parameters.PmaxTotal_W),1.0);
pMismatchIn = (pPrimary-pLoad-pLoss)/ ...
    max(abs(parameters.PmaxTotal_W),1.0);
pOver = max((max(abs(pPrimary),abs(pSecondary))- ...
    parameters.PmaxTotal_W)/max(abs(parameters.PmaxTotal_W),1.0),0.0);
costV = max(parameters.wV,0.0)*vError^2;
costP = max(parameters.wP,0.0)*0.5* ...
    (pMismatchOut^2+pMismatchIn^2);
costMove = max(parameters.wPhi,0.0)*move^2;
costOver = 100.0*pOver^2;
end

function p = sps_power(phi,vPri,vLv,nps,Lsigma,fs)
vp = max(abs(vPri),10.0);
vs = max(abs(nps*vLv),10.0);
scale = vp*vs/(2.0*fs*Lsigma);
duty = min(abs(phi)/pi,0.499);
p = sign(phi)*scale*duty*(1.0-duty);
end

function peak = sps_current_peak(phi,vPri,vLv,nps,Lsigma,fs)
vp = max(abs(vPri),10.0);
vs = max(abs(nps*vLv),10.0);
delta = min(abs(phi),0.499*pi);
omegaL = max(2.0*pi*fs*Lsigma,1.0e-9);
halfCycleDelta = (vp*pi+vs*(2.0*delta-pi))/omegaL;
iPrimaryEdge = -0.5*halfCycleDelta;
iShiftedEdge = iPrimaryEdge+(vp+vs)*delta/omegaL;
peak = max(abs(iPrimaryEdge),abs(iShiftedEdge));
end

function value = std_fixed(x)
count = numel(x);
average = sum(x)/double(count);
accumulator = 0.0;
for index = 1:count
    delta = x(index)-average;
    accumulator = accumulator+delta^2;
end
value = sqrt(accumulator/double(count-1));
end

function value = mean_abs(x)
value = sum(abs(x))/double(numel(x));
end

function value = clamp(value,lower,upper)
value = min(max(value,lower),upper);
end
