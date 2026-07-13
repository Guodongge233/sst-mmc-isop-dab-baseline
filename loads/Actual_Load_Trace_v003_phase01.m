function [I_cpl,I_damp] = Actual_Load_Trace_v003_phase01(t,V_lv)
%#codegen
% Physical CPL trace. Forecast variables are deliberately not referenced.

Vmin = 600.0;
Imax = 5000.0;
tAbs = t + V001_TimeOffset;
Pref = task_power(tAbs,V003_ActualP0,V003_ActualP1, ...
    V003_ActualStart,V003_ActualRamp,V003_ActualStepTime, ...
    V003_ActualStepWidth,V003_ActualStepPower);
Pref = min(max(Pref,0.0),V003_ActualPmax);

Vuse = max(abs(V_lv),Vmin);
I_cpl = min(max(Pref/Vuse,0.0),Imax);
I_damp = 0.0;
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
