function matrices = v003_dab_coupled_matrices(parameters,dt)
%V003_DAB_COUPLED_MATRICES Primary-referred DAB T-equivalent matrices.

if nargin < 2
    dt = parameters.time_step_s;
end
validateattributes(dt,{'numeric'},{'scalar','finite','positive'});

n = parameters.n_primary_secondary;
L1 = parameters.L_external_H+parameters.L_primary_leakage_H;
L2 = n^2*parameters.L_secondary_leakage_H;
Lm = parameters.L_magnetizing_H;
R1 = parameters.R_primary_winding_Ohm+2.0*parameters.switch_Ron_Ohm;
R2 = n^2*(parameters.R_secondary_winding_Ohm+ ...
    2.0*parameters.switch_Ron_Ohm);

M = [L1+Lm -Lm; -Lm L2+Lm];
R = diag([R1 R2]);
inputPolarity = diag([1.0 -1.0]);
A = -(M\R);
B = M\inputPolarity;

augmented = expm([A B; zeros(2,4)]*dt);
Phi = augmented(1:2,1:2);
Gamma = augmented(1:2,3:4);
J = A\(Phi-eye(2));
K = kron(eye(2),A)+kron(A,eye(2));
J2 = K\(kron(Phi,Phi)-eye(4));

matrices = struct('state_definition','x=[IdcL; Isec/n]', ...
    'input_definition','u=[Vpri*spri; n*Vlv*ssec]', ...
    'equation','M*dx/dt=-R*x+diag([1,-1])*u', ...
    'L_primary_series_H',L1,'L_secondary_referred_H',L2, ...
    'R_primary_series_Ohm',R1,'R_secondary_referred_Ohm',R2, ...
    'M_H',M,'R_Ohm',R,'A_per_s',A,'B_A_per_Vs',B, ...
    'dt_s',dt,'Phi',Phi,'Gamma',Gamma, ...
    'homogeneous_integral_J_s',J, ...
    'quadratic_integral_J2_s',J2, ...
    'magnetic_energy_equation','E=0.5*x''*M*x');
end
