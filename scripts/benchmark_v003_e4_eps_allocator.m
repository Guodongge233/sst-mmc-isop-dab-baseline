function report = benchmark_v003_e4_eps_allocator(outputDir)
%BENCHMARK_V003_E4_EPS_ALLOCATOR Time healthy and one-violation decisions.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
if nargin < 1 || strlength(string(outputDir)) == 0
    outputDir = fullfile(repoRoot,'results','repaired_v003', ...
        'S6_E4_fixed_phi_allocator_offline');
end
if ~exist(outputDir,'dir')
    mkdir(outputDir);
end

healthy = fixture(0.300000);
violating = healthy;
raw = readtable(fullfile(repoRoot,'tests','fixtures', ...
    'v003_dab_coupled_checkpoint_fixture.csv'),'TextType','string');
peak = raw(raw.fixture_id == "s6_module4_level3" & ...
    raw.event_role == "decision",:);
module = 4;
violating.time_s = peak.time_s;
violating.iPrimary(module) = peak.IdcL_A;
violating.iSecondary(module) = peak.Isec_A;
violating.vPrimary(module) = peak.Vpri_V;
violating.vLv = peak.Vlv_V;
violating.phiActive(module) = 2;
violating.phiPlan(module) = 3;

run_batch(healthy);
run_batch(violating);
[healthySeconds,violationSeconds,checksum] = ...
    timed_blocks(healthy,violating,500,7);
offset = round((0:23)*50/24);
prefixSegments = sum(mod(-offset,50));
healthySegments = prefixSegments+24*50;
violationSegments = healthySegments+12*50;

report = struct();
report.schema = 'v003_e4_allocator_benchmark_v1';
report.dynamic_switching_simulation_run = false;
report.platform = struct('matlab_version',version, ...
    'computer',computer,'timestamp_utc',char(datetime('now', ...
    'TimeZone','UTC','Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX')));
report.healthy_24_modules = struct('elapsed_s',healthySeconds, ...
    'elapsed_ms',1.0e3*healthySeconds,'candidate_cycles',24, ...
    'segment_propagations',healthySegments);
report.one_violation_24_modules = struct('elapsed_s',violationSeconds, ...
    'elapsed_ms',1.0e3*violationSeconds,'candidate_cycles',36, ...
    'segment_propagations',violationSegments, ...
    'relative_to_healthy',violationSeconds/healthySeconds);
report.benchmark_repetitions_per_block = 500;
report.benchmark_blocks = 7;
report.checksum = checksum;
report.algorithmic_scale = [ ...
    'Healthy modules evaluate one SPS cycle each. A violating module adds ' ...
    'the twelve nonzero fixed-phi delta cycles; work is linear in the ' ...
    'number of predicted-unsafe modules.'];
fileName = fullfile(outputDir,'S6_E4_runtime_benchmark.json');
write_json(fileName,report);
report.json = normalize_path(fileName);
disp(report);
end

function value = run_batch(data)
value = zeros(1,24);
for module = 1:24
    value(module) = v003_dab_e4_fixed_phi_allocator_codegen( ...
        data.time_s,module,data.iPrimary(module),data.iSecondary(module), ...
        data.vPrimary(module),data.vLv,data.phiActive(module),0.0, ...
        data.phiPlan(module),1.0,0.0,0.0,20.0e3);
end
end

function [healthySeconds,violationSeconds,checksum] = ...
    timed_blocks(healthy,violating,repetitions,blockCount)
healthyElapsed = zeros(blockCount,1);
violationElapsed = zeros(blockCount,1);
checksum = 0.0;
for block = 1:blockCount
    if mod(block,2) == 1
        [healthyElapsed(block),part] = timed_batch(healthy,repetitions);
        checksum = checksum+part;
        [violationElapsed(block),part] = timed_batch(violating,repetitions);
        checksum = checksum+part;
    else
        [violationElapsed(block),part] = timed_batch(violating,repetitions);
        checksum = checksum+part;
        [healthyElapsed(block),part] = timed_batch(healthy,repetitions);
        checksum = checksum+part;
    end
end
healthySeconds = median(healthyElapsed)/repetitions;
violationSeconds = median(violationElapsed)/repetitions;
end

function [elapsed,checksum] = timed_batch(data,repetitions)
checksum = 0.0;
tic;
for iteration = 1:repetitions
    checksum = checksum+sum(run_batch(data))+0.0*iteration;
end
elapsed = toc;
end

function data = fixture(time)
data = struct('time_s',time,'iPrimary',zeros(1,24), ...
    'iSecondary',zeros(1,24),'vPrimary',833.0*ones(1,24), ...
    'vLv',800.0,'phiActive',zeros(1,24), ...
    'phiPlan',zeros(1,24));
end

function write_json(fileName,value)
fid = fopen(fileName,'wt');
assert(fid >= 0,'V003:E4Benchmark:Write','Cannot write %s.',fileName);
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
end

function value = normalize_path(value)
value = strrep(value,'\','/');
end
