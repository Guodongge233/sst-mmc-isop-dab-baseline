function summary = run_v003_ac_semantics_cases(forceRun)
%RUN_V003_AC_SEMANTICS_CASES Execute the required A0-A3 diagnostics.

if nargin < 1
    forceRun = false;
end
scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
addpath(genpath(repoRoot));
audit = audit_v003_ac_measurement_semantics();
assert(audit.semantic_mismatch_confirmed, ...
    'V003:ACCases:Audit','The frozen semantic mismatch was not reproduced.');

outDir = fullfile(repoRoot,'results','physical_baseline_v003','ac_semantics');
if ~exist(outDir,'dir')
    mkdir(outDir);
end
stopTime = 0.18;
steadyWindow = [0.14 0.18];
cases = case_definitions();
metrics = cell(numel(cases),1);

for caseIndex = 1:numel(cases)
    caseDef = cases(caseIndex);
    compactFile = fullfile(outDir,[caseDef.id '_compact.mat']);
    if ~forceRun && exist(compactFile,'file') == 2
        cached = load(compactFile,'caseMetrics');
        metrics{caseIndex} = cached.caseMetrics;
        fprintf('Loaded cached %s\n',caseDef.id);
        continue;
    end

    fprintf('Running %s (%d/%d)\n',caseDef.id,caseIndex,numel(cases));
    modelName = caseDef.modelName;
    modelFile = fullfile(repoRoot,'models',[modelName '.slx']);
    syncInfo = sync_v003_acdiag_v001( ...
        caseDef.controllerVariant,false,modelName);
    values = init_v003_phase01_defaults();
    values.FF_EnableMmcLongPreview = 0.0;
    values.V003_AcVoltageMode = caseDef.acVoltageMode;
    values.V003_ActualP0 = 0.0;
    values.V003_ActualP1 = 0.0;
    values.V003_ActualStepPower = 0.0;

    viBlock = find_single(modelName,'MaskType','Three-Phase VI Measurement');
    sourceBlock = find_single(modelName,'MaskType','Three-Phase Source');
    truthGain = find_single(modelName,'Name','Vll_to_phase_power_truth_v001');
    assert(strcmp(get_param(viBlock,'VoltageMeasurement'), ...
        caseDef.voltageMeasurement),'V003:ACCases:MeasurementMode', ...
        'Model measurement mode does not match the case definition.');
    assert(strcmp(get_param(sourceBlock,'InternalConnection'), ...
        caseDef.sourceConnection),'V003:ACCases:SourceConnection', ...
        'Model source connection does not match the case definition.');
    assert(strcmp(get_param(truthGain,'Gain'),caseDef.truthGain), ...
        'V003:ACCases:TruthGain', ...
        'Power-truth gain does not match the case definition.');
    in = Simulink.SimulationInput(modelName);
    in = set_struct_variables(in,values);
    in = in.setModelParameter('StopTime',num2str(stopTime,'%.16g'), ...
        'SimulationMode','normal','ReturnWorkspaceOutputs','on', ...
        'SaveFinalState','off','LoadInitialState','off');

    simTic = tic;
    out = sim(in);
    elapsed = toc(simTic);
    [caseMetrics,trace] = extract_case(out,caseDef,steadyWindow,elapsed);
    manifest = case_manifest(caseDef,caseMetrics,syncInfo,modelFile, ...
        stopTime,steadyWindow);

    save(compactFile,'caseMetrics','trace','manifest','-v7.3');
    writetable(struct2table(caseMetrics,'AsArray',true), ...
        fullfile(outDir,[caseDef.id '_metrics.csv']));
    writetable(trace, ...
        fullfile(outDir,[caseDef.id '_trace.csv']));
    write_json(fullfile(outDir,[caseDef.id '_manifest.json']),manifest);
    plot_case(trace,caseMetrics,fullfile(outDir,[caseDef.id '.png']));
    metrics{caseIndex} = caseMetrics;
    clear out trace manifest
    fprintf('%s complete in %.1f s: Ptrue=%.3f MW, S=%.3f MVA, |P|/S=%.3f\n', ...
        caseDef.id,elapsed,caseMetrics.Pgrid_true_W/1e6, ...
        caseMetrics.S_ll_VA/1e6,caseMetrics.Ptrue_over_S);
