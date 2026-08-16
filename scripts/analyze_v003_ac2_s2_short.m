function report = analyze_v003_ac2_s2_short()
%ANALYZE_V003_AC2_S2_SHORT Fair fixed-forecast candidate-B audit.

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
addpath(genpath(repoRoot));
ids = {'E1_no_mvdc_cap_preview_full', ...
    'F1_ac2_fbsm_slew_250kW_full_720uF', ...
    'S2_ac2_fbsm_slew_200kW_0p32s_fixed_forecast'};
labels = ["ac2be24 golden";"F1 250 kW rejected";"S2 200 kW"];
cases = cell(1,3);
for k = 1:3
    fileName = fullfile(repoRoot,'results','repaired_v003',ids{k}, ...
        [ids{k} '.mat']);
    cases{k} = load(fileName,'result','data','manifest');
end
outDir = fullfile(repoRoot,'results','repaired_v003',ids{3});

windows = [0.24 0.26; 0.26 0.28; 0.28 0.30; 0.30 0.32];
rows = repmat(window_row_template(),12,1);
rowIndex = 0;
for windowIndex = 1:size(windows,1)
    for caseIndex = 1:3
        rowIndex = rowIndex+1;
        rows(rowIndex) = current_window_row(cases{caseIndex}.data, ...
            labels(caseIndex),windows(windowIndex,:));
    end
end
windowTable = struct2table(rows);
writetable(windowTable,fullfile(outDir,[ids{3} '_fair_ac_windows.csv']));

summary = repmat(summary_row_template(),3,1);
for caseIndex = 1:3
    use = windowTable.strategy == labels(caseIndex);
    caseRows = windowTable(use,:);
    summary(caseIndex).strategy = labels(caseIndex);
    summary(caseIndex).raw_arm_peak_A = ...
        cases{caseIndex}.result.arm_current_raw_peak_A;
    summary(caseIndex).raw_arm_peak_time_s = ...
        cases{caseIndex}.result.arm_current_raw_peak_time_s;
    summary(caseIndex).worst_phase_rms_mismatch_ratio = ...
        max(caseRows.phase_rms_mismatch_ratio);
    summary(caseIndex).worst_negative_sequence_ratio = ...
        max(caseRows.negative_sequence_ratio);
    summary(caseIndex).minimum_transient_pf = min(caseRows.transient_pf);
    summary(caseIndex).worst_current_tracking_rms_A = ...
        max(caseRows.current_tracking_rms_A);
end
summaryTable = struct2table(summary);
writetable(summaryTable,fullfile(outDir,[ids{3} '_comparison.csv']));

golden = summary(1);
candidate = summary(3);
candidateResult = cases{3}.result;
candidateLocalPhysical = ...
    candidateResult.P_physical_bound_pass && ...
    candidateResult.P_block_agreement_pass && ...
    candidateResult.P_clarke_agreement_pass && ...
    candidateResult.task_vlv_constraint_pass && ...
    candidateResult.task_mvdc_constraint_pass && ...
    candidateResult.task_fbsm_constraint_pass && ...
    candidateResult.task_vpri_constraint_pass && ...
    candidateResult.task_saturation_pass && ...
    candidateResult.dab_control_pass;
fairAcPass = ...
    candidate.worst_phase_rms_mismatch_ratio <= ...
    golden.worst_phase_rms_mismatch_ratio && ...
    candidate.worst_negative_sequence_ratio <= ...
    golden.worst_negative_sequence_ratio && ...
    candidate.minimum_transient_pf >= golden.minimum_transient_pf && ...
    candidate.worst_current_tracking_rms_A <= ...
    golden.worst_current_tracking_rms_A;

f1Checkpoint = fullfile(repoRoot,'results','repaired_v003',ids{2}, ...
    [ids{2} '_raw_checkpoint.mat']);
s2Checkpoint = fullfile(repoRoot,'results','repaired_v003',ids{3}, ...
    [ids{3} '_raw_checkpoint.mat']);
f1Runtime = load(f1Checkpoint,'values');
s2Runtime = load(s2Checkpoint,'values');
nF1 = round(f1Runtime.values.FF_PredN);
nS2 = round(s2Runtime.values.FF_PredN);
f1Time = reshape(f1Runtime.values.FF_PredTime(1:nF1),1,[]);
f1Power = reshape(f1Runtime.values.FF_PredPower(1:nF1),1,[]);
f1Sigma = reshape(f1Runtime.values.FF_PredSigma(1:nF1),1,[]);
s2Time = reshape(s2Runtime.values.FF_PredTime(1:nS2),1,[]);
s2Power = reshape(s2Runtime.values.FF_PredPower(1:nS2),1,[]);
s2Sigma = reshape(s2Runtime.values.FF_PredSigma(1:nS2),1,[]);
forecastBitExact = nF1 == nS2 && isequal(f1Time,s2Time) && ...
    isequal(f1Power,s2Power) && isequal(f1Sigma,s2Sigma);

