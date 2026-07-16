function report = audit_v003_arm_energy_allocator(writeArtifacts)
%AUDIT_V003_ARM_ENERGY_ALLOCATOR Unit audit for the physical arm-energy MPC.
if nargin < 1
    writeArtifacts = true;
end

plant = v003_repaired_plant();
ePeak = sqrt(2.0)*(plant.Vll_rms_V/sqrt(3.0));
vdc = plant.Vdc_bus_ref_V;
pRated = plant.P_rated_W;
iCommonRated = -pRated/(3.0*vdc);
amplitudeRated = physical_2omega_amplitude( ...
    pRated,iCommonRated,vdc,ePeak,160.0);
amplitudeNoLoad = physical_2omega_amplitude(0.0,0.0,vdc,ePeak,160.0);

sampleTime = 0.473523;
theta = 2.0*pi*50.0*sampleTime;
wPhase = [46137.012,48308.121,42742.766];
wUl = [1076.174,419.632,8374.087];
ePhase = [-7301.632,6815.406,486.226];
iLine = [-188.963,170.536,18.427];
iCirc = [43.647,38.623,-95.606];
pCommand = 2.50e6;
iCommon = -40.360184;
addLimit = 160.0;
amplitude = physical_2omega_amplitude( ...
    pCommand,iCommon,vdc,ePeak,addLimit);
phaseShift = [0.0,-2.0*pi/3.0,2.0*pi/3.0];
base2w = zeros(1,3);
for phase = 1:3
    base2w(phase) = amplitude*cos(2.0*(theta+phaseShift(phase)));
end
armNominal = plant.Nmmc*0.5*plant.C0_F*plant.Vcap_nom_V^2;
[selectedOffset,selected] = select_candidate(wPhase,wUl,ePhase,iLine, ...
    iCirc,vdc,base2w,zeros(1,3),armNominal,addLimit);
holdMetrics = candidate_metrics(wPhase,wUl,ePhase,iLine,iCirc,vdc, ...
    base2w,zeros(1,3),armNominal);

assert(amplitudeNoLoad == 0.0,'V003:W7:NoLoad2w', ...
    'No-load 2w reference must be zero.');
assert(amplitudeRated > 70.0 && amplitudeRated < 100.0, ...
    'V003:W7:Rated2w','Rated physical 2w reference is implausible.');
assert(abs(sum(base2w)) < 1.0e-9,'V003:W7:TwoOmegaZeroSum', ...
    'The analytical 2w component must be zero-sum.');
assert(abs(sum(selectedOffset)) < 1.0e-9, ...
    'V003:W7:OffsetZeroSum','The selected arm-energy offset is not zero-sum.');
assert(max(abs(base2w+selectedOffset)) <= addLimit+1.0e-9, ...
    'V003:W7:ArmEnergyCurrentLimit','Selected current exceeds its limit.');
assert(selected.hardViolation_J <= holdMetrics.hardViolation_J+1.0e-9, ...
    'V003:W7:HardConstraintPriority', ...
    'The selector increased predicted hard-constraint violation.');
assert(selected.spread_J < holdMetrics.spread_J, ...
    'V003:W7:SpreadPriority','The selector did not reduce arm-energy spread.');
assert(selected.wArm_J(6) > holdMetrics.wArm_J(6), ...
    'V003:W7:LowArmRecovery','The selected action does not protect low CL energy.');

report = table(amplitudeNoLoad,amplitudeRated,amplitude, ...
    base2w(1),base2w(2),base2w(3),selectedOffset(1), ...
    selectedOffset(2),selectedOffset(3),holdMetrics.hardViolation_J, ...
    selected.hardViolation_J,holdMetrics.spread_J,selected.spread_J, ...
    holdMetrics.wArm_J(6),selected.wArm_J(6), ...
    'VariableNames',{'no_load_2w_A','rated_2w_A','sample_2w_A', ...
    'sample_base_A','sample_base_B','sample_base_C', ...
    'selected_offset_A','selected_offset_B','selected_offset_C', ...
    'hold_hard_violation_J','selected_hard_violation_J', ...
    'hold_arm_spread_J','selected_arm_spread_J', ...
    'hold_CL_predicted_J','selected_CL_predicted_J'});

if writeArtifacts
    repoRoot = fileparts(fileparts(mfilename('fullpath')));
    outDir = fullfile(repoRoot,'results','repaired_v003','W7_fbsm_repair');
    if ~exist(outDir,'dir')
        mkdir(outDir);
    end
    writetable(report,fullfile(outDir, ...
        'W7_arm_energy_allocator_contract.csv'));
end
disp(report);
end

function amplitude = physical_2omega_amplitude( ...
    pGridCommand,iZCommon,vdc,ePeak,limitValue)
iPeak = max(pGridCommand,0.0)/max(1.5*ePeak,1.0);
denominator = 0.5*vdc*vdc+(20.0/9.0)*ePeak*ePeak;
amplitude = (1.25*vdc*ePeak*iPeak+ ...
    4.0*ePeak*ePeak*iZCommon)/max(denominator,1.0);
amplitude = min(max(amplitude,0.0),limitValue);
end

function [bestOffset,best] = select_candidate(wPhase,wUl,ePhase,iLine, ...
    iCirc,vdc,base2w,offsetPrevious,armNominal,addLimit)
bestOffset = offsetPrevious;
best = struct('hardViolation_J',inf,'spread_J',inf, ...
    'movement_A2',inf,'wArm_J',zeros(1,6));
step = addLimit/8.0;
for qa = -8:8
    for qb = -8:8
        offset = step*[qa,qb,-qa-qb];
        if max(abs(base2w+offset)) <= addLimit+1.0e-9
            candidate = candidate_metrics(wPhase,wUl,ePhase,iLine, ...
                iCirc,vdc,base2w,offset,armNominal);
            candidate.movement_A2 = sum((offset-offsetPrevious).^2);
            if lexicographically_better(candidate,best)
                best = candidate;
                bestOffset = offset;
            end
        end
    end
end
end

function metrics = candidate_metrics(wPhase,wUl,ePhase,iLine,iCirc, ...
    vdc,base2w,offset,armNominal)
horizon = 2.0e-3;
iCandidate = iCirc+base2w+offset;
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