end

metricsArray = vertcat(metrics{:});
summary = struct2table(metricsArray);
writetable(summary,fullfile(outDir,'ac_semantics_summary.csv'));
write_json(fullfile(outDir,'ac_semantics_summary.json'), ...
    struct('schema','v003_ac_semantics_summary_v1','cases',{metricsArray}));
plot_comparison(summary,outDir);
close_if_loaded('TFFMMC_fullMMC_ISOPDAB_v003_acdiag_v001');
close_if_loaded('TFFMMC_fullMMC_ISOPDAB_v003_acdiag_A3_ptg_v001');
disp(summary(:,{'case_id','Pgrid_pseudo_W','Pgrid_true_W', ...
    'Pgrid_block_W','Qgrid_true_var','S_ll_VA','PF_true', ...
    'Ptrue_over_S','power_bound_pass','block_power_match_pass', ...
    'arm_raw_peak_A','FBSM_energy_drift_J'}));
end

function cases = case_definitions()
cases = struct( ...
    'id',{'A0_frozen_current_v001','A1_analytical_phase_v001', ...
    'A2_vll_conversion_v001','A3_phase_to_ground_v001'}, ...
    'label',{'A0 frozen current code','A1 analytical phase voltage', ...
    'A2 Vll to virtual phase','A3 phase-to-ground cross-check'}, ...
    'controllerVariant',{'frozen','diagnostic','diagnostic','diagnostic'}, ...
    'modelName',{'TFFMMC_fullMMC_ISOPDAB_v003_acdiag_v001', ...
    'TFFMMC_fullMMC_ISOPDAB_v003_acdiag_v001', ...
    'TFFMMC_fullMMC_ISOPDAB_v003_acdiag_v001', ...
    'TFFMMC_fullMMC_ISOPDAB_v003_acdiag_A3_ptg_v001'}, ...
    'acVoltageMode',{0.0,1.0,2.0,3.0}, ...
    'voltageMeasurement',{'phase-to-phase','phase-to-phase', ...
    'phase-to-phase','phase-to-ground'}, ...
    'sourceConnection',{'Y','Y','Y','Yg'}, ...
    'truthGain',{'(1/3)*[1 0 -1;-1 1 0;0 -1 1]', ...
    '(1/3)*[1 0 -1;-1 1 0;0 -1 1]', ...
    '(1/3)*[1 0 -1;-1 1 0;0 -1 1]','eye(3)'});
end

function [m,trace] = extract_case(out,caseDef,steadyWindow,elapsed)
[tDbg,dbg] = v003_logged_signal(out,'log_DBG');
[tV,vRaw] = v003_logged_signal(out,'log_Vabc_raw');
[tI,iRaw] = v003_logged_signal(out,'log_Iabc_raw');
[tPb,pBlock] = v003_logged_signal(out,'log_Pgrid_block');
[tQb,qBlock] = v003_logged_signal(out,'log_Qgrid_block');
assert(isequal(tV,tI),'V003:ACCases:TimeBase','Vabc/Iabc times differ.');
pBlock = first_channel(pBlock);
qBlock = first_channel(qBlock);

if strcmp(caseDef.voltageMeasurement,'phase-to-ground')
    vPhase = vRaw-mean(vRaw,2);
    vLine = [vPhase(:,1)-vPhase(:,2),vPhase(:,2)-vPhase(:,3), ...
        vPhase(:,3)-vPhase(:,1)];
    closure = mean(vPhase,2);
else
    [va,vb,vc,closure] = vll_to_virtual_phase_v003( ...
        vRaw(:,1),vRaw(:,2),vRaw(:,3));
    vPhase = [va vb vc];
    vLine = vRaw;
end
[pTrue,qTrue,pClarke] = abc_power(vPhase,iRaw);

