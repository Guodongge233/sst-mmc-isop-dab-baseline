function [stateMinus,stateSame,statePlus,insertedByCount,swapApplied] = ...
    v003_bounded_arm_state_candidates( ...
    vc,iBalance,iArmPhysical,statePrevious,N)
%#codegen
% Build the only three states executable from the previous insertion count.
% Count changes toggle one module. At constant count, one balancing swap is
% allowed when its inserted-voltage step and measured arm current are both
% bounded. iBalance predicts the current sign at physical gate execution.

v = zeros(1,N);
state = zeros(1,N);
for k = 1:N
    v(k) = real(vc(k));
    state(k) = double(real(statePrevious(k)) >= 0.5);
end
nPrevious = int32(round(sum(state)));

if real(iBalance) >= 0.0
    score = v;
else
    score = -v;
end
[~,priority] = sort(score,'ascend');

stateMinus = state;
stateSame = state;
statePlus = state;
bestBypassed = int32(0);
worstInserted = int32(0);
for rank = 1:N
    candidate = priority(rank);
    if bestBypassed == 0 && state(candidate) < 0.5
        bestBypassed = int32(candidate);
    end
    candidate = priority(N-rank+1);
    if worstInserted == 0 && state(candidate) >= 0.5
        worstInserted = int32(candidate);
    end
end

if nPrevious > 0 && worstInserted > 0
    stateMinus(worstInserted) = 0.0;
end
if nPrevious < N && bestBypassed > 0
    statePlus(bestBypassed) = 1.0;
end

swapApplied = 0.0;
if nPrevious > 0 && nPrevious < N && ...
        bestBypassed > 0 && worstInserted > 0
    meanVoltage = max(sum(abs(v))/double(N),50.0);
    balanceImprovement = score(worstInserted)-score(bestBypassed);
    balanceDeadband = 0.002*meanVoltage;
    insertedVoltageStep = abs(v(bestBypassed)-v(worstInserted));
    maxSwapVoltageStep = 0.35*meanVoltage;
    swapCurrentLimit = 0.50*0.80*1200.0;
    if balanceImprovement > balanceDeadband && ...
            insertedVoltageStep <= maxSwapVoltageStep && ...
            abs(real(iArmPhysical)) <= swapCurrentLimit
        stateSame(worstInserted) = 0.0;
        stateSame(bestBypassed) = 1.0;
        swapApplied = 1.0;
    end
end

% Fill a complete prefix-compatible vector for the candidate core, then
% replace the three executable counts with their exact bounded-state sums.
insertedByCount = zeros(1,N+1);
for rank = 1:N
    insertedByCount(rank+1) = insertedByCount(rank)+v(priority(rank));
end
nIndex = double(nPrevious)+1;
insertedByCount(nIndex) = inserted_voltage(v,stateSame,N);
if nPrevious > 0
    insertedByCount(nIndex-1) = inserted_voltage(v,stateMinus,N);
end
if nPrevious < N
    insertedByCount(nIndex+1) = inserted_voltage(v,statePlus,N);
end
end

function value = inserted_voltage(v,state,N)
value = 0.0;
for k = 1:N
    value = value+v(k)*state(k);
end
end