timeTolerance_s = 1.0e-15;
sampleTolerance_W = 1.0e-8;
lookupTolerance_W = 2.0e-7;
timeMaxDifference_s = max_abs_difference(f1Time,s2Time);
powerMaxDifference_W = max_abs_difference(f1Power,s2Power);
sigmaMaxDifference_W = max_abs_difference(f1Sigma,s2Sigma);
forecastNumericallyEquivalent = nF1 == nS2 && ...
    timeMaxDifference_s <= timeTolerance_s && ...
    powerMaxDifference_W <= sampleTolerance_W && ...
    sigmaMaxDifference_W <= sampleTolerance_W;

% The manager is evaluated on the 1 us plant grid and queries four points
% up to 21 ms ahead. Checking the complete grid is stronger than checking
% only the nominal 1 ms supervisory update instants.
queryTime = 0.0:1.0e-6:(0.32+0.021);
[f1PowerLookup,f1PowerInterval] = lookup_trace(queryTime,f1Time,f1Power);
[s2PowerLookup,s2PowerInterval] = lookup_trace(queryTime,s2Time,s2Power);
[f1SigmaLookup,f1SigmaInterval] = lookup_trace(queryTime,f1Time,f1Sigma);
[s2SigmaLookup,s2SigmaInterval] = lookup_trace(queryTime,s2Time,s2Sigma);
lookupIntervalsIdentical = isequal(f1PowerInterval,s2PowerInterval) && ...
    isequal(f1SigmaInterval,s2SigmaInterval);
powerLookupMaxDifference_W = max_abs_difference( ...
    f1PowerLookup,s2PowerLookup);
sigmaLookupMaxDifference_W = max_abs_difference( ...
    f1SigmaLookup,s2SigmaLookup);
lookupNumericallyEquivalent = lookupIntervalsIdentical && ...
    powerLookupMaxDifference_W <= lookupTolerance_W && ...
    sigmaLookupMaxDifference_W <= lookupTolerance_W;

binaryFixtureFile = fullfile(repoRoot,'configs', ...
    'v003_ac2_full_horizon_forecast.mat');
binaryFixture = load(binaryFixtureFile);
binaryFixtureBitExact = nF1 == round(binaryFixture.predN) && ...
    isequal(f1Time,binaryFixture.predTime_s) && ...
    isequal(f1Power,binaryFixture.predPower_W) && ...
    isequal(f1Sigma,binaryFixture.predSigma_W);

