function report = audit_v003_arm_energy_allocator(writeArtifacts)
%AUDIT_V003_ARM_ENERGY_ALLOCATOR Unit audit for absolute arm-energy FCS.
if nargin < 1
    writeArtifacts = true;
end

plant = v003_repaired_plant();
sampleTime = 0.79842;
wPhase = [39100.0,47900.0,52700.0];
wUl = [4100.0,-1200.0,-4200.0];
ePhase = [2500.0,-7900.0,5400.0];
iLine = [-170.0,-35.0,205.0];
iCirc = [-101.0,-148.0,-211.0];
vdc = plant.Vdc_bus_ref_V;
distributionLimit = 0.5*320.0;
armNominal = plant.Nmmc*0.5*plant.C0_F*plant.Vcap_nom_V^2;

[selectedDistribution,selected] = select_candidate(wPhase,wUl, ...
    ePhase,iLine,iCirc,vdc,zeros(1,3),armNominal,distributionLimit);
holdMetrics = candidate_metrics(wPhase,wUl,ePhase,iLine,iCirc,vdc, ...
    zeros(1,3),armNominal);

assert(abs(sum(selectedDistribution)) < 1.0e-9, ...
    'V003:W7:DistributionZeroSum', ...
    'The selected circulating-current distribution is not zero-sum.');
assert(max(abs(selectedDistribution)) <= distributionLimit+1.0e-9, ...
    'V003:W7:DistributionCurrentLimit', ...
    'Selected circulating-current distribution exceeds its limit.');
assert(selected.hardViolation_J <= holdMetrics.hardViolation_J+1.0e-9, ...
    'V003:W7:HardConstraintPriority', ...
    'The selector increased predicted hard-constraint violation.');
assert(selected.spread_J < holdMetrics.spread_J, ...
    'V003:W7:SpreadPriority', ...
    'The selector did not reduce predicted six-arm energy spread.');

report = table(sampleTime,selectedDistribution(1), ...
    selectedDistribution(2),selectedDistribution(3), ...
    holdMetrics.hardViolation_J,selected.hardViolation_J, ...
    holdMetrics.spread_J,selected.spread_J, ...
    min(holdMetrics.wArm_J),min(selected.wArm_J), ...
    max(holdMetrics.wArm_J),max(selected.wArm_J), ...
    'VariableNames',{'sample_time_s','selected_distribution_A', ...
    'selected_distribution_B','selected_distribution_C', ...
    'hold_hard_violation_J','selected_hard_violation_J', ...
    'hold_arm_spread_J','selected_arm_spread_J', ...
    'hold_arm_min_J','selected_arm_min_J', ...
    'hold_arm_max_J','selected_arm_max_J'});

if writeArtifacts
    repoRoot = fileparts(fileparts(mfilename('fullpath')));
    outDir = fullfile(repoRoot,'results','repaired_v003','W7_fbsm_repair');
    if exist(outDir,'dir') ~= 7
        mkdir(outDir);
    end
    writetable(report,fullfile(outDir, ...
        'W7_arm_energy_allocator_contract.csv'));
end
disp(report);
end

function [bestDistribution,best] = select_candidate(wPhase,wUl, ...
    ePhase,iLine,iCirc,vdc,distributionPrevious,armNominal,limitValue)
bestDistribution = distributionPrevious;
best = struct('hardViolation_J',inf,'spread_J',inf, ...
    'movement_A2',inf,'wArm_J',zeros(1,6));
step = limitValue/8.0;
commonCurrent = mean(iCirc);
for qa = -8:8
    for qb = -8:8
        distribution = step*[qa,qb,-qa-qb];
        if max(abs(distribution)) <= limitValue+1.0e-9
            candidate = candidate_metrics(wPhase,wUl,ePhase,iLine, ...
                commonCurrent*ones(1,3),vdc,distribution,armNominal);
            candidate.movement_A2 = sum( ...
                (distribution-distributionPrevious).^2);
            if lexicographically_better(candidate,best)
                best = candidate;
                bestDistribution = distribution;
            end
        end
    end
end
end

function metrics = candidate_metrics(wPhase,wUl,ePhase,iLine,iCirc, ...
    vdc,distribution,armNominal)
horizon = 2.0e-3;
iCandidate = mean(iCirc)+distribution;
wPhasePred = wPhase+horizon*(ePhase.*iLine+vdc*iCandidate);
wUlPred = wUl+horizon*(-2.0*ePhase.*iCandidate-0.5*vdc*iLine);
wArm = [0.5*(wPhasePred+wUlPred),0.5*(wPhasePred-wUlPred)];
hardLow = 0.90^2*armNominal;
hardHigh = 1.10^2*armNominal;
metrics = struct();
metrics.hardViolation_J = max([max(hardLow-wArm), ...
    max(wArm-hardHigh),0.0]);
metrics.spread_J = max(wArm)-min(wArm);
metrics.movement_A2 = 0.0;
metrics.wArm_J = wArm;
end

function better = lexicographically_better(candidate,best)
tol = 1.0e-9;
better = candidate.hardViolation_J < best.hardViolation_J-tol || ...
    (abs(candidate.hardViolation_J-best.hardViolation_J) <= tol && ...
    (candidate.spread_J < best.spread_J-tol || ...
    (abs(candidate.spread_J-best.spread_J) <= tol && ...
    candidate.movement_A2 < best.movement_A2)));
end
