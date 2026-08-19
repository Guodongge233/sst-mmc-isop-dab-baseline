function metadata = extract_v003_dab_coupled_fixtures(outputDir)
%EXTRACT_V003_DAB_COUPLED_FIXTURES Export raw checkpoint samples for tests.
% This extractor never calls the coupled propagator and never calls sim.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
if nargin < 1 || strlength(string(outputDir)) == 0
    outputDir = fullfile(repoRoot,'tests','fixtures');
end
if ~exist(outputDir,'dir')
    mkdir(outputDir);
end
definitions = struct( ...
    'fixture_id',{'s8_module14_level0','s6_module4_level3'}, ...
    'case_id',{'S8_ac2_sps_state_current_0p52s_520uF', ...
    'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast'}, ...
    'module',{14,4},'decision_s',{0.426150,0.456700}, ...
    'latch_s',{0.426173,0.456744}, ...
    'cycle_end_s',{0.426223,0.456794}, ...
    'held_level',{1,2},'selected_level',{0,3});

allRows = table();
events = repmat(struct(),numel(definitions),1);
n = 833.0/800.0;
for index = 1:numel(definitions)
    definition = definitions(index);
    checkpoint = fullfile(repoRoot,'results','repaired_v003', ...
        definition.case_id,[definition.case_id '_raw_checkpoint.mat']);
    saved = load(checkpoint,'out');
    [tIdcL,idcL] = v003_logged_signal(saved.out,'log_IdcL');
    [tIsec,iSec] = v003_logged_signal(saved.out,'log_IdcSec');
    [tImag,iMag] = v003_logged_signal(saved.out,'log_ImagDab');
    [tVpri,vPri] = v003_logged_signal(saved.out,'log_Vpri');
    [tVlv,vLv] = v003_logged_signal(saved.out,'log_Vlv');
    [tBridgePri,vBridgePri] = ...
        v003_logged_signal(saved.out,'log_VbridgePri');
    [tBridgeSec,vBridgeSec] = ...
        v003_logged_signal(saved.out,'log_VbridgeSec');
    [tDbg,dbg] = v003_logged_signal(saved.out,'log_DBG');
    use = tIdcL >= definition.decision_s-0.1e-9 & ...
        tIdcL <= definition.cycle_end_s+0.1e-9;
    time = tIdcL(use);
    module = definition.module;
    rows = table();
    rows.fixture_id = repmat(string(definition.fixture_id),numel(time),1);
    rows.source_case = repmat(string(definition.case_id),numel(time),1);
    rows.module = repmat(module,numel(time),1);
    rows.time_s = time;
    rows.event_role = repmat("sample",numel(time),1);
    rows.event_role(abs(time-definition.decision_s) < 0.1e-9) = "decision";
    rows.event_role(abs(time-(definition.latch_s-1.0e-6)) < 0.1e-9) = ...
        "pre_latch_sample";
    rows.event_role(abs(time-definition.latch_s) < 0.1e-9) = "latch";
    rows.event_role(abs(time-(definition.latch_s+1.0e-6)) < 0.1e-9) = ...
        "post_latch_electrical_sample";
    rows.event_role(abs(time-definition.cycle_end_s) < 0.1e-9) = ...
        "cycle_end";
    rows.Vpri_V = aligned_column(tVpri,vPri,time,module);
    rows.Vlv_V = aligned_column(tVlv,vLv,time,1);
    rows.Vbridge_primary_V = aligned_column( ...
        tBridgePri,vBridgePri,time,module);
    rows.Vbridge_secondary_V = aligned_column( ...
        tBridgeSec,vBridgeSec,time,module);
    rows.primary_bridge_state = sign(rows.Vbridge_primary_V);
    rows.secondary_bridge_state = sign(rows.Vbridge_secondary_V);
    rows.phi_logged_rad = aligned_column(tDbg,dbg,time,112+module);
    quantum = 2.0*pi*20.0e3*1.0e-6;
    rows.phi_logged_level = round(rows.phi_logged_rad/quantum);
    rows.IdcL_A = idcL(use,module);
    rows.Isec_A = aligned_column(tIsec,iSec,time,module);
    rows.Isec_referred_A = rows.Isec_A/n;
    rows.ImagDab_A = aligned_column(tImag,iMag,time,module);
    rows.identity_error_A = rows.IdcL_A-rows.Isec_referred_A- ...
        rows.ImagDab_A;
    allRows = [allRows;rows]; %#ok<AGROW>

    latch = rows(rows.event_role == "latch",:);
    cycle = rows(rows.time_s >= definition.latch_s & ...
        rows.time_s <= definition.cycle_end_s,:);
    events(index).fixture_id = definition.fixture_id;
    events(index).source_case = definition.case_id;
    events(index).source_checkpoint = normalize_path(checkpoint);
    events(index).module = module;
    events(index).decision_s = definition.decision_s;
    events(index).latch_s = definition.latch_s;
    events(index).cycle_end_s = definition.cycle_end_s;
    events(index).held_level = definition.held_level;
    events(index).selected_level = definition.selected_level;
    events(index).boundary_IdcL_A = latch.IdcL_A;
    events(index).boundary_Isec_referred_A = latch.Isec_referred_A;
    events(index).boundary_Isec_A = latch.Isec_A;
    events(index).boundary_ImagDab_A = latch.ImagDab_A;
    events(index).cycle_Ipk_primary_A = max(abs(cycle.IdcL_A));
    events(index).cycle_Ipk_secondary_A = max(abs(cycle.Isec_A));
    events(index).max_identity_error_A = max(abs(rows.identity_error_A));
    clear saved
