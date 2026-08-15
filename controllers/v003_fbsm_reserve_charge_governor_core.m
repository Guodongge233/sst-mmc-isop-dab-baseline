function [dEFbsm,pRate] = v003_fbsm_reserve_charge_governor_core( ...
    t,eReserveRaw,dEFbsmRaw,pRateRaw,chargeLimit)
%V003_FBSM_RESERVE_CHARGE_GOVERNOR_CORE Limit positive reserve accumulation.
% Energy release follows the raw target immediately. The matching positive
% MMC reserve-power command is capped by the same FBSM charging limit.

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
    delta = real(dEFbsmRaw)-dEHold;
    if delta > 0.0
        dEHold = dEHold+min(delta,limit*dt);
    else
        dEHold = real(dEFbsmRaw);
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
