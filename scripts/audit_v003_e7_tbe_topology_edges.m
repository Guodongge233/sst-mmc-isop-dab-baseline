function result = audit_v003_e7_tbe_topology_edges(outputDirectory)
%AUDIT_V003_E7_TBE_TOPOLOGY_EDGES Compare physical discrete edge maps.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
if nargin < 1 || strlength(string(outputDirectory)) == 0
    outputDirectory = fullfile(repoRoot,'results','repaired_v003', ...
        'E7_4cell_switched','offline');
end
if ~exist(outputDirectory,'dir')
    mkdir(outputDirectory);
end
fixture = readtable(fullfile(repoRoot,'tests','fixtures', ...
    'v003_dab_e7_topology_edges.csv'),'TextType','string');
parameters = physical_parameters();
oneStep = table();
tenStep = table();

fixtureIds = unique(fixture.fixture_id,'stable');
for fixtureIndex = 1:numel(fixtureIds)
    rows = sortrows(fixture(fixture.fixture_id == ...
        fixtureIds(fixtureIndex),:),'time_s');
    for row = 3:height(rows)
        assert(abs(rows.time_s(row)-rows.time_s(row-1)-1.0e-6) < 0.1e-9, ...
            'V003:E7Audit:SampleTime','Fixture is not sampled at 1 us.');
        [record,~] = predict_one(rows,row,parameters);
        oneStep = [oneStep;record]; %#ok<AGROW>
    end
    for row = 3:(height(rows)-10)
        [record,valid] = predict_ten(rows,row,parameters);
        if valid
            tenStep = [tenStep;record]; %#ok<AGROW>
        end
    end
end

edgeRows = oneStep.topology_changed;
edgeClassSummary = groupsummary(oneStep(edgeRows,:), ...
    {'primary_transition','secondary_transition','change_scope'}, ...
    {'mean','max'},{'tustin_primary_error_A','tustin_secondary_error_A', ...
    'backward_euler_primary_error_A','backward_euler_secondary_error_A', ...
    'companion_primary_error_A','companion_secondary_error_A'});

oneStepPath = fullfile(outputDirectory,'E7_topology_edge_1us.csv');
tenStepPath = fullfile(outputDirectory,'E7_topology_edge_10us.csv');
summaryPath = fullfile(outputDirectory,'E7_topology_edge_summary.csv');
jsonPath = fullfile(outputDirectory,'E7_topology_edge_audit.json');
plotPath = fullfile(outputDirectory,'E7_topology_edge_error.png');
writetable(oneStep,oneStepPath);
writetable(tenStep,tenStepPath);
writetable(edgeClassSummary,summaryPath);

result = struct();
result.schema = 'v003_e7_tbe_topology_edge_audit_v1';
result.dynamic_simulation_run = false;
result.powergui = struct('release','R2024b', ...
    'simulation_mode','Discrete','solver','Tustin/Backward Euler (TBE)', ...
    'sample_time_s',1.0e-6,'TBEON',1,'compiled_state_count',17, ...
    'compiled_input_count',35,'compiled_output_count',71, ...
    'compiled_switch_count',33);
result.algorithm = ['The uncorrected Tustin companion advances every ' ...
    'sample. On a bridge-state change, the observable current is the ' ...
    'one-half interpolation of that Tustin state and the full-step ' ...
    'Backward-Euler companion state.'];
result.one_step_edge_count = nnz(edgeRows);
result.primary_transition_classes = cellstr(unique( ...
    oneStep.primary_transition(edgeRows),'stable'));
result.secondary_transition_classes = cellstr(unique( ...
    oneStep.secondary_transition(edgeRows),'stable'));
result.change_scope_classes = cellstr(unique( ...
    oneStep.change_scope(edgeRows),'stable'));
result.companion_1us_max_primary_error_A = max( ...
    oneStep.companion_primary_error_A(edgeRows));
result.companion_1us_max_secondary_error_A = max( ...
    oneStep.companion_secondary_error_A(edgeRows));
result.tustin_1us_max_primary_error_A = max( ...
    oneStep.tustin_primary_error_A(edgeRows));
result.tustin_1us_max_secondary_error_A = max( ...
    oneStep.tustin_secondary_error_A(edgeRows));
result.backward_euler_1us_max_primary_error_A = max( ...
    oneStep.backward_euler_primary_error_A(edgeRows));
result.backward_euler_1us_max_secondary_error_A = max( ...
    oneStep.backward_euler_secondary_error_A(edgeRows));
result.companion_10us_max_primary_error_A = max( ...
    tenStep.companion_primary_error_A);
result.companion_10us_max_secondary_error_A = max( ...
    tenStep.companion_secondary_error_A);
result.fixture_csv = relative_path(fullfile(repoRoot,'tests','fixtures', ...
    'v003_dab_e7_topology_edges.csv'),repoRoot);
