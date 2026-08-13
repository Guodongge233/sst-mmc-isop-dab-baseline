function [g1,g2,g3,g4,DBG] = ...
    ISOP_DAB_Controller_v003_micro(t,vpri,vlv,iL,iSec, ...
    iPriDc,iSecDc,ILoad,cPri,cLvPerModule,balanceMode)
%ISOP_DAB_CONTROLLER_V003_MICRO Four-cell laboratory controller shell.

[g1,g2,g3,g4,pTotal,pModel,phiMin,phiMaxNow,phiSatRatio, ...
    pCmdSatRatio,enabled,vPredBest,costBest,phiHold, ...
    tControlLast,lvFilterState,lvFilterTime,pMeasuredPri, ...
    pMeasuredSec,modelError,phiLatchFraction] = ...
    ISOP_DAB_Controller_v003_comparison( ...
    t,vpri,vlv,iL,iSec,iPriDc,iSecDc,ILoad, ...
    5.0e-3,5.2e-3,5.0e-3,20.0e3,76.17799872e-6,100.0/48.0, ...
    48.0,1166.6666666667,50.0,112.5,0.30*pi,1.0,0.0,0.0, ...
    1.0,2.0,0.002,cPri,numel(vpri)*cLvPerModule,50.0e-6,1.0e-6, ...
    balanceMode,6.0,12.5);

DBG = zeros(21,1);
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
for j = 1:4
    DBG(17+j) = phiHold(j);
end
end
