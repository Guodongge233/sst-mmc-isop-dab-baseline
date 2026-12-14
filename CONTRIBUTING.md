# Contributing to the SST model

Independent reproductions are especially useful. A short report can help even if you cannot run the full switching experiment.

## Report a result

[Open an issue](https://github.com/Guodongge233/sst-mmc-isop-dab-baseline/issues/new) with your Git revision, MATLAB release, installed products, case ID, command and the first unexpected measurement or error. Include units and the measurement window. Remove local paths and private data before posting logs.

## Propose a change

1. Start from `main`. Give each new load profile a distinct case ID to preserve the original paired results.
2. Run the relevant checks in the [reproduction guide](docs/reproduce.md). For measurement changes, include a small example that demonstrates the original problem.
3. In the pull request, describe what changed, which cases you ran and what you observed. Indicate whether the results come from an average model, a switching simulation or hardware.

When comparing controllers, keep the plant, initial conditions and load schedule aligned. Report both link and output voltage changes. Include compact tables or plots where useful. Keep large MAT files, generated caches and machine-specific settings out of the pull request.
