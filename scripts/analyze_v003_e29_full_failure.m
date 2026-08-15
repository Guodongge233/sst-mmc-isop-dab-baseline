function evidence = analyze_v003_e29_full_failure(repoRoot,caseId)
%ANALYZE_V003_E29_FULL_FAILURE Diagnose the completed full-task failure.

if nargin < 1 || strlength(string(repoRoot)) == 0
    repoRoot = fileparts(fileparts(mfilename('fullpath')));
end
if nargin < 2 || strlength(string(caseId)) == 0
    caseId = 'E29_no_mvdc_repaired_no_preview_full_720uF';
end
caseId = char(string(caseId));
caseRoot = fullfile(repoRoot,'results','repaired_v003',caseId);
resultFile = fullfile(caseRoot,[caseId '.mat']);
assert(isfile(resultFile),'V003:E29Audit:MissingResult', ...
    'Missing completed result %s.',resultFile);

loaded = load(resultFile,'data','result','manifest');
data = loaded.data;
result = loaded.result;
outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'E29_full_failure_audit');
if ~isfolder(outDir)
    mkdir(outDir);
end

[dabModules,dabEvents,dabSignals] = analyze_dab(data);
[fbsmModules,fbsmEvents,fbsmSignals] = analyze_fbsm(data);
summary = build_summary(result,dabEvents,fbsmEvents);

writetable(summary,fullfile(outDir,'E29_failure_summary.csv'));
writetable(dabModules,fullfile(outDir,'E29_dab_module_summary.csv'));
writetable(fbsmModules,fullfile(outDir,'E29_AL_charge_summary.csv'));
write_figure(data,dabSignals,fbsmSignals,fullfile(outDir, ...
    'E29_full_failure_rootcause.png'));

audit = struct();
audit.schema = 'v003_e29_full_failure_audit_v1';
audit.case_id = caseId;
audit.controller_sha256 = loaded.manifest.controller_sha256;
audit.model_sha256 = loaded.manifest.model_sha256;
audit.no_additional_simulation = true;
audit.dedicated_mvdc_capacitor_present = false;
audit.dab_collapsed_module = dabEvents.collapsed_module;
audit.dab_first_current_violation_s = ...
    dabEvents.first_current_violation_s;
audit.dab_first_level4_s = dabEvents.first_level4_s;
audit.dab_vpri_min_V = dabEvents.vpri_min_V;
audit.dab_vpri_min_time_s = dabEvents.vpri_min_time_s;
audit.fbsm_min_V = fbsmEvents.min_V;
audit.fbsm_min_time_s = fbsmEvents.min_time_s;
audit.fbsm_min_arm = fbsmEvents.arm;
audit.fbsm_min_module = fbsmEvents.module;
audit.fbsm_total_energy_at_min_J = fbsmEvents.total_energy_at_min_J;
audit.AL17_integrated_charge_C = fbsmEvents.AL17_charge_C;
audit.AL17_transition_count = fbsmEvents.AL17_transition_count;
audit.AL_transition_count_median = fbsmEvents.transition_count_median;
audit.output_files = struct( ...
    'summary_csv','E29_failure_summary.csv', ...
    'dab_module_csv','E29_dab_module_summary.csv', ...
    'fbsm_charge_csv','E29_AL_charge_summary.csv', ...
    'figure_png','E29_full_failure_rootcause.png');
write_json(fullfile(outDir,'E29_full_failure_audit.json'),audit);

evidence = struct('summary',summary,'dab_modules',dabModules, ...
    'fbsm_modules',fbsmModules,'audit',audit,'output_directory',outDir);
disp(summary);
end

function [modules,events,signals] = analyze_dab(data)
trace = data.dabTrace;
names = trace.Properties.VariableNames;
time = trace.time_s;
vpri = trace{:,startsWith(names,'Vpri_')};
idc = trace{:,startsWith(names,'IdcL_')};
isec = trace{:,startsWith(names,'Isec_')};
phi = trace{:,startsWith(names,'phi_')};

