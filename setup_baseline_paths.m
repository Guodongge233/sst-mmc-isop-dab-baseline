function setup_baseline_paths()
%SETUP_BASELINE_PATHS Add baseline repository folders to the MATLAB path.
rootDir = fileparts(mfilename('fullpath'));
addpath(genpath(rootDir));
end
