function [stateMinus,statePlus,insertedByCount] = ...
    v003_transition_fair_candidates( ...
    vc,iBalance,statePrevious,stateMinusFallback,statePlusFallback, ...
    insertedByCountFallback,transitionDebt,debtBand,N)
%V003_TRANSITION_FAIR_CANDIDATES Balance switching before voltage ranking.
% Count-changing candidates first use modules with the minimum executable
% transition debt, then apply the normal capacitor-voltage priority.
%#codegen

v = zeros(1,N);
state = zeros(1,N);
stateMinus = zeros(1,N);
statePlus = zeros(1,N);
debt = zeros(1,N);
insertedByCount = zeros(1,N+1);
for k = 1:N
    v(k) = real(vc(k));
    state(k) = double(real(statePrevious(k)) >= 0.5);
    stateMinus(k) = double(real(stateMinusFallback(k)) >= 0.5);
    statePlus(k) = double(real(statePlusFallback(k)) >= 0.5);
    debt(k) = max(real(transitionDebt(k)),0.0);
end
for k = 1:(N+1)
    insertedByCount(k) = real(insertedByCountFallback(k));
end

if real(iBalance) >= 0.0
    score = v;
else
    score = -v;
end
nPrevious = int32(round(sum(state)));
band = max(real(debtBand),0.0);

if nPrevious < N
    minimumDebt = 1.0e30;
    for k = 1:N
        if state(k) < 0.5
            minimumDebt = min(minimumDebt,debt(k));
        end
    end
    bestScore = 1.0e30;
    selected = int32(0);
    for k = 1:N
        if state(k) < 0.5 && debt(k) <= minimumDebt+band+1.0e-12 && ...
                score(k) < bestScore
            bestScore = score(k);
            selected = int32(k);
        end
    end
    if selected > 0
        statePlus = state;
        statePlus(selected) = 1.0;
        insertedByCount(double(nPrevious)+2.0) = ...
            inserted_voltage(v,statePlus,N);
    end
end

if nPrevious > 0
    minimumDebt = 1.0e30;
    for k = 1:N
        if state(k) >= 0.5
            minimumDebt = min(minimumDebt,debt(k));
        end
    end
    worstScore = -1.0e30;
    selected = int32(0);
    for k = 1:N
        if state(k) >= 0.5 && debt(k) <= minimumDebt+band+1.0e-12 && ...
                score(k) > worstScore
            worstScore = score(k);
            selected = int32(k);
        end
    end
    if selected > 0
        stateMinus = state;
        stateMinus(selected) = 0.0;
        insertedByCount(double(nPrevious)) = ...
            inserted_voltage(v,stateMinus,N);
    end
end
end

function value = inserted_voltage(v,state,N)
value = 0.0;
for k = 1:N
    value = value+v(k)*state(k);
end
end