steadyV = window_mask(tV,steadyWindow);
steadyD = window_mask(tDbg,steadyWindow);
steadyPb = window_mask(tPb,steadyWindow);
steadyQb = window_mask(tQb,steadyWindow);
phaseIrms = sqrt(mean(iRaw(steadyV,:).^2,1));
iLineRms = sqrt(mean(phaseIrms.^2));
vllRms = sqrt(mean(vLine(steadyV,:).^2,'all'));
vphaseRms = sqrt(mean(vPhase(steadyV,:).^2,'all'));
pTrueMean = mean(pTrue(steadyV));
qTrueMean = mean(qTrue(steadyV));
pClarkeMean = mean(pClarke(steadyV));
pBlockMean = mean(pBlock(steadyPb));
qBlockMean = mean(qBlock(steadyQb));
apparentPower = sqrt(3.0)*vllRms*iLineRms;
pqMagnitude = hypot(pTrueMean,qTrueMean);

if size(dbg,2) >= 180
    pPseudo = dbg(:,87);
else
    pPseudo = dbg(:,72);
end
pPseudoMean = mean(pPseudo(steadyD));
iRefRms = sqrt(mean(dbg(steadyD,4:6).^2,1));
iCtrlRms = sqrt(mean(dbg(steadyD,7:9).^2,1));

[tArm,arm,armEnvelope] = read_arm_currents(out);
[rawPeak,rawIndex] = max(armEnvelope);
startupMask = tArm <= 0.002;
steadyArm = window_mask(tArm,steadyWindow);

[tCap,wFbsm,capMin,capMax] = fbsm_energy(out);
initialEnergy = wFbsm(1);
finalMask = tCap >= steadyWindow(2)-0.020 & tCap <= steadyWindow(2);
finalEnergy = mean(wFbsm(finalMask));

blockTolerance = max(0.02*abs(pBlockMean),20e3);
clarkeTolerance = max(0.005*abs(pTrueMean),5e3);
m = struct();
m.case_id = string(caseDef.id);
m.case_label = string(caseDef.label);
m.controller_variant = string(caseDef.controllerVariant);
m.ac_voltage_mode = caseDef.acVoltageMode;
m.voltage_measurement = string(caseDef.voltageMeasurement);
m.stop_time_s = tV(end);
m.steady_start_s = steadyWindow(1);
m.steady_end_s = steadyWindow(2);
m.runtime_s = elapsed;
m.Vll_rms_V = vllRms;
m.Vphase_rms_V = vphaseRms;
m.Iline_rms_A = iLineRms;
m.iA_rms_A = phaseIrms(1);
m.iB_rms_A = phaseIrms(2);
m.iC_rms_A = phaseIrms(3);
m.iRefA_rms_A = iRefRms(1);
m.iRefB_rms_A = iRefRms(2);
m.iRefC_rms_A = iRefRms(3);
m.iCtrlA_rms_A = iCtrlRms(1);
m.iCtrlB_rms_A = iCtrlRms(2);
m.iCtrlC_rms_A = iCtrlRms(3);
m.Pgrid_pseudo_W = pPseudoMean;
m.Pgrid_true_W = pTrueMean;
m.Pgrid_clarke_W = pClarkeMean;
m.Pgrid_block_W = pBlockMean;
m.Qgrid_true_var = qTrueMean;
m.Qgrid_block_var = qBlockMean;
m.S_ll_VA = apparentPower;
m.PF_true = pTrueMean/max(pqMagnitude,1.0);
m.PF_from_ll = pTrueMean/max(apparentPower,1.0);
m.Ptrue_over_S = abs(pTrueMean)/max(apparentPower,1.0);
m.Ppseudo_over_S = abs(pPseudoMean)/max(apparentPower,1.0);
m.power_bound_pass = abs(pTrueMean) <= 1.02*apparentPower;
m.block_power_abs_error_W = abs(pTrueMean-pBlockMean);
m.block_power_match_pass = m.block_power_abs_error_W <= blockTolerance;
m.abc_clarke_abs_error_W = abs(pTrueMean-pClarkeMean);
m.abc_clarke_match_pass = m.abc_clarke_abs_error_W <= clarkeTolerance;
m.vll_closure_rms_V = rms(closure(steadyV));
m.phase_zero_sum_rms_V = rms(sum(vPhase(steadyV,:),2));
m.arm_raw_peak_A = rawPeak;
m.arm_raw_peak_time_s = tArm(rawIndex);
m.arm_first_2ms_peak_A = max(armEnvelope(startupMask));
m.arm_steady_peak_A = max(armEnvelope(steadyArm));
m.FBSM_energy_initial_J = initialEnergy;
m.FBSM_energy_final20ms_J = finalEnergy;
m.FBSM_energy_drift_J = finalEnergy-initialEnergy;
m.FBSM_energy_drift_pct = 100.0*(finalEnergy-initialEnergy)/initialEnergy;
m.FBSM_full_min_V = min(capMin);
m.FBSM_full_max_V = max(capMax);

