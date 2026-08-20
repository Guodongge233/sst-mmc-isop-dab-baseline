function metadata = extract_v003_e2_full_selector_fixtures(outputDir)
%EXTRACT_V003_E2_FULL_SELECTOR_FIXTURES Export two complete 24-module states.
% The source cases use SPS only, so their physical/internal EPS delta is zero.
% This function reads existing checkpoints and never calls sim.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
if nargin < 1 || strlength(string(outputDir)) == 0
    outputDir = fullfile(repoRoot,'tests','fixtures');
end
if ~exist(outputDir,'dir')
    mkdir(outputDir);
end
definitions = struct( ...
    'fixture_id',{'s6_module4_full_state','s8_module14_full_state'}, ...
    'case_id',{'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast', ...
    'S8_ac2_sps_state_current_0p52s_520uF'}, ...
    'decision_s',{0.456700,0.426150},'latch_s',{0.456744,0.426173}, ...
    'update_module',{4,14});

allRows = table();
events = cell(numel(definitions),1);
for fixtureIndex = 1:numel(definitions)
    definition = definitions(fixtureIndex);
    checkpoint = fullfile(repoRoot,'results','repaired_v003', ...
        definition.case_id,[definition.case_id '_raw_checkpoint.mat']);
    saved = load(checkpoint,'out','values','plant','caseConfig');
    [rows,event] = extract_fixture(saved,definition,checkpoint);
    allRows = [allRows;rows]; %#ok<AGROW>
    events{fixtureIndex} = event;
    clear saved
end

csvFile = fullfile(outputDir,'v003_e2_full_selector_fixture.csv');
jsonFile = fullfile(outputDir,'v003_e2_full_selector_fixture.json');
writetable(allRows,csvFile);
metadata = struct();
metadata.schema = 'v003_e2_full_selector_fixture_v1';
metadata.dynamic_switching_simulation_run = false;
metadata.generated_from_existing_checkpoint_logs = true;
metadata.module_rows_per_fixture = 24;
metadata.outer_plan_evidence = [ ...
    'The source SPS controllers have no EPS layer. The outer phi plan is ' ...
    'the pre-decision held 24-module vector with the update module replaced ' ...
    'by its checkpoint-logged post-decision latch command.'];
metadata.delta_evidence = [ ...
    'Both source controllers are SPS-only, so deltaActive and deltaNext are ' ...
    'physically zero for all 24 modules; no synthetic EPS state is added.'];
metadata.bias_evidence_boundary = [ ...
    'S6 and S8 predate E1 and do not log E1 persistent per-module active ' ...
    'primary/secondary prediction arrays. Bias is therefore reconstructed ' ...
    'as measured filtered side power minus same-snapshot coupled active-' ...
    'waveform prediction. It is physically consistent but is not claimed ' ...
    'bit-exact to an unavailable E1/E2 persistent controller history.'];
metadata.events = [events{:}];
metadata.csv = normalize_path(csvFile);
write_json(jsonFile,metadata);
metadata.json = normalize_path(jsonFile);
end

function [rows,event] = extract_fixture(saved,definition,checkpoint)
[tDbg,dbg] = v003_logged_signal(saved.out,'log_DBG');
[tVpri,vpri] = v003_logged_signal(saved.out,'log_Vpri');
[tVlv,vlv] = v003_logged_signal(saved.out,'log_Vlv');
[tIdcL,idcL] = v003_logged_signal(saved.out,'log_IdcL');
[tIsec,isec] = v003_logged_signal(saved.out,'log_IdcSec');
decisionRow = exact_row(tDbg,definition.decision_s);
preRow = exact_row(tDbg,definition.decision_s-1.0e-6);
latchRow = exact_row(tDbg,definition.latch_s);
vpriNow = exact_sample(tVpri,vpri,definition.decision_s);
vlvRaw = exact_sample(tVlv,vlv,definition.decision_s);
idcNow = exact_sample(tIdcL,idcL,definition.decision_s);
isecNow = exact_sample(tIsec,isec,definition.decision_s);

