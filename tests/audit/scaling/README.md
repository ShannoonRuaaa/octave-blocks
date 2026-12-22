# Clock and gain scaling audit

Run each command from the project root, in separate fresh sessions on the
same machine. Choose an unused absolute MAT path shared by both sessions.
The MATLAB session needs Simulink. The Octave session can also use an
empty path for an analytical check without MATLAB.

~~~matlab
% MATLAB
addpath('tests/audit/scaling')
stats = audit_scaling(fullfile(tempdir,'ob_scaling.mat'));
~~~

~~~octave
% Octave
ob_setup()
addpath('tests/audit/scaling')
stats = audit_scaling(fullfile(tempdir,'ob_scaling.mat'));
~~~

The model multiplies a clock by 1.0078125 at each gain. Each run checks
all timestamps exactly and every output against the closed form within
1e-12 absolute error. With a reference file, Octave also checks each
sample against Simulink. An optional second argument sets the repeat
count after one warm-up. The default is three measured runs per case.

The timer covers the simulation call including initialization and result
assembly. Model construction and trace extraction are outside it.
Octave uses default interpreted execution with full logging. Simulink
uses normal simulation with output and time saved. Different logging and
optimization settings affect the comparison. Use an idle machine and
increase repeats for performance investigations. Timings are diagnostic.

## Interpreting the measurements

At fixed 128 steps, the chain has 4, 16 or 64 gains. At fixed 16 gains,
the simulation takes 32, 128 or 512 steps of 1/128 second. Each reported
slope is log(last median / first median) / log(16). These are empirical
sensitivities. Fixed costs or noise can even produce negative values.

For B gains and S steps, the interpreted `ob_run` sample loop writes
S+1 rows of B+2 values into its full trace. That trace alone costs
Theta((S+1)(B+2)) cells and corresponding writes. The scalar chain
requires B gain evaluations per sample in a direct traversal. This
analysis excludes graph preparation and makes no general complexity
claim for feedback, adaptive solvers, or optimized backends.
