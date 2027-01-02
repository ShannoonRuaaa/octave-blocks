# Sample times and rate transitions

`model.sample_times` assigns a period and offset to each block in that diagram.
Each row is `[period offset]`; its position matches the block-array position.
Omitting the field or using `[0 0]` retains the existing output-schedule behavior.
Unit Delay, Discrete Integrator, Rate Transition and non-virtual Subsystem
blocks may have a positive period. Other block rows must be `[0 0]`.

```octave
model = ob_example ();
model.blocks(2).type = 'Unit Delay';
model.blocks(2).value = -1;
model.sample_times = [0 0; 0.25 0; 0 0];
result = ob_run (model, [0 0.1 0.6 1]);
plot (result.t, ob_scope_data (result, 3));
```

The Time source is sampled by the delay every 0.25 seconds, independently of
the irregular requested output times. Its delayed output is -1 initially,
0 after the hit at 0.25, 0.25 after 0.5, and so on. Adding output timestamps does
not change the trajectory of blocks whose periods are explicit.

## Sampled feedback

Open **Control and electronics → Sampled feedback demo** in the editor,
or build the same diagram from Octave. The sensor samples every 50 ms.
The PID runs every 100 ms. The actuator first updates at 50 ms and then
every 200 ms. Between hits the RC circuit evolves under the held voltage.

```octave
pid = ob_pid_controller (1, .2, .01, 10, struct ('domain','discrete','Ts',.1));
m = ob_hybrid_loop (ob_rc (1, 1), pid, [.05 0; .2 .05]);
r = ob_run (m, 0:.01:4);
plot (r.t, ob_scope_data (r, 8), r.t, ob_scope_data (r, 9));
legend ('Capacitor voltage', 'Sensor reading');
```

The two rows specify sensor and actuator clocks in seconds. Scope 10
shows the applied command. The optional fourth and fifth arguments are
the constant reference and initial command, both column vectors. Sensor
feedback starts at zero. A numeric controller applies a scalar or matrix
gain to the error. For two channels, try this plant and unity feedback.

```octave
plant = ob_state_space (-eye(2), eye(2), eye(2), zeros(2));
m = ob_hybrid_loop (plant, eye(2), [.1 0; .2 0], [1;2], [0;0]);
report = ob_check_diagram (m);
```

The builder automatically checks fixed signal dimensions and rejects
instantaneous algebraic loops. The editor menu also offers this check
on demand. A sampled hold can feed through at a hit. Use a real delay
only where the model calls for one. The check uses the C exporter's
static shape rules and requires configured root inputs. It inspects
conditional bodies even while disabled, without executing user functions.
Arbitrary host functions and variable-size signals remain outside this check.
Ordinary simulation retains its existing numerical loop solver.

### Inspecting a signal inside a subsystem

Select a block and choose **Control and electronics → Check dimensions
and direct loops** to see the dimensions of each port. From Octave, pass
the block indices from the root down to the selected block. Each output
has a row in `dims` giving its row count and column count.

```octave
m = ob_scalar_initial_example ('nested');
[report, dims, inputs] = ob_check_diagram (m, [5 3 2]);
assert (dims, [1 2]);
assert (inputs, [1 2]);
disp (report.children{5}.sample_times);
[report, sizes] = ob_check_diagram (m, {2, [5 3 2]});
assert (sizes{1}, sizes{2});
```

The report keeps virtual subsystems in the parent graph. Conditional
subsystems have separate reports indexed by their compiled core ID in
`children`. A core has shape `[0 0]` because its numeric outputs are
stored separately. Use the original block path for the port query above.

### Editable subsystem templates

Choose a template from **Control and electronics** and enter the subsystem
to inspect its gains and states. Use the builders for custom parameters.

| Builder | Input and output | Initial state |
| --- | --- | --- |
| `ob_rc(R,C,v0)` | Source voltage to capacitor voltage | Voltage |
| `ob_rlc(R,L,C,x0)` | Series circuit source voltage to capacitor voltage | Current, capacitor voltage |
| `ob_dc_motor(R,L,J,b,Kt,Ke,x0,ports)` | Armature voltage and optional load torque to angular speed in rad/s | Current, speed |
| `ob_pid_controller(P,I,D,N,options)` | Error to control signal | Set via options |
| `ob_luenberger_observer(A,B,C,D,L,x0,rate)` | Stacked column of controls and measurements to estimated states | State estimate |

Use SI units and column vectors for states. For a continuous observer,
omit the rate or use `[0 0]`. For a discrete predictor, supply discrete
matrices, the predictor gain and a positive period with its offset.
The motor defaults to one voltage input and zero load. Choose `'split'`
for separate voltage and load inputs or `'stacked'` for one column vector
`[voltage; load]`. Positive load torque opposes positive rotation, so
`J * dω/dt = Kt * i - b * ω - load`. A negative load assists the motor.
This example applies a 0.02 N m load after 0.17 seconds.

```octave
motor = ob_dc_motor (2, .5, .02, .08, .04, .03, [0; 0], 'split');
motor.inputs = {ob_input_signal(0, 3), ob_input_signal([0 .17], [0; .02])};
r = ob_run (motor, 0:.01:1, struct ('solver', 'ode45'));
speed = cell2mat (r.values(:,end));
```

The following scalar observer example supplies two channels at one root port.

```octave
obs = ob_luenberger_observer (-1, 2, 1, .5, 3);
obs.inputs = {ob_input_signal([0 1], [2 4; 2 4], [2 1])};
estimate = ob_run (obs, 0:.01:1);
disp (estimate.values{end,end});
```

### Design an observer from desired poles

With the optional Octave control package loaded, supply one pole per
state. The builder calls `place(A.', C.', poles).'` once and returns the
numeric gain as a second output. Simulation and generated C use that
gain directly. You can still supply a numeric gain without installing
the control package.

```octave
pkg load control
A = [0 1; 0 0];
C = [1 0];
design = struct ('poles', [-2+1i -2-1i]);
[obs, L] = ob_luenberger_observer (A, [0;1], C, 0, design);
disp (eig (A - L*C));
```

