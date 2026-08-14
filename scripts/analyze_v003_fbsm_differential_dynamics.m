function [identification,bestByArm] = ...
    analyze_v003_fbsm_differential_dynamics(repoRoot,caseId)
%ANALYZE_V003_FBSM_DIFFERENTIAL_DYNAMICS Identify module-level dynamics.

if nargin < 1 || strlength(string(repoRoot)) == 0
    repoRoot = fileparts(fileparts(mfilename('fullpath')));
end
if nargin < 2 || strlength(string(caseId)) == 0
    caseId = 'E13_no_mvdc_interval_charge_sorting_startup_12ms';
end
caseId = char(string(caseId));
caseTag = lower(regexp(caseId,'^[A-Za-z0-9]+','match','once'));
resultFile = fullfile(repoRoot,'results','repaired_v003',caseId, ...
    [caseId '.mat']);
assert(isfile(resultFile),'V003:FbsmDiff:MissingResult', ...
    'Missing result: %s',resultFile);
loaded = load(resultFile,'data');
data = loaded.data;

armNames = {'AP','AL','BP','BL','CP','CL'};
stateDbgColumns = [145 149 153 157 161 165];
moduleCount = 22;
capacitance = 1.8e-3;
tCap = data.tVcap;
tStep = tCap(1:end-1);
dt = diff(tCap);
[tDbg,dbgIndex] = unique(data.t,'last');
dbg = data.dbg(dbgIndex,:);
[tArm,armIndex] = unique(data.tArm,'last');
armCurrent = data.arm(armIndex,:);
gateLags = -3:3;
currentModes = {'start','end','trapezoid'};
rows = repmat(struct(),6*numel(gateLags)*numel(currentModes),1);
row = 0;

