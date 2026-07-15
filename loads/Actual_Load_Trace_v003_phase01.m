function [I_cpl,I_damp] = Actual_Load_Trace_v003_phase01( ...
    t,V_lv,V003_ActualProfileEnable,V003_ActualBreakCount, ...
    V003_ActualBreakTime,V003_ActualBreakRamp,V003_ActualBreakPower, ...
    V001_TimeOffset,V003_ActualP0,V003_ActualP1,V003_ActualStart, ...
    V003_ActualRamp,V003_ActualStepTime,V003_ActualStepWidth, ...
    V003_ActualStepPower,V003_ActualPmax)
%#codegen
% Physical CPL trace. Forecast variables are deliberately not referenced.

Vmin = 600.0;
Imax = 5000.0;
tAbs = t + V001_TimeOffset;
if V003_ActualProfileEnable >= 0.5
    Pref = staged_task_power(tAbs,V003_ActualP0, ...
        V003_ActualBreakCount,V003_ActualBreakTime, ...
        V003_ActualBreakRamp,V003_ActualBreakPower);
else
    Pref = task_power(tAbs,V003_ActualP0,V003_ActualP1, ...
        V003_ActualStart,V003_ActualRamp,V003_ActualStepTime, ...
        V003_ActualStepWidth,V003_ActualStepPower);
end
Pref = min(max(Pref,0.0),V003_ActualPmax);

Vuse = max(abs(V_lv),Vmin);
I_cpl = min(max(Pref/Vuse,0.0),Imax);
I_damp = 0.0;
end

function p = staged_task_power(t,p0,count,tBreak,rBreak,pBreak)
p = p0;
pPrevious = p0;
n = min(max(round(count),0),4);
for k = 1:4
    if k <= n
        pTarget = pBreak(k);
        p = p+(pTarget-pPrevious)*smooth01( ...
            (t-tBreak(k))/max(rBreak(k),1.0e-6));
        pPrevious = pTarget;
    end
end
end

function p = task_power(t,p0,p1,tStart,tRamp,tStep,tWidth,pStep)
p = p0 + (p1-p0)*smooth01((t-tStart)/max(tRamp,1.0e-6));
stepEdge = 2.0e-3;
stepEnd = tStep + max(tWidth,0.0);
if t >= tStep && t <= stepEnd
    p = p + pStep*smooth01((t-tStep)/stepEdge);
elseif t > stepEnd && t < stepEnd + stepEdge
    p = p + pStep*(1.0-smooth01((t-stepEnd)/stepEdge));
end
end

function y = smooth01(x)
if x <= 0.0
    y = 0.0;
elseif x >= 1.0
    y = 1.0;
else
    y = x*x*(3.0-2.0*x);
end
end
