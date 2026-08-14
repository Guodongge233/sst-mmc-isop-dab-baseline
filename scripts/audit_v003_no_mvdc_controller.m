function result = audit_v003_no_mvdc_controller(makeFigure)
%AUDIT_V003_NO_MVDC_CONTROLLER Static no-MVDC path and physics audit.

if nargin < 1
    makeFigure = true;
end
repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
plant = v003_repaired_plant();
defaults = init_v003_repaired_defaults();

activeFiles = { ...
    plant.controllerFile; ...
    fullfile(repoRoot,'controllers','v003_no_mvdc_task_energy_manager_core.m'); ...
    fullfile(repoRoot,'controllers','v003_mmc_energy_candidate_core.m'); ...
    fullfile(repoRoot,'controllers', ...
        'v003_joint_circulating_voltage_candidate_core.m'); ...
    plant.initializerFile; ...
    fullfile(repoRoot,'configs','v003_repaired_plant.m'); ...
    fullfile(repoRoot,'scripts','run_v003_repaired_case.m')};
forbidden = {'FF_MvdcBufferCap','Cmvdc','wMvdc','dEMvdc', ...
    'VdcRefTask','pGridVdcCtrl'};
sourceHits = zeros(numel(activeFiles),numel(forbidden));
for fileIndex = 1:numel(activeFiles)
    source = fileread(activeFiles{fileIndex});
    for tokenIndex = 1:numel(forbidden)
        sourceHits(fileIndex,tokenIndex) = numel( ...
            regexp(source,['\<' forbidden{tokenIndex} '\>'],'match'));
    end
end
assert(~isfield(plant,'Cmvdc_F'), ...
    'V003:NoMvdcAudit:PlantField','Plant still exposes Cmvdc_F.');
assert(~isfield(defaults,'FF_MvdcBufferCap'), ...
    'V003:NoMvdcAudit:DefaultField', ...
    'Controller defaults still expose FF_MvdcBufferCap.');
assert(all(sourceHits == 0,'all'), ...
    'V003:NoMvdcAudit:ActiveToken', ...
    'A retired dedicated-MVDC token remains in an active source file.');

modelWasLoaded = bdIsLoaded(plant.modelName);
load_system(plant.modelFile);
cleanup = onCleanup(@() close_if_needed(plant.modelName,modelWasLoaded));
sst = [plant.modelName '/Solid-state Transformer'];
buffer = find_system(sst,'SearchDepth',1,'LookUnderMasks','all', ...
    'FollowLinks','on','Name','MVDC_Buffer_Capacitor');
assert(isempty(buffer),'V003:NoMvdcAudit:PhysicalBuffer', ...
    'The dedicated MVDC capacitor block still exists.');

mask = Simulink.Mask.get(sst);
c1Parameter = mask.getParameter('C1');
c2Parameter = mask.getParameter('C2');
assert(strcmp(c1Parameter.Prompt,'DAB primary capacitor C1 per module'), ...
    'V003:NoMvdcAudit:C1Prompt','C1 prompt is ambiguous.');
assert(strcmp(c2Parameter.Prompt,'Parallel LVdc capacitor C2 per module'), ...
    'V003:NoMvdcAudit:C2Prompt','C2 prompt is ambiguous.');
c0 = str2double(get_param(sst,'C0'));
c1 = str2double(get_param(sst,'C1'));
c2 = str2double(get_param(sst,'C2'));
lu = str2double(get_param(sst,'Lu'));
lw = str2double(get_param(sst,'Lw'));
lo = str2double(get_param(sst,'Lo'));

primaryCap = [sst '/DAB1/DAB1/Series RLC Branch2'];
lvCap = [sst '/DAB1/DAB1/Series RLC Branch1'];
assert(strcmp(get_param(primaryCap,'Capacitance'),'C1'), ...
    'V003:NoMvdcAudit:C1Connection','C1 is not the DAB primary capacitor.');
assert(strcmp(get_param(lvCap,'Capacitance'),'C2'), ...
    'V003:NoMvdcAudit:C2Connection','C2 is not the LVdc capacitor.');

mutualBlocks = find_system(sst,'SearchDepth',1,'LookUnderMasks','all', ...
    'FollowLinks','on','MaskType','Mutual Inductance');
assert(numel(mutualBlocks) == 3,'V003:NoMvdcAudit:MutualCount', ...
    'Expected three coupled arm reactors.');
mutual = zeros(numel(mutualBlocks),1);
for k = 1:numel(mutualBlocks)
    values = numeric_tokens(get_param(mutualBlocks{k},'MutualImpedance'));
    mutual(k) = values(end);
