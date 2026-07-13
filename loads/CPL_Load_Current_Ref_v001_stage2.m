function [I_cpl, I_damp] = CPL_Load_Current_Ref_Split(t, V_lv)
%#codegen
% v001 stage 2 load profile: smooth 0 -> 2.4 MW CPL ramp.

Vmin = 600.0;
Imax = 5000.0;
tAbs = t + V001_TimeOffset;

if V001_LoadStart > 1.0e6
    Pref = 0.0;
else
    Pref = task_power(tAbs,FF_TaskP0,FF_TaskP1,FF_TaskStart,FF_TaskRamp, ...
        FF_TaskStepTime,FF_TaskStepWidth,FF_TaskStepPower);
    Pref = min(max(Pref,0.0),V001_PloadBase);
end

Vuse = max(abs(V_lv), Vmin);
I_cpl = Pref/Vuse;
I_cpl = min(max(I_cpl, 0.0), Imax);

I_damp = 0.0;
end

function p = task_power(t,p0,p1,tStart,tRamp,tStep,tWidth,pStep)
p = p0 + (p1 - p0)*smooth01((t - tStart)/max(tRamp,1.0e-6));
stepEdge = 2.0e-3;
stepEnd = tStep + max(tWidth,0.0);
if t >= tStep && t <= stepEnd
    p = p + pStep*smooth01((t - tStep)/stepEdge);
elseif t > stepEnd && t < stepEnd + stepEdge
    p = p + pStep*(1.0 - smooth01((t - stepEnd)/stepEdge));
end
end

function y = smooth01(x)
if x <= 0.0
    y = 0.0;
elseif x >= 1.0
    y = 1.0;
else
    y = x*x*(3.0 - 2.0*x);
end
end