for arm = 1:6
    columns = (arm-1)*moduleCount+(1:moduleCount);
    voltage = data.vcap(:,columns);
    derivative = diff(voltage,1,1)./dt;
    measuredDifferential = derivative-mean(derivative,2);
    centeredVoltage = voltage(1:end-1,:)-mean(voltage(1:end-1,:),2);
    measuredVariance = mean(centeredVoltage.^2,2);
    measuredVarianceDerivative = [diff(measuredVariance)./dt(1:end-1);NaN];

    packed = interp1(tDbg,dbg(:,stateDbgColumns(arm)), ...
        tStep,'previous','extrap');
    packed = uint32(max(round(packed),0));
    state = false(numel(tStep),moduleCount);
    for module = 1:moduleCount
        state(:,module) = bitget(packed,module) > 0;
    end
    current = interp1(tArm,armCurrent(:,arm),tCap,'linear','extrap');

    for lag = gateLags
        stateIndex = min(max((1:numel(tStep))'+lag,1),numel(tStep));
        shiftedState = double(state(stateIndex,:));
        centeredState = shiftedState-mean(shiftedState,2);
        for modeIndex = 1:numel(currentModes)
            row = row+1;
            if modeIndex == 1
                intervalCurrent = current(1:end-1);
            elseif modeIndex == 2
                intervalCurrent = current(2:end);
            else
                intervalCurrent = 0.5*(current(1:end-1)+current(2:end));
            end
            predictedDifferential = centeredState.* ...
                (intervalCurrent/capacitance);
            measuredCapCurrent = capacitance*derivative;
            predictedCapCurrent = shiftedState.*intervalCurrent;
            sampleMask = tStep >= 0.50e-3 & abs(intervalCurrent) >= 5.0;
            moduleMask = repmat(sampleMask,1,moduleCount);
            x = predictedDifferential(moduleMask);
            y = measuredDifferential(moduleMask);
            [gain,differentialCorrelation,differentialRmse] = ...
                linear_fit_metrics(x,y);

            predictedVarianceDerivative = 2.0/double(moduleCount)*sum( ...
                centeredVoltage.*predictedDifferential,2);
            varianceMask = sampleMask & isfinite(measuredVarianceDerivative);
            xv = predictedVarianceDerivative(varianceMask);
            yv = measuredVarianceDerivative(varianceMask);
            [varianceGain,varianceCorrelation,varianceRmse] = ...
                linear_fit_metrics(xv,yv);
            directMask = repmat(sampleMask,1,moduleCount);
            [directGain,directCorrelation,directRmse] = ...
                linear_fit_metrics(predictedCapCurrent(directMask), ...
                measuredCapCurrent(directMask));
            bypassMask = directMask & shiftedState < 0.5;
            rows(row).arm = string(armNames{arm});
            rows(row).gate_lag_samples = lag;
            rows(row).current_mode = string(currentModes{modeIndex});
            rows(row).differential_gain = gain;
            rows(row).differential_correlation = differentialCorrelation;
            rows(row).differential_rmse_Vps = differentialRmse;
            rows(row).variance_derivative_gain = varianceGain;
            rows(row).variance_derivative_correlation = varianceCorrelation;
            rows(row).variance_derivative_rmse_V2ps = varianceRmse;
            rows(row).variance_sign_agreement = mean(sign(xv) == sign(yv));
            rows(row).direct_cap_current_gain = directGain;
            rows(row).direct_cap_current_correlation = directCorrelation;
            rows(row).direct_cap_current_rmse_A = directRmse;
            rows(row).bypass_cap_current_mean_A = mean( ...
                measuredCapCurrent(bypassMask));
            rows(row).bypass_cap_current_rms_A = sqrt(mean( ...
                measuredCapCurrent(bypassMask).^2));
            rows(row).sample_count = sum(sampleMask);
        end
    end
end
identification = struct2table(rows);

bestRows = repmat(struct(),6,1);
for arm = 1:6
    armMask = identification.arm == string(armNames{arm});
    armTable = identification(armMask,:);
    [~,bestIndex] = max(armTable.differential_correlation);
    bestRows(arm).arm = string(armNames{arm});
    bestRows(arm).gate_lag_samples = armTable.gate_lag_samples(bestIndex);
    bestRows(arm).current_mode = armTable.current_mode(bestIndex);
    bestRows(arm).differential_gain = ...
        armTable.differential_gain(bestIndex);
    bestRows(arm).differential_correlation = ...
        armTable.differential_correlation(bestIndex);
    bestRows(arm).variance_derivative_correlation = ...
        armTable.variance_derivative_correlation(bestIndex);
    bestRows(arm).variance_sign_agreement = ...
        armTable.variance_sign_agreement(bestIndex);
end
bestByArm = struct2table(bestRows);
[moduleResidual,windowResidual,gateExecution,residualTimeline] = ...
    identify_module_residuals(data,bestByArm,armNames, ...
    stateDbgColumns,moduleCount,capacitance);
transitionBlend = identify_transition_blend(data,armNames, ...
    stateDbgColumns,moduleCount,capacitance);

outDir = fullfile(repoRoot,'results','repaired_v003', ...
    ['no_mvdc_' caseTag '_rootcause']);
if ~exist(outDir,'dir')
    mkdir(outDir);
end
writetable(identification,fullfile(outDir, ...
    [caseTag '_fbsm_differential_identification.csv']));
writetable(bestByArm,fullfile(outDir, ...
    [caseTag '_fbsm_differential_best.csv']));
writetable(moduleResidual,fullfile(outDir, ...
    [caseTag '_fbsm_module_residual.csv']));
writetable(windowResidual,fullfile(outDir, ...
    [caseTag '_fbsm_residual_by_startup_state.csv']));
writetable(gateExecution,fullfile(outDir, ...
    [caseTag '_fbsm_gate_execution_guard.csv']));
writetable(transitionBlend,fullfile(outDir, ...
    [caseTag '_fbsm_transition_blend.csv']));

figureHandle = figure('Color','w','Position',[100 80 1500 760]);
tiledlayout(2,3,'TileSpacing','compact','Padding','compact');
for arm = 1:6
    nexttile;
    armMask = identification.arm == string(armNames{arm}) & ...
        identification.current_mode == "trapezoid";
    armTable = identification(armMask,:);
    plot(armTable.gate_lag_samples, ...
        armTable.differential_correlation,'o-','LineWidth',1.1); hold on;
    plot(armTable.gate_lag_samples, ...
        armTable.variance_derivative_correlation,'s-','LineWidth',1.1);
    yline(0,'k--'); grid on; ylim([-1 1]);
    xlabel('Gate-state lag (samples)'); ylabel('Correlation');
    title([armNames{arm} ' differential dynamics']);
    legend('module derivative','variance derivative','Location','best');
end
plotFile = fullfile(outDir, ...
    [caseTag '_fbsm_differential_identification.png']);
exportgraphics(figureHandle,plotFile,'Resolution',180);
close(figureHandle);

residualFigure = figure('Color','w','Position',[120 100 1400 620]);
tiledlayout(2,3,'TileSpacing','compact','Padding','compact');
for arm = 1:6
    nexttile;
    armRows = moduleResidual(moduleResidual.arm == string(armNames{arm}),:);
    yyaxis left;
    stem(armRows.module,armRows.integrated_residual_V,'filled');
    ylabel('Integrated model residual (V)');
    yyaxis right;
    plot(armRows.module,armRows.measured_centered_change_V, ...
        'o-','LineWidth',1.0);
    ylabel('Measured centered voltage change (V)');
    grid on; xlabel('Module index'); title([armNames{arm} ' residual bias']);
end
residualPlotFile = fullfile(outDir, ...
    [caseTag '_fbsm_module_residual.png']);
exportgraphics(residualFigure,residualPlotFile,'Resolution',180);
close(residualFigure);

timelineFigure = figure('Color','w','Position',[140 110 1400 620]);
tiledlayout(2,3,'TileSpacing','compact','Padding','compact');
for arm = 1:6
    nexttile;
    plot(residualTimeline.time,residualTimeline.cumulative(:,arm), ...
        'LineWidth',1.1); hold on;
    xline(residualTimeline.breaker_close_time_s,'k:');
    yline(0,'k--'); grid on;
    xlabel('Time (s)'); ylabel('Cumulative residual (V)');
    title(sprintf('%s module %d residual',armNames{arm}, ...
        residualTimeline.module(arm)));
end
timelinePlotFile = fullfile(outDir, ...
    [caseTag '_fbsm_residual_timeline.png']);
exportgraphics(timelineFigure,timelinePlotFile,'Resolution',180);
close(timelineFigure);

fprintf('%s FBSM differential identification\n',caseId);
disp(bestByArm);
fprintf('Plot: %s\n',plotFile);
fprintf('Residual plot: %s\n',residualPlotFile);
fprintf('Residual timeline: %s\n',timelinePlotFile);
end

function transitionBlend = identify_transition_blend(data,armNames, ...
    stateDbgColumns,moduleCount,capacitance)
tCap = data.tVcap;
tStep = tCap(1:end-1);
dt = diff(tCap);
[tDbg,dbgIndex] = unique(data.t,'last');
dbg = data.dbg(dbgIndex,:);
[tArm,armIndex] = unique(data.tArm,'last');
armCurrent = data.arm(armIndex,:);
betaSet = (0.0:0.05:1.0).';
rows = repmat(struct(),6*numel(betaSet),1);
row = 0;
for arm = 1:6
    columns = (arm-1)*moduleCount+(1:moduleCount);
    voltage = data.vcap(:,columns);
    derivative = diff(voltage,1,1)./dt;
    measuredDifferential = derivative-mean(derivative,2);
    measuredCapCurrent = capacitance*derivative;
    packed = interp1(tDbg,dbg(:,stateDbgColumns(arm)), ...
        tStep,'previous','extrap');
    packed = uint32(max(round(packed),0));
    state = false(numel(tStep),moduleCount);
    for module = 1:moduleCount
        state(:,module) = bitget(packed,module) > 0;
    end
    stateNow = double(state);
    statePrevious = [stateNow(1,:);stateNow(1:end-1,:)];
    current = interp1(tArm,armCurrent(:,arm),tCap,'linear','extrap');
    intervalCurrent = 0.5*(current(1:end-1)+current(2:end));
    sampleMask = tStep >= 0.50e-3 & abs(intervalCurrent) >= 5.0;
    allMask = repmat(sampleMask,1,moduleCount);
    for beta = betaSet.'
        row = row+1;
        effectiveState = (1.0-beta)*statePrevious+beta*stateNow;
        centeredState = effectiveState-mean(effectiveState,2);
        predictedDifferential = centeredState.* ...
            (intervalCurrent/capacitance);
        [differentialGain,differentialCorrelation,differentialRmse] = ...
            linear_fit_metrics(predictedDifferential(allMask), ...
            measuredDifferential(allMask));
        predictedCapCurrent = effectiveState.*intervalCurrent;
        [directGain,directCorrelation,directRmse] = ...
            linear_fit_metrics(predictedCapCurrent(allMask), ...
            measuredCapCurrent(allMask));
        rows(row).arm = string(armNames{arm});
        rows(row).new_state_fraction = beta;
        rows(row).differential_gain = differentialGain;
        rows(row).differential_correlation = differentialCorrelation;
        rows(row).differential_rmse_Vps = differentialRmse;
        rows(row).direct_gain = directGain;
        rows(row).direct_correlation = directCorrelation;
        rows(row).direct_rmse_A = directRmse;
    end
end
transitionBlend = struct2table(rows);
end

function [moduleResidual,windowResidual,gateExecution,timeline] = ...
    identify_module_residuals(data,bestByArm, ...
    armNames,stateDbgColumns,moduleCount,capacitance)
tCap = data.tVcap;
tStep = tCap(1:end-1);
dt = diff(tCap);
[tDbg,dbgIndex] = unique(data.t,'last');
dbg = data.dbg(dbgIndex,:);
[tArm,armIndex] = unique(data.tArm,'last');
armCurrent = data.arm(armIndex,:);
rows = repmat(struct(),6*moduleCount,1);
windowRows = repmat(struct(),6*moduleCount*10,1);
windowRow = 0;
executionRows = repmat(struct(),6*moduleCount*4,1);
executionRow = 0;
residualByArm = cell(6,1);
startupMode = round(interp1(tDbg,dbg(:,184),tStep,'previous','extrap'));
breaker = interp1(tDbg,dbg(:,185),tStep,'previous','extrap');
closeIndex = find(breaker >= 0.5,1,'first');
if isempty(closeIndex)
    breakerCloseTime = NaN;
else
    breakerCloseTime = tStep(closeIndex);
end
for arm = 1:6
    columns = (arm-1)*moduleCount+(1:moduleCount);
    voltage = data.vcap(:,columns);
    derivative = diff(voltage,1,1)./dt;
    measuredDifferential = derivative-mean(derivative,2);
    packed = interp1(tDbg,dbg(:,stateDbgColumns(arm)), ...
        tStep,'previous','extrap');
    packed = uint32(max(round(packed),0));
    state = false(numel(tStep),moduleCount);
    for module = 1:moduleCount
        state(:,module) = bitget(packed,module) > 0;
    end
    lag = bestByArm.gate_lag_samples(arm);
    stateIndex = min(max((1:numel(tStep))'+lag,1),numel(tStep));
    shiftedState = double(state(stateIndex,:));
    centeredState = shiftedState-mean(shiftedState,2);
    current = interp1(tArm,armCurrent(:,arm),tCap,'linear','extrap');
    mode = bestByArm.current_mode(arm);
    if mode == "start"
        intervalCurrent = current(1:end-1);
    elseif mode == "end"
        intervalCurrent = current(2:end);
    else
        intervalCurrent = 0.5*(current(1:end-1)+current(2:end));
    end
    predictedDifferential = centeredState.* ...
        (intervalCurrent/capacitance);
    gain = bestByArm.differential_gain(arm);
    residual = measuredDifferential-gain*predictedDifferential;
    residualByArm{arm} = residual;
    measuredCentered = voltage-mean(voltage,2);
    measuredCapCurrent = capacitance*derivative;
    previousState = [shiftedState(1,:);shiftedState(1:end-1,:)];
    turnOn = shiftedState > 0.5 & previousState < 0.5;
    turnOff = shiftedState < 0.5 & previousState > 0.5;
    transition = turnOn | turnOff;
    for module = 1:moduleCount
        row = (arm-1)*moduleCount+module;
        rows(row).arm = string(armNames{arm});
        rows(row).module = module;
        rows(row).mean_residual_Vps = mean(residual(:,module));
        rows(row).integrated_residual_V = sum(residual(:,module).*dt);
        rows(row).predicted_centered_change_V = sum( ...
            gain*predictedDifferential(:,module).*dt);
        rows(row).measured_centered_change_V = ...
            measuredCentered(end,module)-measuredCentered(1,module);
        rows(row).closure_error_V = ...
            rows(row).measured_centered_change_V- ...
            rows(row).predicted_centered_change_V- ...
            rows(row).integrated_residual_V;
        rows(row).insertion_duty = mean(shiftedState(:,module));
        rows(row).gate_transition_count = sum(transition(:,module));
        rows(row).turn_on_count = sum(turnOn(:,module));
        rows(row).turn_off_count = sum(turnOff(:,module));
        rows(row).integrated_transition_residual_V = sum( ...
            residual(transition(:,module),module).*dt(transition(:,module)));
        rows(row).integrated_steady_residual_V = sum( ...
            residual(~transition(:,module),module).*dt(~transition(:,module)));
        rows(row).integrated_turn_on_residual_V = sum( ...
            residual(turnOn(:,module),module).*dt(turnOn(:,module)));
        rows(row).integrated_turn_off_residual_V = sum( ...
            residual(turnOff(:,module),module).*dt(turnOff(:,module)));
        insertedMask = shiftedState(:,module) > 0.5 & ...
            ~transition(:,module) & abs(intervalCurrent) >= 5.0;
        bypassMask = shiftedState(:,module) < 0.5 & ...
            ~transition(:,module);
        xInserted = intervalCurrent(insertedMask);
        yInserted = measuredCapCurrent(insertedMask,module);
        [insertedGain,insertedCorrelation,insertedRmse] = ...
            linear_fit_metrics(xInserted,yInserted);
        rows(row).inserted_current_gain = insertedGain;
        rows(row).inserted_current_correlation = insertedCorrelation;
        rows(row).inserted_current_rmse_A = insertedRmse;
        rows(row).inserted_current_bias_A = mean( ...
            yInserted-insertedGain*xInserted);
        rows(row).bypass_current_mean_A = mean( ...
            measuredCapCurrent(bypassMask,module));
        rows(row).bypass_current_rms_A = sqrt(mean( ...
            measuredCapCurrent(bypassMask,module).^2));
        for guard = 0:3
            nearTransition = transition(:,module);
            for shift = 1:guard
                nearTransition = nearTransition | ...
                    [false(shift,1);transition(1:end-shift,module)] | ...
                    [transition(shift+1:end,module);false(shift,1)];
            end
            insertedGuard = shiftedState(:,module) > 0.5 & ...
                ~nearTransition & abs(intervalCurrent) >= 5.0;
            bypassGuard = shiftedState(:,module) < 0.5 & ...
                ~nearTransition;
            [guardGain,guardCorrelation,guardRmse] = ...
                linear_fit_metrics(intervalCurrent(insertedGuard), ...
                measuredCapCurrent(insertedGuard,module));
            executionRow = executionRow+1;
            executionRows(executionRow).arm = string(armNames{arm});
            executionRows(executionRow).module = module;
            executionRows(executionRow).transition_guard_samples = guard;
            executionRows(executionRow).inserted_current_gain = guardGain;
            executionRows(executionRow).inserted_current_correlation = ...
                guardCorrelation;
            executionRows(executionRow).inserted_current_rmse_A = guardRmse;
            executionRows(executionRow).bypass_current_mean_A = mean( ...
                measuredCapCurrent(bypassGuard,module));
            executionRows(executionRow).bypass_current_rms_A = sqrt(mean( ...
                measuredCapCurrent(bypassGuard,module).^2));
            executionRows(executionRow).inserted_sample_count = ...
                sum(insertedGuard);
            executionRows(executionRow).bypass_sample_count = ...
                sum(bypassGuard);
        end
        modes = unique(startupMode(:)).';
        for mode = modes
            mask = startupMode == mode;
            windowRow = windowRow+1;
            windowRows(windowRow).arm = string(armNames{arm});
            windowRows(windowRow).module = module;
            windowRows(windowRow).startup_state = mode;
            windowRows(windowRow).startup_state_name = ...
                startup_state_name(mode);
            windowRows(windowRow).start_s = min(tStep(mask));
            windowRows(windowRow).end_s = max(tStep(mask)+dt(mask));
            windowRows(windowRow).integrated_residual_V = sum( ...
                residual(mask,module).*dt(mask));
            windowRows(windowRow).transition_residual_V = sum( ...
                residual(mask & transition(:,module),module).* ...
                dt(mask & transition(:,module)));
            windowRows(windowRow).steady_residual_V = sum( ...
                residual(mask & ~transition(:,module),module).* ...
                dt(mask & ~transition(:,module)));
        end
    end
end
moduleResidual = struct2table(rows);
windowResidual = struct2table(windowRows(1:windowRow));
gateExecution = struct2table(executionRows(1:executionRow));
timeline.time = tCap(2:end);
timeline.module = zeros(1,6);
timeline.cumulative = zeros(numel(dt),6);
timeline.breaker_close_time_s = breakerCloseTime;
for arm = 1:6
    armRows = moduleResidual(moduleResidual.arm == string(armNames{arm}),:);
    [~,topIndex] = max(abs(armRows.integrated_residual_V));
    module = armRows.module(topIndex);
    timeline.module(arm) = module;
    timeline.cumulative(:,arm) = cumsum( ...
        residualByArm{arm}(:,module).*dt);
end
end

function name = startup_state_name(state)
names = ["S0_PARAM_CHECK","S1_CONTROLLER_PRIME", ...
    "S2_ARM_VOLTAGE_MATCH","S3_AC_CONNECT", ...
    "S4_MMC_CURRENT_RAMP","S5_MMC_ENERGY_SETTLE", ...
    "S6_DAB_ZERO_TRANSFER","S7_DAB_POWER_RAMP", ...
    "S8_LOAD_RAMP","S9_NORMAL"];
index = round(state)+1;
if index >= 1 && index <= numel(names)
    name = names(index);
else
    name = "UNKNOWN";
end
end

function [gain,correlation,rmse] = linear_fit_metrics(x,y)
x = x(:);
y = y(:);
gain = sum(x.*y)/max(sum(x.*x),eps);
xCentered = x-mean(x);
yCentered = y-mean(y);
correlation = sum(xCentered.*yCentered)/max( ...
    sqrt(sum(xCentered.^2)*sum(yCentered.^2)),eps);
rmse = sqrt(mean((y-gain*x).^2));
end
