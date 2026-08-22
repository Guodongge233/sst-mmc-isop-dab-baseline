function result = benchmark_v003_e6_selector(outputDirectory)
%BENCHMARK_V003_E6_SELECTOR Warm interpreted selector timing evidence.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
if nargin < 1
    outputDirectory = fullfile(repoRoot,'results','repaired_v003', ...
        'E6_4cell_switched','offline');
end
if ~exist(outputDirectory,'dir')
    mkdir(outputDirectory);
end
fixture = readtable(fullfile(repoRoot,'tests','fixtures', ...
    'v003_dab_e6_edge_events.csv'));
row = fixture(1,:);
offsets = zeros(1,24);
offsets(3) = 27;
primaryLimit = 1.20*sqrt(2.0)*140.0e3/833.0;
secondaryLimit = 1.20*sqrt(2.0)*140.0e3/800.0;
e5Violation = @() call_e5(row,offsets,primaryLimit,secondaryLimit);
e6Violation = @() call_e6(row,offsets,primaryLimit,secondaryLimit);
e5Healthy = @() call_e5_healthy(offsets,primaryLimit,secondaryLimit);
e6Healthy = @() call_e6_healthy(offsets,primaryLimit,secondaryLimit);
e5Violation(); e6Violation(); e5Healthy(); e6Healthy();
result = struct('schema','v003_e6_selector_benchmark_v1', ...
    'runtime','MATLAB interpreted warm timeit', ...
    'dynamic_simulation_run',false, ...
    'candidate_grid_size_when_violating',195, ...
    'edge_propagations_per_e6_candidate',51, ...
    'e5_healthy_ms',1.0e3*timeit(e5Healthy), ...
    'e6_healthy_ms',1.0e3*timeit(e6Healthy), ...
    'e5_violation_ms',1.0e3*timeit(e5Violation), ...
    'e6_violation_ms',1.0e3*timeit(e6Violation));
result.e6_to_e5_violation_ratio = ...
    result.e6_violation_ms/result.e5_violation_ms;
result.scope = ['Host interpreted timing only; generated-code WCET is ' ...
    'not established by this benchmark.'];
path = fullfile(outputDirectory,'E6_selector_runtime_benchmark.json');
fid = fopen(path,'w','n','UTF-8');
assert(fid >= 0,'V003:E6Benchmark:JsonOpen','Cannot write %s.',path);
cleanup = onCleanup(@() fclose(fid));
fwrite(fid,jsonencode(result,'PrettyPrint',true),'char');
clear cleanup
disp(result);
end

function call_e5(row,offsets,primaryLimit,secondaryLimit)
outputs = cell(1,15);
[outputs{:}] = v003_dab_e5_select_one_codegen( ...
    row.bench_decision_time_s,3,row.IdcL_A,row.Isec_A,row.Vpri_V, ...
    row.Vlv_V,row.phi_active_level,row.delta_active_level,3,7, ...
    offsets,primaryLimit,secondaryLimit); %#ok<NASGU>
end

function call_e6(row,offsets,primaryLimit,secondaryLimit)
outputs = cell(1,15);
[outputs{:}] = v003_dab_e6_select_one_codegen( ...
    row.bench_decision_time_s,3,row.IdcL_A,row.Isec_A,row.Vpri_V, ...
    row.Vlv_V,row.phi_active_level,row.delta_active_level,3,7, ...
    offsets,primaryLimit,secondaryLimit); %#ok<NASGU>
end

function call_e5_healthy(offsets,primaryLimit,secondaryLimit)
outputs = cell(1,15);
[outputs{:}] = v003_dab_e5_select_one_codegen(0.3,1,0.0,0.0, ...
    833.0,800.0,1,0,1,7,offsets,primaryLimit,secondaryLimit); %#ok<NASGU>
end

function call_e6_healthy(offsets,primaryLimit,secondaryLimit)
outputs = cell(1,15);
[outputs{:}] = v003_dab_e6_select_one_codegen(0.3,1,0.0,0.0, ...
    833.0,800.0,1,0,1,7,offsets,primaryLimit,secondaryLimit); %#ok<NASGU>
end
