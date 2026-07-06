function [I_cpl, I_damp] = CPL_Load_Current_Ref_Split(t, V_lv)
%#codegen
% v001 stage 2 load profile: smooth 0 -> 2.4 MW CPL ramp.

Pbase = V001_PloadBase;
Vmin = 600.0;
Imax = 5000.0;
tStart = V001_LoadStart;
tRamp = V001_LoadRamp;
tAbs = t + V001_TimeOffset;

x = (tAbs - tStart)/tRamp;
if x <= 0.0
    g = 0.0;
elseif x >= 1.0
    g = 1.0;
else
    g = x*x*(3.0 - 2.0*x);
end

Pref = Pbase*g;
Vuse = max(abs(V_lv), Vmin);
I_cpl = Pref/Vuse;
I_cpl = min(max(I_cpl, 0.0), Imax);

I_damp = 0.0;
end