fs = saved.values.V001_fsDab;
dt = saved.values.V003_PowerStep_s;
q = 2.0*pi*fs*dt;
phiActive = round(dbg(preRow,113:136)/q);
phiOuterPlan = phiActive;
phiOuterPlan(definition.update_module) = round( ...
    dbg(latchRow,112+definition.update_module)/q);
deltaActive = zeros(1,24);
deltaActualNext = zeros(1,24);
phaseSign = saved.values.V001_DAB_PHASE_SIGN;
secondaryShift = saved.values.V001_DAB_SECONDARY_SHIFT;
phiBias = saved.values.V001_DAB_PHI_BIAS;

[pActivePrimary,pActiveSecondary,~,~,~,~] = ...
    v003_dab_eps_plan_codegen(definition.decision_s,idcNow,isecNow, ...
    vpriNow,vlvRaw(1),phiActive,deltaActive,phiActive,deltaActive, ...
    phaseSign,secondaryShift,phiBias,fs);
[pPlanPrimary,pPlanSecondary,peakPlanPrimary,peakPlanSecondary,~,~] = ...
    v003_dab_eps_plan_codegen(definition.decision_s,idcNow,isecNow, ...
    vpriNow,vlvRaw(1),phiActive,deltaActive,phiOuterPlan, ...
    deltaActualNext,phaseSign,secondaryShift,phiBias,fs);

pMeasuredPrimary = dbg(preRow,45);
pMeasuredSecondary = dbg(preRow,48);
pMaxTotal = 2.8e6;
[biasPrimary,biasSecondary] = v003_dab_eps_prediction_bias_codegen( ...
    pMeasuredPrimary,pMeasuredSecondary,pActivePrimary,pActiveSecondary, ...
    pMaxTotal);
measuredLoss = min(max(pMeasuredPrimary-pMeasuredSecondary,0.0), ...
    0.10*pMaxTotal);
vLvControl = dbg(decisionRow,138);
pLoad = max(dbg(decisionRow,15),0.0)*max(vLvControl,10.0);
[pBal,balanceScale] = balance_terms(vpriNow,vlvRaw(1),saved,fs);
levelLimit = stage_level_limit(definition.decision_s,saved,q);

module = (1:24).';
rows = table();
rows.fixture_id = repmat(string(definition.fixture_id),24,1);
rows.source_case = repmat(string(definition.case_id),24,1);
rows.decision_time_s = repmat(definition.decision_s,24,1);
rows.latch_time_s = repmat(definition.latch_s,24,1);
rows.module = module;
rows.update_module = repmat(definition.update_module,24,1);
rows.is_update_module = module == definition.update_module;
rows.Vpri_V = vpriNow(:);
rows.IdcL_A = idcNow(:);
rows.Isec_A = isecNow(:);
rows.phi_active_level = phiActive(:);
rows.delta_active_level = deltaActive(:);
rows.phi_outer_plan_level = phiOuterPlan(:);
rows.delta_actual_next_level = deltaActualNext(:);
rows.active_prediction_primary_W = pActivePrimary(:);
rows.active_prediction_secondary_W = pActiveSecondary(:);
rows.actual_plan_prediction_primary_W = pPlanPrimary(:);
rows.actual_plan_prediction_secondary_W = pPlanSecondary(:);
rows.actual_plan_peak_primary_A = peakPlanPrimary(:);
rows.actual_plan_peak_secondary_A = peakPlanSecondary(:);
rows.p_balance_W = pBal(:);
rows.Vlv_raw_V = repmat(vlvRaw(1),24,1);
rows.Vlv_control_V = repmat(vLvControl,24,1);
rows.measured_primary_W = repmat(pMeasuredPrimary,24,1);
rows.measured_secondary_W = repmat(pMeasuredSecondary,24,1);
rows.load_power_W = repmat(pLoad,24,1);
rows.measured_loss_W = repmat(measuredLoss,24,1);
rows.bias_primary_W = repmat(biasPrimary,24,1);
rows.bias_secondary_W = repmat(biasSecondary,24,1);
rows.balance_scale_W = repmat(balanceScale,24,1);
rows.level_limit = repmat(levelLimit,24,1);
rows.Pmax_total_W = repmat(pMaxTotal,24,1);
rows.lv_cap_estimate_F = repmat(saved.values.FF_LvCapEstimate,24,1);
rows.weight_voltage = repmat(saved.values.FF_VoltageMpcWeightV,24,1);
rows.weight_power = repmat(saved.values.FF_VoltageMpcWeightP,24,1);
rows.weight_movement = repmat(saved.values.FF_VoltageMpcWeightPhi,24,1);
rows.fs_Hz = repmat(fs,24,1);
rows.phase_sign = repmat(phaseSign,24,1);
rows.secondary_shift = repmat(secondaryShift,24,1);
rows.phi_bias_rad = repmat(phiBias,24,1);

