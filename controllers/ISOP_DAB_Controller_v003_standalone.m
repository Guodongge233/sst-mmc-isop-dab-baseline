function [g1,g2,g3,g4,DBG] = ...
    ISOP_DAB_Controller_v003_standalone(t,vpri,vlv,iL,iSec, ...
    iPriDc,iSecDc,ILoad,cPri,cLvPerModule,balanceMode)
%ISOP_DAB_CONTROLLER_V003_STANDALONE Isolated 24-cell DAB controller shell.
% balanceMode: 0 none, 1 equal power, 2 voltage spread, 3 proposed energy.

[g1,g2,g3,g4,pTotal,pModel,phiMin,phiMaxNow,phiSatRatio, ...
    pCmdSatRatio,enabled,vPredBest,costBest,phiHold, ...
    tControlLast,lvFilterState,lvFilterTime,pMeasuredPri, ...
    pMeasuredSec,modelError,phiLatchFraction] = ...
    ISOP_DAB_Controller_v003_comparison( ...
    t,vpri,vlv,iL,iSec,iPriDc,iSecDc,ILoad, ...
    5.0e-3,5.2e-3,5.0e-3,20.0e3,13.225347e-6,25.0/24.0, ...
    800.0,2.8e6,50.0,45.0e3,0.30*pi,1.0,0.0,0.0, ...
    1.0,2.0,0.002,cPri,numel(vpri)*cLvPerModule,50.0e-6,1.0e-6, ...
    balanceMode,285.0,297.0);

DBG = zeros(41,1);
DBG(1) = pTotal;
DBG(2) = pModel;
DBG(3) = phiMin;
DBG(4) = phiMaxNow;
DBG(5) = phiSatRatio;
DBG(6) = pCmdSatRatio;
DBG(7) = enabled;
DBG(8) = vPredBest;
DBG(9) = costBest;
DBG(10) = tControlLast;
DBG(11) = lvFilterState;
DBG(12) = lvFilterTime;
DBG(13) = pMeasuredPri;
DBG(14) = pMeasuredSec;
DBG(15) = modelError;
DBG(16) = phiLatchFraction;
DBG(17) = balanceMode;
for j = 1:24
    DBG(17+j) = phiHold(j);
end
end
