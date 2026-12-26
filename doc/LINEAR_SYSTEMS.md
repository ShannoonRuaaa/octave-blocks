# Continuous linear-system builders

`ob_state_space(A,B,C,D,x0)` and `ob_transfer_function(num,den,x0)` create
ordinary virtual subsystem models from Integrator, Gain, Sum, and interface
blocks. Their diagrams remain inspectable and editable, require no control
package, and use the existing solvers and C exporter.

```octave
model = ob_linear_system_example ();
result = ob_run (model, 0:.05:5);
octave_blocks (model);
```

This example drives `1/(s+1)^2` with a delayed unit step. Enter the plant in
the editor to inspect its realization. To reuse a builder, assign its returned
model to a Subsystem block's `value` field. To run it directly, configure its
root input data with the ordinary [Inport API](INPUTS.md).

## State-space equations

The builder implements `x' = A*x + B*u`, `y = C*x + D*u`, and initial state
x0. Dimensions are A(n,n), B(n,m), C(p,n), D(p,m), and x0(n,1); initial state
defaults to zero. One vector input port carries m-by-1 data when m is positive,
and one output port carries p-by-1 data. These equations and dimensions follow
the [State-Space reference](https://www.mathworks.com/help/simulink/slref/statespace.html).

```octave
plant = ob_state_space ([-1 0;0 -2], eye(2), [1 2;3 -1], ...
                        [.5 0;0 -.25], [.2;-.3]);
oscillator = ob_state_space ([0 1;-1 0], [], eye(2), [], [1;0]);
```

Empty B and D select an autonomous system with no input port. Zero states
produce pure feedthrough, or constant zero for an autonomous system. An
exactly zero D branch is omitted so an unnecessary dependency does not turn
state-breaking feedback into an apparent algebraic loop.

Parameters are finite, full, real numeric matrices converted to double. The
builder uses constant matrices. Sparse systems, time-varying parameters,
descriptor equations, and native Simulink block/file compatibility remain
outside this builder's scope.

## Transfer functions

The SISO builder accepts coefficient vectors in descending powers of s,
removes leading zeros, normalizes by the first nonzero denominator coefficient,
and requires a proper transfer function. Constant gain, direct terms, and zero
numerators are supported; common factors are not cancelled. These conventions
match the [Transfer Fcn reference](https://www.mathworks.com/help/simulink/slref/transferfcn.html).

```octave
plant = ob_transfer_function (1, [1 2 1]);   % 1/(s+1)^2
lead = ob_transfer_function ([2 1], [1 3]); % (2s+1)/(s+3)
```

For normalized denominator `[1 a1 ... an]`, the controllable realization uses
`x = [z z' ... z^(n-1)]'`, a superdiagonal of ones in A, last row
`[-an ... -a1]`, and B equal to the last coordinate vector. Padding the
numerator to `[b0 b1 ... bn]` gives D=b0 and
`C=[bn ... b1]-b0*[an ... a1]`.

Optional x0 refers to this realization's state, rather than output derivatives.
It is a builder extension: the native Simulink Transfer Fcn block uses zero
initial states. Internal state ordering is not promised to match `tf2ss`.
For SIMO zero-pole models use `ob_zero_pole`. Discrete realizations use
`ob_discrete_transfer_function` or `ob_discrete_state_space`. Descriptor
systems remain outside this subset.

## Control package interchange

The optional [GNU Octave Control package](https://gnu-octave.github.io/pkg-control/)
provides the numerical design and analysis functions. Install it once with
`pkg install -forge control` if it is missing. Load it before constructing
Control objects. Export loads the package on demand. Ordinary diagrams,
including saved imports, can run without it.

```octave
pkg load control
G = tf (1, [1 3 2]);
T = feedback (pid (2, 1) * G, 1);
fig = octave_blocks (T);
% Edit the diagram, then export the unsaved root model.
edited = ob_export_control (fig, 'tf');
bode (edited)
```

The editor starts with a unit step on the first input and zeros on the
others. Change this with Inputs. Run plots the root Outport when the
import has no Scope. For continuous models the initial grid is 0 to 10 s
in 0.01 s increments. Discrete models start with 100 sample intervals.
Adjust the grid in Settings for the dynamics of your system.

### Scripted conversion

```octave
pkg load control
plant = ss ([-2 1; -1 -3], eye (2), eye (2), zeros (2));
model = ob_import_control (plant, [0.5; -0.25]);
model.inputs = {ob_input_signal(0, [1 -0.5], [2 1])};
r = ob_run (model, 0:0.01:2);
y = ob_scope_data (r, find (strcmp ({model.blocks.type}, 'Outport')));
[G, info] = ob_export_control (model);
K = lqr (G, eye (2), eye (2));
sampled = ob_import_control (c2d (G, 0.05, 'zoh'), info.x0);
```

The script API returns a virtual subsystem with one column-vector Inport
and one column-vector Outport. Assign input data only when using it at
the root. Each input dataset row is a sample. A subsystem gets its input
from the surrounding diagram. `info.x0` uses the state ordering of the
state-space realization. Transfer functions do not encode initial states.

Exact export reads the current block values and verifies the state-space
builder wiring, block order and sample times. Renaming or moving blocks
and changing compatible gain values are supported. It also works with
`ob_transfer_function`, `ob_discrete_transfer_function` and their
state-space builders. Names for the system, input and output channels and
state-space states are kept as strings. Model history, user data and channel
groups are outside this interface.

For other continuous diagrams with root Inports and Outports, explicitly
request a local approximation with
`[G, point] = ob_export_control (model, 'ss', 'linearize', x0, u0)`.
This calls `ob_linearize`. Interpret G as perturbations about the returned
operating point. The resulting transfer function or state-space model
does not reproduce nonlinear dynamics away from that point.

Import accepts proper real `ss` and `tf` objects, including Octave's
`zpk` and proper PID results. Explicit descriptor matrices, unspecified
discrete periods, offsets and mixed rates are unsupported. For transfer
functions, `ssdata` selects the realization. Use Control's `d2c`,
`minreal`, `place`, `lqr`, `margin` and `nyquist` directly on the
exported system. No automatic model reduction is performed.

## Verification

Run `ob_setup ('tests'); test_ob_control_package ();` with Control installed.
For independent reference traces, run the following in MATLAB with Simulink
from the repository root, choosing an unused output path.

```matlab
addpath('tests')
reference_ob_control_matlab('control-reference.mat')
```

In Octave, run `test_ob_control_package ('control-reference.mat')` after
`ob_setup ('tests')`. The reference generator uses Simulink blocks and
MATLAB matrix exponentials and requires no Control System Toolbox.

`test_ob_linear_systems` checks analytical first/second-order responses, an
oscillator, MIMO feedthrough, autonomous/zero-state systems, zero numerators,
nonzero state, feedback, invalid parameters, and model persistence. State-space
cases run with RK4, ode45, and ode15s. Compiled fixtures separately compare
linear models under the existing static-double RK4 C subset.