end
m = mean(mutual);
seriesBlocks = find_system(sst,'SearchDepth',1,'LookUnderMasks','all', ...
    'FollowLinks','on','MaskType','Series RLC Branch');
seriesR = zeros(0,1);
for k = 1:numel(seriesBlocks)
    if strcmp(get_param(seriesBlocks{k},'BranchType'),'L') && ...
            strcmp(get_param(seriesBlocks{k},'Inductance'),'Lo')
        seriesR(end+1,1) = str2double(get_param( ...
            seriesBlocks{k},'Resistance')); %#ok<AGROW>
    end
end
assert(numel(seriesR) == 3,'V003:NoMvdcAudit:SeriesCount', ...
    'Expected three AC series inductors.');

rt = sfroot;
chart = find(rt,'-isa','Stateflow.EMChart','Path', ...
    [plant.modelName '/MPC_PR_SPS_Controller']);
assert(numel(chart) == 1,'V003:NoMvdcAudit:ChartCount', ...
    'Expected one production controller chart.');
sourceBodyHash = sha256_text(chart_body(fileread(plant.controllerFile)));
chartBodyHash = sha256_text(chart_body(chart.Script));
assert(strcmp(sourceBodyHash,chartBodyHash), ...
    'V003:NoMvdcAudit:ChartHash', ...
    'Embedded controller body differs from the production source file.');
retiredChartParameters = 0;
for k = 1:numel(forbidden)
    data = find(chart,'-isa','Stateflow.Data','Name',forbidden{k});
    retiredChartParameters = retiredChartParameters+numel(data);
end
assert(retiredChartParameters == 0,'V003:NoMvdcAudit:ChartParameter', ...
    'A retired dedicated-MVDC parameter remains in Stateflow.');

lCircVoltage = lu-m;
lCircCommon = 2.0*lCircVoltage;
lAcDifferential = 0.5*(0.5*(lu+lw)+m);
lAcEquivalent = lo+lAcDifferential;
rAcEquivalent = mean(seriesR);
assert(abs(lAcEquivalent-plant.Lac_equivalent_H) <= 1.0e-12, ...
    'V003:NoMvdcAudit:LacMismatch', ...
    'Controller AC inductance differs from the model-derived value.');
assert(abs(rAcEquivalent-plant.Rac_series_Ohm) <= 1.0e-12, ...
    'V003:NoMvdcAudit:RacMismatch', ...
    'Controller AC resistance differs from the physical branch value.');

sourceCase = 'E4_current_guard_original_energy_bw_0p52s';
sourceFile = fullfile(repoRoot,'results','repaired_v003',sourceCase, ...
    [sourceCase '.mat']);
assert(exist(sourceFile,'file') == 2,'V003:NoMvdcAudit:E4Missing', ...
    'Historical E4 result is required for the counterfactual audit.');
saved = load(sourceFile,'data','result','manifest');
formalMetrics = readtable(fullfile(fileparts(sourceFile), ...
    [sourceCase '_metrics.csv']));
formalManifest = jsondecode(fileread(fullfile(fileparts(sourceFile), ...
    [sourceCase '_manifest.json'])));
t = saved.data.t;
dbg = saved.data.dbg;
use = t >= 0.220;
armReferenceSums = [dbg(:,103)+dbg(:,104), ...
    dbg(:,105)+dbg(:,106),dbg(:,107)+dbg(:,108)];
vC1Stack = dbg(:,243);
oldCommonResidual = armReferenceSums-vC1Stack;
physicalCenterCounterfactual = armReferenceSums-20000.0;
oldCommonRms = rms_value(oldCommonResidual(use,:));
newCommonRms = rms_value(physicalCenterCounterfactual(use,:));
oldCommonPeak = max(abs(oldCommonResidual(use,:)),[],'all');
newCommonPeak = max(abs(physicalCenterCounterfactual(use,:)),[],'all');

tArm = saved.data.tArm;
arm = saved.data.arm;
useArm = tArm >= 0.220;
oldIndependentEnergy = 0.5*lu*sum(arm.^2,2);
coupledEnergy = zeros(size(tArm));
for phase = 1:3
    iUpper = arm(:,2*phase-1);
    iLower = arm(:,2*phase);
    coupledEnergy = coupledEnergy+0.5*lu*(iUpper.^2+iLower.^2)- ...
        m*iUpper.*iLower;
end
rawPeak = formalMetrics.arm_current_raw_peak_A(1);
rawPeakTime = formalMetrics.arm_current_raw_peak_time_s(1);

outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'no_mvdc_controller_audit');
if ~exist(outDir,'dir')
    mkdir(outDir);
end
sourceTable = array2table(sourceHits, ...
    'VariableNames',matlab.lang.makeValidName(forbidden), ...
    'RowNames',cellfun(@(x) relative_path(x,repoRoot),activeFiles, ...
    'UniformOutput',false));
sourceTable.active_file = string(sourceTable.Properties.RowNames);
sourceTable = movevars(sourceTable,'active_file','Before',1);
writetable(sourceTable,fullfile(outDir,'active_source_token_audit.csv'), ...
    'WriteRowNames',false);

metric = [ ...
    "active_retired_token_hits";"model_dedicated_cap_block_count"; ...
    "stateflow_retired_parameter_count";"C0_FBSM_per_module_F"; ...
    "C1_primary_per_module_F";"C2_LVdc_per_module_F"; ...
    "C2_LVdc_equivalent_F";"L_arm_self_H";"L_arm_mutual_H"; ...
    "L_circulating_voltage_H";"L_common_drive_H"; ...
    "L_ac_series_H";"L_ac_differential_H";"L_ac_equivalent_H"; ...
    "R_ac_equivalent_Ohm";"E4_raw_arm_peak_A"; ...
    "E4_raw_arm_peak_time_s";"E4_old_common_residual_rms_V"; ...
    "E4_physical_center_counterfactual_rms_V"; ...
    "E4_old_common_residual_peak_V"; ...
    "E4_physical_center_counterfactual_peak_V"; ...
    "E4_old_independent_arm_energy_mean_J"; ...
    "E4_coupled_arm_energy_mean_J"; ...
    "E4_old_independent_arm_energy_peak_J"; ...
    "E4_coupled_arm_energy_peak_J"];
value = [sum(sourceHits,'all');numel(buffer);retiredChartParameters;c0;c1;c2; ...
    24*c2;lu;m;lCircVoltage;lCircCommon;lo;lAcDifferential;lAcEquivalent; ...
    rAcEquivalent;rawPeak;rawPeakTime;oldCommonRms;newCommonRms; ...
    oldCommonPeak;newCommonPeak;mean(oldIndependentEnergy(useArm)); ...
    mean(coupledEnergy(useArm));max(oldIndependentEnergy(useArm)); ...
    max(coupledEnergy(useArm))];
unit = ["count";"count";"count";repmat("F",4,1); ...
    repmat("H",7,1);"Ohm";"A";"s";repmat("V",4,1);repmat("J",4,1)];
summary = table(metric,value,unit);
writetable(summary,fullfile(outDir,'no_mvdc_controller_audit_summary.csv'));

if makeFigure
    figureValue = figure('Visible','off','Color','w', ...
        'Position',[100 100 1200 720]);
    tiledlayout(2,1,'TileSpacing','compact','Padding','compact');
    nexttile;
    plot(t(use),oldCommonResidual(use,:),'Color',[0.75 0.25 0.20 0.32]);
    hold on;
    plot(t(use),physicalCenterCounterfactual(use,:), ...
        'Color',[0.10 0.42 0.68 0.38]);
    yline(0,'k:');
    grid on;
    ylabel('Arm-sum residual (V)');
    title(['Historical E4 one-step residual only; ' ...
        'not a closed-loop stability result']);
    legend('Old A','Old B','Old C','Physical A','Physical B','Physical C', ...
        'Location','best','NumColumns',3);
    nexttile;
    plot(tArm(useArm),oldIndependentEnergy(useArm), ...
        'Color',[0.75 0.25 0.20],'LineWidth',1.0);
    hold on;
    plot(tArm(useArm),coupledEnergy(useArm), ...
        'Color',[0.10 0.42 0.68],'LineWidth',1.0);
    grid on;
    xlabel('Time (s)');
    ylabel('Six-arm magnetic energy (J)');
    title('Historical E4: independent-arm formula vs coupled-reactor energy');
    legend('Old independent 5 mH sum','Physical coupled energy', ...
        'Location','best');
    exportgraphics(figureValue,fullfile(outDir, ...
        'no_mvdc_controller_counterfactual.png'),'Resolution',180);
    close(figureValue);
end

manifest = struct();
manifest.schema = 'v003_no_mvdc_controller_audit_v1';
manifest.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
manifest.model = plant.modelName;
manifest.model_file = plant.modelFile;
manifest.controller_file = plant.controllerFile;
manifest.controller_body_sha256 = sourceBodyHash;
manifest.chart_body_sha256 = chartBodyHash;
manifest.historical_source_case = sourceCase;
manifest.historical_source_model_sha256 = formalManifest.model_sha256;
manifest.historical_source_controller_sha256 = ...
    formalManifest.controller_sha256;
