function candidates = v003_dab_eps_enumerate_full_plan_offline( ...
    s,moduleList,activeModules)
%V003_DAB_EPS_ENUMERATE_FULL_PLAN_OFFLINE Enumerate EPS post-action plans.
% This is an offline evidence helper. It uses the approved coupled E2
% predictor and the unchanged E2 cost, while exposing both the E2 local
% ordering and a candidate-specific 24-module post-action ordering.

if nargin < 2 || isempty(moduleList)
    moduleList = 1:24;
end
if nargin < 3
    primaryLimit = s.primary_limit_A;
    secondaryLimit = s.secondary_limit_A;
    activeModules = find(max(s.future_primary_plan_A/primaryLimit- ...
        1.0,0.0).^2+max(s.future_secondary_plan_A/secondaryLimit- ...
        1.0,0.0).^2 > 0.0);
end
moduleList = reshape(double(moduleList),1,[]);
activeModules = reshape(double(activeModules),1,[]);
assert(all(moduleList >= 1 & moduleList <= 24 & ...
    moduleList == round(moduleList)), ...
    'V003:E3Replay:ModuleList','moduleList must contain modules 1:24.');

rows = repmat(empty_row(),numel(moduleList)*195,1);
rowIndex = 0;
for module = moduleList
    [boundaryPrimary,boundarySecondary,prefixPrimary,prefixSecondary, ...
        referencePrimary,referenceSecondary] = module_boundary(s,module);
    for deltaLevel = 0:2:24
        for phiLevel = -7:7
            rowIndex = rowIndex+1;
            rows(rowIndex) = candidate_row(s,module,boundaryPrimary, ...
                boundarySecondary,prefixPrimary,prefixSecondary, ...
                referencePrimary,referenceSecondary,phiLevel,deltaLevel);
        end
    end
end
candidates = struct2table(rows);
candidates.e2_chosen = false(height(candidates),1);
candidates.e2_rank = nan(height(candidates),1);
for module = moduleList
    use = find(candidates.module == module & candidates.grid_eligible);
    [order,best] = rank_e2(candidates,use);
    candidates.e2_rank(order) = (1:numel(order)).';
    candidates.e2_chosen(best) = true;
end
candidates.e3_rank = nan(height(candidates),1);
candidates.e3_chosen = false(height(candidates),1);
candidates.recovery_active_module = ismember( ...
    candidates.module,activeModules);
recoveryRows = find(candidates.grid_eligible & ...
    candidates.recovery_active_module);
if ~isempty(recoveryRows)
    [order,best] = rank_e3(candidates,recoveryRows);
    candidates.e3_rank(order) = (1:numel(order)).';
    candidates.e3_chosen(best) = true;
end
end

function [boundaryPrimary,boundarySecondary,prefixPrimary, ...
    prefixSecondary,referencePrimary,referenceSecondary] = ...
    module_boundary(s,module)
q = 2.0*pi*s.fs_Hz*1.0e-6;
offset = round(s.secondary_shift*50.0);
phiActive = round((s.phi_bias_rad+s.phase_sign* ...
    s.phi_active_level(module)*q)/q)-offset;
phiReference = round((s.phi_bias_rad+s.phase_sign* ...
    s.phi_plan_level(module)*q)/q)-offset;
[boundaryPrimary,boundarySecondary,prefixPrimary,prefixSecondary] = ...
    v003_dab_eps_to_boundary_codegen(s.time_s,module, ...
    s.i_primary_A(module),s.i_secondary_A(module), ...
    s.v_primary_V(module),s.v_lv_raw_V,phiActive, ...
    s.delta_active_level(module));
[~,~,referencePrimary,referenceSecondary] = ...
    v003_dab_eps_cycle_e2_codegen(boundaryPrimary,boundarySecondary, ...
    prefixPrimary,prefixSecondary,s.v_primary_V(module), ...
    s.v_lv_raw_V,phiReference,0.0);
