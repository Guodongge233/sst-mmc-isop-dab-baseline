function [stateOut,tChangeOut,applied] = v003_arm_state_dwell( ...
    statePrevious,stateCandidate,t,tChangePrevious,minDwell,forceChange,N)
%V003_ARM_STATE_DWELL Enforce settling time for same-count sorting swaps.
% Count changes remain executable immediately; only optional balancing
% permutations wait for the identified gate-execution transient to settle.
%#codegen

stateOut = zeros(1,N);
candidate = zeros(1,N);
for k = 1:N
    stateOut(k) = double(real(statePrevious(k)) >= 0.5);
    candidate(k) = double(real(stateCandidate(k)) >= 0.5);
end
tChangeOut = tChangePrevious;
applied = 0.0;
different = sum(abs(candidate-stateOut)) > 0.5;
ready = real(t)-real(tChangePrevious) >= max(real(minDwell),0.0)-1.0e-12;
if different && (forceChange >= 0.5 || ready)
    stateOut = candidate;
    tChangeOut = real(t);
    applied = 1.0;
end
end
