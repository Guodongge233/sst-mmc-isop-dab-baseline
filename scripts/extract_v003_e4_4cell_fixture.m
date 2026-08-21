function fixture = extract_v003_e4_4cell_fixture()
%EXTRACT_V003_E4_4CELL_FIXTURE Save compact checkpoint-backed bench data.
% This function reads the existing E4 checkpoint and never calls sim().

repoRoot = fileparts(fileparts(mfilename('fullpath')));
selection = select_v003_e45_4cell_subset();
sourceModules = reshape(selection.source_module_indices,1,[]);
caseId = 'E4_ac2_eps_allocator_0p52s_520uF_fixed_forecast';
caseDir = fullfile(repoRoot,'results','repaired_v003',caseId);
checkpoint = fullfile(caseDir,[caseId '_raw_checkpoint.mat']);
loaded = load(checkpoint,'out');
out = loaded.out;

[t,Vpri] = ts_matrix(out.log_Vpri);
[~,Vlv] = ts_matrix(out.log_Vlv);
[~,IdcL] = ts_matrix(out.log_IdcL);
[~,Isec] = ts_matrix(out.log_IdcSec);
[~,Imag] = ts_matrix(out.log_ImagDab);
[tDbg,dbgRaw] = ts_matrix(out.log_DBG);
[dbgSample,keep] = unique(round(tDbg/1.0e-6),'last');
dbgFinal = dbgRaw(keep,:);
[matched,dbgRow] = ismember(round(t/1.0e-6),dbgSample);
assert(all(matched),'V003:E4Fixture:Timebase', ...
    'Every plant sample must have a final controller evaluation.');
dbg = dbgFinal(dbgRow,:);

outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'E4_dynamic_rootcause_offline');
if ~exist(outDir,'dir')
    mkdir(outDir);
end
% This sample precedes the first recorded E4 substitution at 0.313550 s.
% E4 and S6 have identical saved DAB plant signals here.
fixture = snapshot_at(0.300000,t,Vpri,Vlv,IdcL,Isec,Imag,dbg, ...
    sourceModules,caseId,checkpoint,repoRoot, ...
    'v003_e4_4cell_common_fixture_v2');
focusFixture = snapshot_at(0.455950,t,Vpri,Vlv,IdcL,Isec,Imag,dbg, ...
    sourceModules,caseId,checkpoint,repoRoot, ...
    'v003_e4_4cell_failure_fixture_v2');
benchFixture = snapshot_from_raw(repoRoot, ...
    'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast', ...
    0.300000,sourceModules,'v003_e45_4cell_bench_fixture_v1');

writetable(struct2table(fixture.module_table), ...
    fullfile(outDir,'E4_4cell_common_fixture.csv'));
write_json(fullfile(outDir,'E4_4cell_common_fixture.json'),fixture);
writetable(struct2table(focusFixture.module_table), ...
    fullfile(outDir,'E4_4cell_failure_fixture.csv'));
write_json(fullfile(outDir,'E4_4cell_failure_fixture.json'),focusFixture);
writetable(struct2table(benchFixture.module_table), ...
    fullfile(outDir,'E45_4cell_bench_fixture.csv'));
write_json(fullfile(outDir,'E45_4cell_bench_fixture.json'),benchFixture);

write_virtual_replay(repoRoot,outDir,caseId,sourceModules);
write_virtual_replay(repoRoot,outDir, ...
    'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast',sourceModules);

% The ideal source represents the omitted MMC environment. A causal
% one-DAB-cycle average removes ripple that the retained switches generate.
environmentTime = (fixture.source_time_s:50.0e-6:0.520000).';
selectedMvdc = sum(Vpri(:,sourceModules),2);
selectedMvdcCycleMean = movmean(selectedMvdc,[49 0],1,'Endpoints','shrink');
mvdc = interp1(t,selectedMvdcCycleMean,environmentTime,'linear');
vlv = interp1(t,Vlv,environmentTime,'linear');
pload = interp1(t,dbg(:,32),environmentTime,'previous')*4.0/24.0;
environment = table(environmentTime-fixture.source_time_s,mvdc,vlv, ...
    pload,'VariableNames',{'time_local_s','MVDC_selected_cycle_mean_V', ...
    'Vlv_recorded_V','Pload_scaled_recorded_W'});
