function result = v003_dab_tbe_companion_reference( ...
    xMeasured,uBeforePrevious,uPrevious,uCurrent, ...
    changedIntoMeasurement,changedOnPredictedEdge,parameters,dt)
%V003_DAB_TBE_COMPANION_REFERENCE Matrix reference for SPS TBE switching.

if nargin < 8
    dt = parameters.time_step_s;
end
matrices = v003_dab_coupled_matrices(parameters,dt);
M = matrices.M_H;
R = matrices.R_Ohm;
D = diag([1.0 -1.0]);
AT = (M/dt+R/2.0)\(M/dt-R/2.0);
BT = (M/dt+R/2.0)\D/2.0;
ABE = (M/dt+R)\(M/dt);
BBE = (M/dt+R)\D;

if changedIntoMeasurement
    correction = 0.5*(BT*(uBeforePrevious+uPrevious)+ ...
        BBE*uPrevious);
    zPrevious = (0.5*(AT+ABE))\(xMeasured-correction);
    zCurrent = AT*zPrevious+BT*(uBeforePrevious+uPrevious);
else
    zPrevious = xMeasured;
    zCurrent = xMeasured;
end

zNext = AT*zCurrent+BT*(uPrevious+uCurrent);
backwardEulerNext = ABE*zCurrent+BBE*uCurrent;
if changedOnPredictedEdge
    xNext = 0.5*(zNext+backwardEulerNext);
else
    xNext = zNext;
end
result = struct('x_next',xNext,'companion_current',zCurrent, ...
    'companion_next',zNext,'recovered_previous_companion',zPrevious, ...
    'backward_euler_next',backwardEulerNext,'AT',AT,'BT',BT, ...
    'ABE',ABE,'BBE',BBE);
end
