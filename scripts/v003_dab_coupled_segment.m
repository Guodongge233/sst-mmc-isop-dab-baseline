function [xNext,segment] = v003_dab_coupled_segment( ...
    x,vPrimary,vLv,primaryState,secondaryState,parameters,matrices)
%V003_DAB_COUPLED_SEGMENT Exact constant-bridge two-state propagation.

if nargin < 7 || isempty(matrices)
    matrices = v003_dab_coupled_matrices(parameters);
end
validateattributes(x,{'numeric'},{'column','numel',2,'finite'});
validateattributes(vPrimary,{'numeric'},{'scalar','finite','nonnegative'});
validateattributes(vLv,{'numeric'},{'scalar','finite','nonnegative'});
assert(ismember(primaryState,[-1 0 1]) && ...
    ismember(secondaryState,[-1 1]),'V003:DabEps:BridgeState', ...
    'Bridge states must be primary {-1,0,1}, secondary {-1,1}.');

n = parameters.n_primary_secondary;
u = [vPrimary*primaryState; n*vLv*secondaryState];
affine = matrices.B_A_per_Vs*u;
xEquilibrium = -(matrices.A_per_s\affine);
transient = x-xEquilibrium;
xNext = matrices.Phi*x+matrices.Gamma*u;

transientIntegral = matrices.homogeneous_integral_J_s*transient;
integralX = xEquilibrium*matrices.dt_s+transientIntegral;
quadraticTransient = reshape( ...
    matrices.quadratic_integral_J2_s*kron(transient,transient),2,2);
integralXX = xEquilibrium*xEquilibrium.'*matrices.dt_s+ ...
    xEquilibrium*transientIntegral.'+ ...
    transientIntegral*xEquilibrium.'+quadraticTransient;
integralXX = 0.5*(integralXX+integralXX.');

segment = struct();
segment.primary_state = primaryState;
segment.secondary_state = secondaryState;
segment.input_V = u;
segment.x_start_A = x;
segment.x_end_A = xNext;
segment.integral_x_As = integralX;
segment.integral_xx_A2s = integralXX;
segment.primary_integral_As = integralX(1);
segment.secondary_referred_integral_As = integralX(2);
segment.secondary_integral_As = n*integralX(2);
segment.primary_squared_integral_A2s = integralXX(1,1);
segment.secondary_referred_squared_integral_A2s = integralXX(2,2);
segment.secondary_squared_integral_A2s = n^2*integralXX(2,2);
segment.magnetic_energy_start_J = 0.5*x.'*matrices.M_H*x;
segment.magnetic_energy_end_J = 0.5*xNext.'*matrices.M_H*xNext;
end