writetable(environment,fullfile(outDir, ...
    'E4_4cell_environment_0p300_0p520.csv'));

disp(struct2table(fixture.module_table));
fprintf(['Common fixture %.6f s: Vlv %.6f V, scaled load %.3f kW; ' ...
    'focus fixture %.6f s; bench fixture %.6f s.\n'], ...
    fixture.source_time_s,fixture.Vlv_V,fixture.scaled_Pload_W/1.0e3, ...
    focusFixture.source_time_s,benchFixture.source_time_s);
end

function fixture = snapshot_from_raw(repoRoot,caseId,fixtureTime, ...
    sourceModules,schema)
checkpoint = fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '_raw_checkpoint.mat']);
loaded = load(checkpoint,'out');
out = loaded.out;
[t,Vpri] = ts_matrix(out.log_Vpri);
[~,Vlv] = ts_matrix(out.log_Vlv);
[~,IdcL] = ts_matrix(out.log_IdcL);
[~,Isec] = ts_matrix(out.log_IdcSec);
[~,Imag] = ts_matrix(out.log_ImagDab);
[tDbg,dbgRaw] = ts_matrix(out.log_DBG);
[dbgSample,keep] = unique(round(tDbg/1.0e-6),'last');
dbgFinal = dbgRaw(keep,:);
[matched,dbgRow] = ismember(round(t/1.0e-6),dbgSample);
assert(all(matched),'V003:E4Fixture:BenchTimebase', ...
    'Every bench plant sample must have a controller evaluation.');
fixture = snapshot_at(fixtureTime,t,Vpri,Vlv,IdcL,Isec,Imag, ...
    dbgFinal(dbgRow,:),sourceModules,caseId,checkpoint,repoRoot,schema);
end

function fixture = snapshot_at(fixtureTime,t,Vpri,Vlv,IdcL,Isec,Imag, ...
    dbg,sourceModules,caseId,checkpoint,repoRoot,schema)
[timeError,row] = min(abs(t-fixtureTime));
assert(timeError <= 0.51e-6,'V003:E4Fixture:Sample', ...
    'The requested E4 fixture sample is unavailable.');
