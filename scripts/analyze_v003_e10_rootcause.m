function report = analyze_v003_e10_rootcause()
%ANALYZE_V003_E10_ROOTCAUSE Reproduce the E10 failure chronology.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
caseId = 'E10_no_mvdc_bounded_state_full_720uF';
caseFile = fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '.mat']);
assert(exist(caseFile,'file') == 2, ...
    'V003:E10RootCause:MissingCase','Missing %s.',caseFile);
loaded = load(caseFile,'result','data');
result = loaded.result;
data = loaded.data;
t = data.t;
dbg = data.dbg;
dab = data.dabTrace;

names = ["FBSM_max_gt_1p10pu";"FBSM_min_lt_800V"; ...
    "arm_current_gt_960A";"DAB_candidate_violation"; ...
    "MVDC_lt_18kV";"Vpri_mean_lt_700V"; ...
    "LVdc_lt_792V";"LVdc_lt_700V";"LVdc_lt_1V"];
times = [first_time(t,dbg(:,10) > 1.10*1097.0); ...
    first_time(t,dbg(:,11) < 800.0); ...
    first_time(t,dbg(:,268) > 960.0); ...
    first_time(t,dbg(:,271) > 0.0); ...
    first_time(t,dbg(:,243) < 18.0e3); ...
    first_time(t,dbg(:,13) < 700.0); ...
    first_time(dab.time_s,dab.Vlv_V < 792.0); ...
    first_time(dab.time_s,dab.Vlv_V < 700.0); ...
    first_time(dab.time_s,dab.Vlv_V < 1.0)];
chronology = table(names,times,'VariableNames',{'event','first_time_s'});

summary = table(string(result.case_id),result.elapsed_s, ...
    result.arm_current_raw_peak_A,result.arm_current_raw_peak_time_s, ...
    result.task_arm_state_hamming_max,result.task_vlv_min_V, ...
    result.task_vlv_max_V,result.task_vcap_min_V,result.task_vcap_max_V, ...
    result.task_vpri_min_V,result.task_vpri_max_V,result.IdcL_raw_peak_A, ...
    result.Isec_raw_peak_A,result.task_dab_candidate_current_peak_max_A, ...
    result.task_dab_candidate_current_violation_max_A, ...
    string(result.failure_class), ...
    'VariableNames',{'case_id','elapsed_s','raw_arm_peak_A', ...
    'raw_arm_peak_time_s','arm_hamming_max','LVdc_min_V','LVdc_max_V', ...
    'FBSM_min_V','FBSM_max_V','Vpri_min_V','Vpri_max_V', ...
    'IdcL_peak_A','Isec_peak_A','DAB_candidate_peak_A', ...
    'DAB_candidate_violation_A','failure_class'});

outDir = fullfile(repoRoot,'results','repaired_v003', ...
    'no_mvdc_e10_rootcause');
if ~exist(outDir,'dir')
    mkdir(outDir);
end
writetable(chronology,fullfile(outDir,'e10_failure_chronology.csv'));
writetable(summary,fullfile(outDir,'e10_failure_summary.csv'));

figureHandle = figure('Visible','off','Color','w', ...
    'Position',[100 100 1500 900]);
tiledlayout(2,2,'TileSpacing','compact','Padding','compact');

nexttile;
plot(t,dbg(:,10),'r-','LineWidth',1.0); hold on;
plot(t,dbg(:,11),'b-','LineWidth',1.0);
yline(1.10*1097.0,'r--'); yline(0.90*1097.0,'b--');
xline(times(2),'k:');
xlabel('Time (s)'); ylabel('FBSM capacitor voltage (V)');
title('FBSM failure precedes LVdc collapse'); grid on;
legend({'maximum','minimum','1.10 pu','0.90 pu'},'Location','best');

nexttile;
yyaxis left;
plot(dab.time_s,dab.Vlv_V,'Color',[0.08 0.35 0.70], ...
    'LineWidth',1.0); hold on;
yline(792,'--'); yline(808,'--'); ylabel('LVdc (V)');
yyaxis right;
plot(t,dbg(:,236)/1e6,'Color',[0.80 0.25 0.15], ...
    'LineWidth',1.0); ylabel('Load power (MW)');
xlabel('Time (s)'); title('LVdc and physical load'); grid on;

nexttile;
plot(data.tArm,data.armEnvelope,'Color',[0.20 0.50 0.25], ...
    'LineWidth',0.9); hold on;
yline(960,'--'); yline(1200,'--');
xlabel('Time (s)'); ylabel('Raw arm-current envelope (A)');
title('Arm current after FBSM imbalance'); grid on;

nexttile;
yyaxis left;
plot(t,dbg(:,34),'Color',[0.48 0.20 0.64],'LineWidth',1.0);
ylabel('Maximum phase shift (rad)');
yyaxis right;
plot(t,dbg(:,271),'Color',[0.85 0.33 0.10],'LineWidth',1.0);
ylabel('DAB candidate violation (A)');
xlabel('Time (s)'); title('DAB saturation is downstream'); grid on;

plotFile = fullfile(outDir,'e10_failure_chronology.png');
exportgraphics(figureHandle,plotFile,'Resolution',180);
close(figureHandle);

report = struct('pass',true,'summary',summary,'chronology',chronology, ...
    'output_directory',outDir,'plot_file',plotFile);
disp(summary);
disp(chronology);
end

function value = first_time(t,condition)
index = find(condition,1,'first');
if isempty(index)
    value = NaN;
else
    value = t(index);
end
end
