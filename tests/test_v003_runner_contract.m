function result = test_v003_runner_contract()
%TEST_V003_RUNNER_CONTRACT Reject frozen baselines and unequal state files.
root = fileparts(fileparts(mfilename('fullpath')));
text = fileread(fullfile(root,'scripts','run_v003_case.m'));
assert(contains(text,'commonOpFile'));
assert(contains(text,'no_frozen_reference_numbers = true'));
assert(~contains(text,'13.921') && ~contains(text,'13.790620'), ...
    'Runner contains a hand-filled no-preview reference.');
assert(~contains(text,'noff_sameplant_op'), ...
    'Runner contains a separate no-preview operating point.');
result = struct('pass',true,'frozenNumbersFound',false, ...
    'separateNoPreviewStateFound',false);
end
