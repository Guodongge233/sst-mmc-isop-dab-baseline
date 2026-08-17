function failureClass = v003_final_energy_drift_failure( ...
    stopTime_s,finalWindowStart_s)
%V003_FINAL_ENERGY_DRIFT_FAILURE Describe the actual metric window.

windowDuration_ms = 1.0e3*(stopTime_s-finalWindowStart_s);
failureClass = string(sprintf( ...
    'final %.6g ms energy drift',windowDuration_ms));
end
