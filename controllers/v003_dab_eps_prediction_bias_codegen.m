function [biasPrimary,biasSecondary,pPredPrimaryTotal, ...
    pPredSecondaryTotal] = v003_dab_eps_prediction_bias_codegen( ...
    pMeasuredPrimary,pMeasuredSecondary,pPredPrimary,pPredSecondary, ...
    pMaxTotal)
%V003_DAB_EPS_PREDICTION_BIAS Match each measured power to its model side.

%#codegen
pPredPrimaryTotal = 0.0;
pPredSecondaryTotal = 0.0;
for j = 1:24
    pPredPrimaryTotal = pPredPrimaryTotal+pPredPrimary(j);
    pPredSecondaryTotal = pPredSecondaryTotal+pPredSecondary(j);
end
biasLimit = 0.25*abs(pMaxTotal);
biasPrimary = min(max(pMeasuredPrimary-pPredPrimaryTotal, ...
    -biasLimit),biasLimit);
biasSecondary = min(max(pMeasuredSecondary-pPredSecondaryTotal, ...
    -biasLimit),biasLimit);
end