phiQuantum = 2.0*pi*20.0e3*1.0e-6;
module = sourceModules(:);
bench_module = (1:4).';
Vpri_V = Vpri(row,module).';
IdcL_A = IdcL(row,module).';
Isec_A = Isec(row,module).';
Imag_A = Imag(row,module).';
phi_active_level = round(dbg(row,112+module).'/phiQuantum);
if size(dbg,2) >= 280
    delta_active_level = round(dbg(row,256+module).');
else
    delta_active_level = zeros(4,1);
end
source_carrier_offset_sample = round((module-1)*50/24);
bench_carrier_offset_sample = round((bench_module-1)*50/4);
tableOut = table(bench_module,module,Vpri_V,IdcL_A,Isec_A,Imag_A, ...
    phi_active_level,delta_active_level,source_carrier_offset_sample, ...
    bench_carrier_offset_sample);

fixture = struct();
fixture.schema = schema;
fixture.source_case = caseId;
fixture.source_checkpoint = strrep(checkpoint,[repoRoot filesep],'');
fixture.source_time_s = t(row);
fixture.Vlv_V = Vlv(row);
fixture.Pload_W = dbg(row,32);
fixture.scaled_Pload_W = dbg(row,32)*4.0/24.0;
fixture.control_time_s = dbg(row,137);
fixture.Pmodel_scaled_W = dbg(row,40)*4.0/24.0;
fixture.Pprimary_filter_scaled_W = dbg(row,45)*4.0/24.0;
fixture.Psecondary_filter_scaled_W = dbg(row,48)*4.0/24.0;
fixture.full_phi_active_level = round(dbg(row,113:136)/phiQuantum);
if size(dbg,2) >= 280
    fixture.full_delta_active_level = round(dbg(row,257:280));
else
    fixture.full_delta_active_level = zeros(1,24);
end
fixture.module_table = table2struct(tableOut);
fixture.note = ['Source-module identity and time are test-fixture ' ...
    'provenance only; no production controller receives either value.'];
end

function write_virtual_replay(repoRoot,outDir,caseId,sourceModules)
caseFile = fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '.mat']);
loaded = load(caseFile,'data');
dab = loaded.data.dabTrace;
sourceTime = dab.time_s;
replayTime = (0.300000:50.0e-6:0.520000).';
matrix = zeros(numel(replayTime),5*24);
names = cell(1,5*24);
signalNames = {'Vpri','IdcL','Isec','IpriDc','IsecDc'};
columnOffset = [3 4 5 10 11];
for signal = 1:5
    for module = 1:24
        sourceColumn = columnOffset(signal)+12*(module-1);
        outputColumn = (signal-1)*24+module;
        matrix(:,outputColumn) = interp1(sourceTime, ...
            dab{:,sourceColumn},replayTime,'linear');
        names{outputColumn} = sprintf('%s_%02d', ...
            signalNames{signal},module);
    end
end
replay = array2table(matrix,'VariableNames',names);
replay = addvars(replay,replayTime-0.300000,'Before',1, ...
    'NewVariableNames','time_local_s');
replay.MVDC_selected_V = sum(matrix(:,sourceModules),2);
replay.Vlv_V = interp1(sourceTime,dab.Vlv_V,replayTime,'linear');
replay.Pload_scaled_W = interp1(loaded.data.t,loaded.data.dbg(:,32), ...
    replayTime,'previous')*4.0/24.0;
file = fullfile(outDir,[caseId '_4cell_virtual_replay.csv']);
writetable(replay,file);

rawFile = fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '_raw_checkpoint.mat']);
assert(isfile(rawFile),'V003:E4Fixture:RawCheckpoint', ...
    'Missing raw checkpoint for %s.',caseId);
rawLoaded = load(rawFile,'out');
rawOut = rawLoaded.out;
[rawTimeAll,rawDbgAll] = ts_matrix(rawOut.log_DBG);
[~,finalRow] = unique(round(rawTimeAll/1.0e-6),'last');
rawTime = rawTimeAll(finalRow);
rawDbgData = rawDbgAll(finalRow,:);
controlTime = rawDbgData(:,137);
reconstructMask = rawTime >= 0.300000-0.25e-6 & ...
    rawTime <= 0.500050+0.25e-6 & ...
    controlTime >= 0.300000-0.25e-6 & ...
    controlTime <= 0.500000+0.25e-6;
rawTime = rawTime(reconstructMask);
rawDbgData = rawDbgData(reconstructMask,:);
controlTime = controlTime(reconstructMask);
phiActive = rawDbgData(:,112+sourceModules);
if size(rawDbgData,2) >= 256+max(sourceModules)
    deltaActive = rawDbgData(:,256+sourceModules);
else
    deltaActive = zeros(size(phiActive));
end
carrierOffsets = round((sourceModules-1)*50.0/24.0);
[futurePhi,futureDelta,stepsToBoundary] = ...
    reconstruct_v003_future_latch_commands(rawTime,controlTime, ...
    phiActive,deltaActive,carrierOffsets);
controlSample = round(controlTime/1.0e-6);
decision = [true;diff(controlSample) ~= 0];
mask = decision & controlTime >= 0.300000-0.25e-6 & ...
    controlTime <= 0.500000+0.25e-6;
