# External root inputs

Root Inport blocks receive supplied signals. Their positive, consecutive port
numbers select entries in the root model's `inputs` cell array. Nested Inports
continue to receive signals from their enclosing subsystem wires. Input data
belongs to the root model and is saved with it.

In the command API, `sim`'s `LoadExternalInput`/`ExternalInput` and the From
Workspace block build these tables from workspace variables
([SIMULINK_API.md](SIMULINK_API.md#external-input-data)).

## Configure a sampled signal

```octave
model = ob_example ();
model.blocks(1).type = 'Inport';
model.blocks(1).value = 1;
model.inputs = {ob_input_signal ([0 0.5 1], [0; 1; 0], [1 1], 'zoh')};
result = ob_run (model, 0:0.1:1);
plot (result.t, ob_scope_data (result, 3));
```

`ob_input_signal(times, values, shape, method, zero_after)` validates and normalizes a
dataset. The result has `t`, `values`, `shape`, and `method` fields. Times become
a column vector; each row of `values` contains one complete signal sample.
There must be one row per time and `prod(shape)` columns per row. Times must be
finite and nondecreasing. Samples must be full, finite, real doubles.
`shape` is a two-element positive-integer vector `[rows cols]`; it defaults to
`[1 columns(values)]`. The default method is `zoh`.
The constructor also accepts a scalar struct with `t` and `values` fields and
optional `shape`, `method`, `zero_after` and `repeat_step` fields. It applies the same defaults and rejects
unknown fields. Simulation normalizes the input data without modifying the
supplied model, and records the normalized tables in `result.inputs`.

For a matrix signal, flatten each sample in Octave column order. This supplies
`[1 2; 3 4]` at time 0 and `[2 4; 6 8]` at time 1:

```octave
matrix_input = ob_input_signal ([0 1], [1 3 2 4; 2 6 4 8], [2 2], 'linear');
model.inputs{1} = matrix_input;
```

The downstream blocks must accept that matrix shape. In particular, an
Integrator's initial condition must have the same shape as its derivative.
Use `zeros(2,2)` for a two-by-two integrated state. A single sample specifies a
constant input for all simulation times.

Dataset positions follow port numbers, not block-array order. If a root Inport
with `value = 2` appears before the Inport with `value = 1`, it still receives
`model.inputs{2}`.

## Timing and interpolation

| Method | Between samples | At an input knot |
| --- | --- | --- |
| `zoh` | Holds the preceding sample. | Uses the new sample for outputs and discrete sampling. Continuous integration ending at the knot uses the previous sample's left limit. |
| `linear` | Interpolates each matrix component between adjacent rows. | Uses the last sample at that time. |

### Jumps at repeated timestamps

Use consecutive rows at the same time to represent a jump. Linear
interpolation approaches the first row at that time. The exact output,
discrete samples and the outgoing segment use the last row. A zero-order
hold keeps the value from the preceding distinct time until the jump.

```octave
s = ob_input_signal ([0 1 1 2], [2; 4; 8; 10], [], 'linear');
ob_input_value (s, 1, true)  % 4, incoming limit
ob_input_value (s, 1)        % 8, value at the jump
ob_input_value (s, 1.5)      % 9, on the outgoing ramp
```

These rules apply to data timestamps only. Requested simulation output
times must still increase strictly. When a workspace table starts or ends
with a jump, Octave Blocks uses the outermost sample for linear extrapolation
on that side because the two endpoint rows define no finite slope.

### Endpoint values

By default, the table holds its first and last samples outside the supplied
interval. Pass `true` as the optional fifth argument to return a zero of the
signal's shape strictly after the final sample. For example, with
`ob_input_signal ([0 1], [2; 4], [1 1], 'linear', true)`, the value at
one second is 4. The integral from zero to two seconds is 3. This option
corresponds to From Workspace's `OutputAfterFinalValue` setting
`'Setting to zero'`. A discrete source updates at its next clock hit.

RK4, ode45, and ode15s split continuous integration intervals at input knots.
This preserves jumps even when an input changes between requested output
times. The extra internal boundaries do not update Unit Delay or Discrete
Integrator blocks. Explicit sample-time rows control their own clocks;
inherited `[0 0]` rows retain the requested-output schedule. See
[MULTIRATE.md](MULTIRATE.md).
For example, a held input that jumps at 0.35 seconds is integrated from exactly
that time even if outputs are requested only at 0, 0.3, 0.6, and 1 seconds.

`ob_input_value(signal, time)` evaluates a dataset directly. Its optional third
argument requests the left limit at that time, which is useful for inspecting
ZOH transitions. The simulation engine applies this rule at integration
segment endpoints automatically.

## Editor and persistence

Add numbered **Inport** blocks at the root, then use **Inputs** to configure
each root port. The dialog accepts Octave expressions for sample times, sample
rows, and shape, plus `zoh` or `linear` as the method. Choose `hold`, `zero` or
`repeat T` (for example, `repeat 0.5` for a half-second sample interval)
for the output after the last sample. Expressions are evaluated
in the Octave base workspace when submitted. **Inputs** always configures root
data, including when the editor is displaying a subsystem's contents.

The editor checks each signal against its declared `model.port_shapes` entry.
For example, a port expecting `[2 1]` rejects a row vector of shape `[1 2]`.
The editor applies all port datasets together. Cancelling a later port or
entering invalid data leaves earlier ports and the undo and redo history
unchanged. The edits participate
in Undo/Redo and the unsaved-change marker. **Input demo** loads a model with a
sampled input feeding an Integrator and Scope.

Models may be saved before input data is configured. Simulation and C export
require a valid dataset for every root port. Extra datasets, malformed samples,
or input data attached to a nested subsystem are rejected. Renumbering a root
Inport in the editor or with `set_param` moves its saved dataset and shape
with the block. Deleting it removes its dataset. Configure newly added ports
before running. A separate `ExternalInput` table still supplies columns in
port-number order, so reorder that table yourself if needed.

For matrix input through the command API, put each sample on a separate
page. This example feeds a 2-by-3 signal to a single root Inport.

```octave
frames.time = [0; 1];
frames.signals.dimensions = [2 3];
a = [1 3 5; 2 4 6];
frames.signals.values = cat (3, a, 3*a);
out = sim ('plant', 'LoadExternalInput', 'on', 'ExternalInput', 'frames');
```

The same structure works as a From Workspace variable. At 0.5 seconds
linear interpolation gives `2*a`. Native `ob_input_signal` tables still
store one row per time, with each matrix flattened in column-major order.

```octave
model = ob_input_example ();
ob_save_model ('input-model.mat', model, [0 1 0.1]);
[model, settings, options] = ob_load_model ('input-model.mat');
result = ob_run (model, ob_time_grid(settings(1), settings(2), settings(3)), options);
```

## From Workspace sampling

In the Simulink command interface, interpolation controls how the block
reads the table. Sample time controls when it updates the output.

```octave
new_system ('sampled');
add_block ('simulink/Sources/From Workspace', 'sampled/F', ...
           'VariableName', '[0.25 2; 0.75 4; 1.25 6]', ...
           'Interpolate', 'off', 'OutputAfterFinalValue', 'Holding final value', ...
           'SampleTime', '0.5');
add_block ('simulink/Sinks/Out1', 'sampled/y');
add_line ('sampled', 'F/1', 'y/1');
out = sim ('sampled', [0 0.25 0.4 0.6 0.75 1 1.3 1.6]);
disp (out.yout(:)');  % 0 0 0 2 2 4 4 6
set_param ('sampled/F', 'SampleTime', '[0.5 0.125]');
out = sim ('sampled', [0 0.25 0.4 0.6 0.75 1 1.3 1.6]);
disp (out.yout(:)');  % 0 0 0 0 2 2 4 4
close_system ('sampled', 0);
```

At time zero the table has no preceding sample, so the output starts
at zero. The first value arrives at 0.25 seconds and reaches the output
at the 0.5-second clock hit. With the offset, the source samples at
0.125, 0.625, 1.125 and 1.625 seconds. The first data value therefore
reaches the output at 0.625 seconds. The source starts with a zero of
the signal's shape and keeps it until the first hit. The native clock
measures offsets from the start of the run; `sim` in the R2026b profile
measures them [from time zero](MULTIRATE.md#sample-hits-in-the-command-api).

Set `SampleTime` to `'0'` to follow the
table directly. See the [MathWorks From Workspace reference](https://www.mathworks.com/help/simulink/slref/fromworkspace.html)
and [supported options](SIMULINK_API.md).

## Repeating a sequence without timestamps

Set the From Workspace structure's `time` field to `[]`, disable interpolation
and specify a positive sample period or inherit a discrete clock. Each clock hit consumes one row
or one matrix frame. Choose `Cyclic repetition` to restart after the final
sample. The other supported choices are `Holding final value` and
`Setting to zero`.

```octave
seq.time = [];
seq.signals.values = [2; 4; 8];
seq.signals.dimensions = 1;
new_system ('looped');
add_block ('simulink/Sources/From Workspace', 'looped/F', ...
           'VariableName', 'seq', 'SampleTime', '[0.5 0.25]', ...
           'Interpolate', 'off', 'OutputAfterFinalValue', 'Cyclic repetition');
add_block ('simulink/Sinks/Out1', 'looped/y');
add_line ('looped', 'F/1', 'y/1');
out = sim ('looped', 0:0.25:2);
disp (out.yout(:)');  % 0 2 2 4 4 8 8 2 2
close_system ('looped', 0);
```

For a native table, set `s = ob_input_signal ((0:2)*0.5, [2; 4; 8]);`
and `s.repeat_step = 0.5;`. The interval must match the uniform spacing
of the supplied rows. Each time may differ from `t(1) + k*repeat_step`
only by rounding: at most 8 `eps` relative to the times' magnitude and
never more than `repeat_step/16`. So `[0 .1 .2 .3]` with
`repeat_step = 0.1` is accepted although `0.3 != 3*0.1`. The times are
stored as given. Repetition requires `zoh` and cannot be combined
with `zero_after`. Octave and generated C store one cycle. For direct
native inputs, the Octave integrator limits each integration interval to
one million repeated segments. Use a shorter output interval for faster
signals. The first sample
is held before the native table starts. From Workspace adds a clocked hold
that supplies zero until an offset hit. The example matches MATLAB R2026b
with Simulink's fixed-step `ode4` solver at a step size of 0.25 seconds.

## From Workspace inside a subsystem

Use the same block path inside a virtual, enabled, triggered or resettable subsystem. The command
API keeps its public Inports and control connections unchanged. For example,
this diagram adds a workspace signal to a constant supplied by the parent.

```octave
new_system ('nested');
add_block ('simulink/Sources/Constant', 'nested/u', 'Value', '10');
add_block ('simulink/Ports & Subsystems/Subsystem', 'nested/S');
delete_line ('nested/S', 'In1/1', 'Out1/1');
add_block ('simulink/Sources/From Workspace', 'nested/S/F', ...
           'VariableName', '[0 2; 1 4; 2 8]', 'SampleTime', '0.5');
add_block ('simulink/Math Operations/Add', 'nested/S/A');
add_line ('nested/S', 'In1/1', 'A/1');
add_line ('nested/S', 'F/1', 'A/2');
add_line ('nested/S', 'A/1', 'Out1/1');
add_block ('simulink/Sinks/Out1', 'nested/y');
add_line ('nested', 'u/1', 'S/1');
add_line ('nested', 'S/1', 'y/1');
out = sim ('nested', [0 0.25 0.5 1 1.5 2]);
disp (out.yout(:)');  % 12 12 13 14 16 18
close_system ('nested', 0);
```

In an enabled subsystem a timestamped source reads simulation time at each
active hit. An untimed sequence consumes one row per active hit. For example,
when the gate opens at 0.75 seconds on a 0.5-second clock, the first active
hit is at 1 second. The timed source then reads the value at 1 second and
the untimed source reads its first row. Both behaviors were checked against
Simulink R2026b with a constant added to the source.

In a sampled resettable subsystem a reset restores a Unit Delay's initial
condition while workspace playback continues. For example, an untimed
sequence of 2, 4, 8 with sample time `[0.5 0.25]` reads 4 at 0.75 seconds.
A reset at 1 second leaves 4 on the output until 8 arrives at 1.25 seconds.
The same hold applies to timestamped data inside a virtual child. Run
[`reference_ob_reset_workspace`](../tests/reference/reference_ob_reset_workspace.m)
in MATLAB with Simulink to reproduce the traces in `test_ob_external_inputs`.

`get_model` returns the executable graph. It routes nested tables through
private data ports and places the sampler outside a resettable subsystem
to preserve the held value. A [clocked Unit Delay](CONDITIONAL.md#resettable-subsystems)
inside the body can sample the source at a different rate.
An untimed sequence inside an enabled or triggered body uses one Unit Delay
per row so the sequence advances only on active hits. This increases generated
code size for long sequences.
`save_system` stores the original block and its workspace expression.

## Inherited sample time and triggers

Set `SampleTime` to `'-1'` to inherit the clock. In a triggered subsystem
this is required, including for sources inside a virtual child of that
subsystem. With timestamps, the source evaluates the table at each trigger
time. Without timestamps it consumes one row per trigger and holds the
output between triggers.

For example, with rows 2, 4, 8 and `Cyclic repetition`, rising edges at
0.5, 1.5, 2 and 3.5 seconds produce 2, 4, 8 and 2. The same sequence with
`Holding final value` ends at 8 and with `Setting to zero` ends at 0.
`test_ob_external_inputs` checks these cases against Simulink R2026b traces
with a constant of 10 added to the signal inside the subsystem.

Outside a triggered body, Octave Blocks follows downstream connections
through stateless operations and numbered ports of virtual subsystems.
A source can feed a Unit Delay in a sibling subsystem and inherit its
period and offset. A consumer with a continuous state, such as an
Integrator, takes precedence and requires timestamped data.

If several discrete blocks consume the same signal, the source uses a
common clock. These examples use two Unit Delays and match Simulink R2026b
with a 0.25-second fixed step.

| First delay | Second delay | Inherited sample time |
| --- | --- | --- |
| `0.5` | `1` | `0.5` |
| `0.5` | `0.75` | `0.25` |
| `[0.5 0.25]` | `[1 0.25]` | `[0.5 0.25]` |
| `[0.5 0.25]` | `[1 0.75]` | `0.25` |

The common period is the greatest common divisor of the periods. If the
offsets agree and fit inside that period, the source retains the offset.
Otherwise the offsets also contribute to the divisor and the clock starts
at the simulation origin. Inference stops at conditional boundaries and
inherited state blocks. If no consumer supplies a rate, the source uses
the configured model step.

## Generated C

Supported input tables, shapes, and interpolation are included in generated C
for standalone runs. A C host can supply replacement signals through the
generated input-provider API, including input-event boundaries for jumps.
The sampled-data and host input behavior, packing order, return codes, and
examples are documented in [CODEGEN.md](CODEGEN.md).

External sampled inputs do not trigger block sample hits themselves. Independent
sample times are configured through `model.sample_times`; a general event
system, broader data types, and arbitrary Octave callback inputs remain
compatibility work.

Run `test_ob_inputs` in Octave for scalar/matrix signal, interpolation,
discontinuity, discrete-timing, hierarchy, validation, and persistence checks.