end

function row = candidate_row(s,module,boundaryPrimary, ...
    boundarySecondary,prefixPrimary,prefixSecondary,referencePrimary, ...
    referenceSecondary,phiLevel,deltaLevel)
q = 2.0*pi*s.fs_Hz*1.0e-6;
offset = round(s.secondary_shift*50.0);
phiElectrical = round((s.phi_bias_rad+s.phase_sign* ...
    double(phiLevel)*q)/q)-offset;
[peakPrimary,peakSecondary,pPrimary,pSecondary,futurePrimary, ...
    futureSecondary,terminalPrimary,terminalSecondary] = ...
    v003_dab_eps_cycle_e2_codegen(boundaryPrimary,boundarySecondary, ...
    prefixPrimary,prefixSecondary,s.v_primary_V(module), ...
    s.v_lv_raw_V,phiElectrical,double(deltaLevel));

pPrimaryModules = s.p_primary_plan_W;
pSecondaryModules = s.p_secondary_plan_W;
peakPrimaryModules = s.peak_primary_plan_A;
peakSecondaryModules = s.peak_secondary_plan_A;
futurePrimaryModules = s.future_primary_plan_A;
futureSecondaryModules = s.future_secondary_plan_A;
terminalPrimaryModules = s.terminal_primary_plan_A;
terminalSecondaryModules = s.terminal_secondary_plan_A;
pPrimaryModules(module) = pPrimary;
pSecondaryModules(module) = pSecondary;
peakPrimaryModules(module) = peakPrimary;
peakSecondaryModules(module) = peakSecondary;
futurePrimaryModules(module) = futurePrimary;
futureSecondaryModules(module) = futureSecondary;
terminalPrimaryModules(module) = terminalPrimary;
terminalSecondaryModules(module) = terminalSecondary;
pPrimaryTotal = sum(pPrimaryModules);
pSecondaryTotal = sum(pSecondaryModules);

move = abs(double(phiLevel)-s.phi_plan_level(module))+ ...
    0.5*abs(double(deltaLevel)-s.delta_plan_level(module));
[baseCost,vPred,vCost,pCost,moveCost,pOverCost] = lv_cost( ...
    pSecondaryTotal+s.bias_secondary_W,pPrimaryTotal+s.bias_primary_W, ...
    s.p_measured_secondary_W,s.p_load_W,s.measured_loss_W, ...
    s.v_lv_control_V,move,s);
vpriSum = max(sum(abs(s.v_primary_V)),100.0);
iSeries = pPrimaryTotal/vpriSum;
pInput = s.v_primary_V*iSeries;
wNow = 0.5*720e-6*s.v_primary_V.^2;
wPred = wNow+s.control_period_s*(pInput-pPrimaryModules);
vpriMetric = std(wPred,1)/max(0.02*mean(wNow),1.0);
balanceError = (pPrimaryModules-pInput-s.p_balance_W)/ ...
    max(s.balance_scale_W,1.0);
vpriCost = 0.10*vpriMetric^2;
balanceCost = 0.50*mean(balanceError.^2);
primaryLimit = s.primary_limit_A;
secondaryLimit = s.secondary_limit_A;
currentCenterCost = 0.02*(mean((peakPrimaryModules/primaryLimit).^2)+ ...
    mean((peakSecondaryModules/secondaryLimit).^2));
moduleScale = max(abs(s.p_max_total_W)/24.0,1.0);
planResidual = hypot((pPrimary-referencePrimary)/moduleScale, ...
    (pSecondary-referenceSecondary)/moduleScale)/sqrt(2.0);
trajectoryCost = max(s.weight_power,0.0)*planResidual^2;
totalCost = baseCost+vpriCost+balanceCost+currentCenterCost+ ...
    trajectoryCost;

