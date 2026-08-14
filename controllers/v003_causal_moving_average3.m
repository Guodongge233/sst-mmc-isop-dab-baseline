function [aMean,bMean,cMean,tState,sampleCount] = ...
    v003_causal_moving_average3( ...
    t,aRaw,bRaw,cRaw,sampleTime,windowTime)
%V003_CAUSAL_MOVING_AVERAGE3 Fixed-memory anti-aliasing for three currents.
% The arm-energy MPC updates every 1 ms. Its state must therefore represent
% control-band circulating current rather than a single switching-ripple
% sample. Duplicate solver evaluations at one timestamp are counted once.
%#codegen

maxBufferSamples = 4096;
persistent buffer runningSum writeIndex countState tLast ...
    windowSamplesState initialized
if isempty(buffer)
    buffer = zeros(3,maxBufferSamples);
    runningSum = zeros(1,3);
    writeIndex = int32(1);
    countState = int32(0);
    tLast = -1.0;
    windowSamplesState = int32(0);
    initialized = 0.0;
end

ts = min(max(real(sampleTime),0.25e-6),2.0e-6);
windowSamples = int32(round(max(real(windowTime),ts)/ts));
windowSamples = min(max(windowSamples,int32(1)), ...
    int32(maxBufferSamples));
reset = initialized < 0.5 || t <= 1.0e-12 || t < tLast || ...
    windowSamples ~= windowSamplesState;
if reset
    buffer(:,:) = 0.0;
    runningSum(:) = 0.0;
    writeIndex = int32(1);
    countState = int32(0);
    tLast = t-ts;
    windowSamplesState = windowSamples;
    initialized = 1.0;
end

if t+1.0e-12 >= tLast+0.5*ts
    sample = [real(aRaw),real(bRaw),real(cRaw)];
    if countState < windowSamples
        index = countState+int32(1);
        buffer(:,index) = sample(:);
        runningSum = runningSum+sample;
        countState = countState+int32(1);
        writeIndex = countState+int32(1);
        if writeIndex > windowSamples
            writeIndex = int32(1);
        end
    else
        index = writeIndex;
        old = buffer(:,index).';
        buffer(:,index) = sample(:);
        runningSum = runningSum+sample-old;
        writeIndex = writeIndex+int32(1);
        if writeIndex > windowSamples
            writeIndex = int32(1);
        end
    end
    tLast = t;
end

denominator = max(double(countState),1.0);
meanValue = runningSum/denominator;
aMean = meanValue(1);
bMean = meanValue(2);
cMean = meanValue(3);
tState = tLast;
sampleCount = double(countState);
end
