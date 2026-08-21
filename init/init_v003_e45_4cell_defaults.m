function values = init_v003_e45_4cell_defaults(mode)
%INIT_V003_E45_4CELL_DEFAULTS Full-scale physics and scaled task profile.

if nargin < 1
    mode = 0.0;
end
plant = v003_e45_4cell_switched_plant();
values = struct();
values.L1 = 2.5e-6;
values.TPn = 140e3;
values.Tf = plant.fs_Hz;
values.TV1 = 833.0;
values.TR1 = 5.0e-3;
values.TL1 = 5.3e-6;
values.TV2 = 800.0;
values.TR2 = 4.8e-3;
values.TL2 = 5.0e-6;
values.TMR = 1.0e9;
values.TML = 0.5e-3;
values.C1 = plant.C1_F;
values.V1 = plant.initial_Vlv_V;
values.C2 = plant.C2_F;
values.V2 = plant.Vpri_nom_V;

% Replay the production task profile from the common 0.300 s DAB state.
scale = plant.N/24.0;
values.V001_TimeOffset = plant.source_time_s;
values.V003_ActualProfileEnable = 1.0;
values.V003_ActualBreakCount = 4.0;
values.V003_ActualBreakTime = [0.21 0.30 0.38 0.68];
values.V003_ActualBreakRamp = [0.01 0.01 0.10 0.04];
values.V003_ActualBreakPower = scale*[0.30e6 1.20e6 2.40e6 1.60e6];
values.V003_ActualP0 = 0.0;
values.V003_ActualP1 = 0.0;
values.V003_ActualStart = 1.0;
values.V003_ActualRamp = 0.1;
values.V003_ActualStepTime = 1.0e9;
values.V003_ActualStepWidth = 0.0;
values.V003_ActualStepPower = 0.0;
values.V003_ActualPmax = plant.P_rated_W;

values.E45TB_Mode = double(mode);
values.E45TB_ModeSwitchTime_s = -1.0;
values.E45TB_Cpri_F = plant.C1_F;
values.E45TB_ClvPerModule_F = plant.C2_F;
values.E45TB_TimeOffset_s = plant.source_time_s;
values.E45TB_LvInitial_V = plant.initial_Vlv_V;
values.E45TB_LoadInitial_W = plant.initial_Pload_W;
values.E45TB_LoadInitial_A = ...
    plant.initial_Pload_W/max(plant.initial_Vlv_V,10.0);
values.E45TB_InitialPhiLevel = plant.initial_phi_level;
values.E45TB_InitialDeltaLevel = plant.initial_delta_level;
values.E45TB_CarrierOffsetSamples = plant.carrier_offset_samples;
values.E45TB_InitialPprimaryFilter_W = plant.initial_Pprimary_filter_W;
values.E45TB_InitialPsecondaryFilter_W = plant.initial_Psecondary_filter_W;
values.E45TB_InitialControllerState = [plant.initial_phi_level_24 ...
    plant.initial_delta_level_24 plant.initial_Pprimary_filter_W ...
    plant.initial_Psecondary_filter_W plant.source_time_s ...
    plant.warmupTime_s plant.initial_phi_level ...
    plant.initial_delta_level plant.carrier_offset_samples ...
    plant.source_module_indices];
replayFile = plant.virtualReplayS6File;
if round(mode) == 1
    commandFile = plant.commandReplayE4File;
else
    commandFile = plant.commandReplayS6File;
end
sourceOffset = plant.source_time_s-0.300000;
replay = readtable(replayFile);
virtualMatrix = [replay{:,2:(1+5*24)} replay.Vlv_V];
values.E45TB_VirtualReplay = shifted_replay_timeseries( ...
    replay.time_local_s,virtualMatrix,sourceOffset, ...
    plant.replayDuration_s,plant.warmupTime_s);
values.E45TB_LvTargetReplay = shifted_replay_timeseries( ...
    replay.time_local_s,replay.Vlv_V,sourceOffset, ...
    plant.replayDuration_s,plant.warmupTime_s);
selectedVpriColumns = 1+plant.source_module_indices;
selectedMvdc = sum(replay{:,selectedVpriColumns},2);
selectedMvdc = movmean(selectedMvdc,[1 0],1,'Endpoints','shrink');
values.E45TB_MVDC_SOURCE = shifted_replay_timeseries( ...
    replay.time_local_s,selectedMvdc,sourceOffset, ...
    plant.replayDuration_s,plant.warmupTime_s);
command = readtable(commandFile);
values.E45TB_CommandReplay = shifted_command_timeseries( ...
    command.time_local_s,command{:,2:end},sourceOffset, ...
    plant.replayDuration_s,plant.warmupTime_s,plant.source_time_s, ...
    plant.carrier_offset_samples);
loadPower = command.Pload_full_W*plant.N/24.0;
values.E45TB_LoadPowerReplay_W = shifted_replay_timeseries( ...
    command.time_local_s,loadPower,sourceOffset, ...
    plant.replayDuration_s,plant.warmupTime_s);

names = fieldnames(values);
for index = 1:numel(names)
    assignin('base',names{index},values.(names{index}));
end

function output = shifted_replay_timeseries( ...
    time,data,offset,duration,warmupTime)
time = time(:);
if isvector(data)
    data = data(:);
end
keep = time >= offset-1.0e-12 & time <= offset+duration+1.0e-12;
assert(any(keep),'V003:E45Bench:ReplayWindow', ...
    'The requested reduced-bench replay window is unavailable.');
replayTime = max(time(keep)-offset,0.0);
replayData = data(keep,:);
later = replayTime > 1.0e-12;
outputTime = [0.0;warmupTime;warmupTime+replayTime(later)];
outputData = [replayData(1,:);replayData(1,:);replayData(later,:)];
output = timeseries(outputData,outputTime);
end

function output = shifted_command_timeseries( ...
    time,data,offset,duration,warmupTime,sourceTime,carrierOffsets)
output = shifted_replay_timeseries(time,data,offset,duration,warmupTime);
aligned = output.Data;
controllerTime = sourceTime-warmupTime+output.Time;
for module = 1:4
    columns = [module 4+module 8+module];
    held = aligned(1,columns);
    for row = 1:size(aligned,1)
        sample = floor(controllerTime(row)/1.0e-6+0.25);
        atBoundary = mod(sample+round(carrierOffsets(module)),50) == 0;
        if atBoundary
            held = aligned(row,columns);
        end
        aligned(row,columns) = held;
    end
    changed = find(any(abs(diff(aligned(:,columns),1,1)) > 1.0e-12,2))+1;
    for index = 1:numel(changed)
        row = changed(index);
        if row > 1
            aligned(row-1,columns) = aligned(row,columns);
        end
    end
end
output = timeseries(aligned,output.Time);
end

end