end

csvFile = fullfile(outputDir,'v003_dab_coupled_checkpoint_fixture.csv');
jsonFile = fullfile(outputDir,'v003_dab_coupled_checkpoint_fixture.json');
writetable(allRows,csvFile);
metadata = struct();
metadata.schema = 'v003_dab_coupled_checkpoint_fixture_v1';
metadata.generated_from_checkpoint_logs_only = true;
metadata.dynamic_simulation_run = false;
metadata.coupled_propagator_called = false;
metadata.sample_interval_s = 1.0e-6;
metadata.turns_ratio_primary_secondary = n;
metadata.gate_to_network_convention = [ ...
    'At a latch timestamp phi_logged is the post-event command while the ' ...
    'same-timestamp bridge voltage is the pre-event electrical state. The ' ...
    'selected command first appears in the bridge-voltage sample at t+1 us.'];
metadata.replay_peak_tolerance_primary_A = 0.75;
metadata.replay_peak_tolerance_secondary_A = 0.75;
metadata.tolerance_basis = [ ...
    'The committed electrical voltage and current logs are sampled at 1 us. ' ...
    'Using those measured bridge voltages, the largest coupled-model peak ' ...
    'residual across the two fixtures is about 0.51 A; 0.75 A covers the ' ...
    'remaining sub-sample switching instant without masking an L/R or ' ...
    'turns-ratio error.'];
metadata.events = events;
metadata.csv = normalize_path(csvFile);
write_json(jsonFile,metadata);
metadata.json = normalize_path(jsonFile);
end

function value = aligned_column(sourceTime,sourceData,targetTime,column)
value = zeros(numel(targetTime),1);
for index = 1:numel(targetTime)
    [distance,row] = min(abs(sourceTime-targetTime(index)));
    assert(distance <= 0.1e-9,'V003:DabEps:FixtureAlignment', ...
        'Checkpoint signal is not aligned at %.9f s.',targetTime(index));
    value(index) = sourceData(row,column);
end
end

function write_json(fileName,value)
fid = fopen(fileName,'w');
assert(fid >= 0,'V003:DabEps:FixtureJson','Cannot open fixture JSON.');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
clear cleanup
end

function value = normalize_path(value)
value = strrep(value,'\','/');
end
