function [pPrimary,pSecondary,periodicPrimary,periodicSecondaryRef] = ...
    v003_dab_eps_periodic_power_e5_codegen( ...
    boundaryPrimary,boundarySecondaryRef,terminalPrimary, ...
    terminalSecondary,vPrimaryMeasured,vLvMeasured,phiLevel,deltaLevel)
%V003_DAB_EPS_PERIODIC_POWER_E5_CODEGEN Periodic power of one EPS waveform.
% The one-cycle terminal state supplies the affine cycle forcing.  The
% precomputed A^50 and inv(I-A^50) constants come from the same approved
% 1 us coupled two-current transition used by the online predictor.

%#codegen
n = 833.0/800.0;
a50_11 = 0.974115103213638;
a50_12 = -0.0269602715680409;
a50_21 = -0.0255978424047021;
a50_22 = 0.972609626021134;
k11 = 1451.3593585541;
k12 = -1428.56911992615;
k21 = -1356.37681185089;
k22 = 1371.58723079434;

terminalSecondaryRef = terminalSecondary/n;
gammaPrimary = terminalPrimary-(a50_11*boundaryPrimary+ ...
    a50_12*boundarySecondaryRef);
gammaSecondary = terminalSecondaryRef-(a50_21*boundaryPrimary+ ...
    a50_22*boundarySecondaryRef);
periodicPrimary = k11*gammaPrimary+k12*gammaSecondary;
periodicSecondaryRef = k21*gammaPrimary+k22*gammaSecondary;

vPrimary = real(vPrimaryMeasured);
vLv = real(vLvMeasured);
vSecondaryRef = n*vLv;
iPrimary = periodicPrimary;
iSecondaryRef = periodicSecondaryRef;
primaryEnergy = 0.0;
secondaryEnergy = 0.0;
for slot = 0:49
    [primaryState,secondaryState] = v003_dab_eps_bridge_state( ...
        slot,phiLevel,deltaLevel,50);
    [iPrimary,iSecondaryRef,intPrimary,intSecondaryRef] = ...
        v003_dab_eps_step_codegen(iPrimary,iSecondaryRef, ...
        vPrimary,vSecondaryRef,primaryState,secondaryState);
    primaryEnergy = primaryEnergy+vPrimary*primaryState*intPrimary;
    secondaryEnergy = secondaryEnergy+ ...
        vLv*secondaryState*n*intSecondaryRef;
end
pPrimary = primaryEnergy/50.0e-6;
pSecondary = secondaryEnergy/50.0e-6;
end