Use an observable pair and complex poles in conjugate pairs. For a
decaying error choose poles in the open left half-plane for continuous
models or inside the unit circle for discrete predictors. Supply discrete
matrices and discrete poles directly when the sample period is positive.
See the [Octave control package reference](https://gnu-octave.github.io/pkg-control/place.html).

### Steady-state Kalman gains

When you know the noise statistics, pass a covariance structure in the
gain position. The optional Octave control package computes the gain once.
The resulting subsystem contains numeric matrices and runs without the
package. The following example has one state and a known input.

```octave
pkg load control
noise = struct ('Q', .875, 'R', 1);
[pred, L, P] = ob_luenberger_observer (.5, .2, 1, 0, noise, [], [.1 0]);
pred.inputs = {ob_input_signal(0, [1 1], [2 1])};
r = ob_run (pred, [0 .1 .2]);
disp (cell2mat (r.values(:,end)));  % 0, 0.45, 0.5625
```

By default a discrete observer reports the estimate before processing
the current measurement. Here the predictor gain is 0.25 and the prior
error variance is 1. The measurement at time zero first affects the
output at 0.1 seconds. Continuous models use the continuous estimator.
The third output is empty for explicit gains and pole placement.

The design assumes process noise `w` enters the state equation through
`G*w` and measurement noise enters the output through `H*w + v`. Use
`Q` for the covariance of `w`, `R` for that of `v` and optional `N` for
their cross covariance. By default `G` is identity and `H` and `N` are
zero. The joint covariance must be positive semidefinite and the
effective measurement covariance positive definite. Use noise intensities
for continuous designs and per-step covariances for sampled designs,
including `'track-input'`. The builder does not inject random noise or
update the covariance during simulation.

Set `noise.type = 'current'` to correct the reported state at each
measurement hit. The internal predictor still uses `L` to advance once
per hit. The fourth output `Mx` maps the current innovation to the state
correction. For the example above, `L = 0.25`, `Mx = 0.5` and the first
reported estimate changes from zero to 0.5.

```octave
noise.type = 'current';
[obs, L, P, Mx] = ob_luenberger_observer (.5, .2, 1, 0, noise, [], [.1 0]);
obs.inputs = pred.inputs;
r = ob_run (obs, [0 .1 .2]);
disp (cell2mat (r.values(:,end)));  % 0.5, 0.725, 0.78125
```

The output holds the initial state until the first hit, then holds each
corrected value until the next hit. This mode supports both standard and
tracked inputs. It introduces direct dependence on the measurement and,
when `D` is nonzero, the command. Use the default `'delayed'` mode to
break an instantaneous feedback loop. `P` remains the prior covariance.
`Mx` is empty for delayed, continuous and explicit-gain designs.

### Continuous covariance dynamics

For a continuous Kalman–Bucy observer, supply an initial covariance
`P0` and leave the sample rate at `[0 0]`. The continuous solver advances
the estimate and the **Error covariance** Integrator together. The
builder returns the initial gain and covariance. This mode works without
the control package.

```octave
noise = struct ('P0', 0, 'Q', 1, 'R', 1);
[obs, L, P] = ob_luenberger_observer (0, 1, 1, 0, noise);
obs.inputs = {ob_input_signal(0, [0 1], [2 1])};
r = ob_run (obs, 0:.05:2, struct ('solver', 'ode45', 'maxstep', .02));
estimate = cell2mat (r.values(:,end));
plot (r.t, estimate, r.t, 1-sech(r.t));
```

In this example the covariance is `tanh(t)` and the estimate is
`1-sech(t)`. In general the covariance derivative is
`A*P + P*A' + W - L*(C*P + S')`, where `W` is the process intensity,
`S` is the process and measurement cross intensity and
`L = (P*C' + S)/V` uses the effective measurement intensity `V`.
Noise statistics are constant by default. Large integration steps can cause
loss of positive semidefiniteness. Check convergence with smaller steps
or tighter tolerances for poorly conditioned systems.

### Recursive covariance for sampled observers

Add `P0` to the noise structure to start from a known prior covariance
and recompute the gains at each sample. Use a symmetric positive
semidefinite matrix with one row and column per state. This mode
requires a positive sample period. It uses ordinary Octave Blocks
operations and works without the control package.

```octave
noise = struct ('P0', 0, 'Q', 1, 'R', 1, 'type', 'current');
[obs, L, P, Mx] = ob_luenberger_observer (1, 1, 1, 0, noise, [], [.2 0]);
obs.inputs = {ob_input_signal(0, [0 1], [2 1])};
r = ob_run (obs, [0 .2 .4]);
disp (cell2mat (r.values(:,end)));  % 0, 0.5, 0.8
```

Here the initial estimate has zero uncertainty. The first measurement
therefore has no effect. Process noise increases the uncertainty before
the next measurement. The current gain rises from 0 to 0.5 to 0.6.
The builder returns the initial gains and prior covariance. The
subsystem's **Prior covariance** Unit Delay stores the evolving matrix.

The implementation conditions a joint prediction on one sensor at a
time, retaining correlations between sensors, process noise and
measurements. Current and delayed outputs, separate and stacked ports,
and `'track-input'` are supported. Plant matrices remain fixed.
This covariance update uses subtraction and can lose
precision for ill-conditioned measurements. It is not a square-root filter.

### Change noise statistics during simulation

With `P0` set, add an `alternate` structure containing a second `Q` and
`R` and optionally `N` (defaults to zero). Both profiles share `G` and
`H`. This adds a scalar input after the existing ports, port 2 for
stacked inputs or port 3 for split inputs. Connect a sensor quality
signal or supply a schedule as shown below.

```octave
alt = struct ('Q', 2, 'R', 4);
noise = struct ('P0', 0, 'Q', 1, 'R', 1, 'alternate', alt);
obs = ob_luenberger_observer (0, 1, 1, 0, noise);
obs.inputs = {ob_input_signal(0, [0 1], [2 1]), ...
              ob_input_signal([0 1], [0; 1], [], 'linear')};
r = ob_run (obs, 0:.01:1, struct ('solver', 'ode45'));
```

The input saturates to the interval [0, 1]. Zero selects the base
profile and one selects the alternate. Intermediate values interpolate
the joint covariance before calculating the gain. Both endpoints are
validated when the model is built. Continuous observers evaluate the
blend at solver stages. Sampled observers read it at each measurement
hit, including when tracking a continuous command. The builder's gain
outputs describe the base profile at the initial covariance.

### Drive a hybrid loop with external signals

Pass an `ob_input_signal` as the fourth argument for a changing reference.
Use a column shape such as `[2 1]` for a two-state target. With a split
observer configured for two noise profiles, supply a scalar signal as
the seventh argument. For example, increase measurement noise while
tracking a ramp on an RC circuit.

```octave
d = struct ('P0',1,'Q',.1,'R',1,'alternate',struct('Q',.1,'R',4));
obs = ob_luenberger_observer (-1, 1, 1, 0, d, [], [0 0], 'split');
target = ob_input_signal ([0 1 2], [0;1;1], [], 'linear');
blend = ob_input_signal ([0 .75 1.5], [0;1;0]);
m = ob_hybrid_loop (ob_rc (1,1), 2, [.05 0; .1 0], target, 0, obs, blend);
r = ob_run (m, 0:.05:2, struct ('solver','ode45'));
plot (r.t, ob_scope_data (r, 8), r.t, ob_scope_data (r, 12));
legend ('Plant voltage', 'Estimated voltage');
```

The reference and blend appear in `m.inputs` in that order. With a constant
reference the blend alone occupies port 1. Replace those signals with
same-shaped inputs to replay a different scenario. The actuator still
holds its command between hits. The blend follows the observer clock,
independently of the sensor and actuator clocks.

### Feedback from estimated states

Select **Control and electronics → Observer feedback demo** to control a
series RLC circuit using only a voltage measurement. The sensor samples
every 50 ms, the predictor updates every 100 ms and the actuator samples
every 200 ms. The observer estimates both current and voltage. Scope 12
records these estimates in that order.

```octave
m = ob_observer_feedback_example ();
r = ob_run (m, 0:.05:8);
z = ob_scope_data (r, 12);
plot (r.t, ob_scope_data (r, 8), r.t, z(:,2));
legend ('Capacitor voltage', 'Predicted voltage');
```

For a custom model, pass `'split'` as the eighth argument to
`ob_luenberger_observer` and supply the resulting subsystem as the sixth
argument to `ob_hybrid_loop`. Port 1 receives the held actuator command
and port 2 receives the sampled measurement. The controller multiplies
the state reference minus the estimate by its gain. Choose the reference
for the desired equilibrium, accounting for steady-state error.

### Track commands between predictor hits

The default discrete predictor uses the command at its own hit for the
whole prediction interval. When the actuator can change sooner, use
`'track-input'` with **continuous** plant matrices and a **discrete**
predictor gain or discrete poles. In this example the actuator runs
every 70 ms with a 30 ms offset. The observer updates every 200 ms.

```octave
obs = ob_luenberger_observer (-1, 1, 1, 0, .3, [], [.2 0], 'split', 'track-input');
m = ob_hybrid_loop (ob_rc (1, 1), 2, [.2 0; .07 .03], 1, 0, obs);
r = ob_run (m, 0:.01:1, struct ('solver', 'ode45'));
plot (r.t, ob_scope_data (r, 8), r.t, ob_scope_data (r, 12));
```

The estimate is the sum of a sampled continuous response and a discrete
correction. Before a delayed first hit the output holds the initial
estimate while the input response accumulates. At each hit the predictor
uses the new measurement to correct the next estimate. The continuous
solver follows the command between hits.

To keep the two terms bounded on unstable plants, the builder computes
the sampled transition `Ad` and held-input map `Gamma` for the pair
`(A, I)` using `ob_c2d_state_space`. During each interval the continuous
response follows `z' = A*z + B*u - K*z[k]`. The builder chooses
`K = pinv(Gamma, tolerance)*Ad` and adds `Gamma*K*z[k]` to the next
discrete correction. This cancels the effect of the internal feedback
on the estimate while removing accumulated response in directions
reachable by held inputs. Near resonance the pseudoinverse drops weak
directions. Very long periods or poorly scaled systems can still lose
precision. Use a shorter period when growth within one interval is large.

## Mixed-rate arithmetic

In the R2026b command profile, a Unit Delay with `SampleTime = -1`
inherits a known discrete input clock. Sum and Product use the greatest
common divisor of zero-offset input periods. For example, inputs sampled
every 0.5 s and 0.75 s give an inherited period of 0.25 s. With a solver
step of 0.125 s, the delay holds its initial condition for the first two
samples and publishes the value computed at time zero at 0.25 s.

The resolved delay period travels with the executable model returned by
`ob_simulink ('get_model', name)`. Changing output times leaves those
hits intact. See [the mixed-rate comparison](../tests/audit/test_ob_mixed_clocks.m)
for the MATLAB, Octave and generated C checks.

For inputs with a shared offset smaller than the common period, the
result keeps that offset. With clocks `[0.5 0.125]` and `[0.75 0.125]`,
the result clock is `[0.25 0.125]`. The inherited delay emits zero before
0.125 s, its initial condition at 0.125 s and the first sample at 0.375 s.
If offsets differ or the shared offset reaches or exceeds the common
period, the result starts at zero time. Its period is the greatest common
divisor of all periods and positive offsets. See the
[six offset cases](../tests/audit/test_ob_offset_arithmetic.m).

### Feedback with an inherited Unit Delay

When a sampled signal drives a Sum inside a feedback loop, an inherited
Unit Delay in the loop follows that signal's clock. For example, sum
the 0.5 s and 0.75 s inputs first, then add half the previous state.
The state updates every 0.25 s. A second accumulator downstream can
inherit the same period through a Gain. The
[feedback comparison](../tests/audit/test_ob_feedback_clocks.m) checks
both states, including the case where the two clocks share an offset.

Feeding different rates into separate sums inside the same inherited
loop raises an inconsistent sample times error. Combine the inputs
before the loop or set the Unit Delay sample time explicitly. A loop
without a known external discrete clock needs an explicit rate for
independent scheduling. This inference does not solve instantaneous
algebraic loops.

### Rate Transition after local arithmetic

In the R2026b profile, set `OctaveInputSampleTime` to `'auto'` on a Rate
Transition fed by a Sum or Product in the same diagram. With input periods
of 0.5 s and 0.75 s, the transfer sees the common 0.25 s clock. For a
deterministic 0.125 s output with integrity enabled, the first two samples
hold the initial condition. At 0.25 s the transfer publishes the arithmetic
result from time zero. A 0.5 s output samples the current result at each hit.

The [transfer comparison](../tests/audit/test_ob_mixed_transfers.m) checks
clock queries and outputs against Simulink, including a third input that
changes the common period. In a virtual, enabled or resettable subsystem,
the arithmetic inputs can arrive through different parent ports. For
example, feed the 0.5 s and 0.75 s signals through two Inports and connect
their Product through a Gain to an internal transfer. The transfer inherits
0.25 s. Changing the second source to 1 s updates the clock to 0.5 s.
See the [subsystem comparison](../tests/audit/test_ob_inner_mixed_transfers.m)
for the model and sparse output checks.

If the transfer lives outside the subsystem and receives the mixed result
directly from its Outport, specify the input period. Native mode retains its
single-rate transfer inference and output-schedule timing for inherited delays.

### External Delay initialization

In the R2026b profile, set `InitialConditionSource` to `Input port`
to seed a Delay from another signal. Connect the initial value to
port 2 for a fixed length or port 3 when port 2 supplies the length.
The first sample hit fills the history with the value at that instant.
Later changes to the initial input do not affect the stored samples.

For example, a three-stage Delay driven by a constant 9, with a Clock
as its initial input and sample time `[.5 .25]`, emits zero until .25 s.
It then emits .25 until 1.75 s, when the first 9 arrives. The history
capacity must be positive.

For a scalar input, a row or column vector supplies one sample per
stage. For a column signal, use a matrix with one row per channel and
one column per stage, oldest first. A three-stage Delay initialized
with `[1 2 3; 4 5 6]` emits `[1;4]`, `[2;5]` and `[3;6]` on its first
three hits. A variable Delay with the same upper limit and a requested
length of two starts with `[2;5]`. A scalar initial value fills all
channels and stages. A scalar data input expands to the history's
channel count.

These layouts need statically known dimensions. The
[external history comparison](../tests/audit/test_ob_delay_port_history.m)
covers changing history and length inputs, offset clocks, compiled widths
and sparse output requests. The block keeps one copy of the initial
history, captured at the first hit, and reads one column of it per hit
until the data input has crossed the delay. Its stored coefficients and
block count therefore grow linearly with the delay capacity.

### Variable delay length

In the R2026b command profile, use the second port of a Delay block to
select how many samples back to read. For example, in an open model
with sources named `Data` and `Length`:

```octave
add_block ('simulink/Discrete/Delay', [m '/D'], ...
           'DelayLengthSource', 'Input port', 'DelayLengthUpperLimit', '3', ...
           'InitialCondition', '[10 20 30]', 'SampleTime', '[.5 .25]');
add_line (m, 'Data/1', 'D/1');
add_line (m, 'Length/1', 'D/2');
```

At 0.25 seconds and every 0.5 seconds thereafter, the block truncates
the scalar request toward zero and clamps it to the range 0 through 3.
At the first hit, lengths 0, 1, 2 and 3 select the current input, 30,
20 and 10 respectively. The output holds between hits. The history
advances even when the selected length is zero. With inherited timing,
the data input supplies the clock. Use an explicit period when the
length input alone carries the desired clock.

The upper limit must be a positive integer and defaults to 100. Choose
the smallest limit that covers the required history. Model size and
per-hit work grow linearly with the limit because each sample uses
one Unit Delay and one Switch. Fractional requests truncate silently.

### Explicit and inherited delay chains

In the R2026b command profile, Unit Delay and positive-length Delay
blocks emit zero before a positive first offset. At the first hit the
port publishes its initial condition. A three-sample Delay repeats a
scalar condition for three hits, then publishes the first captured input
on the fourth. A discrete sample time inherited from an upstream delay
applies to every stage of the chain.

For a Delay of length N greater than one, supply N initial samples in
output order. A row or column vector such as `[1 2 3]` initializes a
scalar signal. For column signals, put one sample in each column of an
initial history matrix. For example, `[1 2 3; 4 5 6]` emits `[1;4]`,
`[2;5]`, then `[3;6]`. Repeat a column for uniform vector initialization. This
interpretation applies only to the R2026b command profile.

For example, a Unit Delay with initial condition 4 and sample time
`[0.5 0.375]` contributes zero to a downstream continuous Integrator
until 0.375 s. Over the following half second it contributes 2.
The [hybrid delay comparison](../tests/audit/test_ob_offset_delays.m)
checks the integral and the sampled outputs on dense and sparse grids.

### Inherited FIR clocks

In the R2026b command profile, a Discrete FIR Filter with
`SampleTime = -1` runs at the clock of its data input. For example,
behind a Zero-Order Hold with sample time `[.5 .25]` it advances every
0.5 s starting at 0.25 s, whatever the solver step. An input combining
0.5 s and 0.25 s signals gives a 0.25 s filter. Continuous data uses the
base rate. The same rule applies inside virtual, enabled and nested
subsystems. In a triggered subsystem the filter advances on each trigger.
The output is zero before the first hit, also for an explicit offset.

With `CoefSource` set to `Input port`, the weights do not affect the
filter's clock or that of the blocks after it. Each hit reads the latest
weights, which may change more slowly or continuously. Weights with a
shorter discrete period than the data, or the same period and a smaller
offset, raise `ob_simulink:InconsistentSampleTimes`. Simulink rejects the
same models. Give the filter an explicit period to use such weights.

The [FIR clock comparison](../tests/audit/test_ob_fir_clocks.m) checks
these cases against the filter equation, with compiled and saved models
on nonzero offsets.

### Inherited clocks of filters and other states

In the R2026b command profile, a Discrete Filter, Discrete Transfer Fcn,
Discrete State-Space, Relay or Backlash with `SampleTime = -1` runs at the
clock of its input, as Unit Delay, Delay, Discrete FIR Filter and
Discrete-Time Integrator do. The rules below apply to all of them, except
that a Relay or Backlash with continuous input has no clock and follows that
input:

- **Discrete input.** The block takes the period and offset of the input.
- **Continuous input.** The block runs at the fixed step. Under a
  variable-step solver it uses the common period of the model, or without
  discrete clocks the [default period](#variable-step-timing). This includes
  signals from Sine Wave, Ramp, Signal Generator, Chirp Signal and time-based
  Pulse Generator blocks and paths through stateless library blocks. Before,
  only Clock and continuous states were recognized, and other states updated
  at every output time. A Unit Delay that accumulates a continuous
  signal, so that it is in a loop with a Sum, follows the same rule.
- **Constant input.** The block takes the clock of the blocks it feeds. For
  example, a filter of a Constant whose output is added to a 0.5 s signal
  runs every 0.5 s. When nothing downstream has a clock, it runs at the
  fastest rate of the model. A Memory block has the rate of the fixed step.

Expected values stepped by hand from these rules are checked in Octave and
Simulink by the [start time comparison](../tests/audit/test_ob_start_time.m).

### Inherited clocks of library blocks

In the R2026b command profile, these blocks follow the same rules when
their sample time parameter is -1:

| Blocks | Parameter |
| --- | --- |
| Counter Free-Running, Counter Limited, Repeating Sequence Stair, Unit Delay Enabled, Unit Delay Resettable | `tsamp` |
| Tapped Delay | `samptime` |
| Uniform Random Number, Random Number, Digital Clock, sample-based Pulse Generator, Discrete Zero-Pole, Zero-Order Hold, Constant | `SampleTime` |
| Difference, Discrete Derivative, Transfer Fcn First Order, Transfer Fcn Lead or Lag, Transfer Fcn Real Zero, MinMax Running Resettable, Detect Change, Detect Increase, Detect Decrease, Detect Rise Positive, Detect Rise Nonnegative, Detect Fall Negative, Detect Fall Nonpositive | `SampleTime`, an Octave-only parameter; Simulink's blocks always inherit |

-1 is the default, except for the sources in the third row: Constant has
`inf`, Pulse Generator and Digital Clock have 1 and the random numbers 0.1.

- **Sources.** A block without an input has a constant input in the sense of
  the previous section. In an enabled or resettable subsystem it runs at the
  fastest clock of the body, its inputs and its control, and in an atomic or
  For Each subsystem at the fastest clock of the body and its inputs. A
  Counter Limited behind a 0.25 s enable signal therefore advances every
  0.25 s while it is enabled.
- **Loops and actions.** In an iterator subsystem the block advances once per
  iteration, and in an action subsystem once per activation. Both run at their
  own clock, even when the model has a faster one. Blocks in an iterator
  subsystem report a `CompiledSampleTime` of `[-1 -1]`. Step and Sine Wave are
  refused there.
- **Rate Transition.** A Rate Transition does not pass its output sample time
  back to a source.
- **Event-driven subsystems.** In a triggered or function-call subsystem the
  block advances once per execution. A Discrete Derivative is refused there.
- **Two inputs.** Unit Delay Enabled and Unit Delay Resettable run at the
  common clock of both inputs. MinMax Running Resettable needs one input
  whose clock contains that of the other, as in Simulink; other pairs raise
  `ob_simulink:InconsistentSampleTimes`.
- **Variable-step solvers.** When the fastest signal is continuous, random
  numbers, Digital Clock and sample-based pulses raise
  `ob_simulink:UnresolvedClock`, because there is no period to inherit.
- **Zero-Order Hold.** A hold of constant data has no clock. A hold of
  continuous data samples at the solver step.
- **Constant.** With `inf` the value never changes and the block has no
  clock. With a period, `[period offset]` or -1 the block has that clock and
  passes it on to inherited blocks that it feeds, and its output is zero
  before the first hit. A subsystem output that it drives directly, with an
  `InitialOutput` of `[]`, shows the value from the first hit on, even before
  the subsystem first runs. 0 means the fixed step. A period or 0 is refused in triggered, action and function-call
  subsystems.
- **Sine Wave and Step.** `SampleTime` 0 is the default and continuous. With a
  period or `[period offset]` the block holds the value of its last sample hit
  and outputs zero before the first one. With -1 the block takes the clock of
  the blocks that it feeds. It stays continuous when they are continuous, or
  under a variable-step solver without another clock. `[0 1]` is refused. Clock,
  Ramp, Signal Generator, Chirp Signal and Repeating Sequence have no sample
  time parameter in Simulink either.
- **Repeating Sequence Interpolated.** `tsamp` of -1 means the smallest
  difference of `TimeValues`, as in Simulink, so the block has a period of
  its own and is refused in event-driven subsystems.

The [sample time comparison](../tests/audit/test_ob_sample_times.m) steps
these rules by hand and runs in Octave and Simulink.

### Discrete solvers

In the R2026b profile, `Solver` can be `FixedStepDiscrete` or
`VariableStepDiscrete`. Without continuous states they take the same steps
as any other fixed-step or variable-step solver. With continuous states
`sim` raises `ob_simulink:UnsupportedSolver`, as Simulink does.

### Discrete-time integrator clocks

In the R2026b command profile, a forward Euler Discrete-Time Integrator
with `SampleTime = -1` inherits a known discrete input period and offset.
The period determines both when the state advances and the factor
multiplying its input. For example, if a Zero-Order Hold samples every
0.5 s, the next state is `x + 0.5*u` even when the solver steps every
0.125 s. With a positive offset, the block emits zero until the first
hit and then exposes its initial condition. This also applies to
explicitly specified positive offsets.

The [integrator comparison](../tests/audit/test_ob_integrator_clocks.m)
checks a continuous ramp, a sampled ramp, the integral of the held
output and a sampled feedback loop with input `u - x`.

### Integration and accumulation methods

Set `IntegratorMethod` to a method such as `Integration: Trapezoidal` or
`Accumulation: Backward Euler`. Integration scales the sampled input by
the sample period. Accumulation uses a scale of one. Call the resulting
increment `d`. At a sample hit the block computes the output below and
then advances the stored state to `x + d`.

| Method | Output at a hit |
| --- | --- |
| Forward Euler (default) | `x` |
| Backward Euler | `x + d` |
| Trapezoidal | `x + d/2` |

With the default initialization, the first hit uses the specified initial
condition for `x`. The latter two methods have direct feedthrough. Switching
from forward Euler can therefore introduce an algebraic loop.

Use an explicit positive sample period or, in the R2026b profile, inherit
a known discrete input clock. With a continuous Clock input and
`ode4`, the integrator inherits the fixed step, including an automatic
step. For adaptive solvers, see [variable-step timing](#variable-step-timing).
The
[six-method comparison](../tests/audit/test_ob_integrator_methods.m)
checks sample hits, held outputs and compiled port clocks.

### Automatic fixed-step timing

In the R2026b profile, `FixedStep = auto` uses the common grid of
periodic hits in the model. Without periodic hits, the default grid
divides the simulation span into 50 intervals. For example, 0.5 s and
0.75 s periods give a 0.25 s step. Adding a 0.125 s offset to the first
clock reduces the step to 0.125 s.

An inherited discrete integrator driven by a Constant uses the base
step when a continuous Clock is present. In a purely discrete model
with those two periodic sources, it takes the faster task's clock
`[0.5 0.125]`, including its offset. An integrator driven directly by a
discrete signal keeps that signal's own clock. The
[automatic timing comparison](../tests/audit/test_ob_auto_integrator.m)
checks output times, state values and compiled clocks.

When the shortest period belongs to several tasks, the inherited
clock uses the earliest offset among them. For example, the
[equal-period comparison](../tests/audit/test_ob_equal_periods.m)
checks that both orders of `[0.5 0.375]` and `[0.5 0.125]` select
`[0.5 0.125]`. The first Forward Euler update becomes visible at
0.625 s for this clock.

### Variable-step timing

In the R2026b profile, a Discrete-Time Integrator with `SampleTime = -1`
driven by Clock uses the common grid of periodic hits when the model
has discrete clocks. Otherwise the default period is the simulation span
divided by 50, capped by an explicit `MaxStep`. A smaller solver step
between hits leaves the sampled output unchanged.

For example, a 3 s run with a 0.5 s Zero-Order Hold gives the integrator
a 0.5 s period. With no continuous states and automatic `MaxStep`, the
output grid starts at 0, 0.06, 0.12, …, 0.48 and restarts at 0.5 s.
The first 0.5 s interval has nine logged samples before the next hit.
Specifying output times bypasses this logging grid.

The [variable-step comparison](../tests/audit/test_ob_variable_integrator.m)
checks compiled periods, discrete timestamps and the integral of a
held signal under `ode45` and `ode15s`. For continuous states it checks
the values at each solver's output times.

### Adaptive output times

With `Solver = ode23` or `ode45` in the R2026b profile, smooth continuous models
with explicit discrete clocks log accepted integration steps and every
scheduled hit. At a hit, the logged sample includes the discrete update.
For example, a 3 s run with a 0.5 s integrator and `MaxStep = 0.4` can
log at 0.5, 0.9 and 1 s. Changing the initial slope or tolerance can
change the number of output rows. Use `SpecifiedOutputTimes` for a
fixed set of timestamps.

The [ode23 audit](../tests/audit/test_ob_ode23_mesh.m) compares all nine
times and states of a Simulink R2026b decay run in normal, accelerator
and rapid-accelerator modes. The explicit Bogacki–Shampine method uses
four stages and cubic interpolation inside a trial. Rejected trials
do not add output samples. The audit also checks an offset hold,
a repeated workspace timestamp and two continuous control events.

For continuous feedback through Transport Delay, the R2026b `ode23` and `ode45`
solvers record the delay input at each accepted step before the next trial.
The input may come from an Integrator or from Gain, Sum and Product
expressions on continuous states and constants, including through virtual
subsystem ports. For example, a delay fed by `x^2 + 0.25` interpolates
between stored values of the entire expression. The interpreter and
generated C discard rejected trial samples. See the
[nonlinear feedback audit](../tests/audit/test_ob_delay_expression.m).

Clock and continuous From Workspace inputs with linear interpolation
can also feed the delay. The delay interpolates between accepted samples
of the source. For a table with a corner between two accepted steps,
this can give a different value from looking up the table at the
shifted time. The [source audit](../tests/audit/test_ob_delay_sources.m)
checks both automatic and specified output times. It also checks a
workspace trigger that crosses zero between accepted delay samples.
Simulink can log an extra exact-zero row at that trigger.

With zero crossings enabled, a continuous From Workspace block with
linear interpolation brackets repeated timestamps. A final switch to
zero also adds internal samples. With interpolation off, the solver
samples the held value at accepted steps. A requested output can
therefore change the recorded history. The [workspace event audit](../tests/audit/test_ob_delay_workspace_events.m)
checks a change at 0.31 s, a 0.23 s delay and both automatic and
specified output grids, including an output exactly at the change.

The delayed jump at 0.54 s is sensitive to rounding. In a separate
R2026b comparison using the same model and output times
`[0 .07 .41 .73 1]`, ode45 ended at 1.46000019 versus 1.46009370
in Simulink for a repeated timestamp. For a switch to zero the values
were 1.30997355 and 1.31007033 respectively. The interpreter and
compiled worker agreed with each other.

Cascaded delays keep separate histories. Each delay samples its input
at the same accepted instant before any history advances. Combining
the delays into one longer delay can change the result, especially when
their initial outputs differ.

Unit Delay, Discrete Integrator and Rate Transition blocks (including
Zero-Order Hold) can run on explicit clocks alongside Transport Delay.
Each clock updates at its own hits, including hits between requested
outputs. A sampled input that changes at a hit contributes both its
old and new values to the delay history. For example, a jump at 0.17 s
delayed by 0.23 s appears at 0.40 s. The value at that instant is the
new sample. The [clocked delay audit](../tests/audit/test_ob_clocked_delay.m)
checks this boundary, a hold with a 0.03 s offset and a feedback loop
with independent 0.11 s and 0.17 s clocks.

Transport Delay reports a continuous output clock `[0 0]` even when its
input is sampled. An inherited Unit Delay or positive-length Delay on
this output uses the model base period. With no periodic task, a
variable-step run uses the smaller of `MaxStep` and one fiftieth of the
simulation duration. A fixed-step run uses the fixed period. For example,
a one-second run with `MaxStep = 0.1` samples every 0.02 s. Adding a
0.11 s periodic task instead gives an inherited period of 0.11 s. Changing
the requested output grid does not change either clock. The
[inheritance audit](../tests/audit/test_ob_inherited_delay_clock.m)
checks one and three stages against Simulink.

The interpreter can also run a feedback loop through a sampled Enabled,
Resettable or Triggered Subsystem when the Transport Delay is outside
the conditional body. The delay keeps recording at accepted steps while
the body is disabled. When the active set changes, each Integrator keeps
its own error scale. At a reset hit, the next trial uses the state after
the reset. The [conditional delay audit](../tests/audit/test_ob_conditional_delay.m)
checks a 0.23 s delay and a control that changes sign every 0.25 s against
Simulink. Accelerator requests for these models use the interpreter.

With local zero crossings enabled, a scalar Transport Delay can drive
Enable, Trigger or Reset directly. The interpreter checks the shifted
history samples within each trial and both sides of the initial-output
boundary. The [delayed control audit](../tests/audit/test_ob_delayed_controls.m)
checks a ramp crossing at 0.375 s that reaches the subsystem at 0.605 s
and a jump at 0.23 s when the initial output expires. The delay stays
outside the conditional body. Conditional C export remains unsupported.

With local zero crossings enabled, a continuous state can control the
subsystem between scheduled hits. The interpreter brackets the first
sign change within the accepted trial and records the incoming delay
sample before switching. Specified output grids hide those internal
samples. The [crossing audit](../tests/audit/test_ob_delay_crossings.m)
uses a ramp crossing zero at 0.375 s and checks both sides of the event.
Automatic logging can differ by an exact-zero row. For the ode23 reset
example, Simulink R2026b logged 51 rows including zero and Octave Blocks
logged 50 with negative and positive samples bracketing zero. Compare
signal values at the event or request a common output grid.
Transport Delay inside a conditional body, a delayed signal used
directly as a continuous guard and unresolved clocks remain outside
this adaptive path.

A scalar initial output expands to every state
element. Conversely, a scalar input fills every element of a vector
history once the delay expires. Two nonscalar values must have the same
shape. The [scalar expansion audit](../tests/audit/test_ob_delay_broadcast.m)
checks both directions against Simulink. At the exact delay boundary,
the output still uses the initial history. After that point it uses the
recorded input. The solver can reject and retry steps across this jump.
When a step exceeds a delay, the R2026b interface extrapolates linearly
from the last two accepted samples, holding the first sample until a
second is available. This can overshoot near a jump. Reduce `MaxStep`
below the shortest delay to avoid extrapolation. Specified output times
can change the history samples and therefore the solution. The
[cascade audit](../tests/audit/test_ob_delay_cascade.m) checks the state
and both delay outputs against Simulink.
The [ode23 audit](../tests/audit/test_ob_ode23_delay.m) and
[ode45 audit](../tests/audit/test_ob_ode45_delay.m) compare both output
modes to Simulink. The step bound caps the trial without forcing a sample
at each multiple of the bound. For automatic output, `SimulationMode`
`accelerator` compiles this continuous feedback.
The [compiled audit](../tests/audit/test_ob_compiled_delay_mesh.m)
also covers vector states and history capacity retries. With
`SpecifiedOutputTimes`, both `accelerator` and `rapid-accelerator` compile
this feedback. Each requested time ends an integration interval. Interior
accepted steps update delay history without adding rows to the result.
The [requested output audit](../tests/audit/test_ob_requested_delay.m)
checks irregular grids against Simulink. With automatic output,
`rapid-accelerator` still uses the interpreter for these models.
The [history audit](../tests/audit/test_ob_delay_boundary.m) covers a jump
on and between requested hits. Direct native `ob_accelerate` calls with
automatic output still require matching initial values.

This applies to arithmetic, continuous Integrators, periodic delays,
discrete integrators and holds, including virtual subsystems. User
functions, transport delays and
explicit zero-crossing detection retain their existing timing policies.
Accelerator and rapid-accelerator modes can compute timestamps and
signals together in C for these arithmetic models, including
[sampled workspace inputs](#workspace-inputs-with-ode45).
The proposed step size and error weights persist across clock
hits. A hit updates held outputs before the row is returned. Check
`out.result.compiled_mesh` for `ode45` to identify this path.
Other models can still run at timestamps planned by Octave or use
the interpreter. The [hybrid solver comparison](../tests/audit/test_ob_hybrid_mesh.m)
checks timestamps, analytical integrals, exponential decay and sample offsets.

### Adaptive stiff output times

In the R2026b profile, `ode15s` uses Octave's SUNDIALS IDA solver
and logs accepted steps for continuous arithmetic models with periodic
clocks. Integration restarts at sample hits and continuous workspace
input timestamps. A workspace table feeding only explicit holds adds
no restarts between hits. When one branch reads the same table directly,
the solver still stops at its timestamps. The [input clock comparison](../tests/audit/test_ob_stiff_input_clocks.m)
checks the accepted times, step counts and signals in both accelerator modes.
The sample at a hit includes the discrete update. With `MaxStep` set
to `auto`, the upper bound is one fiftieth of the simulation span.

The [stiff response comparison](../tests/audit/test_ob_stiff_mesh.m)
checks a 2 ms time constant alongside a 1 s time constant. It compares
the states at each solver's own timestamps against the analytical
solution. MATLAB and Octave can choose different step counts.

Accelerator and rapid-accelerator modes collect accepted `ode15s` steps
in compiled C for continuous Integrator, Gain, Sum, Product, Clock and
Constant graphs, including flattened virtual subsystems and continuous
workspace inputs. The [compiled logging comparison](../tests/audit/test_ob_stiff_accelerator.m)
checks timestamps, state values, derived outputs and workspace jumps.
Explicit zero-offset clocks on Zero-Order Hold, Rate Transition, Unit
Delay and Discrete Integrator blocks also support compiled logging.
At simultaneous hits the log contains a single row after all clock
updates. The [periodic comparison](../tests/audit/test_ob_periodic_accelerator.m)
checks held signals, delayed samples and the integral between hits.
For [enabled and resettable subsystems](../tests/audit/test_ob_ida_conditional.m)
with sampled controls, compiled logging preserves the held output while
disabled and records the post-reset state at a reset hit. Explicit child
clocks still schedule hits while the body is disabled.

For [explicit offset clocks](../tests/audit/test_ob_ida_offsets.m), both
accelerator modes compile sampled models with one continuous state.
With multiple continuous states, use `sim(name,'SimulationMode','rapid-accelerator')`
to request compiled logging. Ordinary accelerator mode keeps interpreter
timing for these models, even after a rapid run. The state count includes
child subsystems. A decimal tick such as `0.1 + 3*0.3` at a stop time of
`1` produces one final row at exactly `1`.

Continuous control crossings and inherited major-step holds use the
interpreter for automatic stiff output through `sim`. Check
`SimulationMetadata.Accelerated` to see which path ran.
Specified output times bypass automatic logging.

### Cyclic playback with ode15s

For a From Workspace sequence without timestamps, set **Interpolate**
to off, **Output after final value** to **Cyclic repetition**, and
choose a discrete sample time. For example, `[0.1 0.05]` plays
`[2; -1; 4]` starting at 0.05 s and repeats the first row at 0.35 s.
The source holds zero until its first hit.

When every consumer samples an input through a periodic Rate Transition,
the solver retains its integration history across unused table rows.
The [cyclic playback comparison](../tests/audit/test_ob_stiff_cycles.m)
checks two sources with independent clocks, simultaneous hits and a
partial final cycle. It also checks that extra rows between sample
hits leave both the accepted times and the output values unchanged.

### Stiff control crossings

With local zero crossings enabled, the solver monitors scalar controls
on triggered, enabled and resettable subsystems. It stops at the first
accepted IDA step containing a detected sign change. A cubic Hermite
interpolant uses the endpoint states and derivatives to locate the
crossing. The scheduler commits the event and restarts integration
from that state, so a feedback change affects the rest of the interval.

The [state comparison](../tests/audit/test_ob_stiff_roots.m) checks
exponential decay, oscillation, paired roots, activation, reset and
feedback. The [input comparison](../tests/audit/test_ob_stiff_inputs.m)
checks held and linear controls, including departures from zero plateaus.
Turning points help detect multiple crossings in a single step. Accuracy
depends on the state interpolant. Reduce `MaxStep` for fast transients
and check convergence when events occur close together.

### Sampled subsystem controls

Automatic ode45 output times also apply to Enabled and Resettable
Subsystems controlled directly by a Constant, periodic Unit Delay,
Discrete Integrator or Rate Transition (including a Zero-Order Hold).
Direct linear controls can also schedule events as described below.

When an enabled subsystem switches off, the solver removes its states
from the active vector. The solver keeps advancing time even when every
integrator is inactive. A faster clock inside the body still schedules
output times, while the disabled states stay frozen.

The [subsystem timing comparison](../tests/audit/test_ob_conditional_mesh.m)
uses a 500 ms control signal and a 200 ms maximum step. It checks the
inner state, the integral of the subsystem output, and the effect of a
250 ms hold inside the body.

Both **Triggered Subsystem** and **Enabled and Triggered Subsystem** support automatic
ode45 timing when the trigger has a resolved periodic clock. Each tick
checks for the selected edge. Only an accepted edge updates an inherited
Unit Delay inside the body. The surrounding plant integrates the held
output up to the event and receives the new value at the event.

The [trigger timing comparison](../tests/audit/test_ob_trigger_mesh.m)
checks rising, falling and either-edge triggers with a 500 ms period,
both at zero offset and with the first sample delayed by 125 ms. A
separate 250 ms enable clock suppresses two edges in the final case.

### Linear control crossings

With automatic ode45 times and local zero crossings enabled, a scalar
linear input table can drive the control port of a top-level Triggered,
Enabled or Resettable Subsystem directly. Use a continuous From Workspace
source or a root Inport with strictly increasing timestamps. The scheduler
locates zeros between knots and checks the selected direction. Arrival
at zero and departure after a zero plateau can be separate events.

For example, a signal rising from −1 at 0 s to 1 at 0.75 s captures
the Clock value at 0.375 s. The [control comparison](../tests/audit/test_ob_control_roots.m)
checks the event times, memory updates and integrated output. Octave
brackets an interior crossing with samples on both sides. R2026b can
save two or three closely spaced rows, so raw row counts may differ.
Continuous input runs use the interpreter. Continuous From Workspace
blocks can also have repeated timestamps or switch to zero after the
last sample. The scheduler checks both sides of each jump.

### Held workspace controls

Set **Sample time** to `0` and **Interpolate** to `off` on a scalar
From Workspace block to hold each value until the next timestamp.
A direct control changes sign at the new sample. For example,
`[0 -1; .375 1; .625 -1]` gives a rising edge at 0.375 s and a
falling edge at 0.625 s. The last row at a repeated time wins.

When the control combines a held signal and a continuous state,
ode45 checks the expression on each side of a sample change. A
crossing can occur between samples even when the next held value
restores the original sign. The [held control comparison](../tests/audit/test_ob_held_controls.m)
checks a crossing at 0.4 s followed by a reversal at 0.43 s. It uses
a smaller MATLAB step to resolve brief pulses independently.

### State-dependent controls

With automatic ode45 output times and local zero crossings enabled, a
top-level Triggered, Enabled or Resettable Subsystem can take a scalar
control from an Integrator or Clock, including expressions built from
these signals, constants, Gain, Sum and Product. The interpreter checks
the signs of the controls at accepted steps. When a sign changes, it
bisects the step using the solver's quartic interpolant, updates the
subsystems at the crossing and recomputes the remaining trajectory.
Accelerator requests report an interpreter fallback for these models.

For example, start an integrator at −0.375 and feed it a constant 1
plus the output of a triggered subsystem. Use the integrator as a
rising trigger and pass 1 through the subsystem. At 0.375 s the slope
changes from 1 to 2. The [state crossing comparison](../tests/audit/test_ob_state_roots.m)
checks this feedback loop, a decaying state crossing a threshold, an
oscillator and two controls sharing a model with a periodic hold.

For scalar polynomial controls, the solver also checks turning points
inside an accepted step. It propagates the quartic state interpolant
through arithmetic blocks, uses Octave's `roots` to locate extrema and
checks the actual control at each candidate. This catches a sign change
followed by a return to the original sign before the step ends.

The [interior crossing comparison](../tests/audit/test_ob_interior_roots.m)
includes two to four crossings and a near miss. With MaxStep set to
0.75 s, R2026b missed the pair at 0.36 and 0.39 s. The test uses a
0.01 s MATLAB reference and checks Octave against the same analytical
times at the larger bound.

The extra search covers scalar expressions through degree 32 in the
step coordinate. Other expressions retain endpoint checks. A tangency
or poorly resolved state can still hide an event. Reduce MaxStep when
validating short pulses. Logged rows around a crossing can differ from
R2026b.

### Nested state crossings

The solver also watches local state expressions inside virtual,
enabled and resettable bodies. A suspended parent freezes its inner
integrators and removes their controls from the crossing search.
When the parent resumes, the solver locates the next crossing using
the child's current state and its own hold or reset settings.

For example, a unit ramp starting at −0.625 reaches zero at 0.625 s.
Disabling the parent from 0.5 to 1 s delays that crossing until
1.125 s. The [nested comparison](../tests/audit/test_ob_nested_state_roots.m)
also checks late initialization, held and reset descendants, and two
crossings inside a child whose parent has its own continuous control.

An inner control can also connect directly to a child Inport. The
scheduler follows the numbered ports through virtual, enabled and
resettable parents to the source of the control, including an outer
integrator or a continuous linear workspace table.

The [routed control comparison](../tests/audit/test_ob_routed_roots.m)
includes two boundaries with reversed port order. If the outer state
crosses zero at 0.625 s while a parent is paused from 0.5 to 1 s,
an inner trigger can detect the changed sign at 1 s. A parent first
enabled at 1 s instead initializes the trigger history at that time.
The outer crossing can add a logged row while the body is paused.

A child can also combine its own integrator state with an outer
integrator or Clock signal supplied through an Inport. For example,
consider a trigger when wall time plus active time reaches 2.25 s.
It fires at 1.125 s if the child runs throughout. Pausing the child
from 0.5 to 1 s delays the trigger to 1.375 s because the outer state
continues to advance.

The [mixed-state comparison](../tests/audit/test_ob_mixed_state_roots.m)
checks this calculation, a parent reset, two crossings within a step
and a sum of three integrators across two conditional boundaries.
The solver uses the same trial time for all active states.

An input can also come from a scalar, linearly interpolated workspace
table. For a trigger that combines
tables and integrator states, ode45 checks the union of the tables'
timestamps inside each step and searches for turning points between
them. These checks do not force extra output rows at every timestamp.
The [workspace and state comparison](../tests/audit/test_ob_table_state_roots.m)
includes two tables whose dips cause crossings at 0.36, 0.40, 0.76
and 0.80 s. Accelerator requests use the interpreter for these crossings.

For a continuous From Workspace block, a repeated timestamp ends one
segment with the first value and starts the next with the last value.
With **Setting to zero**, the last sample applies at its timestamp and
zero applies immediately afterward. The [jump comparison](../tests/audit/test_ob_jump_controls.m)
checks two jumps followed by a smooth crossing, the final switch to
zero and the integrated output. Root Inports still require strictly
increasing timestamps for this search.

### Triggers inside event-driven parents

With adaptive ode45, a triggered child samples its control only when
the parent executes. A pulse entirely between parent executions has
no effect. A parent that first executes at 1.75 s records the child's
initial trigger level then. If that level is high, a falling edge at
2.25 s can fire the child and a rising edge at 2.75 s can fire it again.

The [adaptive comparison](../tests/audit/test_ob_adaptive_cascade.m)
checks triggered and enabled-and-triggered parents, late enabling and
a parent trigger combining an integrator and a linear workspace input.
Separate Unit Delays track the parent and child executions. An integrator
outside the parent checks how long each child output was held.
The child inherits the parent event clock. Continuous integrators
inside triggered bodies remain unsupported.

### Combined enable and trigger crossings

For a top-level **Enabled and Triggered Subsystem** with a continuous
trigger, automatic ode45 timing considers both control ports. Each
can use a linear input table or a supported state expression. The
enable can also be constant or sampled. An edge executes the body only
when Enable is positive. An edge arriving at an exactly zero Enable
can therefore be skipped even when both signals are about to rise.

A periodic trigger checks Enable on its own clock. For example, if
Enable falls at 0.625 s and the Outport resets when disabled, a
continuous trigger lets the output reset at 0.625 s. A trigger sampled
every 0.5 s from time zero delays that reset until 1 s. The
[combined control comparison](../tests/audit/test_ob_combined_roots.m)
checks simultaneous changes, all three edge selections, and independent
hold and reset settings for the output and an inherited Unit Delay.

### Workspace inputs with ode45

With automatic output times in the R2026b profile, a sampled From
Workspace block updates on its declared clock. Table entries between
hits do not add output rows. A continuous From Workspace block or
root Inport supplies values at solver stages.

For **Cyclic repetition**, supply a structure with empty `time`, disable
interpolation and set a discrete sample time. Each hit advances one row.
For **Setting to zero**, a timed table keeps its last value at the final
timestamp. A sampled block switches to zero on the first hit strictly
afterward. Untimed rows follow the sample clock, including its offset.

With local zero crossings enabled, a continuous root From Workspace block
brackets the switch to zero with samples on both sides. The solver uses
quartic interpolation within the accepted step to estimate the state at
the boundary. The [workspace ending comparison](../tests/audit/test_ob_workspace_endings.m)
checks both interpolation modes, offset clocks and cyclic sequences.

In accelerator and rapid-accelerator modes, sampled workspace inputs
can run in the compiled worker with automatic `ode45` times. The worker
reads the table on the sample clock and preserves the held value
between hits. Ordinary accelerator mode keeps continuous inputs on the
interpreter. For flat models, use `sim(name,'SimulationMode','rapid-accelerator')`
to compile continuous tables too. The command API supplies the jump times
and final switches to zero. The worker brackets them on both sides and
resumes integration with the previous trial step. The
[rapid-mode audit](../tests/audit/test_ob_rapid_workspace.m) compares every
logged row, including jumps coincident with a downstream hold. Conditional
models requiring workspace jump location still use the interpreter.

For enabled and resettable subsystems with sampled controls and explicit
clocks, the compiled `ode45` worker chooses the steps and logs accepted
states. When the active integrators change, it keeps the proposed step
and rebuilds the error weights. With all integrators disabled, the solver
advances time without changing held outputs. The [switched plant check](../tests/audit/test_ob_ode45_conditional.m)
alternates between two systems with a 1000-fold difference in input amplitude.
The [offset clock check](../tests/audit/test_ob_ode45_offsets.m) covers a
delayed enable signal, coincident parent and child hits and a final decimal
tick within rounding tolerance of the stop time. That tick produces one
output row at the stop time.

For direct compiled evaluation of continuous tables, call
`ob_accelerate (model, [start stop], options, 8, true)` with `ode45`.
This evaluates each trial stage at its own time. Continuous linear
tables with repeated timestamps and continuous inputs that switch to
zero before the end of the run require jump location and are rejected.
The [compiled workspace comparison](../tests/audit/test_ob_workspace_accelerator.m)
checks both interpolation methods, offset sampling and coincident jumps.

Solver stages can skip short pulses. In the [workspace comparison](../tests/audit/test_ob_workspace_mesh.m),
both Simulink and the compatibility profile integrate a continuous
staircase input to approximately 5.59539 at default tolerances with
`MaxStep = 0.3`. Its exact integral is 5.34. For integration that
respects every table breakpoint, use native `ob_run`. The comparison
also checks the native result against the exact area.

### Repeated workspace timestamps

With default zero-crossing settings, a continuous, linearly interpolated
From Workspace block at the model root treats two rows at the same
interior time as a jump. For example, `[0 2; 0.5 2; 0.5 4; 2 4]` changes
from 2 to 4 at 0.5 s. Adaptive output includes closely spaced samples
on either side. A hold sampling exactly at 0.5 s reads 4. Keep the full
precision of `tout` when inspecting the transition.

For ordinary data with interpolation off, or with a table supplied
through a root Inport, the solver reads the table at its trial stages
without forcing these extra samples. [Held controls](#held-workspace-controls)
can still schedule subsystem events. The [repeated timestamp comparison](../tests/audit/test_ob_workspace_jumps.m)
also checks a piecewise-linear integral and decimal clocks whose hits
round to opposite sides of a jump.

### Discrete integrator limits

Set `LimitOutput` to `on` to bound both the stored state and the visible
output. The parameters `LowerSaturationLimit` and `UpperSaturationLimit` default
to `-inf` and `inf`. Leave one side infinite for a one-sided limit. The
lower bound must be smaller than the upper bound and the initial condition
must lie within the interval.

For example, with bounds of ±1, state 0.8 and increment 0.3, trapezoidal
integration emits 0.95 and saves 1 for the next hit. A negative increment
then moves the state away from the limit immediately. The
[saturation comparison](../tests/audit/test_ob_integrator_limits.m) checks
recovery with explicit and inherited sample times.

Use column vectors to set independent limits for each channel. For
example, `LowerSaturationLimit = [-0.5; -Inf]` and
`UpperSaturationLimit = [Inf; 0.5]` bound the first channel from below
and the second from above. A scalar initial condition expands to both
channels. Nonscalar parameters must have matching dimensions, and every
channel must start within its own bounds. The R2026b profile also sizes
a Zero-Order Hold from its input when the shape is statically known.
See the [two-channel comparison](../tests/audit/test_ob_integrator_channels.m).

### Discrete integrator reset

Set `ExternalReset` to add a second input to a Discrete-Time Integrator.
Connect the data signal to port 1 and a scalar reset signal to port 2.
The integrator checks reset at its sample hits. The comparison uses
positive versus nonpositive values for edges and nonzero values for level.

| Setting | When the state returns to its initial condition |
| --- | --- |
| `none` | No reset port (default) |
| `rising` | The previous sample was nonpositive and the current one is positive |
| `falling` | The previous sample was positive and the current one is nonpositive |
| `either` | Either of these changes |
| `level` | The current or previous sample is nonzero, including the first zero after release |

Reset precedes both the output calculation and the state update. For
example, with initial state 3, period 0.5 s and input 2, a reset hit
produces 3 for forward Euler, 4 for backward Euler and 3.5 for trapezoidal
integration. See the [reset comparison](../tests/audit/test_ob_integrator_reset.m)
for all six methods with explicit and inherited timing.

With independent periodic data and reset inputs, an explicit integrator
period determines when the block checks for edges. A pulse that starts
and ends between two hits can go unnoticed. With inherited timing in
the R2026b profile, a 0.5 s data period and a 0.75 s reset period give
a common 0.25 s step. Moving the first data hit to 0.125 s reduces that
step to 0.125 s. The [independent reset comparison](../tests/audit/test_ob_reset_rates.m)
checks all six methods across rising, falling, either-edge and level resets,
including sparse output requests.

With a fixed-step solver in the R2026b profile, a continuous Step or
continuous From Workspace reset signal makes an inherited integrator
check the reset at every solver step. The transition time does not
set the period. For example, a Step at 0.61 s is first seen at 0.625 s
on a 0.125 s grid. An explicitly timed 0.5 s integrator sees it at 1 s.
The [irregular reset comparison](../tests/audit/test_ob_irregular_reset.m)
also checks short pulses from a workspace signal with interpolation off.

For a Step with `SampleTime = -1`, the R2026b profile works backwards
from the consumers. A 0.5 s reset consumer moves a 0.61 s transition
to 1 s. Adding a 0.75 s Unit Delay on a parallel branch gives the Step
a 0.25 s clock, so its output changes at 0.75 s. The explicit 0.5 s
integrator still observes the reset at 1 s. Only the executable copy
uses the aligned time. The [inherited Step comparison](../tests/audit/test_ob_inherited_step.m)
checks the clocks and traces while adding and removing consumers.
A delay with a positive offset passes that offset back to the Step.
With only a root output connected, the Step runs at the fastest clock of
the model, or at the fixed solver step without any clock. In a conditional
or atomic subsystem it runs at the fastest clock of that subsystem.

An inherited Step feeding the data input of a Triggered or Enabled and
Triggered Subsystem takes the trigger clock into account. For example,
a 0.75 s trigger and a parallel 0.5 s delay give the source a 0.25 s
period. With a single trigger at `[0.5 0.125]`, the source holds zero
until 0.125 s, even with a nonzero initial value. At that first hit the
default trigger records its input. A later rising edge executes the
body. The [trigger comparison](../tests/audit/test_ob_trigger_step.m)
checks both subsystem types, including a downstream discrete integrator.

When the trigger is inside an Enabled or Resettable Subsystem, the
inner trigger period and offset can propagate back through the outer
data input to an inherited Step. The outer Enable or Reset signal has
its own clock. Adding a data input after wiring these controls preserves
the control connections. The [nested trigger comparison](../tests/audit/test_ob_nested_trigger.m)
checks both outer subsystem types with a separate input for the trigger.

### External initial conditions

Set `InitialConditionSource` to `external` on a Discrete-Time Integrator.
The last input supplies the initial value. Use port 2 without reset or
port 3 when port 2 carries the reset signal. The default `internal`
setting reads the `InitialCondition` parameter.

The block samples the external value at its first hit and at each reset.
Changes between these events do not overwrite the stored state. With
sample time `[0.5 0.125]` and an initial signal of `3 + t`, the first
state is 3.125. A rising reset at 1.25 s loads 4.625 at the next hit,
1.625 s. With limits enabled, the block clips the sampled initial value
before computing the output and advancing the state.

The [external initialization comparison](../tests/audit/test_ob_external_initial.m)
covers scalar and two-channel signals, offsets, saturation and reset.

### Initial state or initial output

`InitialConditionSetting` determines how a Discrete-Time Integrator uses
the initial value at startup and on reset. The library block defaults to
`Auto`, which initializes the state. The `built-in/DiscreteIntegrator`
block defaults to `Output`. With `Output`, the block emits
the initial value exactly after any limits apply. The source can be
internal or external.

For an initial value of 4, input of 2 and integration period of 0.5 s,
the increment is 1. The following values apply at the initialization hit.

| Method | Auto output | Output setting | State saved with Output |
| --- | ---: | ---: | ---: |
| Forward Euler | 4 | 4 | 5 |
| Backward Euler | 5 | 4 | 4 |
| Trapezoidal | 4.5 | 4 | 4.5 |

Subsequent hits use the ordinary update until the next reset.
The [initialization comparison](../tests/audit/test_ob_initial_setting.m)
also covers accumulation, inherited sampling and a positive offset.
The legacy `Compatibility` setting cannot be selected for new blocks.

## Periods, offsets, and hits

Periods must be finite and positive. Offsets must be finite, nonnegative, and
strictly smaller than their period. In native models they are relative to the
simulation start:

```text
hit(k) = start_time + offset + k * period, k = 0, 1, 2, ...
```

The scheduler computes times from integer ticks, rather than repeatedly adding
the period. A model starting at 10 with period 0.3 and offset 0.1 has its first
hit at 10.1, then 10.4, 10.7, and so on. Before the first hit, a native delay emits
its initial condition. A `[0 0]` row has no independent clock and participates
at requested output times instead. `[0 nonzero]`, negative periods, invalid
offsets, nonfinite values, and metadata with the wrong number of rows are
rejected when validating the model.

Nominal clock/output collisions are grouped within
`8*eps(1)*max(realmin, abs(start_time), abs(a), abs(b))`. Including the origin
handles cancellation across time zero; avoiding an absolute one-second floor
keeps very small offsets near zero distinct. Positive offsets are never sampled
at initialization. Output timestamps are retained exactly as requested.

### Sample hits in the command API

`sim` in the R2026b command profile counts sample times from zero, as
Simulink does:

```text
hit(k) = offset + k * period, for every hit(k) >= StartTime
```

With `StartTime` 1.25 and period 0.5 the first hits are 1.5 and 2. A block
outputs zero before its own first hit, whatever its initial condition. This
also holds for blocks whose output is not zero for a zero input, such as Bias
and a logical NOT, and for conditional subsystems with a nonzero
`InitialOutput`. A deterministic slow-to-fast Rate Transition publishes its
initial condition from the first hit of its output rate.

To Workspace blocks with `SaveFormat` `Timeseries` log the hits. In a model
without continuous states, the default output times of a variable-step solver
are `StartTime`, the hits and `StopTime`.

The rule applies to `sim` in every simulation mode, to the accelerator
target built by `slbuild` and to the model returned by
`[model, config, options] = ob_simulink ('get_model', name)`, and so to C
exported from it. That model is prepared for a run that starts at
`config(1)`; with a fixed step, `config` holds the first and last grid
points, as in `sim`. After changing `StartTime`, call `get_model` again. The
editor opened with `open_system` keeps the native rule above. The two agree
when the start is a multiple of every period and no clock has an offset. The
[start time comparison](../tests/audit/test_ob_start_time.m) runs in both
products.

## Discrete state behavior

At an explicit Unit Delay or Discrete Integrator's first hit, its initial
condition remains the visible output. It samples its input to prepare the
next hit:

| Block | Value prepared for the next hit |
| --- | --- |
| Unit Delay | Current input. |
| Discrete Integrator | Current state plus `period * current_input` (forward Euler). |

At the next hit, the previously prepared value becomes visible, and the block
captures another value for its following hit. Output-only timestamps do not
change these explicit states. All due state changes commit simultaneously,
including when several periods coincide or an explicit hit coincides with an
output-schedule state update. This avoids block-array execution order changing
feedback behavior.

Unit Delay and Discrete Integrator blocks with `[0 0]` preserve their original
behavior: at each requested output time, they emit the previous interval's
prepared state, then capture the next state. The inherited Euler interval is
the distance to the next output time; the explicit Euler interval is its
configured period. Mixing explicit and inherited schedules is supported, but
changing the output grid still changes inherited state updates.

## Rate Transition

A Rate Transition block samples its current input at a hit and holds that
value until its next hit. It introduces no additional Unit Delay. Set its
`value` to the initial held value and its sample-time row to the destination
period/offset. With `[0 0]`, it samples at output times.

At a hit, the Rate Transition is evaluated in signal dependency order, so a
downstream Rate Transition sees an upstream Rate Transition's newly sampled
value when both hit together. It is direct feedthrough at hits and therefore
does not break an algebraic loop. A Unit Delay or stateful Integrator is still
needed to break direct signal feedback.

For example, Time → Rate Transition with period 0.25 emits 0, 0.25, 0.5, ... at
its hits. Time → Unit Delay with the same period emits its initial condition,
0, 0.25, ... instead.

`ob_rate_transition(IN_RATE, OUT_RATE, IC, DET, INTEGRITY)` (0.3.0) builds
Simulink's Integrity/Deterministic semantics as a subsystem between explicit
rates:

- slow-to-fast deterministic is a Unit Delay at the input rate;
- integrity-only returns the last slow sample strictly before each output
  hit (this needs a common base period of both rates);
- integrity off ignores DET and reads the current input at each output hit;
- fast-to-slow, equal-rate and continuous-to-discrete transfers hold at the
  output rate.

IC is used by the delaying modes and by an integrity-protected output that
hits before its first input sample. The output is 0 before the first output
hit, as Simulink logs it. Deterministic transfer with offsets
or non-integer rate ratios raises Simulink's errors; discrete-to-continuous
and inherited (−1) output rates are rejected. 29 recorded Simulink 26.2 cases
agree (`tests/test_ob_routing_builders.m`). The native Rate Transition block
keeps the sample-and-hold behaviour described above. The command API uses
that native mapping by default (`OctaveInputSampleTime = -1`).

For transfer modes, set a positive `OutPortSampleTime` and supply an input
rate or choose `'auto'` in the Octave-specific `OctaveInputSampleTime` field.
For example, with a Unit Delay sampled every 0.75 s driving Transfer, use

```octave
set_param ('demo/Transfer', 'OctaveInputSampleTime', 'auto', ...
           'OutPortSampleTime', '0.25', 'InitialCondition', '5');
```

With both flags on, the first three samples are 5. The next three
contain the Unit Delay's initial output. Changing the producer period
recomputes the transfer on the next run.

`'auto'` (1.1.0) infers the input rate from the block that drives the
Rate Transition, in this order of rules:

- A declared clock is used as it is: a block with an explicit discrete
  sample time, a preceding Rate Transition or a From Workspace block with
  an explicit `SampleTime`.
- The continuous sources are Clock, Integrator and Limited Integrator
  outputs (the command API realizes an Integrator with `LimitOutput` or
  `ExternalReset` as a Limited Integrator) and From Workspace blocks with
  `SampleTime` 0. No other block counts as continuous.
- Inference follows Gain, Sum and Product through virtual subsystem
  inputs and outputs, even if you add the downstream blocks first.
  Each output keeps its own clock. Constants impose no timing constraint,
  matching discrete periods and offsets pass through unchanged, and a
  continuous input makes the arithmetic continuous.
- In the R2026b profile, local Sum and Product blocks combine different
  discrete periods using the [common clock](#rate-transition-after-local-arithmetic).
- Unresolved cases include other mixed discrete clocks, constant-only paths, Step, Sine Wave and Ramp sources (realized
  as subsystems), root Inports, From Workspace blocks with an inherited
  `SampleTime`, arbitrary Function blocks, inputs inside triggered bodies and unresolved
  feedback. Specify the input rate explicitly for these.

For sampled enabled subsystems, a downstream automatic transfer uses
the clock of the data driving the selected output. The enable signal
can run at a different rate. A triggered subsystem publishes on its
trigger clock and holds its output between qualifying edges. With a
0.125 s data period, a 0.25 s trigger and a deterministic transfer to
0.125 s, the transfer delivers the preceding trigger-clock sample.
See [the gated clock comparison](../tests/audit/test_ob_gated_clocks.m).

In the R2026b profile, a periodic trigger is checked at every source
hit, even when output requests skip those times. A trigger nested
inside another triggered body sees its input only when the parent
executes. For example, if the parent fires at 0.25 s and 0.75 s,
a pulse entirely between those events cannot advance an inner Unit
Delay. With the default initial trigger state, the first parent
execution records the inner signal without firing the inner trigger.
The [nested event comparison](../tests/audit/test_ob_event_cascade.m)
checks rising, falling and either-edge execution, including a parent
that becomes enabled after several trigger hits.

Combined enabled and triggered subsystems also use the trigger clock for
downstream transfers. The enable signal determines whether an edge can
update the output. A sampled resettable subsystem retains the clock of
each data output. The reset signal can restore a delay's initial state
without changing its sample period. The [control clock comparison](../tests/audit/test_ob_control_clocks.m)
checks these cases with a 0.25 s control and a 0.125 s receiving clock.

An automatic Rate Transition **inside** an enabled or resettable
subsystem can inherit the rate of an external source through the data
port and through nested virtual blocks. The control clock does not
replace the data clock. For example, a 0.75 s source still hits at
1.5 s after enabling at 1 s. A deterministic transfer to 0.25 s first
publishes its initial condition at that hit. See the
[inner transfer tests](../tests/audit/test_ob_inner_clocks.m) for both
directions and a reset between source hits.

For example, a virtual subsystem can pass a 0.5 s signal through one
port and scale a 0.75 s signal on another. A deterministic transfer
from the second output to 0.25 s uses the previous 0.75 s sample.
Changing the first signal to 1 s leaves the second path unchanged.
In the R2026b profile a discrete PID with inherited sample time also
uses its connected port's clock. A second automatic transfer after that
controller inherits the same producer clock. See the paired MATLAB and
Octave [virtual clock comparison](../tests/audit/test_ob_virtual_clocks.m).

When a virtual output combines a 0.5 s signal and a 0.75 s signal in a
Sum, a discrete PID with `SampleTime = -1` updates its integral, derivative
filter and output every 0.25 s. A downstream automatic Rate Transition
uses this 0.25 s period. Setting the PID period to 0.5 s overrides the
inherited rate for both execution and `CompiledSampleTime`. Set it back
to `-1` to follow the input again. The [mixed PID comparison](../tests/audit/test_ob_mixed_pid_clocks.m)
checks both outputs, including sparse interpreter and compiled C runs.

The inferred rate selects the same Integrity/Deterministic mode as an
explicit rate. `sim` and `get_model` refuse an `'auto'` block with
`ob_simulink:InvalidParameter`: with a non-positive `OutPortSampleTime`
("automatic input rate needs a positive OutPortSampleTime"), or when the
rate is unresolved ("cannot infer the input rate of X from Y; set
OctaveInputSampleTime explicitly"). An inferred rate that the selected
mode rejects raises the builder's identifier, for example
`ob_rate_transition:Deterministic` for a deterministic transfer between
periods that are not integer multiples. While a model is still being
wired, `save_system`, `close_system (name, 1)` or
`close_system (name, file)`, `open_system` and In1/Out1 `Port`
renumbering infer what they can but do not fail: a block whose rate cannot
be inferred yet stays the native hold in those operations and keeps its
`'auto'` setting, so the next run infers it again.

### Unprotected continuous transfers

With continuous input and integrity off (an unprotected transfer,
`ob_rate_transition (0, T, IC, DET, false)`, or the command API with
`Integrity` off and `OctaveInputSampleTime` 0 or `'auto'` on a continuous
source), the builder sets `unprotected_transfer = true` on the subsystem
model it returns. In the diagram that contains the transfer, the compiler
then gives these direct consumers one shared private major-step hold:

- the data input (port 1) of an Integrator or Limited Integrator;
- Gain, Sum and Product blocks whose input clock resolves to continuous
  by the rules above, because another input traces to one of the
  continuous sources, for example a Clock or an Integrator.

The hold samples at output times, scheduled clock hits and, for `ode45`
and `ode15s` with a finite `maxstep`, steps of at most `maxstep`; `rk4`
refreshes it at output times and sample hits only. A private update does
not advance an inherited Unit Delay, and solver-internal adaptive steps do
not independently refresh the hold. `result.compiled_model.major_holds`
lists the hold blocks of a run. A transfer inside a conditional subsystem
body refreshes when the body executes; `maxstep` boundaries come only from
transfers in the root diagram and its virtual subsystems.

Every other consumer sees the output-rate hold, as in 1.0.0: the public
output with its Scopes, Outports and discrete consumers, a Limited
Integrator's reset port, arithmetic whose clock is unresolved (for
example a Step, Sine Wave or Function input next to the transfer), and an
Integrator or arithmetic block reached through a virtual subsystem Inport
or Outport ("direct" means in the same diagram). The interpreter, C export
and the accelerator use the same holds and boundaries. With continuous
subsystem controls and `zero_crossings`, the interpreter also refreshes the
hold where a control stops the solver (Step times, input knots, guard
crossings); C export refuses such a model (`ob_codegen:Unsupported`).

The flag is set when the transfer is built. A model struct built by
1.0.0, for example a file saved with `ob_save_model`, has no
`unprotected_transfer` field and keeps the output-rate hold until the
transfer is rebuilt with `ob_rate_transition`. `sim` realizes command-API
blocks again on every run, so it always uses the major-step hold. If the
blocks or wiring inside such a subsystem are edited afterwards, `ob_run`,
`ob_codegen` and `ob_accelerate` refuse it with
`octave_blocks:UnprotectedTransfer`.

The immediate consumer determines which value a branch receives. These
examples use a Clock driving an unprotected 0.25 s transfer, a zero
initial state, and 0.05 s output spacing. The table gives the Integrator
output at one second in the recorded Simulink R2026b runs.

| Path from transfer to Integrator | ode4 | ode45 with 0.04 s maximum step |
| --- | ---: | ---: |
| Gain of 2 | 0.75 | 0.75 |
| Add constant 1 | 1.375 | 1.375 |
| Add Clock | 0.975 | 0.983 |
| Multiply by Clock | 0.320625 | 0.324785 |
| Gain of 2, then add Clock | 1.25 | 1.25 |

In the last row, the Gain consumes the sampled output. Adding the Clock
later leaves that first branch sampled.

With `MaxStep` `auto` (the default) and `ode23`, `ode45`, `ode15s` or a solver
mapped onto them (`VariableStepAuto`, `ode113`, `ode23s`, `ode23t`,
`ode23tb`), `sim` bounds the step by the simulation span divided by 50,
following the [Simulink duration rule](https://www.mathworks.com/help/simulink/gui/maxstepsize.html),
in a model where an unprotected transfer has at least one of the direct
consumers above in the root diagram or its virtual subsystems. The bound
applies to every continuous state of that model. A model whose unprotected
transfers feed only Scopes, Outports, discrete blocks or other held
consumers keeps the unbounded automatic step of 1.0.0, and `ode4` never
gets the bound. `save_system` keeps `MaxStep` `auto`, so after
`load_system` the bound follows the model's `StopTime`. Periodic-source
frequency constraints are not inferred. `ob_run`, `ob_codegen` and
`ob_accelerate` do not add the bound; set `options.maxstep` explicitly to
reproduce it.

## Continuous integration and input jumps

The continuous solver splits integration at scheduled sample hits, Step
transitions, and external-input knots. Discrete outputs remain held during
intermediate RK4 or adaptive-solver stages. Integration ending at a hit uses
the previous held value; after the hit the solver uses the new held value.
Output queries at a hit show the new state/sampled value.

External ZOH inputs and Step sources use their right-side value when sampled
at the same time as a hit. An external input knot between rate hits changes
the source signal but does not update the rate-controlled block.

For Time → native Rate Transition (period 0.25) → continuous Integrator, the state at
time 1 is exactly `0.25*(0 + 0.25 + 0.5 + 0.75) = 0.375`, independent of whether
the requested output grid includes the intermediate hits. This hold behavior
is shared by `rk4`, `ode45`, and `ode15s`.

## Hierarchy, persistence, and scope

Each subsystem's child model stores its own `sample_times` rows. Virtual
subsystem boundaries preserve those periods and offsets when compiling the
hierarchy. Virtual Subsystem blocks have no own clock; configure their
inner state/transition blocks instead. Child offsets have the same origin as
root offsets, matching their flattened execution schedule.

Sample-time metadata is saved with the model. Older files without it retain
their output-schedule behavior. `result.compiled_model.sample_times` exposes the
flattened schedule used during execution.
`result.sample_hits` records hit times for each flat block, with
`result.block_paths` identifying its hierarchy path. Algebraic and continuous
blocks have no discrete hit list.

In the editor, **Rate Transition** adds the sampled hold block. Select a Unit
Delay, Discrete Integrator, or Rate Transition and click **Sample time** to edit
its period/offset. **Edit** changes its initial state. These edits participate
in undo/redo. **Rate demo** loads Time → Rate Transition (0.25 seconds) →
Integrator → Scope and sets the run configuration to `[0 1 0.1]`.

This implements deterministic numerical rate crossings with sample-and-hold
semantics. It does not yet implement asynchronous tasks, thread scheduling,
real-time deadlines, or Simulink's complete set of Rate
Transition block data-integrity and transfer-delay modes. Simulink 26.2
recordings (`simulink-inner-clocks-reference.json`, compared by
`test_ob_simulink_extended`) cover the following transfer modes:

- **Deterministic transfer** (Simulink's default: Integrity and
  Deterministic on). A slow-to-fast Rate Transition outputs the *previous*
  slow sample, updated only at slow hits: its initial condition at the
  first slow hit, then each slow value one slow period late. The
  `ob_rate_transition` builder matches the enabled-body recording,
  including the Outport's initial output before the first slow hit.
  The native hold passes the current sample. Since 1.1.0, `sim`'s
  `FixedStep` `auto` counts the transfer's output rate in the fundamental
  sample time of a model without continuous states, as Simulink does,
  although the builder holds only a slow Unit Delay.
- **Integrity and Deterministic off.** The logged Rate Transition output is
  the same 0.25 s staircase in both products. With a Clock input and
  outputs every 0.05 s, the direct Integrator reaches 0.475 at t = 1
  under ode4 and 0.483 under ode45 with a 0.04 s maximum step. Both
  complete traces match the recorded values within test tolerances.

In enabled bodies with inner clocks, an Outport fed by a Rate Transition
updates only when the Rate Transition hits. A slow Unit Delay that drives an
Outport directly shares its buffer, so a faster Rate Transition that samples
it before its first hit after (re)activation samples the Outport's value;
see [CONDITIONAL.md](CONDITIONAL.md#when-the-outports-of-a-body-with-inner-clocks-update).

Run `test_ob_multirate` in Octave for explicit/legacy schedules, simultaneous
hits, offsets, held integration, nested models, validation, and persistence.
Generated-code timing is verified through the compiled C tests described in
[CODEGEN.md](CODEGEN.md).

Enabled bodies now support independent inner clocks in Octave simulation,
including skipped inactive hits and globally aligned phase on resume. Their
enclosing clock samples the enable control. Inherited controls additionally
sample at inner-clock hits (in Octave and in both C exporters, also when
those hits fall between output times). Triggered bodies retain
inherited-only execution,
and C export supports the same enabled inner clocks. See
[CONDITIONAL.md](CONDITIONAL.md) and `test_ob_enabled_multirate`.

Hit comparisons allow floating-point coincidence within a bound
capped by one sixteenth of the shortest configured
period. This avoids merging whole hits merely because the absolute start time
is large. The Octave scheduler and both C emitters use the same comparison for
their supported schedules. Periods that cannot advance representable time are
rejected explicitly.
