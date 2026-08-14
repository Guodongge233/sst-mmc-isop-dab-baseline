function [stateMinus,statePlus,insertedByCount,minusUsed,plusUsed] = ...
    v003_cached_boundary_candidates( ...
    vc,statePrevious,stateMinusFallback,statePlusFallback, ...
    insertedByCountFallback,boundaryModule,N)
%V003_CACHED_BOUNDARY_CANDIDATES Reuse one module on rapid level reversals.
% The insertion-count candidates are unchanged. A valid cached module only
% replaces the identity of the module toggled at the same count boundary.
%#codegen

v = zeros(1,N);
state = zeros(1,N);
stateMinus = zeros(1,N);
statePlus = zeros(1,N);
insertedByCount = zeros(1,N+1);
for k = 1:N
    v(k) = real(vc(k));
    state(k) = double(real(statePrevious(k)) >= 0.5);
    stateMinus(k) = double(real(stateMinusFallback(k)) >= 0.5);
    statePlus(k) = double(real(statePlusFallback(k)) >= 0.5);
end
for k = 1:(N+1)
    insertedByCount(k) = real(insertedByCountFallback(k));
end

nPrevious = int32(round(sum(state)));
minusUsed = 0.0;
plusUsed = 0.0;
if nPrevious > 0
    boundary = double(nPrevious);
    module = int32(round(real(boundaryModule(boundary))));
    if module >= 1 && module <= N && state(module) >= 0.5
        stateMinus = state;
        stateMinus(module) = 0.0;
        insertedByCount(boundary) = inserted_voltage(v,stateMinus,N);
        minusUsed = 1.0;
    end
end
if nPrevious < N
    boundary = double(nPrevious)+1.0;
    module = int32(round(real(boundaryModule(boundary))));
    if module >= 1 && module <= N && state(module) < 0.5
        statePlus = state;
        statePlus(module) = 1.0;
        insertedByCount(double(nPrevious)+2.0) = ...
            inserted_voltage(v,statePlus,N);
        plusUsed = 1.0;
    end
end
end

function value = inserted_voltage(v,state,N)
value = 0.0;
for k = 1:N
    value = value+v(k)*state(k);
end
end
