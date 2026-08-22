function metadata = extract_v003_e7_topology_edge_fixtures(outputDir)
%EXTRACT_V003_E7_TOPOLOGY_EDGE_FIXTURES Export 1 us switch-edge fixtures.
% This function reads existing checkpoints only and never calls sim.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
if nargin < 1 || strlength(string(outputDir)) == 0
    outputDir = fullfile(repoRoot,'tests','fixtures');
end
if ~exist(outputDir,'dir')
    mkdir(outputDir);
end

baseFile = fullfile(repoRoot,'tests','fixtures', ...
    'v003_dab_coupled_checkpoint_fixture.csv');
rows = readtable(baseFile,'TextType','string');
rows = rows(:,fixture_columns());

caseId = 'E4_ac2_eps_allocator_0p52s_520uF_fixed_forecast';
checkpoint = fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '_raw_checkpoint.mat']);
assert(isfile(checkpoint),'V003:E7Fixture:E4Checkpoint', ...
    'The existing E4 checkpoint is unavailable.');
saved = load(checkpoint,'out');
e4 = extract_window(saved.out,caseId,'e4_module14_eps_delta8',14, ...
    0.481740,0.481790);
clear saved
rows = [rows;e4];

csvFile = fullfile(outputDir,'v003_dab_e7_topology_edges.csv');
jsonFile = fullfile(outputDir,'v003_dab_e7_topology_edges.json');
writetable(rows,csvFile);

metadata = struct();
metadata.schema = 'v003_dab_e7_topology_edge_fixture_v1';
metadata.dynamic_simulation_run = false;
metadata.generated_from_existing_checkpoint_logs_only = true;
metadata.sample_interval_s = 1.0e-6;
metadata.turns_ratio_primary_secondary = 833.0/800.0;
metadata.row_count = height(rows);
metadata.fixture_ids = cellstr(unique(rows.fixture_id,'stable'));
metadata.source_checkpoints = { ...
    'results/repaired_v003/S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast/S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast_raw_checkpoint.mat', ...
    'results/repaired_v003/S8_ac2_sps_state_current_0p52s_520uF/S8_ac2_sps_state_current_0p52s_520uF_raw_checkpoint.mat', ...
    normalize_path(checkpoint)};
metadata.csv = normalize_path(csvFile);
write_json(jsonFile,metadata);
metadata.json = normalize_path(jsonFile);
end

function rows = extract_window(out,caseId,fixtureId,module,tStart,tEnd)
[tPrimary,iPrimary] = v003_logged_signal(out,'log_IdcL');
[tSecondary,iSecondary] = v003_logged_signal(out,'log_IdcSec');
[tVpri,vPri] = v003_logged_signal(out,'log_Vpri');
[tVlv,vLv] = v003_logged_signal(out,'log_Vlv');
[tBridgePrimary,vBridgePrimary] = ...
    v003_logged_signal(out,'log_VbridgePri');
[tBridgeSecondary,vBridgeSecondary] = ...
    v003_logged_signal(out,'log_VbridgeSec');
use = tPrimary >= tStart-0.1e-9 & tPrimary <= tEnd+0.1e-9;
time = tPrimary(use);
n = 833.0/800.0;

rows = table();
rows.fixture_id = repmat(string(fixtureId),numel(time),1);
rows.source_case = repmat(string(caseId),numel(time),1);
rows.module = repmat(module,numel(time),1);
rows.time_s = time;
rows.Vpri_V = aligned_column(tVpri,vPri,time,module);
rows.Vlv_V = aligned_column(tVlv,vLv,time,1);
rows.Vbridge_primary_V = aligned_column( ...
    tBridgePrimary,vBridgePrimary,time,module);
rows.Vbridge_secondary_V = aligned_column( ...
    tBridgeSecondary,vBridgeSecondary,time,module);
rows.primary_bridge_state = round(rows.Vbridge_primary_V./rows.Vpri_V);
rows.secondary_bridge_state = round(rows.Vbridge_secondary_V./rows.Vlv_V);
rows.IdcL_A = iPrimary(use,module);
rows.Isec_A = aligned_column(tSecondary,iSecondary,time,module);
rows.Isec_referred_A = rows.Isec_A/n;
end

function names = fixture_columns()
names = {'fixture_id','source_case','module','time_s','Vpri_V','Vlv_V', ...
    'Vbridge_primary_V','Vbridge_secondary_V','primary_bridge_state', ...
    'secondary_bridge_state','IdcL_A','Isec_A','Isec_referred_A'};
end

function value = aligned_column(sourceTime,sourceData,targetTime,column)
value = zeros(numel(targetTime),1);
for index = 1:numel(targetTime)
    [distance,row] = min(abs(sourceTime-targetTime(index)));
    assert(distance <= 0.1e-9,'V003:E7Fixture:Alignment', ...
        'Checkpoint signal is not aligned at %.9f s.',targetTime(index));
    value(index) = sourceData(row,column);
end
end

function write_json(path,value)
fid = fopen(path,'w','n','UTF-8');
assert(fid >= 0,'V003:E7Fixture:JsonOpen','Cannot write %s.',path);
cleanup = onCleanup(@() fclose(fid));
fwrite(fid,jsonencode(value,'PrettyPrint',true),'char');
clear cleanup
end

function value = normalize_path(value)
value = strrep(value,'\','/');
end