keep = downsample_indices(numel(tV),6000);
trace = table(tV(keep),vRaw(keep,1),vRaw(keep,2),vRaw(keep,3), ...
    vPhase(keep,1),iRaw(keep,1),iRaw(keep,2),iRaw(keep,3), ...
    pTrue(keep),qTrue(keep), ...
    interp1(tPb,pBlock,tV(keep),'linear','extrap'), ...
    interp1(tQb,qBlock,tV(keep),'linear','extrap'), ...
    interp1(tDbg,pPseudo,tV(keep),'previous','extrap'), ...
    interp1(tCap,wFbsm,tV(keep),'linear','extrap'), ...
    interp1(tArm,armEnvelope,tV(keep),'linear','extrap'), ...
    interp1(tArm,arm(:,1),tV(keep),'linear','extrap'), ...
    'VariableNames',{'time_s','Vraw1_V','Vraw2_V','Vraw3_V', ...
    'VphaseA_V','Ia_A','Ib_A','Ic_A','Ptrue_W','Qtrue_var', ...
    'Pblock_W','Qblock_var','Ppseudo_W','FBSM_energy_J', ...
    'arm_envelope_A','iAP_A'});
end

function [p,q,pClarke] = abc_power(v,i)
p = sum(v.*i,2);
vAlpha = (2/3)*(v(:,1)-0.5*v(:,2)-0.5*v(:,3));
vBeta = (2/3)*(sqrt(3)/2)*(v(:,2)-v(:,3));
iAlpha = (2/3)*(i(:,1)-0.5*i(:,2)-0.5*i(:,3));
iBeta = (2/3)*(sqrt(3)/2)*(i(:,2)-i(:,3));
pClarke = 1.5*(vAlpha.*iAlpha+vBeta.*iBeta);
q = 1.5*(vBeta.*iAlpha-vAlpha.*iBeta);
end

function [tArm,arm,envelope] = read_arm_currents(out)
names = {'log_iAP','log_iAL','log_iBP','log_iBL','log_iCP','log_iCL'};
arm = [];
tArm = [];
for k = 1:numel(names)
    [tk,xk] = v003_logged_signal(out,names{k});
    if k == 1
        tArm = tk;
        arm = zeros(numel(tArm),numel(names));
    else
        assert(isequal(tArm,tk),'V003:ACCases:ArmTime','Arm time bases differ.');
    end
    arm(:,k) = xk;
end
envelope = max(abs(arm),[],2);
end

function [tCap,energy,capMin,capMax] = fbsm_energy(out)
names = {'log_VaP','log_VaL','log_VbP','log_VbL','log_VcP','log_VcL'};
Csm = 1.8e-3;
energy = [];
capMin = [];
capMax = [];
tCap = [];
for k = 1:numel(names)
    [tk,xk] = v003_logged_signal(out,names{k});
    if k == 1
        tCap = tk;
        energy = zeros(numel(tCap),1);
        capMin = inf(numel(tCap),1);
        capMax = zeros(numel(tCap),1);
    else
        assert(isequal(tCap,tk),'V003:ACCases:CapTime','FBSM time bases differ.');
    end
    energy = energy+0.5*Csm*sum(xk.^2,2);
    capMin = min(capMin,min(abs(xk),[],2));
    capMax = max(capMax,max(abs(xk),[],2));
end
end

function manifest = case_manifest(caseDef,m,syncInfo,modelFile,stopTime,window)
manifest = struct();
manifest.schema = 'v003_ac_semantics_case_v1';
manifest.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
manifest.case_definition = caseDef;
manifest.stop_time_s = stopTime;
manifest.steady_window_s = window;
manifest.DAB = 'off';
manifest.load = 'off';
manifest.preview = 'off';
manifest.model_sha256 = v003_sha256_file(modelFile);
manifest.controller_sync = syncInfo;
manifest.metrics = m;
end