localPrimaryViolation = max(peakPrimary/primaryLimit-1.0,0.0);
localSecondaryViolation = max(peakSecondary/secondaryLimit-1.0,0.0);
localViolation = hypot(localPrimaryViolation,localSecondaryViolation);
futurePrimaryViolation = max(futurePrimary/primaryLimit-1.0,0.0);
futureSecondaryViolation = max(futureSecondary/secondaryLimit-1.0,0.0);
futureViolation = hypot(futurePrimaryViolation,futureSecondaryViolation);
terminalNorm = hypot(terminalPrimary/primaryLimit, ...
    terminalSecondary/secondaryLimit)/sqrt(2.0);
localRecovery = sqrt(futureViolation^2+terminalNorm^2+trajectoryCost);

primaryViolationModules = max(peakPrimaryModules/primaryLimit-1.0,0.0);
secondaryViolationModules = max( ...
    peakSecondaryModules/secondaryLimit-1.0,0.0);
moduleViolation = hypot(primaryViolationModules,secondaryViolationModules);
fullViolation = norm(moduleViolation,2);
fullViolationMax = max(moduleViolation);
futurePrimaryViolationModules = max( ...
    futurePrimaryModules/primaryLimit-1.0,0.0);
futureSecondaryViolationModules = max( ...
    futureSecondaryModules/secondaryLimit-1.0,0.0);
futureModuleViolation = hypot(futurePrimaryViolationModules, ...
    futureSecondaryViolationModules);
controllableViolation = norm(futureModuleViolation,2);
terminalPlanNorm = sqrt(mean(0.5*((terminalPrimaryModules/ ...
    primaryLimit).^2+(terminalSecondaryModules/secondaryLimit).^2)));
fullRecovery = sqrt(controllableViolation^2+terminalPlanNorm^2+ ...
    trajectoryCost);

row = empty_row();
row.module = module;
row.phi_level = phiLevel;
row.delta_level = deltaLevel;
row.grid_eligible = abs(phiLevel) <= s.level_limit;
row.is_outer_plan_hold = phiLevel == s.phi_plan_level(module) && ...
    deltaLevel == s.delta_plan_level(module);
row.reference_primary_W = referencePrimary;
row.reference_secondary_W = referenceSecondary;
row.primary_power_W = pPrimary;
row.secondary_power_W = pSecondary;
row.primary_power_error_W = pPrimary-referencePrimary;
row.secondary_power_error_W = pSecondary-referenceSecondary;
row.full_peak_primary_A = peakPrimary;
row.full_peak_secondary_A = peakSecondary;
row.future_peak_primary_A = futurePrimary;
row.future_peak_secondary_A = futureSecondary;
row.terminal_primary_A = terminalPrimary;
row.terminal_secondary_A = terminalSecondary;
row.predicted_vlv_V = vPred;
row.lv_voltage_cost = vCost;
row.power_cost = pCost;
row.movement_cost = moveCost;
row.power_over_cost = pOverCost;
row.vpri_cost = vpriCost;
row.balance_cost = balanceCost;
row.current_center_cost = currentCenterCost;
row.plan_tracking_cost = trajectoryCost;
row.total_cost = totalCost;
row.local_violation = localViolation;
row.local_feasible = localViolation <= 1.0e-12;
row.future_violation = futureViolation;
row.terminal_norm = terminalNorm;
row.e2_recovery_residual = localRecovery;
row.full_plan_violation = fullViolation;
row.full_plan_violation_max = fullViolationMax;
row.full_plan_feasible = fullViolation <= 1.0e-12;
row.controllable_plan_violation = controllableViolation;
row.terminal_plan_norm = terminalPlanNorm;
row.full_plan_recovery_residual = fullRecovery;
end

function [cost,vPred,vCost,pCost,moveCost,overCost] = lv_cost( ...
    pSec,pPri,pDelayed,pLoad,pLoss,vLv,move,s)