manifest.historical_source_pass = logical(formalMetrics.pass(1));
manifest.historical_mat_result_arm_peak_A = ...
    saved.result.arm_current_raw_peak_A;
manifest.historical_formal_metrics_arm_peak_A = rawPeak;
manifest.historical_mat_metrics_peak_discrepancy_A = ...
    rawPeak-saved.result.arm_current_raw_peak_A;
manifest.historical_evidence_only = true;
dynamicCase = 'E27_no_mvdc_energy_path_repair_no_load_0p12s';
dynamicMetricsFile = fullfile(repoRoot,'results','repaired_v003', ...
    dynamicCase,[dynamicCase '_metrics.csv']);
manifest.dynamic_validation_case = dynamicCase;
manifest.dynamic_validation_of_current_controller = false;
manifest.dynamic_validation_of_no_mvdc_energy_path = false;
if isfile(dynamicMetricsFile)
    dynamicMetrics = readtable(dynamicMetricsFile);
    dynamicPass = logical(dynamicMetrics.task_hard_constraints_pass(1)) && ...
        logical(dynamicMetrics.mmc_energy_stability_pass(1)) && ...
        dynamicMetrics.arm_current_raw_peak_A(1) <= 1200.0 && ...
        abs(dynamicMetrics.task_final_total_energy_slope_W(1)) <= 1.0e3;
    manifest.dynamic_validation_of_current_controller = dynamicPass;
    manifest.dynamic_validation_of_no_mvdc_energy_path = dynamicPass;
    manifest.dynamic_runner_pass = logical(dynamicMetrics.pass(1));
    manifest.dynamic_runner_failure_class = ...
        char(string(dynamicMetrics.failure_class(1)));
    manifest.dynamic_raw_arm_peak_A = ...
        dynamicMetrics.arm_current_raw_peak_A(1);
    manifest.dynamic_fbsm_energy_slope_W = ...
        dynamicMetrics.task_final_fbsm_energy_slope_W(1);
    manifest.dynamic_total_energy_slope_W = ...
        dynamicMetrics.task_final_total_energy_slope_W(1);
end
manifest.counterfactual_limitation = [ ...
    'The physical-center trace is an algebraic one-step residual. E6 ' ...
    'later proved that cancelling Vdc-vU-vL removes C1 terminal-voltage ' ...
    'restoration and is dynamically unstable under the task trace.'];
write_json(fullfile(outDir,'no_mvdc_controller_audit_manifest.json'),manifest);

result = struct('pass',true,'summary',summary,'source_audit',sourceTable, ...
    'output_directory',outDir,'manifest',manifest);
disp(summary);
clear cleanup
end

function values = numeric_tokens(text)
matches = regexp(text,'[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?', ...
    'match');
values = str2double(matches);
assert(~isempty(values) && all(isfinite(values)), ...
    'V003:NoMvdcAudit:NumericParse','Cannot parse numeric block parameter.');
end

function value = rms_value(x)
value = sqrt(mean(x.^2,'all'));
end

function value = relative_path(path,root)
value = strrep(path,[root filesep],'');
value = strrep(value,'\','/');
end

function close_if_needed(modelName,wasLoaded)
if ~wasLoaded && bdIsLoaded(modelName)
    close_system(modelName,0);
end
end

function body = chart_body(value)
value = strrep(value,sprintf('\r\n'),sprintf('\n'));
value = strrep(value,sprintf('\r'),sprintf('\n'));
marker = strfind(value,'%#codegen');
assert(~isempty(marker),'V003:NoMvdcAudit:CodegenMarker', ...
    'Controller source is missing the code-generation marker.');
body = value(marker(1):end);
end

function hash = sha256_text(value)
value = strrep(value,sprintf('\r\n'),sprintf('\n'));
value = strrep(value,sprintf('\r'),sprintf('\n'));
digest = java.security.MessageDigest.getInstance('SHA-256');
digest.update(typecast(uint8(unicode2native(value,'UTF-8')),'int8'));
hash = lower(reshape(dec2hex(typecast(digest.digest(),'uint8'),2).',1,[]));
end

function write_json(path,value)
text = jsonencode(value,'PrettyPrint',true);
fid = fopen(path,'w');
assert(fid >= 0,'V003:NoMvdcAudit:JsonOpen','Cannot open %s.',path);
cleanup = onCleanup(@() fclose(fid));
fwrite(fid,text,'char');
clear cleanup
end