result.one_step_csv = relative_path(oneStepPath,repoRoot);
result.ten_step_csv = relative_path(tenStepPath,repoRoot);
result.summary_csv = relative_path(summaryPath,repoRoot);
result.plot = relative_path(plotPath,repoRoot);
write_json(jsonPath,result);
plot_errors(oneStep(edgeRows,:),plotPath);
disp(result);
end

function [record,prediction] = predict_one(rows,row,parameters)
n = parameters.n_primary_secondary;
xMeasured = [rows.IdcL_A(row-1);rows.Isec_A(row-1)/n];
xActual = [rows.IdcL_A(row);rows.Isec_A(row)/n];
uBefore = bridge_input(rows,row-2,n);
uPrevious = bridge_input(rows,row-1,n);
uCurrent = bridge_input(rows,row,n);
stateBefore = [rows.primary_bridge_state(row-2); ...
    rows.secondary_bridge_state(row-2)];
statePrevious = [rows.primary_bridge_state(row-1); ...
    rows.secondary_bridge_state(row-1)];
stateCurrent = [rows.primary_bridge_state(row); ...
    rows.secondary_bridge_state(row)];
changedInto = any(stateBefore ~= statePrevious);
changedCurrent = any(statePrevious ~= stateCurrent);

pure = v003_dab_tbe_edge_reference(xMeasured,uPrevious,uCurrent, ...
    parameters,1.0e-6);
matrices = v003_dab_coupled_matrices(parameters,1.0e-6);
D = diag([1.0 -1.0]);
ABE = (matrices.M_H/1.0e-6+matrices.R_Ohm)\ ...
    (matrices.M_H/1.0e-6);
BBE = (matrices.M_H/1.0e-6+matrices.R_Ohm)\D;
xBackward = ABE*xMeasured+BBE*uCurrent;
prediction = v003_dab_tbe_companion_reference(xMeasured,uBefore, ...
    uPrevious,uCurrent,changedInto,changedCurrent,parameters,1.0e-6);

primaryTransition = transition_name(statePrevious(1),stateCurrent(1));
secondaryTransition = transition_name(statePrevious(2),stateCurrent(2));
if statePrevious(1) ~= stateCurrent(1) && ...
        statePrevious(2) ~= stateCurrent(2)
    scope = "simultaneous";
elseif statePrevious(1) ~= stateCurrent(1)
    scope = "primary_only";
elseif statePrevious(2) ~= stateCurrent(2)
    scope = "secondary_only";
else
    scope = "none";
end
scale = [1.0;n];
record = table(rows.fixture_id(row),rows.source_case(row), ...
    rows.module(row),rows.time_s(row),statePrevious(1),stateCurrent(1), ...
    statePrevious(2),stateCurrent(2),primaryTransition, ...
    secondaryTransition,scope,changedCurrent,xActual(1),n*xActual(2), ...
    pure.x_next(1),n*pure.x_next(2),xBackward(1),n*xBackward(2), ...
    prediction.x_next(1),n*prediction.x_next(2), ...
    abs((pure.x_next(1)-xActual(1))*scale(1)), ...
    abs((pure.x_next(2)-xActual(2))*scale(2)), ...
    abs((xBackward(1)-xActual(1))*scale(1)), ...
    abs((xBackward(2)-xActual(2))*scale(2)), ...
    abs((prediction.x_next(1)-xActual(1))*scale(1)), ...
    abs((prediction.x_next(2)-xActual(2))*scale(2)), ...
    'VariableNames',{'fixture_id','source_case','module','time_s', ...
    'primary_previous','primary_current','secondary_previous', ...
    'secondary_current','primary_transition','secondary_transition', ...
    'change_scope','topology_changed','actual_primary_A', ...
    'actual_secondary_A','tustin_primary_A','tustin_secondary_A', ...
    'backward_euler_primary_A','backward_euler_secondary_A', ...
    'companion_primary_A','companion_secondary_A', ...
    'tustin_primary_error_A','tustin_secondary_error_A', ...
    'backward_euler_primary_error_A', ...
    'backward_euler_secondary_error_A','companion_primary_error_A', ...
    'companion_secondary_error_A'});
end

function [record,valid] = predict_ten(rows,startRow,parameters)
valid = abs(rows.time_s(startRow+10)-rows.time_s(startRow)-10.0e-6) ...
    < 0.1e-9;
if ~valid
    record = table();
    return;
end
n = parameters.n_primary_secondary;
xObservable = [rows.IdcL_A(startRow);rows.Isec_A(startRow)/n];
uBefore = bridge_input(rows,startRow-1,n);
uPrevious = bridge_input(rows,startRow,n);
stateBefore = [rows.primary_bridge_state(startRow-1); ...
    rows.secondary_bridge_state(startRow-1)];
statePrevious = [rows.primary_bridge_state(startRow); ...
    rows.secondary_bridge_state(startRow)];
