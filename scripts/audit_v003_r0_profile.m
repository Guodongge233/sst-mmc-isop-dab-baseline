function result = audit_v003_r0_profile()
% Audit the exact physical CPL profile used by the W7 R0 case.
repoRoot = fileparts(fileparts(mfilename('fullpath')));
cfg = v003_repaired_cases('R0_repaired_no_preview');
trace = cfg.actual;
t = (0:50e-6:cfg.stopTime_s).';
p = zeros(size(t));
for k = 1:numel(t)
    [current,~] = Actual_Load_Trace_v003_phase01( ...
        t(k),800.0,double(trace.profileEnable),trace.breakCount, ...
        trace.breakTime_s,trace.breakRamp_s,trace.breakPower_W, ...
        0.0,trace.P0_W,trace.P1_W,trace.start_s,trace.ramp_s, ...
        trace.stepTime_s,trace.stepWidth_s,trace.stepPower_W, ...
        trace.Pmax_W);
    p(k) = 800.0*current;
end

result = struct();
result.case_id = cfg.id;
result.preview_enable = cfg.previewEnable;
result.startup_max_W = max(p(t <= 0.200));
result.stage_0p3MW_mean_W = mean(p(t >= 0.240 & t <= 0.290));
result.stage_1p2MW_mean_W = mean(p(t >= 0.320 & t <= 0.370));
result.stage_2p4MW_mean_W = mean(p(t >= 0.500 & t <= 0.670));
result.recovery_1p6MW_mean_W = mean(p(t >= 0.740 & t <= 0.900));
result.peak_W = max(p);
result.pass = result.preview_enable == 0.0 && ...
    abs(result.startup_max_W) <= 1.0 && ...
    abs(result.stage_0p3MW_mean_W-0.30e6) <= 1.0 && ...
    abs(result.stage_1p2MW_mean_W-1.20e6) <= 1.0 && ...
    abs(result.stage_2p4MW_mean_W-2.40e6) <= 1.0 && ...
    abs(result.recovery_1p6MW_mean_W-1.60e6) <= 1.0;
assert(result.pass,'V003:W7:ProfileContract', ...
    'R0 physical task profile does not match its staged-power contract.');

outDir = fullfile(repoRoot,'results','repaired_v003','R0_profile_contract');
if exist(outDir,'dir') ~= 7
    mkdir(outDir);
end
keep = unique([1:20:numel(t) numel(t)]);
writetable(table(t(keep),p(keep), ...
    'VariableNames',{'time_s','Pload_W'}), ...
    fullfile(outDir,'R0_profile_trace.csv'));
writetable(struct2table(result,'AsArray',true), ...
    fullfile(outDir,'R0_profile_metrics.csv'));

fig = figure('Visible','off','Color','w','Position',[100 100 980 420]);
plot(t,p/1e6,'Color',[0.05 0.35 0.70],'LineWidth',1.5);
grid on;
xlim([0 cfg.stopTime_s]);
ylim([-0.05 2.55]);
xlabel('Time (s)');
ylabel('Physical load power (MW)');
title('W7 R0 independent physical CPL trajectory');
exportgraphics(fig,fullfile(outDir,'R0_profile.png'),'Resolution',180);
close(fig);
end
