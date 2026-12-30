# Compatibility and numerical audit

Use a fresh process from the checkout root. The suite creates temporary
models and clears the session's diagram and signal registries.

```sh
octave-cli -qf --eval "addpath(fullfile(pwd,'tests','audit')); run_audit()"
```

CI runs this command with a MEX toolchain and IDA. It requires acceleration,
checks signal shape and values, tests workspace rollback and incomplete
signal comparisons, runs five compatibility suites and checks analytical
solver trajectories and clock/gain chains. The timings are diagnostic.

For a fresh comparison on Windows with MATLAB and Simulink installed, run
`pwsh -File tests/audit/Compare-Matlab.ps1`. The script keeps the raw logs
and MAT files in a new temporary directory. It compares 19 printed records
at their displayed precision. The stepping example uses two MATLAB runs
with different stop times as the numerical reference. The solver and
[scaling](scaling/README.md) tests compare unrounded arrays. Adaptive
solvers use different output grids, so each trace is checked against the
analytic solution and only endpoints are compared directly.

The reference workloads sample a subset of the library. They do not establish
general Simulink compatibility or a guaranteed runtime ratio.