changedInto = any(stateBefore ~= statePrevious);
initial = v003_dab_tbe_companion_reference(xObservable,uBefore, ...
    uPrevious,uPrevious,changedInto,false,parameters,1.0e-6);
z = initial.companion_current;
changeCount = 0;
for row = (startRow+1):(startRow+10)
    uCurrent = bridge_input(rows,row,n);
    stateCurrent = [rows.primary_bridge_state(row); ...
        rows.secondary_bridge_state(row)];
    changed = any(statePrevious ~= stateCurrent);
    step = companion_from_state(z,uPrevious,uCurrent,changed,parameters);
    z = step.companion_next;
    xObservable = step.x_next;
    uPrevious = uCurrent;
    statePrevious = stateCurrent;
    changeCount = changeCount+double(changed);
end
xActual = [rows.IdcL_A(startRow+10);rows.Isec_A(startRow+10)/n];
record = table(rows.fixture_id(startRow),rows.source_case(startRow), ...
    rows.module(startRow),rows.time_s(startRow), ...
    rows.time_s(startRow+10),changeCount,xActual(1),n*xActual(2), ...
    xObservable(1),n*xObservable(2),abs(xObservable(1)-xActual(1)), ...
    n*abs(xObservable(2)-xActual(2)), ...
    'VariableNames',{'fixture_id','source_case','module','start_time_s', ...
    'end_time_s','topology_change_count','actual_primary_A', ...
    'actual_secondary_A','companion_primary_A','companion_secondary_A', ...
    'companion_primary_error_A','companion_secondary_error_A'});
end

function result = companion_from_state(z,uPrevious,uCurrent,changed,p)
matrices = v003_dab_coupled_matrices(p,1.0e-6);
D = diag([1.0 -1.0]);
AT = (matrices.M_H/1.0e-6+matrices.R_Ohm/2.0)\ ...
    (matrices.M_H/1.0e-6-matrices.R_Ohm/2.0);
BT = (matrices.M_H/1.0e-6+matrices.R_Ohm/2.0)\D/2.0;
ABE = (matrices.M_H/1.0e-6+matrices.R_Ohm)\ ...
    (matrices.M_H/1.0e-6);
BBE = (matrices.M_H/1.0e-6+matrices.R_Ohm)\D;
zNext = AT*z+BT*(uPrevious+uCurrent);
xBackward = ABE*z+BBE*uCurrent;
xNext = zNext;
if changed
    xNext = 0.5*(zNext+xBackward);
end
result = struct('x_next',xNext,'companion_next',zNext);
end

function value = bridge_input(rows,row,n)
value = [rows.Vpri_V(row)*rows.primary_bridge_state(row); ...
    n*rows.Vlv_V(row)*rows.secondary_bridge_state(row)];
end

function value = transition_name(previous,current)
value = string(sprintf('%+d_to_%+d',round(previous),round(current)));
end

function p = physical_parameters()
p = struct('time_step_s',1.0e-6, ...
    'n_primary_secondary',833.0/800.0,'L_external_H',2.5e-6, ...
    'L_primary_leakage_H',5.3e-6,'L_secondary_leakage_H',5.0e-6, ...
    'L_magnetizing_H',0.5e-3,'R_primary_winding_Ohm',5.0e-3, ...
    'R_secondary_winding_Ohm',4.8e-3,'switch_Ron_Ohm',1.0e-3);
end

function plot_errors(edges,path)
figure('Visible','off','Color','w','Position',[100 100 1050 520]);
tiledlayout(1,2,'TileSpacing','compact','Padding','compact');
nexttile;
event = (1:height(edges)).';
semilogy(event,max(edges.tustin_primary_error_A,1.0e-6),'o'); hold on;
semilogy(event,max(edges.backward_euler_primary_error_A,1.0e-6),'s');
semilogy(event,max(edges.companion_primary_error_A,1.0e-6),'d');
ylabel('primary 1 us error (A)'); xlabel('edge event'); grid on;
legend('pure Tustin','full BE','TBE companion','Location','best');
nexttile;
plot(edges.time_s,edges.tustin_primary_error_A,'.'); hold on;
plot(edges.time_s,edges.backward_euler_primary_error_A,'.');
plot(edges.time_s,edges.companion_primary_error_A,'.');
ylabel('primary 1 us error (A)'); xlabel('source time (s)'); grid on;
legend('pure Tustin','full BE','TBE companion','Location','best');
exportgraphics(gcf,path,'Resolution',160);
close(gcf);
end

function write_json(path,value)
fid = fopen(path,'w','n','UTF-8');
assert(fid >= 0,'V003:E7Audit:JsonOpen','Cannot write %s.',path);
cleanup = onCleanup(@() fclose(fid));
fwrite(fid,jsonencode(value,'PrettyPrint',true),'char');
clear cleanup
end

function value = relative_path(path,root)
value = strrep(path,[root filesep],'');
value = strrep(value,'\','/');
end