ceq = max(abs(s.lv_cap_estimate_F),1.0e-6);
eNow = 0.5*ceq*max(abs(vLv),10.0)^2;
ePred = max(eNow+s.control_period_s*(pDelayed-pLoad)+ ...
    3.0*s.control_period_s*(pSec-pLoad),0.0);
vPred = sqrt(2.0*ePred/ceq);
vError = (vPred-800.0)/4.0;
pOut = (pSec-pLoad)/max(abs(s.p_max_total_W),1.0);
pIn = (pPri-pLoad-pLoss)/max(abs(s.p_max_total_W),1.0);
pOver = max((max(abs(pPri),abs(pSec))-s.p_max_total_W)/ ...
    max(abs(s.p_max_total_W),1.0),0.0);
vCost = s.weight_voltage*vError^2;
pCost = s.weight_power*0.5*(pOut^2+pIn^2);
moveCost = s.weight_movement*move^2;
overCost = 100.0*pOver^2;
cost = vCost+pCost+moveCost+overCost;
end

function [order,best] = rank_e2(candidates,use)
feasible = use(candidates.local_feasible(use));
infeasible = use(~candidates.local_feasible(use));
[~,feasibleOrder] = sort(candidates.total_cost(feasible),'ascend');
[~,infeasibleOrder] = sortrows( ...
    [candidates.e2_recovery_residual(infeasible), ...
    candidates.total_cost(infeasible)],[1 2]);
order = [feasible(feasibleOrder);infeasible(infeasibleOrder)];
best = order(1);
end

function [order,best] = rank_e3(candidates,use)
feasible = use(candidates.full_plan_feasible(use));
infeasible = use(~candidates.full_plan_feasible(use));
[~,feasibleOrder] = sortrows([candidates.total_cost(feasible), ...
    candidates.module(feasible),candidates.delta_level(feasible), ...
    candidates.phi_level(feasible)],[1 2 3 4]);
[~,infeasibleOrder] = sortrows( ...
    [candidates.controllable_plan_violation(infeasible), ...
    candidates.full_plan_recovery_residual(infeasible), ...
    candidates.total_cost(infeasible),candidates.module(infeasible), ...
    candidates.delta_level(infeasible),candidates.phi_level(infeasible)], ...
    [1 2 3 4 5 6]);
order = [feasible(feasibleOrder);infeasible(infeasibleOrder)];
best = order(1);
end

function row = empty_row()
row = struct('module',0,'phi_level',0,'delta_level',0, ...
    'grid_eligible',false,'is_outer_plan_hold',false, ...
    'reference_primary_W',0.0,'reference_secondary_W',0.0, ...
    'primary_power_W',0.0,'secondary_power_W',0.0, ...
    'primary_power_error_W',0.0,'secondary_power_error_W',0.0, ...
    'full_peak_primary_A',0.0,'full_peak_secondary_A',0.0, ...
    'future_peak_primary_A',0.0,'future_peak_secondary_A',0.0, ...
    'terminal_primary_A',0.0,'terminal_secondary_A',0.0, ...
    'predicted_vlv_V',0.0,'lv_voltage_cost',0.0,'power_cost',0.0, ...
    'movement_cost',0.0,'power_over_cost',0.0,'vpri_cost',0.0, ...
    'balance_cost',0.0,'current_center_cost',0.0, ...
    'plan_tracking_cost',0.0,'total_cost',0.0, ...
    'local_violation',0.0,'local_feasible',false, ...
    'future_violation',0.0,'terminal_norm',0.0, ...
    'e2_recovery_residual',0.0,'full_plan_violation',0.0, ...
    'full_plan_violation_max',0.0,'full_plan_feasible',false, ...
    'controllable_plan_violation',0.0,'terminal_plan_norm',0.0, ...
    'full_plan_recovery_residual',0.0,'e2_chosen',false, ...
    'e2_rank',NaN,'e3_chosen',false,'e3_rank',NaN, ...
    'recovery_active_module',false);
end
