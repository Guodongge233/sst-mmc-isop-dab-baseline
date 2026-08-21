function [phiNext,deltaNext,stepsToBoundary] = ...
    reconstruct_v003_future_latch_commands( ...
    time,controlTime,phiActive,deltaActive,carrierOffsetSamples)
%RECONSTRUCT_V003_FUTURE_LATCH_COMMANDS Recover commands at the next latch.
% Inputs contain the final controller evaluation at every 1 us plant sample.
% A common-FCS command is read immediately after each module's next boundary.

time = time(:);
controlTime = controlTime(:);
assert(size(phiActive,1) == numel(time) && ...
    size(deltaActive,1) == numel(time), ...
    'V003:E45FuturePlan:Rows','Active command rows must match time.');
moduleCount = size(phiActive,2);
assert(size(deltaActive,2) == moduleCount && ...
    numel(carrierOffsetSamples) == moduleCount, ...
    'V003:E45FuturePlan:Width','Active commands and offsets must agree.');

sample = round(time/1.0e-6);
controlSample = round(controlTime/1.0e-6);
assert(all(abs(time-double(sample)*1.0e-6) <= 0.26e-6), ...
    'V003:E45FuturePlan:Grid','Fixture must use the 1 us electrical grid.');
[uniqueSample,lastRow] = unique(sample,'last');
phiFinal = phiActive(lastRow,:);
deltaFinal = deltaActive(lastRow,:);

phiNext = zeros(size(phiActive));
deltaNext = zeros(size(deltaActive));
stepsToBoundary = zeros(size(phiActive));
uniqueControl = unique(controlSample,'stable');
for controlIndex = 1:numel(uniqueControl)
    thisControl = uniqueControl(controlIndex);
    rows = controlSample == thisControl;
    for module = 1:moduleCount
        offset = round(carrierOffsetSamples(module));
        steps = mod(-(thisControl+offset),50);
        targetSample = thisControl+steps;
        targetIndex = find(uniqueSample == targetSample,1,'last');
        assert(~isempty(targetIndex), ...
            'V003:E45FuturePlan:BoundaryMissing', ...
            'Missing module %d boundary sample %d.',module,targetSample);
        phiNext(rows,module) = phiFinal(targetIndex,module);
        deltaNext(rows,module) = deltaFinal(targetIndex,module);
        stepsToBoundary(rows,module) = steps;
    end
end
end
