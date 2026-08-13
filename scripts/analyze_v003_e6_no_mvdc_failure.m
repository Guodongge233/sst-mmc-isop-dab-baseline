function report = analyze_v003_e6_no_mvdc_failure()
%ANALYZE_V003_E6_NO_MVDC_FAILURE Diagnose E6 without rerunning Simulink.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
caseIds = {'E1_no_mvdc_cap_preview_full', ...
    'E6_no_mvdc_current_controller_full_720uF'};
labels = {'historical_pass','static_repair_failure'};
outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'E6_no_mvdc_failure_analysis');
if exist(outDir,'dir') ~= 7
    mkdir(outDir);
end

thresholds = struct();
thresholds.vLvLow_V = 792.0;
thresholds.vLvHigh_V = 808.0;
thresholds.vMvdcLow_V = 19.0e3;
thresholds.vMvdcHigh_V = 21.0e3;
thresholds.vPriLow_V = 0.70*(20.0e3/24.0);
thresholds.vPriHigh_V = 1.30*(20.0e3/24.0);
thresholds.vPriStd_V = 150.0;
thresholds.phiSatFraction = 0.10;
thresholds.armPeak_A = 1.20e3;

rowTables = cell(1,numel(caseIds));
series = cell(1,numel(caseIds));
for k = 1:numel(caseIds)
    caseDir = fullfile(repoRoot,'results','repaired_v003',caseIds{k});
    saved = load(fullfile(caseDir,[caseIds{k} '.mat']),'data','result');
    data = saved.data;
    t = data.t(:);
    dbg = data.dbg;
    dab = data.dabTrace;
    tDab = dab.time_s;
    vLv = dab.Vlv_V;
    vPri = zeros(height(dab),24);
    phi = zeros(height(dab),24);
    iPri = zeros(height(dab),24);
    for module = 1:24
        suffix = sprintf('%02d',module);
        vPri(:,module) = dab.(['Vpri_' suffix '_V']);
        phi(:,module) = dab.(['phi_' suffix '_rad']);
        iPri(:,module) = dab.(['IdcL_' suffix '_A']);
    end
    vPriStd = std(vPri,0,2);
    vPriMin = min(vPri,[],2);
    vPriMax = max(vPri,[],2);
    vMvdc = sum(abs(vPri),2);
    phiSat = interp1(t,dbg(:,36),tDab,'previous','extrap');
    armEnvelope = data.armEnvelope(:);
    tArm = data.tArm(:);

    row = struct();
    row.case_id = string(caseIds{k});
    row.label = string(labels{k});
    row.t_vlv_outside_792_808_s = first_event(tDab, ...
        vLv < thresholds.vLvLow_V | vLv > thresholds.vLvHigh_V);
    row.t_mvdc_outside_19_21kV_s = first_event(tDab, ...
        vMvdc < thresholds.vMvdcLow_V | vMvdc > thresholds.vMvdcHigh_V);
    row.t_vpri_std_over_150V_s = first_event(tDab, ...
        vPriStd > thresholds.vPriStd_V);
    row.t_vpri_module_bound_s = first_event(tDab, ...
        vPriMin < thresholds.vPriLow_V | vPriMax > thresholds.vPriHigh_V);
    row.t_phi_sat_over_10pct_s = first_event(tDab, ...
        tDab >= 0.22 & phiSat > thresholds.phiSatFraction);
    row.arm_peak_A = saved.result.arm_current_raw_peak_A;
    row.arm_peak_time_s = saved.result.arm_current_raw_peak_time_s;
    if row.arm_peak_A > thresholds.armPeak_A
        row.t_arm_over_1200A_s = row.arm_peak_time_s;
    else
        row.t_arm_over_1200A_s = NaN;
    end
    row.idcl_peak_A = saved.result.IdcL_raw_peak_A;
    row.idcl_peak_time_s = saved.result.IdcL_raw_peak_time_s;
    row.idcl_peak_module = saved.result.IdcL_raw_peak_module;
    row.vlv_min_V = min(vLv);
    row.vlv_max_V = max(vLv);
    row.mvdc_min_V = min(vMvdc);
    row.mvdc_max_V = max(vMvdc);
    row.vpri_std_max_V = max(vPriStd);
    row.phi_sat_max_fraction = max(phiSat);

    task = t >= 0.22;
    row.grid_command_mean_MW = mean(dbg(task,3))/1e6;
    row.grid_true_mean_MW = mean(dbg(task,88))/1e6;
    row.grid_command_error_rms_MW = rms_value( ...
        dbg(task,88)-dbg(task,3))/1e6;
    row.current_tracking_rms_A = rms_value([ ...
        dbg(task,7)-dbg(task,4);dbg(task,8)-dbg(task,5); ...
        dbg(task,9)-dbg(task,6)]);
    row.fbsm_energy_min_kJ = min(dbg(task,221))/1e3;
    row.fbsm_energy_max_kJ = max(dbg(task,221))/1e3;
    row.vpri_energy_min_kJ = min(dbg(task,226))/1e3;
    row.vpri_energy_max_kJ = max(dbg(task,226))/1e3;
    row.preview_reserve_min_kJ = min(dbg(task,57))/1e3;
    row.preview_reserve_max_kJ = max(dbg(task,57))/1e3;
    row.current_voltage_margin_zero_fraction = mean(dbg(task,201) <= 1e-12);
    rowTables{k} = struct2table(row);

    series{k} = struct('t',t,'dbg',dbg,'tDab',tDab,'vLv',vLv, ...
        'vPri',vPri,'vPriStd',vPriStd,'vPriMin',vPriMin, ...
        'vPriMax',vPriMax,'vMvdc',vMvdc,'phiSat',phiSat, ...
        'tArm',tArm,'armEnvelope',armEnvelope,'iPri',iPri);