report = struct();
report.schema = 'v003_ac2_s2_short_fair_audit_v2';
report.generated_utc = char(datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
report.dynamic_simulation_run = false;
report.controller_charge_limit_W = 200.0e3;
report.forecast_sample_count = nS2;
report.s2_f1_runtime_forecast_bit_exact = forecastBitExact;
report.s2_f1_time_max_abs_difference_s = timeMaxDifference_s;
report.s2_f1_power_max_abs_difference_W = powerMaxDifference_W;
report.s2_f1_sigma_max_abs_difference_W = sigmaMaxDifference_W;
report.s2_f1_lookup_intervals_identical = lookupIntervalsIdentical;
report.s2_f1_power_lookup_max_abs_difference_W = ...
    powerLookupMaxDifference_W;
report.s2_f1_sigma_lookup_max_abs_difference_W = ...
    sigmaLookupMaxDifference_W;
report.s2_f1_runtime_forecast_numerically_equivalent = ...
    forecastNumericallyEquivalent && lookupNumericallyEquivalent;
report.s2_historical_csv_fixture_sha256 = ...
    cases{3}.manifest.case_config.forecastFixtureSha256;
report.future_binary_fixture_sha256 = v003_sha256_file(binaryFixtureFile);
report.future_binary_fixture_bit_exact_to_f1 = binaryFixtureBitExact;
report.short_rerun_required_for_csv_roundoff = false;
report.raw_arm_peak_golden_A = golden.raw_arm_peak_A;
report.raw_arm_peak_f1_A = summary(2).raw_arm_peak_A;
report.raw_arm_peak_s2_A = candidate.raw_arm_peak_A;
report.raw_arm_peak_s2_time_s = candidate.raw_arm_peak_time_s;
report.raw_arm_peak_reduction_from_golden_pct = 100.0*(1.0- ...
    candidate.raw_arm_peak_A/golden.raw_arm_peak_A);
report.raw_arm_target_A = 1180.0;
report.raw_arm_margin_A = 1180.0-candidate.raw_arm_peak_A;
report.golden_worst_phase_mismatch_ratio = ...
    golden.worst_phase_rms_mismatch_ratio;
report.s2_worst_phase_mismatch_ratio = ...
    candidate.worst_phase_rms_mismatch_ratio;
report.golden_worst_negative_sequence_ratio = ...
    golden.worst_negative_sequence_ratio;
report.s2_worst_negative_sequence_ratio = ...
    candidate.worst_negative_sequence_ratio;
report.golden_minimum_transient_pf = golden.minimum_transient_pf;
report.s2_minimum_transient_pf = candidate.minimum_transient_pf;
report.golden_worst_tracking_rms_A = ...
    golden.worst_current_tracking_rms_A;
report.s2_worst_tracking_rms_A = candidate.worst_current_tracking_rms_A;
report.LVdc_min_V = candidateResult.task_vlv_min_V;
report.LVdc_max_V = candidateResult.task_vlv_max_V;
report.MVDC_min_V = candidateResult.task_mvdc_min_V;
report.MVDC_max_V = candidateResult.task_mvdc_max_V;
report.FBSM_min_V = candidateResult.task_vcap_min_V;
report.FBSM_max_V = candidateResult.task_vcap_max_V;
report.Vpri_min_V = candidateResult.task_vpri_min_V;
report.Vpri_max_V = candidateResult.task_vpri_max_V;
report.arm_margin_pass = candidate.raw_arm_peak_A <= 1180.0;
report.local_physical_paths_pass = candidateLocalPhysical;
report.fair_ac_non_regression_pass = fairAcPass;
report.stage_b_short_pass = ...
    report.s2_f1_runtime_forecast_numerically_equivalent && ...
    binaryFixtureBitExact && report.arm_margin_pass && ...
    candidateLocalPhysical && fairAcPass;
report.full_0p9s_run_authorized = report.stage_b_short_pass;
report.legacy_last_window_flags_are_diagnostic = true;
report.forecast_fixture_decision = [ ...
    'Do not repeat the 4.4 h S2 plant run for sub-nanosecond/' ...
    'sub-microwatt CSV roundoff. F2 uses the F1-bit-exact MAT fixture.'];
report.unresolved_before_full = ...
    'Only full 0-0.9 s can verify long-horizon FBSM energy recovery.';

jsonFile = fullfile(outDir,[ids{3} '_fair_audit.json']);
fid = fopen(jsonFile,'w');
assert(fid >= 0,'V003:Ac2Minimal:S2Audit','Cannot open S2 audit JSON.');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(report,'PrettyPrint',true));
clear cleanup
write_figure(cases,labels,fullfile(outDir,[ids{3} '_comparison.png']));
disp(report);
end

function row = current_window_row(data,strategy,window)
use = data.t >= window(1) & data.t <= window(2);
t = data.t(use);
iabc = data.dbg(use,7:9);
iref = data.dbg(use,4:6);
iRms = sqrt(mean(iabc.^2,1));
kernel = exp(-1i*2.0*pi*50.0*t);
phasor = sqrt(2.0)*mean(iabc.*kernel,1);
a = exp(1i*2.0*pi/3.0);
positive = abs((phasor(1)+a*phasor(2)+a*a*phasor(3))/3.0);
negative = abs((phasor(1)+a*a*phasor(2)+a*phasor(3))/3.0);
eabc = data.dbg(use,84:86);
vab = eabc(:,1)-eabc(:,2);
vbc = eabc(:,2)-eabc(:,3);
vca = eabc(:,3)-eabc(:,1);
vllRms = sqrt(mean((vab.^2+vbc.^2+vca.^2)/3.0));
iLineRms = sqrt(mean(iabc.^2,'all'));
pTrue = mean(data.dbg(use,88));
row = window_row_template();
row.strategy = strategy;
row.window_start_s = window(1);
row.window_end_s = window(2);
row.phase_rms_mismatch_ratio = ...
    (max(iRms)-min(iRms))/max(mean(iRms),1.0e-9);