function plot_case(trace,m,fileName)
fig = figure('Visible','off','Color','w','Position',[100 100 1400 900]);
tiledlayout(fig,3,1,'Padding','compact','TileSpacing','compact');
nexttile; hold on; grid on;
plot(trace.time_s,trace.Ppseudo_W/1e6,'Color',[0.75 0.20 0.15], ...
    'DisplayName','legacy pseudo');
plot(trace.time_s,trace.Ptrue_W/1e6,'Color',[0.10 0.45 0.75], ...
    'DisplayName','phase abc');
plot(trace.time_s,trace.Pblock_W/1e6,'k--','DisplayName','Power Measurement');
ylabel('Power (MW)'); legend('Location','best');
title(sprintf('%s: |P|/S = %.3f',m.case_id,m.Ptrue_over_S), ...
    'Interpreter','none');
nexttile; hold on; grid on;
plot(trace.time_s,trace.Ia_A,'DisplayName','iA');
plot(trace.time_s,trace.Ib_A,'DisplayName','iB');
plot(trace.time_s,trace.Ic_A,'DisplayName','iC');
ylabel('Grid current (A)'); legend('Location','best');
nexttile; yyaxis left; grid on;
plot(trace.time_s,trace.FBSM_energy_J/1e3,'Color',[0.15 0.55 0.30]);
ylabel('FBSM energy (kJ)'); yyaxis right;
plot(trace.time_s,trace.arm_envelope_A,'Color',[0.65 0.20 0.55]);
ylabel('Raw arm envelope (A)'); xlabel('Time (s)');
exportgraphics(fig,fileName,'Resolution',180);
close(fig);
end

function plot_comparison(summary,outDir)
fig = figure('Visible','off','Color','w','Position',[100 100 1300 700]);
tiledlayout(fig,1,2,'Padding','compact','TileSpacing','compact');
nexttile; grid on; hold on;
b = bar(categorical(summary.case_id), ...
    [summary.Pgrid_pseudo_W summary.Pgrid_true_W summary.Pgrid_block_W]/1e6);
b(1).FaceColor = [0.75 0.20 0.15];
b(2).FaceColor = [0.10 0.45 0.75];
b(3).FaceColor = [0.20 0.20 0.20];
ylabel('Power (MW)'); legend('Pseudo','True abc','P/Q block','Location','best');
title('Grid power semantics');
nexttile; grid on; hold on;
bar(categorical(summary.case_id), ...
    [summary.Ptrue_over_S summary.Ppseudo_over_S]);
yline(1.02,'r--','|P| <= 1.02 S');
ylabel('Power / apparent-power bound');
legend('|P true|/S','|P pseudo|/S','Location','best');
title('Physical consistency');
exportgraphics(fig,fullfile(outDir,'ac_semantics_comparison.png'),'Resolution',180);
close(fig);
end

function block = find_single(modelName,varargin)
blocks = find_system(modelName,'SearchDepth',1,varargin{:});
assert(numel(blocks) == 1,'V003:ACCases:BlockCount', ...
    'Expected one matching block, found %d.',numel(blocks));
block = blocks{1};
end

function in = set_struct_variables(in,values)
names = fieldnames(values);
for k = 1:numel(names)
    in = in.setVariable(names{k},values.(names{k}));
end
end

function x = first_channel(x)
if size(x,2) > 1
    x = x(:,1);
end
end

function mask = window_mask(t,window)
mask = t >= window(1) & t <= window(2);
assert(any(mask),'V003:ACCases:EmptyWindow', ...
    'Window %.6f..%.6f is empty.',window(1),window(2));
end

function idx = downsample_indices(n,maxPoints)
stride = max(1,ceil(n/maxPoints));
idx = unique([1:stride:n n]);
end

function write_json(fileName,value)
fid = fopen(fileName,'wt');
if fid < 0
    error('V003:ACCases:Write','Cannot write %s.',fileName);
end
cleanup = onCleanup(@() fclose(fid)); %#ok<NASGU>
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
end

function close_if_loaded(modelName)
if bdIsLoaded(modelName)
    close_system(modelName,0);
end
end