[vpriMin,indexLinear] = min(vpri,[],'all','linear');
[indexTime,indexModule] = ind2sub(size(vpri),indexLinear);
phiQuantum = 2.0*pi*20.0e3*1.0e-6;
firstLevel4 = find(phi(:,indexModule) > 3.1*phiQuantum,1,'first');
firstViolation = find(data.dbg(:,271) > 1.0,1,'first');

module = (1:24)';
vpri_min_V = min(vpri,[],1)';
vpri_max_V = max(vpri,[],1)';
phi_abs_max_rad = max(abs(phi),[],1)';
idc_peak_A = max(abs(idc),[],1)';
isec_peak_A = max(abs(isec),[],1)';
modules = table(module,vpri_min_V,vpri_max_V,phi_abs_max_rad, ...
    idc_peak_A,isec_peak_A);

events = struct();
events.collapsed_module = indexModule;
events.vpri_min_V = vpriMin;
events.vpri_min_time_s = time(indexTime);
events.first_level4_s = value_or_nan(time,firstLevel4);
events.first_current_violation_s = ...
    value_or_nan(data.t,firstViolation);
events.first_current_violation_A = ...
    value_or_nan(data.dbg(:,271),firstViolation);

signals = struct('time',time,'vpri',vpri,'phi',phi,'idc',idc, ...
    'collapsedModule',indexModule);
end

function [modules,events,signals] = analyze_fbsm(data)
[minimum,indexLinear] = min(data.vcap,[],'all','linear');
[indexTime,indexCell] = ind2sub(size(data.vcap),indexLinear);
arm = ceil(indexCell/22);
module = indexCell-(arm-1)*22;
minTime = data.tVcap(indexTime);

% Reconstruct the executed AL insertion state from PWMAL4. For s in {0,1},
% fbsm_gates emits PWM4=s, so DBG(149) is the packed physical state.
t = data.tVcap;
use = t >= 0.220 & t <= minTime;
t = t(use);
voltage = data.vcap(use,23:44);
[tDbg,indexDbg] = unique(data.t,'last');
packed = interp1(tDbg,data.dbg(indexDbg,149),t,'previous','extrap');
state = false(numel(t),22);
for cellIndex = 1:22
    state(:,cellIndex) = bitget(uint32(max(round(packed),0)), ...
        cellIndex) > 0;
end
[tArm,indexArm] = unique(data.tArm,'last');
armCurrent = interp1(tArm,data.arm(indexArm,2),t,'linear','extrap');
dt = diff(t);
currentMean = 0.5*(armCurrent(1:end-1)+armCurrent(2:end));
charge = sum((dt.*currentMean).*double(state(1:end-1,:)),1);
duty = sum(dt.*double(state(1:end-1,:)),1)/(t(end)-t(1));
transitions = sum(abs(diff(double(state))),1);
voltageChange = voltage(end,:)-voltage(1,:);
chargeVoltageChange = charge/1.8e-3;

module_index = (1:22)';
V_start_V = voltage(1,:)';
V_end_V = voltage(end,:)';
V_min_V = min(voltage,[],1)';
delta_V = voltageChange';
charge_predicted_delta_V = chargeVoltageChange';
integrated_charge_C = charge';
insertion_duty = duty';
transition_count = transitions';
modules = table(module_index,V_start_V,V_end_V,V_min_V,delta_V, ...
    charge_predicted_delta_V,integrated_charge_C,insertion_duty, ...
    transition_count);

dbgAtMin = interp1(data.t,data.dbg,minTime,'linear');
events = struct();
events.min_V = minimum;
events.min_time_s = minTime;
events.cell = indexCell;
events.arm = arm;
events.module = module;
events.total_energy_at_min_J = dbgAtMin(221);
events.AL17_charge_C = charge(17);
events.AL17_transition_count = transitions(17);
events.transition_count_median = median(transitions);

signals = struct('time',t,'voltage',voltage,'targetModule',17);
end

function summary = build_summary(result,dab,fbsm)
metric = [ ...
    "runtime";"LVdc minimum";"LVdc maximum";"LVdc peak-to-peak"; ...
    "raw six-arm peak";"DAB first current violation"; ...
    "DAB first module level >= 4";"Vpri minimum"; ...
    "Vpri collapsed module";"FBSM minimum"; ...
    "FBSM total energy at minimum";"AL17 integrated insertion charge"; ...
    "AL17 transition count";"AL median transition count"];