end

summary = vertcat(rowTables{:});
writetable(summary,fullfile(outDir,'e6_failure_timeline_summary.csv'));

e6 = series{2};
eventNames = {'VpriStd150','VpriBound','MVDC19to21kV', ...
    'LVdc792to808','PhiSat10pct','Arm1200A'};
eventTimes = [summary.t_vpri_std_over_150V_s(2); ...
    summary.t_vpri_module_bound_s(2); ...
    summary.t_mvdc_outside_19_21kV_s(2); ...
    summary.t_vlv_outside_792_808_s(2); ...
    summary.t_phi_sat_over_10pct_s(2); ...
    summary.t_arm_over_1200A_s(2)];
events = table(string(eventNames(:)),eventTimes, ...
    'VariableNames',{'event','first_time_s'});
writetable(events,fullfile(outDir,'e6_failure_event_order.csv'));

moduleRows = repmat(struct(),24,1);
for module = 1:24
    [peakCurrent,indexPeak] = max(abs(e6.iPri(:,module)));
    moduleRows(module).module = module;
    moduleRows(module).vpri_min_V = min(e6.vPri(:,module));
    moduleRows(module).vpri_max_V = max(e6.vPri(:,module));
    moduleRows(module).idcl_peak_A = peakCurrent;
    moduleRows(module).idcl_peak_time_s = e6.tDab(indexPeak);
    moduleRows(module).t_vpri_bound_s = first_event(e6.tDab, ...
        e6.vPri(:,module) < thresholds.vPriLow_V | ...
        e6.vPri(:,module) > thresholds.vPriHigh_V);
end
moduleSummary = struct2table(moduleRows);
writetable(moduleSummary,fullfile(outDir,'e6_module_extrema.csv'));

sampleTime = (0.20:0.005:0.55).';
trajectory = compact_trajectory(e6,sampleTime);
writetable(trajectory,fullfile(outDir,'e6_failure_trajectory_5ms.csv'));

fig = figure('Visible','off','Color','w','Position',[100 100 1500 1100]);
tiledlayout(fig,4,2,'TileSpacing','compact','Padding','compact');
for k = 1:2
    s = series{k};
    nexttile(k);
    plot(s.tDab,s.vLv,'LineWidth',1.0); hold on;
    yline(792,'--'); yline(808,'--');
    ylabel('LVdc (V)'); title(labels{k},'Interpreter','none'); grid on;
    nexttile(2+k);
    plot(s.tDab,s.vMvdc/1e3,'LineWidth',1.0); hold on;
    yline(19,'--'); yline(21,'--');
    ylabel('sum|Vpri| (kV)'); grid on;
    nexttile(4+k);
    plot(s.tDab,s.vPriStd,'LineWidth',1.0); hold on;
    yline(150,'--'); ylabel('std(Vpri) (V)'); grid on;
    nexttile(6+k);
    plot(s.t,s.dbg(:,88)/1e6,'LineWidth',1.0); hold on;
    plot(s.t,s.dbg(:,3)/1e6,'LineWidth',1.0);
    plot(s.t,s.dbg(:,41)/1e6,'LineWidth',1.0);
    ylabel('Power (MW)'); xlabel('Time (s)');
    legend('Pgrid true','Pgrid command','PDAB primary', ...
        'Location','best'); grid on;