commandTime = controlTime(mask);
command = zeros(sum(mask),24);
command(:,1:4) = futurePhi(mask,:);
command(:,5:8) = futureDelta(mask,:);
for benchModule = 1:4
    module = sourceModules(benchModule);
    command(:,8+benchModule) = interp1(sourceTime, ...
        dab{:,14+12*(module-1)},commandTime,'previous');
end
if size(rawDbgData,2) >= 282
    command(:,13) = rawDbgData(mask,281);
    command(:,14) = rawDbgData(mask,282);
end
command(:,15) = rawDbgData(mask,32);
[rawVlvTime,rawVlvData] = ts_matrix(rawOut.log_Vlv);
command(:,16) = interp1(rawVlvTime,rawVlvData(:,1), ...
    commandTime,'linear');
% S6 has no EPS layer, so its recovered future waveform is exactly the
% future outer SPS plan consumed by E5. E4 columns 17:20 are provenance only.
command(:,17:20) = futurePhi(mask,:);
command(:,21:24) = stepsToBoundary(mask,:);
names = {'phi_next_01_rad','phi_next_02_rad', ...
    'phi_next_03_rad','phi_next_04_rad', ...
    'delta_next_01_level','delta_next_02_level', ...
    'delta_next_03_level','delta_next_04_level', ...
    'Pmodel_01_W','Pmodel_02_W','Pmodel_03_W','Pmodel_04_W', ...
    'substitution_count','unresolved_count','Pload_full_W','Vlv_V', ...
    'phi_sps_plan_next_01_rad','phi_sps_plan_next_02_rad', ...
    'phi_sps_plan_next_03_rad','phi_sps_plan_next_04_rad', ...
    'steps_to_boundary_01','steps_to_boundary_02', ...
    'steps_to_boundary_03','steps_to_boundary_04'};
commandReplay = array2table(command,'VariableNames',names);
commandReplay = addvars(commandReplay,commandTime-0.300000,'Before',1, ...
    'NewVariableNames','time_local_s');
writetable(commandReplay,fullfile(outDir, ...
    [caseId '_4cell_command_replay.csv']));

[rawIsecDcTime,rawIsecDcData] = ts_matrix(rawOut.log_IsecDcDab);
environmentMask = rawIsecDcTime >= 0.300000 & ...
    rawIsecDcTime <= 0.520000;
environmentTime = rawIsecDcTime(environmentMask);
aggregateOutputCurrentTarget = ...
    sum(rawIsecDcData(environmentMask,:),2)*4.0/24.0;
selectedOutputCurrent = ...
    sum(rawIsecDcData(environmentMask,sourceModules),2);
environmentInjectionCurrent = ...
    aggregateOutputCurrentTarget-selectedOutputCurrent;
environmentCurrentReplay = table(environmentTime-0.300000, ...
    aggregateOutputCurrentTarget,selectedOutputCurrent, ...
    environmentInjectionCurrent,'VariableNames', ...
    {'time_local_s','aggregate_output_current_target_A', ...
    'selected_output_current_A','environment_injection_current_A'});
writetable(environmentCurrentReplay,fullfile(outDir, ...
    [caseId '_4cell_environment_current_replay.csv']));
end

function [t,data] = ts_matrix(signal)
t = signal.Time(:);
data = signal.Data;
if ndims(data) == 3 && size(data,3) == numel(t)
    data = squeeze(data(:,1,:)).';
elseif isvector(data)
    data = data(:);
else
    data = reshape(data,numel(t),[]);
end
end

function write_json(path,value)
textValue = jsonencode(value,'PrettyPrint',true);
fid = fopen(path,'w');
assert(fid >= 0,'V003:E4Fixture:JsonOpen','Cannot write %s.',path);
cleanup = onCleanup(@() fclose(fid));
fwrite(fid,textValue,'char');
clear cleanup
end