value = [result.elapsed_s;result.task_vlv_min_V;result.task_vlv_max_V; ...
    result.task_vlv_pp_V;result.arm_current_raw_peak_A; ...
    dab.first_current_violation_s;dab.first_level4_s;dab.vpri_min_V; ...
    dab.collapsed_module;fbsm.min_V;fbsm.total_energy_at_min_J; ...
    fbsm.AL17_charge_C;fbsm.AL17_transition_count; ...
    fbsm.transition_count_median];
unit = ["s";"V";"V";"V";"A";"s";"s";"V";"index";"V"; ...
    "J";"C";"count";"count"];
summary = table(metric,value,unit);
end

function write_figure(data,dab,fbsm,fileName)
figureHandle = figure('Color','w','Position',[80 60 1260 780]);
tiledlayout(2,2,'TileSpacing','compact','Padding','compact');

nexttile;
plot(data.t,data.dbg(:,236)/1.0e6,'k--','LineWidth',1.0); hold on;
plot(data.t,data.dbg(:,88)/1.0e6,'Color',[0.10 0.45 0.75], ...
    'LineWidth',1.0);
plot(data.t,data.dbg(:,233)/1.0e6,'Color',[0.80 0.25 0.15], ...
    'LineWidth',1.0);
xlabel('Time (s)'); ylabel('Power (MW)'); grid on;
title('Physical power path');
legend({'Load','Grid true','DAB primary'},'Location','best');

nexttile;
plot(dab.time,min(dab.vpri,[],2),'Color',[0.75 0.20 0.15]); hold on;
plot(dab.time,mean(dab.vpri,2),'Color',[0.15 0.15 0.15]);
plot(dab.time,max(dab.vpri,[],2),'Color',[0.15 0.50 0.75]);
plot(dab.time,dab.vpri(:,dab.collapsedModule),'k','LineWidth',1.2);
yline(0.70*(20000/24),'r--');
xlabel('Time (s)'); ylabel('Vpri (V)'); grid on;
title(sprintf('C1/Vpri collapse in module %d',dab.collapsedModule));
legend({'Minimum','Mean','Maximum','Collapsed module','0.7 pu'}, ...
    'Location','best');

nexttile;
yyaxis left;
plot(dab.time,dab.phi(:,dab.collapsedModule),'Color',[0.20 0.45 0.75], ...
    'LineWidth',1.1);
ylabel('Phase shift (rad)');
yyaxis right;
plot(dab.time,abs(dab.idc(:,dab.collapsedModule)), ...
    'Color',[0.80 0.25 0.15]);
yline(285.0,'r--'); ylabel('|IdcL| (A)');
xlabel('Time (s)'); grid on;
title('Runaway phase action and module current');

nexttile;
plot(fbsm.time,min(fbsm.voltage,[],2),'Color',[0.75 0.20 0.15]); hold on;
plot(fbsm.time,mean(fbsm.voltage,2),'Color',[0.15 0.15 0.15]);
plot(fbsm.time,max(fbsm.voltage,[],2),'Color',[0.15 0.50 0.75]);
plot(fbsm.time,fbsm.voltage(:,fbsm.targetModule),'k','LineWidth',1.2);
yline(0.90*1097.0,'r--');
xlabel('Time (s)'); ylabel('AL capacitor voltage (V)'); grid on;
title('AL arm module 17 charge-allocation failure');
legend({'Minimum','Mean','Maximum','Module 17','0.9 pu'}, ...
    'Location','best');

exportgraphics(figureHandle,fileName,'Resolution',180);
close(figureHandle);
end

function value = value_or_nan(vector,index)
if isempty(index)
    value = NaN;
else
    value = vector(index);
end
end

function write_json(fileName,value)
fid = fopen(fileName,'wt');
assert(fid >= 0,'V003:E29Audit:Write','Cannot write %s.',fileName);
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
end