event = struct('fixture_id',definition.fixture_id, ...
    'source_case',definition.case_id, ...
    'source_checkpoint',normalize_path(checkpoint), ...
    'decision_time_s',definition.decision_s, ...
    'latch_time_s',definition.latch_s, ...
    'update_module',definition.update_module, ...
    'outer_phi_plan_level',phiOuterPlan(definition.update_module), ...
    'measured_primary_W',pMeasuredPrimary, ...
    'measured_secondary_W',pMeasuredSecondary, ...
    'instantaneous_active_prediction_primary_W',sum(pActivePrimary), ...
    'instantaneous_active_prediction_secondary_W',sum(pActiveSecondary), ...
    'reconstructed_bias_primary_W',biasPrimary, ...
    'reconstructed_bias_secondary_W',biasSecondary);
end

function [pBal,balanceScale] = balance_terms(vpri,vLv,saved,fs)
energy = 0.5*720e-6*vpri.^2;
pBal = min(max(50.0*(energy-mean(energy)),-45.0e3),45.0e3);
pBal = pBal-mean(pBal);
n = saved.plant.turns_ratio_pri_sec;
L = saved.plant.L_DAB_H;
q = 2.0*pi*fs*saved.values.V003_PowerStep_s;
balanceScale = max(abs(sps_power(q,mean(abs(vpri)),vLv,n,L,fs)),1.0e3);
end

function level = stage_level_limit(time,saved,quantum)
maxLevel = max(floor(abs(0.30*pi)/quantum+1.0e-9),1.0);
tPowerStart = 0.08+4.0/saved.values.V001_fsDab;
ramp = saved.values.V001_DabRampTime;
stage = smooth01((time-tPowerStart)/max(ramp,1.0e-6));
level = 1.0+floor((maxLevel-1.0)*stage);
level = min(max(level,1.0),maxLevel);
end

function y = smooth01(x)
x = min(max(x,0.0),1.0);
y = x*x*(3.0-2.0*x);
end

function power = sps_power(phi,vPrimary,vLv,n,L,fs)
scale = max(abs(vPrimary),10.0)*max(abs(n*vLv),10.0)/(2.0*fs*L);
duty = min(abs(phi)/pi,0.499);
power = sign(phi)*scale*duty*(1.0-duty);
end

function row = exact_row(time,target)
[distance,row] = min(abs(time-target));
assert(distance <= 0.1e-9,'V003:E2Fixture:Alignment', ...
    'Checkpoint signal is not aligned at %.9f s.',target);
end

function value = exact_sample(time,data,target)
row = exact_row(time,target);
value = data(row,:);
end

function write_json(fileName,value)
fid = fopen(fileName,'w');
assert(fid >= 0,'V003:E2Fixture:JsonOpen','Unable to open fixture JSON.');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
clear cleanup
end

function value = normalize_path(value)
value = strrep(value,'\','/');
end
