function summary = rebuild_v003_ac_semantics_summary()
%REBUILD_V003_AC_SEMANTICS_SUMMARY Recompute S from three-phase RMS data.

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);
outDir = fullfile(repoRoot,'results','physical_baseline_v003','ac_semantics');
ids = {'A0_frozen_current_v001','A1_analytical_phase_v001', ...
    'A2_vll_conversion_v001','A3_phase_to_ground_v001'};
metrics = struct([]);
for k = 1:numel(ids)
    compactFile = fullfile(outDir,[ids{k} '_compact.mat']);
    saved = load(compactFile,'caseMetrics','trace','manifest');
    caseMetrics = correct_apparent_power(saved.caseMetrics);
    trace = saved.trace;
    manifest = saved.manifest;
    manifest.metrics = caseMetrics;
    manifest.apparent_power_definition = ...
        'sqrt(3)*Vll_rms*sqrt(mean([IrmsA^2 IrmsB^2 IrmsC^2]))';
    save(compactFile,'caseMetrics','trace','manifest','-v7.3');
    writetable(struct2table(caseMetrics,'AsArray',true), ...
        fullfile(outDir,[ids{k} '_metrics.csv']));
    write_json(fullfile(outDir,[ids{k} '_manifest.json']),manifest);
    if k == 1
        metrics = repmat(caseMetrics,numel(ids),1);
    else
        metrics(k) = orderfields(caseMetrics,metrics(1));
    end
end

summary = struct2table(metrics);
writetable(summary,fullfile(outDir,'ac_semantics_summary.csv'));
write_json(fullfile(outDir,'ac_semantics_summary.json'), ...
    struct('schema','v003_ac_semantics_summary_v1','cases',{metrics}));
plot_comparison(summary,fullfile(outDir,'ac_semantics_comparison.png'));
disp(summary(:,{'case_id','Iline_rms_A','Pgrid_true_W','Qgrid_true_var', ...
    'S_ll_VA','PF_true','Ptrue_over_S','power_bound_pass'}));
end

function m = correct_apparent_power(m)
phaseRms = [m.iA_rms_A m.iB_rms_A m.iC_rms_A];
m.Iline_rms_A = sqrt(mean(phaseRms.^2));
m.S_ll_VA = sqrt(3.0)*m.Vll_rms_V*m.Iline_rms_A;
m.PF_from_ll = m.Pgrid_true_W/max(m.S_ll_VA,1.0);
m.Ptrue_over_S = abs(m.Pgrid_true_W)/max(m.S_ll_VA,1.0);
m.Ppseudo_over_S = abs(m.Pgrid_pseudo_W)/max(m.S_ll_VA,1.0);
m.power_bound_pass = abs(m.Pgrid_true_W) <= 1.02*m.S_ll_VA;
end

function plot_comparison(summary,fileName)
fig = figure('Visible','off','Color','w','Position',[100 100 1300 700]);
tiledlayout(fig,1,2,'Padding','compact','TileSpacing','compact');
nexttile; grid on; hold on;
b = bar(categorical(summary.case_id), ...
    [summary.Pgrid_pseudo_W summary.Pgrid_true_W summary.Pgrid_block_W]/1e6);
b(1).FaceColor = [0.75 0.20 0.15];
b(2).FaceColor = [0.10 0.45 0.75];
b(3).FaceColor = [0.20 0.20 0.20];
ylabel('Power (MW)');
legend('Pseudo','True abc','P/Q block','Location','best');
title('Grid power semantics');
nexttile; grid on; hold on;
bar(categorical(summary.case_id), ...
    [summary.Ptrue_over_S summary.Ppseudo_over_S]);
yline(1.02,'r--','|P| <= 1.02 S');
ylabel('Power / apparent-power bound');
legend('|P true|/S','|P pseudo|/S','Location','best');
title('Physical consistency');
exportgraphics(fig,fileName,'Resolution',180);
close(fig);
end

function write_json(fileName,value)
fid = fopen(fileName,'wt');
if fid < 0
    error('V003:ACRebuild:Write','Cannot write %s.',fileName);
end
cleanup = onCleanup(@() fclose(fid)); %#ok<NASGU>
fprintf(fid,'%s\n',jsonencode(value,'PrettyPrint',true));
end
