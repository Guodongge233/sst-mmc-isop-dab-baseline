function [stateMinus,statePlus,insertedByCount,minusUsed,plusUsed] = ...
    v003_cached_boundary_candidates( ...
    vc,statePrevious,stateMinusFallback,statePlusFallback, ...
    insertedByCountFallback,boundaryModule,N)
%V003_CACHED_BOUNDARY_CANDIDATES Reuse one module on rapid level reversals.
% The insertion-count candidates are unchanged. A valid cached module only
% replaces the identity of the module toggled at the same count boundary and
% only when both modules are inside the capacitor-voltage deadband.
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
voltageBand = 0.002*max(sum(abs(v))/double(N),50.0);
minusUsed = 0.0;
plusUsed = 0.0;
if nPrevious > 0
    boundary = double(nPrevious);
    module = int32(round(real(boundaryModule(boundary))));
    fallbackModule = toggled_module(state,stateMinus,1.0,N);
    if module >= 1 && module <= N && fallbackModule > 0 && ...
            state(module) >= 0.5 && ...
            abs(v(module)-v(fallbackModule)) <= voltageBand+1.0e-12
        stateMinus = state;
        stateMinus(module) = 0.0;
        insertedByCount(boundary) = inserted_voltage(v,stateMinus,N);
        minusUsed = 1.0;
    end
end
if nPrevious < N
    boundary = double(nPrevious)+1.0;
    module = int32(round(real(boundaryModule(boundary))));
    fallbackModule = toggled_module(state,statePlus,-1.0,N);
    if module >= 1 && module <= N && fallbackModule > 0 && ...
            state(module) < 0.5 && ...
            abs(v(module)-v(fallbackModule)) <= voltageBand+1.0e-12
        statePlus = state;
        statePlus(module) = 1.0;
        insertedByCount(double(nPrevious)+2.0) = ...
            inserted_voltage(v,statePlus,N);
        plusUsed = 1.0;
    end
end
end

function module = toggled_module(statePrevious,stateCandidate,direction,N)
module = int32(0);
for k = 1:N
    delta = statePrevious(k)-stateCandidate(k);
    if direction*delta > 0.5
        module = int32(k);
        return;
    end
end
end

function value = inserted_voltage(v,state,N)
value = 0.0;
for k = 1:N
    value = value+v(k)*state(k);
end
end