row.negative_sequence_ratio = negative/max(positive,1.0e-6);
row.transient_pf = pTrue/max(sqrt(3.0)*vllRms*iLineRms,1.0);
row.current_tracking_rms_A = sqrt(mean((iabc-iref).^2,'all'));
end

function row = window_row_template()
row = struct('strategy',"",'window_start_s',0.0,'window_end_s',0.0, ...
    'phase_rms_mismatch_ratio',0.0,'negative_sequence_ratio',0.0, ...
    'transient_pf',0.0,'current_tracking_rms_A',0.0);
end

function row = summary_row_template()
row = struct('strategy',"",'raw_arm_peak_A',0.0, ...
    'raw_arm_peak_time_s',0.0,'worst_phase_rms_mismatch_ratio',0.0, ...
    'worst_negative_sequence_ratio',0.0,'minimum_transient_pf',0.0, ...
    'worst_current_tracking_rms_A',0.0);
end

function value = max_abs_difference(a,b)
if numel(a) ~= numel(b)
    value = inf;
else
    value = max(abs(double(a(:))-double(b(:))));
end
end

function [value,rightIndex] = lookup_trace(queryTime,time,power)
queryTime = reshape(queryTime,1,[]);
time = reshape(time,1,[]);
power = reshape(power,1,[]);
n = numel(time);
value = zeros(size(queryTime));
rightIndex = ones(size(queryTime));
k = 2;
for j = 1:numel(queryTime)
    query = queryTime(j);
    if query <= time(1)
        value(j) = power(1);
        rightIndex(j) = 1;
        continue;
    end
    while k <= n && query > time(k)
        k = k+1;
    end
    if k > n
        value(j) = power(n);
        rightIndex(j) = n+1;
    else
        dt = max(time(k)-time(k-1),1.0e-9);
        blend = min(max((query-time(k-1))/dt,0.0),1.0);
        value(j) = power(k-1)+blend*(power(k)-power(k-1));
        rightIndex(j) = k;
    end
end
end

function write_figure(cases,labels,fileName)
colors = [0.12 0.12 0.12; 0.78 0.32 0.12; 0.05 0.43 0.67];
f = figure('Visible','off','Color','w','Position',[100 100 1400 850]);
layout = tiledlayout(2,2,'TileSpacing','compact','Padding','compact');

ax = nexttile(layout); hold(ax,'on');
lineHandle = gobjects(3,1);
for k = 1:3
    lineHandle(k) = plot(ax,cases{k}.data.tArm,cases{k}.data.armEnvelope, ...
        'Color',colors(k,:),'LineWidth',0.9);
    plot(ax,cases{k}.result.arm_current_raw_peak_time_s, ...
        cases{k}.result.arm_current_raw_peak_A,'o', ...
        'Color',colors(k,:),'MarkerFaceColor',colors(k,:), ...
        'HandleVisibility','off');
end
yline(ax,1200,'--','1200 A acceptance'); xlim(ax,[0.24 0.32]);
ylabel(ax,'Raw arm envelope (A)'); title(ax,'All six raw arm currents');
legend(ax,lineHandle,labels,'Location','northwest'); grid(ax,'on');

ax = nexttile(layout); hold(ax,'on');
for k = 1:3
    plot(ax,cases{k}.data.t,cases{k}.data.dbg(:,33), ...
        'Color',colors(k,:),'LineWidth',0.9);
end
yline(ax,792,'--'); yline(ax,808,'--'); xlim(ax,[0.22 0.32]);
ylabel(ax,'LVdc (V)'); title(ax,'LVdc regulation'); grid(ax,'on');

ax = nexttile(layout); hold(ax,'on');
for k = 1:3
    plot(ax,cases{k}.data.t,cases{k}.data.dbg(:,243)/1.0e3, ...
        'Color',colors(k,:),'LineWidth',0.9);
end
xlim(ax,[0.22 0.32]); ylabel(ax,'MVDC (kV)');
title(ax,'No dedicated MVDC capacitor'); grid(ax,'on');

ax = nexttile(layout); hold(ax,'on');
for k = 1:3
    plot(ax,cases{k}.data.t,cases{k}.data.dbg(:,65)/1.0e3, ...
        'Color',colors(k,:),'LineWidth',0.9);
end
xlim(ax,[0.22 0.32]); ylabel(ax,'FBSM preview target (kJ)');
title(ax,'Single changed mechanism'); grid(ax,'on');
xlabel(layout,'Continuous simulation time (s)');
title(layout,'Golden baseline, rejected F1, and fixed-forecast candidate B');
exportgraphics(f,fileName,'Resolution',180);
close(f);
end
