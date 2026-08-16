function [dEFbsm,pRate] = ...
    v003_fbsm_positive_reserve_charge_governor_core( ...
    t,eReserveRaw,dEFbsmRaw,pRateRaw,chargeLimit)
%V003_FBSM_POSITIVE_RESERVE_CHARGE_GOVERNOR_CORE Limit positive reserve only.
% Negative reserve targets and their recovery follow the raw manager.

persistent dEHold tLast initialized
limit = max(real(chargeLimit),0.0);
if isempty(initialized)
    dEHold = 0.0;
    tLast = t;
    initialized = 1.0;
elseif t <= 1.0e-12 || t < tLast
    dEHold = 0.0;
    tLast = t;
end

dt = t-tLast;
if dt > 0.0 && dt < 5.0e-3
    rawTarget = real(dEFbsmRaw);
    if rawTarget <= 0.0
        dEHold = rawTarget;
    else
        positiveHold = max(dEHold,0.0);
        delta = rawTarget-positiveHold;
        if delta > 0.0
            dEHold = positiveHold+min(delta,limit*dt);
        else
            dEHold = rawTarget;
        end
    end
    tLast = t;
elseif dt >= 5.0e-3
    dEHold = real(dEFbsmRaw);
    tLast = t;
end
dEFbsm = dEHold;

pRate = real(pRateRaw);
if eReserveRaw > 1.0 && dEFbsmRaw > 0.0 && pRate > 0.0
    fbsmShare = min(max(dEFbsmRaw/eReserveRaw,0.05),1.0);
    pRate = min(pRate,limit/fbsmShare);
end
end