end
exportgraphics(fig,fullfile(outDir,'e6_vs_e1_rootcause.png'), ...
    'Resolution',180);
close(fig);

manifest = struct();
manifest.schema = 'v003_e6_no_mvdc_failure_analysis_v1';
manifest.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
manifest.input_cases = caseIds;
manifest.no_new_simulation = true;
manifest.thresholds = thresholds;
manifest.summary = table2struct(summary);
manifest.event_order = table2struct(events);
write_json(fullfile(outDir,'e6_failure_analysis_manifest.json'),manifest);

report = struct('summary',summary,'events',events, ...
    'moduleSummary',moduleSummary,'trajectory',trajectory, ...
    'outputDirectory',outDir);
disp(summary);
disp(events);
end

function trajectory = compact_trajectory(series,sampleTime)
t = series.t;
dbg = series.dbg;
tDab = series.tDab;
tArm = series.tArm;
sample = @(x) interp1(t,x,sampleTime,'linear','extrap');
sampleDab = @(x) interp1(tDab,x,sampleTime,'linear','extrap');
sampleArm = @(x) interp1(tArm,x,sampleTime,'linear','extrap');
vLv = sampleDab(series.vLv);
vMvdc = sampleDab(series.vMvdc);
vPriStd = sampleDab(series.vPriStd);
vPriMin = sampleDab(series.vPriMin);
vPriMax = sampleDab(series.vPriMax);
idclMax = sampleDab(max(abs(series.iPri),[],2));
phiSat = sampleDab(series.phiSat);
iRms = sqrt((sample(dbg(:,7)).^2+sample(dbg(:,8)).^2+ ...
    sample(dbg(:,9)).^2)/3.0);
iRefRms = sqrt((sample(dbg(:,4)).^2+sample(dbg(:,5)).^2+ ...
    sample(dbg(:,6)).^2)/3.0);
trajectory = table(sampleTime,vLv,vMvdc,vPriStd,vPriMin,vPriMax, ...
    idclMax,phiSat,sampleArm(series.armEnvelope), ...
    sample(dbg(:,236))/1e6,sample(dbg(:,88))/1e6, ...
    sample(dbg(:,3))/1e6,sample(dbg(:,232))/1e6, ...
    sample(dbg(:,41))/1e6,sample(dbg(:,45))/1e6, ...
    sample(dbg(:,221))/1e3,sample(dbg(:,226))/1e3, ...
    sample(dbg(:,247))/1e3,sample(dbg(:,248))/1e3, ...
    sample(dbg(:,57))/1e3,sample(dbg(:,65))/1e3, ...
    (sample(dbg(:,57))-sample(dbg(:,65)))/1e3, ...
    sample(dbg(:,249))/1e6,iRms,iRefRms,sample(dbg(:,201)), ...
    sample(dbg(:,250)),sample(dbg(:,251)), ...
    'VariableNames',{'time_s','Vlv_V','Vmvdc_V','Vpri_std_V', ...
    'Vpri_min_V','Vpri_max_V','IdcL_abs_max_A','phi_sat_fraction', ...
    'arm_abs_max_A','Pload_MW','Pgrid_true_MW','Pgrid_command_MW', ...
    'Pmmc_dc_MW','Pdab_primary_MW','Pdab_primary_filtered_MW', ...
    'Wfbsm_kJ','Wvpri_kJ','Wmmc_buffer_kJ','Wmmc_target_kJ', ...
    'preview_reserve_kJ','preview_fbsm_kJ','preview_vpri_kJ', ...
    'loss_estimate_MW','Iabc_inst_rms_A','Iref_inst_rms_A', ...
    'current_voltage_margin_pu','iZ_common_ff_A','iZ_energy_A'});
end

function tEvent = first_event(t,condition)
index = find(condition,1,'first');
if isempty(index)
    tEvent = NaN;
else
    tEvent = t(index);
end
end

function value = rms_value(x)
x = x(isfinite(x));
if isempty(x)
    value = NaN;
else
    value = sqrt(mean(x.*x));
end
end

function write_json(path,value)
fid = fopen(path,'w');
assert(fid >= 0,'V003:E6Analysis:OpenFailed','Cannot open %s.',path);
cleanup = onCleanup(@() fclose(fid)); %#ok<NASGU>
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
end
