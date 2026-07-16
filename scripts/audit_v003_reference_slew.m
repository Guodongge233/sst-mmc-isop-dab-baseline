function report = audit_v003_reference_slew(writeArtifacts)
%AUDIT_V003_REFERENCE_SLEW Reproduce the abc-slew power execution defect.
if nargin < 1
    writeArtifacts = true;
end

dt = 1.0e-6;
t = (0.0:dt:0.080).';
theta = 2.0*pi*50.0*t;
iPeak = 420.0;
rate = 20.0e3;
target = [iPeak*sin(theta), ...
    iPeak*sin(theta-2.0*pi/3.0), ...
    iPeak*sin(theta+2.0*pi/3.0)];

old = zeros(size(target));
new = zeros(size(target));
dHold = 0.0;
qHold = 0.0;
for k = 2:numel(t)
    maxStep = rate*dt;
    old(k,:) = old(k-1,:)+limit_vector( ...
        target(k,:)-old(k-1,:),maxStep);

    [alphaTarget,betaTarget] = abc_to_alpha_beta(target(k,:));
    s = sin(theta(k));
    c = cos(theta(k));
    dTarget = s*alphaTarget-c*betaTarget;
    qTarget = c*alphaTarget+s*betaTarget;
    dHold = dHold+limit_scalar_local(dTarget-dHold,maxStep);
    qHold = qHold+limit_scalar_local(qTarget-qHold,maxStep);
    alpha = dHold*s+qHold*c;
    beta = -dHold*c+qHold*s;
    new(k,:) = alpha_beta_to_abc(alpha,beta);
end

settled = t >= 0.040;
oldVector = vector_magnitude(old);
newVector = vector_magnitude(new);
report = struct();
report.schema = 'v003_reference_slew_audit_v1';
report.target_peak_A = iPeak;
report.grid_frequency_Hz = 50.0;
report.slew_rate_A_per_s = rate;
report.required_sinusoidal_slope_A_per_s = 2.0*pi*50.0*iPeak;
report.old_vector_mean_A = mean(oldVector(settled));
report.new_vector_mean_A = mean(newVector(settled));
report.old_tracking_rms_A = rms(old(settled,:)-target(settled,:),'all');
report.new_tracking_rms_A = rms(new(settled,:)-target(settled,:),'all');
report.pass = report.new_vector_mean_A > 0.995*iPeak && ...
    report.new_tracking_rms_A < 0.5 && ...
    report.old_tracking_rms_A > 100.0;

if writeArtifacts
    repoRoot = fileparts(fileparts(mfilename('fullpath')));
    outDir = fullfile(repoRoot,'results','repaired_v003', ...
        'R0_repaired_no_preview');
    if ~exist(outDir,'dir')
        mkdir(outDir);
    end
    writetable(struct2table(report,'AsArray',true),fullfile(outDir, ...
        'R0_reference_slew_contract.csv'));
    fig = figure('Visible','off','Color','w','Position',[80 80 1050 620]);
    layout = tiledlayout(fig,2,1,'TileSpacing','compact','Padding','compact');
    nexttile(layout);
    plot(t,target(:,1),'k','LineWidth',1.1); hold on;
    plot(t,old(:,1),'Color',[0.85 0.33 0.10]);
    plot(t,new(:,1),'Color',[0.00 0.45 0.74]);
    grid on; ylabel('Phase-A reference (A)');
    legend('Target','Old abc slew','New dq slew','Location','best');
    nexttile(layout);
    plot(t,oldVector,'Color',[0.85 0.33 0.10]); hold on;
    plot(t,newVector,'Color',[0.00 0.45 0.74]);
    yline(iPeak,'k--');
    grid on; xlabel('Time (s)'); ylabel('Current-vector magnitude (A)');
    legend('Old abc slew','New dq slew','Target','Location','best');
    title(layout,'MMC current-reference slew execution contract');
    exportgraphics(fig,fullfile(outDir, ...
        'R0_reference_slew_contract.png'),'Resolution',180);
    close(fig);
end
end

function y = limit_vector(x,limit)
y = min(max(x,-limit),limit);
end

function y = limit_scalar_local(x,limit)
y = min(max(x,-limit),limit);
end

function [alpha,beta] = abc_to_alpha_beta(x)
alpha = (2.0/3.0)*(x(1)-0.5*x(2)-0.5*x(3));
beta = (2.0/3.0)*(sqrt(3.0)/2.0)*(x(2)-x(3));
end

function x = alpha_beta_to_abc(alpha,beta)
x = [alpha, ...
    -0.5*alpha+(sqrt(3.0)/2.0)*beta, ...
    -0.5*alpha-(sqrt(3.0)/2.0)*beta];
end

function magnitude = vector_magnitude(x)
alpha = (2.0/3.0)*(x(:,1)-0.5*x(:,2)-0.5*x(:,3));
beta = (2.0/3.0)*(sqrt(3.0)/2.0)*(x(:,2)-x(:,3));
magnitude = sqrt(alpha.^2+beta.^2);
end
