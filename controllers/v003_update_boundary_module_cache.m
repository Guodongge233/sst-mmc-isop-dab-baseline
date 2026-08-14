function [boundaryModule,invalidated] = ...
    v003_update_boundary_module_cache( ...
    boundaryModulePrevious,statePrevious,stateNew,N)
%V003_UPDATE_BOUNDARY_MODULE_CACHE Remember the executed boundary module.
%#codegen

boundaryModule = zeros(1,N,'int32');
previous = zeros(1,N);
next = zeros(1,N);
for k = 1:N
    boundaryModule(k) = int32(round(real(boundaryModulePrevious(k))));
    previous(k) = double(real(statePrevious(k)) >= 0.5);
    next(k) = double(real(stateNew(k)) >= 0.5);
end

nPrevious = int32(round(sum(previous)));
nNew = int32(round(sum(next)));
countDelta = nNew-nPrevious;
transitionCount = int32(round(sum(abs(next-previous))));
changedModule = int32(0);
invalidated = 0.0;
if countDelta == 1 && transitionCount == 1
    for k = 1:N
        if next(k)-previous(k) > 0.5
            changedModule = int32(k);
        end
    end
    boundaryModule(nNew) = changedModule;
elseif countDelta == -1 && transitionCount == 1
    for k = 1:N
        if previous(k)-next(k) > 0.5
            changedModule = int32(k);
        end
    end
    boundaryModule(nPrevious) = changedModule;
elseif countDelta == 0 && transitionCount == 0
    % No transition leaves every cached boundary valid.
else
    boundaryModule(:) = int32(0);
    invalidated = 1.0;
end
end
