function replay = v003_dab_replay_checkpoint_fixture(rows,parameters)
%V003_DAB_REPLAY_CHECKPOINT_FIXTURE Replay one logged electrical cycle.
% The current at sample k is the pre-update state. The bridge-voltage sample
% at k+1 is therefore used over [t(k),t(k+1)], matching the saved one-beat
% gate-to-network convention without a case-, time-, or module exception.

required = {'time_s','Vbridge_primary_V','Vbridge_secondary_V', ...
    'IdcL_A','Isec_A'};
assert(all(ismember(required,rows.Properties.VariableNames)), ...
    'V003:DabEps:FixtureColumns','Fixture is missing electrical columns.');
assert(height(rows) >= 2,'V003:DabEps:FixtureLength', ...
    'Fixture replay requires at least two samples.');
rows = sortrows(rows,'time_s');
dt = diff(rows.time_s);
assert(max(abs(dt-parameters.time_step_s)) <= 1.0e-12, ...
    'V003:DabEps:FixtureStep','Fixture samples must use the plant step.');

n = parameters.n_primary_secondary;
matrices = v003_dab_coupled_matrices(parameters);
predicted = zeros(height(rows),2);
predicted(1,:) = [rows.IdcL_A(1) rows.Isec_A(1)/n];
x = predicted(1,:).';
for index = 1:(height(rows)-1)
    electrical = index+1;
    primaryVoltage = rows.Vbridge_primary_V(electrical);
    secondaryVoltage = rows.Vbridge_secondary_V(electrical);
    primaryState = sign(primaryVoltage);
    secondaryState = sign(secondaryVoltage);
    assert(primaryState ~= 0 && secondaryState ~= 0, ...
        'V003:DabEps:FixtureBridgeZero', ...
        'The SPS checkpoint fixture requires nonzero bridge voltages.');
    [x,~] = v003_dab_coupled_segment(x,abs(primaryVoltage), ...
        abs(secondaryVoltage),primaryState,secondaryState, ...
        parameters,matrices);
    predicted(index+1,:) = x.';
end

replay = struct();
replay.interval_convention = ...
    'x(t[k])->x(t[k+1]) uses the electrical bridge sample at t[k+1]';
replay.time_s = rows.time_s;
replay.predicted_primary_A = predicted(:,1);
replay.predicted_secondary_referred_A = predicted(:,2);
replay.predicted_secondary_A = n*predicted(:,2);
replay.actual_primary_A = rows.IdcL_A;
replay.actual_secondary_A = rows.Isec_A;
replay.Ipk_primary_predicted_A = max(abs(replay.predicted_primary_A));
replay.Ipk_secondary_predicted_A = max(abs(replay.predicted_secondary_A));
replay.Ipk_primary_actual_A = max(abs(replay.actual_primary_A));
replay.Ipk_secondary_actual_A = max(abs(replay.actual_secondary_A));
replay.Ipk_primary_error_A = replay.Ipk_primary_predicted_A- ...
    replay.Ipk_primary_actual_A;
replay.Ipk_secondary_error_A = replay.Ipk_secondary_predicted_A- ...
    replay.Ipk_secondary_actual_A;
end
