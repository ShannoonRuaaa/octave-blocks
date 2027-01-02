# Conditional subsystem execution

A Subsystem can now own an execution context instead of being flattened into
its parent. Configure it with **Edit** after selecting the Subsystem. The
dialog sets its name, mode, state policy, output policy, initial outputs,
initial trigger control, and control timing. **Enter** still edits the child diagram. A label shows
the mode and the last input's control-port number.

| Mode | Execution rule at each configured sample hit |
| --- | --- |
| `virtual` | Ordinary subsystem flattening; no control port. |
| `enabled` | Execute while the scalar control is positive. |
| `rising` | Execute on a rise through or to zero. |
| `falling` | Execute on a fall through or to zero. |
| `either` | Execute on either trigger direction. |

Data input ports retain their Inport numbers. The extra, last input is the
control signal. It must be a finite real scalar; logical controls are also
accepted. On trigger modes, consecutive rises or falls through a zero sample
are suppressed; a plateau can rearm that direction.

Differences from Simulink R2026b, recorded by the edge-case producer
([REFERENCE_EVIDENCE.md](REFERENCE_EVIDENCE.md#edge-case-producer)): a vector
control is refused, while Simulink executes an Enabled Subsystem when
any element of a vector enable is positive (`venable_vector`). `sim` runs
conditional subsystems with sampled controls and suppresses a rise that
leaves a zero reached from below under every solver. Simulink does the same
with fixed-step solvers, but under `ode45` with zero-crossing detection a
rising Triggered Subsystem executes again when the control leaves the plateau
(a 1e-9 plateau at t = 0.5, `plateau_trigger_ode45`). An enable of 0 on a
plateau does not execute in either product.

### Initial trigger control

`initial_control` sets the previous control value at initialization. It is
either a finite real scalar, whose sign is used, or the string
`'compatibility'`. The default stays 0. The values map onto Simulink's
[InitialTriggerSignalState](https://www.mathworks.com/help/simulink/slref/trigger.html):

| `initial_control` | InitialTriggerSignalState | First evaluation |
| --- | --- | --- |
| `0` (default) | `zero` | An edge from 0 can execute the body. |
| positive | `positive` | An edge from +1 can execute the body. |
| negative | `negative` | An edge from -1 can execute the body. |
| `'compatibility'` | `compatibility (no trigger on first evaluation)`, Simulink's default | Never executes; it only records the sample as the previous value. |

The first evaluation is the context's first major hit. It happens at the start
time, or later when a disabled Enabled ancestor first activates or a
trigger-only wrapper first executes. A zero first sample under
`'compatibility'` therefore lets the next positive sample fire a rising edge.
At the root, `'compatibility'` behaves like `sign(first sample)`. The Simulink
API maps the Trigger block's `InitialTriggerSignalState` onto this field (see
[SIMULINK_API.md](SIMULINK_API.md)). Resettable modes accept only numeric
values, because Simulink's Reset block has no such setting.

Simulink 26.2 traces confirm every row for trigger-only subsystems. They cover
first samples that are negative, zero and positive, in rising, falling and
either modes. They also cover delayed first evaluations, wrapped
grandchildren, ancestor resets (see below) and continuous triggers located by
ode45. Combined enable-and-trigger modes always behave like `'compatibility'`
and ignore the numeric values; see [COMBINED_CONTROLS.md](COMBINED_CONTROLS.md).

Conditional execution defaults to sampled: use **Sample time** on the selected Subsystem
to set its control-sampling period and offset. `[0 0]` retains the requested
output schedule for bodies without inner clocks. When enabled bodies contain
inner clocks, inherited control also samples at their union of hit times.
An explicit clock is processed even between sparse output requests. Control
changes between hits are not located as zero-crossing events.

Set `child.execution.control='continuous'` to locate enable/trigger changes
between output requests. This requires `options.zero_crossings=true` and no
explicit enclosing control period. The editor exposes the timing setting in
**Edit** and clears that Subsystem's explicit rate when continuous is selected.
See [CONTINUOUS_CONTROLS.md](CONTINUOUS_CONTROLS.md) for lifecycle, clocks,
initialization, plateau rules and current C restrictions.

## States and outputs

Enabled mode supports independent `held`/`reset` policies. `states='reset'`
reinitializes the child on its next activation after a disabled hit.
`outputs='reset'` uses the declared initial output while disabled. Like
Simulink's per-Outport `OutputWhenDisabled`, `outputs` may also be a cell
with one `'held'` or `'reset'` per numbered Outport, in port order, for
example `{'held','reset','held'}`; a single string applies to every port.
Trigger modes without an enable require held states and outputs (every
listed policy `'held'`). Combined modes support independent policies, also
per port; see [COMBINED_CONTROLS.md](COMBINED_CONTROLS.md). The child commits its state on first execution. Static shape inference does not invoke Functions in an inactive body.

Declare one finite real numeric initial output per numbered Outport. The
default is a scalar zero for each port. A matrix initial output fixes its
port's shape. A scalar initial output is expanded to the shape of the
port's signal, as Simulink expands a scalar `InitialOutput`: a 2-element
port with initial output `-4` shows `[-4 -4]`, both before its first
execution and when a reset port returns to it. The shape comes from static
shape propagation through the body with the shapes of its inputs
(`ob_expand_initial_outputs`, the rule the C exporters use) at the body's
first evaluation. Each body the runtime initializes has the scalar initial
outputs of the conditional subsystems inside it expanded the same way, so a
nested port holds its full shape before the nested body first runs. A
subsystem whose first evaluation comes after the start (an explicit sample
offset) also holds the expanded value from `t = 0`: the root runtime
initialization (`ob_run`, `ob_runtime_init`) applies `ob_expand_initial_outputs`
to the root model, as the editor and `sim` do before a run.
When a Function determines the shape, the first actual execution resolves it.
Supply a correctly shaped initial output to keep a fixed width before activation.
A scalar value fixes the
shape only when it is not the still-unexpanded initial output of a nested
subsystem. Once known, every later output must keep it.

```octave
model = ob_conditional_example ();
result = ob_run (model, 0:6);
assert (isequal (ob_scope_data(result,4)', [-1 0 1 1 1 2 5]));

child = model.blocks(3).value;
child.execution.states = 'reset';
model.blocks(3).value = child;
result = ob_run (model, 0:6);
assert (isequal (ob_scope_data(result,4)', [-1 0 1 1 1 0 5]));
```

`child.execution` accepts `mode`, `states`, `outputs`, `initial_outputs` (a cell
array), `initial_control` (a scalar or `'compatibility'`), and `control` (`sampled` or `continuous`). When adding a conditional mode, connect its new
control input. Converting back to virtual in the editor removes that control
wire and clears the Subsystem's explicit rate; Undo restores the change.
Virtual mode ignores conditional state/output settings, so unused initial
output metadata does not constrain later edits to its interface.

Discrete blocks with `[0 0]` use inherited execution. A Unit Delay advances once
per execution. Enabled Euler uses the first sample interval following its
previous execution, retaining that interval through a disabled pause. Triggered
Euler uses elapsed time between executions. Enabled descendants inherit their
parent's active interval so a disabled ancestor cannot advance their state.
When an ancestor disables, active descendants cache the interval from their
last sample to that boundary without taking a new sample. Reenabling consumes
that interval rather than integrating the disabled wall-time gap. Explicit
descendant control periods retain their configured step.
Both emit their initial condition
on first execution. Rate Transition samples the current input on execution.
Enabled bodies also support continuous Integrator states, including inside
nested virtual and enabled children. All active continuous states share the
parent's RK4, ode45, or ode15s solver stages. Current parent stage inputs feed
child derivatives and instantaneous outputs; a child is not separately advanced
using old inputs at the next sample hit. While disabled, its continuous states
freeze. Reenabling retains or resets them according to the state policy.
The disabled output policy remains independent of the retained state.
Resetting an enclosing body rebuilds its nested contexts under each
descendant's own policy. Enabled and combined descendants keep their whole
context and apply their own Enable setting when they next activate. A
combined descendant's trigger history is neither reset nor re-armed for a
first evaluation. A trigger-only descendant restarts its states, but keeps
its held outputs until its next trigger, even across repeated resets. With a
numeric `initial_control` its trigger history also restarts from that value.
With `'compatibility'` the trigger history is kept instead: the last evaluated
sample stays the previous value, together with its edge flags, and a first
evaluation that has not happened yet stays pending. So a rise into zero just
before the reset, followed by a positive sample after it, does not fire again.
The no-trigger rule is not re-armed. The rules apply recursively: an Enabled
or combined context inside a reset trigger-only descendant keeps its whole
context too. Simulink 26.2 traces confirm each of these rules, including the
kept edge flags (see [COMBINED_CONTROLS.md](COMBINED_CONTROLS.md)).

With the default sampled timing, the enable gate follows the enclosing
Subsystem's configured clock. Minor solver stages do not toggle it or advance child sample histories. An
enabled continuous body's outputs can change between hits; the hit controls
activation, rather than sample-and-hold of the entire continuous body. General
enable/trigger crossings are available through the explicit continuous control
setting. Triggered bodies continue to reject
continuous Integrator states and independent inner clocks.

```octave
model = ob_enabled_continuous_example ();
result = ob_run (model, [0 0.5 1 1.5 2 2.5 3]);
assert (max(abs(ob_scope_data(result,4)' - [0 .5 1 1 1 1.5 2])) < 1e-10);
octave_blocks (model);
```

## Independent clocks in enabled bodies

In Octave simulation, inner Unit Delay, Discrete Integrator, Rate Transition,
and conditional Subsystem blocks may have independent periods and offsets.
Configure them with **Enter**, select the inner block, then **Sample time**.
Every inner offset is relative to the root simulation start, including through
virtual/enabled nesting; `sim` in the R2026b profile counts
[from time zero](MULTIRATE.md#sample-hits-in-the-command-api). Clocks advance while disabled, but inactive blocks
skip their hits. Reenabling never replays missed updates or rephases a clock
to the activation time. An explicit-rate Euler update uses its own period.
An independently clocked nested enabled Subsystem also supplies its own period
to inherited Euler blocks, rather than the faster ancestor's interval.

An explicit enclosing Subsystem clock samples only its enable/trigger control;
active inner clocks can execute between those control samples. This is a local
schema choice, not Simulink's `SystemSampleTime` parameter. With an inherited
enabled control, inner hits join requested output times as control sampling
points. Continuous states share the root solver between these hidden hits.
Minor stages evaluate active flow graphs without executing discrete updates.

```octave
model = ob_enabled_multirate_example ();
result = ob_run (model, [0 1]);
assert (isequal(ob_scope_data(result,4)', [0 .375]));
assert (isequal(ob_scope_data(result,5)', [0 .25]));
octave_blocks (model);
```

The example enables execution on `[.375,.875)`. Its `.25` inner clock runs at
`.5` and `.75`, retaining its global phase. This follows the discrete-clock
rule illustrated by [MathWorks' enabled subsystem example](https://www.mathworks.com/help/simulink/ug/enabled-subsystems.html).

### When the Outports of a body with inner clocks update

Simulink runs each Outport at the sample time it inherits from its source,
so it copies a new value only when that source executes while enabled, and
a clocked block that drives an Outport directly writes into that
Outport's signal buffer. Octave Blocks applies both rules in enabled
bodies with inner clocks; every recorded Simulink 26.2 trace
(`simulink-inner-clocks-reference.json`,
`simulink-conditional-outputs-reference.json`) agrees exactly:

- A port's *gates* are the Unit Delays, Discrete Integrators and Rate
  Transitions with their own period that drive it, through blocks without a
  period of their own. A port that also depends on a changing Inport,
  Time, continuous Integrator, inherited-rate state, or a nested
  conditional output that itself follows its body's rate, follows the
  body's own rate. A nested output driven by a clocked block passes that
  clock on (see
  [Clock inheritance through enabled wrappers](#clock-inheritance-through-enabled-wrappers)).
  Constants, including a Constant wired directly to a subsystem data port,
  do not add clock hits. A port driven entirely by constants still
  publishes at activation. See the
  [enabled workspace example](INPUTS.md#from-workspace-inside-a-subsystem).
- The port takes a new value only when one of its gates hits, or, for a
  port following the body's rate, at every evaluation of the body. Between
  those it keeps its held value, or its initial output before its first
  update. So at activation a port fed by a 0.25 s Unit Delay shows its
  initial output until the delay's first hit, not the delay's initial
  condition; after a `states='reset'` reactivation between hits it keeps
  its held value until the reset block executes. A port with an offset
  clock waits for its first offset hit.
- A gate that drives a port directly (through Outport/Inport copies only)
  shares that port's buffer: until it executes after the body is
  (re)initialized, every block that reads it sees the port's value, not
  the gate's initial condition: the `InitialOutput` at first, the old
  output after a `states='reset'` reactivation, and the initial output
  again after an `OutputWhenDisabled='reset'`. In the recorded traces a
  Sum of a 0.125 s delay (initial condition -1) and a 0.25 s delay that
  drives a reset port with `InitialOutput` -9 shows -1 + -9 = -10 at the
  0.375 s activation, and 0.75 + -9 = -8.25 at a held reactivation after
  that port was reset. A gate driving several ports shares the
  lowest-numbered one. A gate that drives no port directly shows its own
  initial condition until it executes; Simulink was not probed for that
  case. Readers of an inherited-rate block that drives a port (a Gain of a
  0.25 s delay read at 0.125 s, say) see the Gain's current value, also
  not probed.
- `OutputWhenDisabled='reset'` acts at the port's own rate: a port fed only
  by gates returns to its initial output at the first hit of one of their
  clocks after the body is disabled (a 0.25 s port disabled at 0.875 resets
  at 1.0); other ports reset at once. Reenabling before that hit cancels it.

Octave Blocks keeps a shared gate's real state as its pending update while
its output shows the port's value (`ob_conditional_buffers`), so flows,
checkpoints and the gate's next hit see the same buffer.
`ob_gated_outputs_example` shows each case. Bodies without inner clocks are
unchanged: every port follows the body's rate.

Sample-time propagation itself is not general: blocks without an explicit
period still evaluate at every evaluation of their body.
Generated C supports the same inner clocks through a root-owned inventory
and transient event frames. Clock phase and pending captures survive inactive
periods; initialization/reset affects child state, not global ticks. Both C
exporters apply the same Outport rule, shared buffers, per-port reset
policies and scalar initial-output expansion (`ob_conditional_gating`,
compared with Octave in `test_ob_inner_clock_c_cases` and
`test_ob_event_codegen_cases`). An inherited-rate enabled control is
sampled at its body's inner clock hits in both exporters.
RK4 C export also supports declared continuous controls with
`zero_crossings=true`; omitting the required option fails before replacement.

## Hierarchy, scopes, and checkpoints

Nested virtual and conditional children retain their own contexts. Read an
inner signal with `ob_signal_values`, `ob_scope_data`, or `ob_runtime_outputs`
and its ordinary hierarchical path. Historical inner signals before the first
execution are represented as `NaN` gaps once a sample shape is known. A child
that never executes reports that no sample exists. The editor skips those
scopes and can still show scopes with available samples.

Model files save configuration. Runtime MAT checkpoints also save nested
states, pending updates, trigger history, and held output buffers. Failed
execution preserves the prior parent and child contexts. Function side effects
outside these contexts cannot be rolled back.

Compiled atomic cores use internal paths ending in zero and store structured
snapshots in `result.flat_values`; their numeric output proxies also have
internal paths. Use ordinary positive block paths through the signal APIs
instead of treating every compiled value as a numeric signal.

## Compatibility and verification

The reference behaviors are tracked against MathWorks documentation for
[enabled subsystems](https://www.mathworks.com/help/simulink/ug/enabled-subsystems.html)
and [triggered subsystems](https://www.mathworks.com/help/simulink/ug/triggered-subsystems.html).
`test_ob_conditional` verifies analytical traces, zero plateaus, reset/hold
policies, matrices, multiple outputs, nested execution, sparse output clocks,
continuous parent integration, inactive invalid functions, checkpoints, and
rollback. `test_ob_enabled_continuous` additionally checks shared parent/child
oscillator dynamics, matrix states, sampled gating, pause/resume, nested
ancestor pauses, output/state reset, and runtime checkpoint/error rollback
with all three solvers. `test_ob_enabled_multirate` additionally checks global
phase/offsets, skipped and hidden hits, inherited control-clock unions, pause
and reset behavior, matrix-compatible contexts, nested clock routing, mixed
continuous/discrete bodies, Outport timing of clocked sources with per-port
reset at the port's clock (`ob_gated_outputs_example`), checkpoints, and
transactional failures.

### Resettable subsystems

Use `reset_rising`, `reset_falling` or `reset_either` for a body
that runs while its reset input is low or high. By default the parent samples the
reset port on its own hits. A faster inner clock can update state between
those hits without sampling the reset port again.

A Unit Delay with sample time `[0.5 0.25]` runs at 0.25, 0.75, 1.25 seconds
and so on. If the parent detects a reset at 1 second, the direct Outport
keeps the output from 0.75 seconds until the delay publishes its initial
condition at 1.25 seconds. A reset at 0.75 seconds takes effect on that hit.
Neither reset shifts the clock or rewinds a From Workspace source.

The second output of [the MATLAB reference script](../tests/reference/reference_ob_reset_workspace.m)
contains six Simulink traces for the Unit Delay cases in `test_ob_external_inputs`.
`test_ob_advanced_simulink` checks a faster Discrete Integrator against
calculated values with all three reset modes and zero crossings on and off.
The standalone C suite compares the generated traces with Octave.

#### Continuous state with a sampled Reset port

An Integrator inside a resettable subsystem shares the parent solver.
The reset port samples its input at its configured hits. When it detects
the selected edge, the Integrator publishes its initial condition at
that hit. Integration resumes immediately, even if the reset input stays
high. A pulse entirely between hits can go undetected.

For example, with initial condition −3, derivative 2 and a rising reset
at 1 second, the output is −1.5 at 0.75 seconds, −3 at 1 second and
−2.5 at 1.25 seconds. A falling reset at 2 seconds instead lets the
output reach 0.5 at 1.75 seconds before it returns to −3.

Run [`reference_ob_reset_integrator`](../tests/reference/reference_ob_reset_integrator.m)
in MATLAB with `'ode4'`, `'ode45'` or `'ode15s'`. Columns correspond to
rising, falling and either edge. The comparison uses the 13 reset sample
times from 0 to 3 seconds. [The Octave cases](../tests/ob_reset_integrator_cases.m)
also check exponential decay with feedback and a Step between samples
against their analytical solutions. Generated C uses RK4.

#### Continuous Reset port

Set `execution.control` to `'continuous'` on the subsystem and enable
zero-crossing detection in the solver. Leave the subsystem sample time
inherited. A reset can then occur between output requests. Blocks with
their own clocks keep their original phase.

```octave
m = ob_conditional_example ();
m.blocks(1).type = 'Constant';
m.blocks(1).value = 2;
m.blocks(3).value.blocks(2).type = 'Integrator';
m.blocks(3).value.blocks(2).value = -3;
m.blocks(3).value.execution = struct ('mode', 'reset_either', 'control', 'continuous');
m.inputs = {ob_input_signal([0 1.375 3], [-1.25; 1.5; -1.75], [], 'linear')};
opts = struct ('zero_crossings', true, 'maxstep', .1);
r = ob_run (m, 0:.25:3, opts);
disp ([r.events.time]);  % 0.625 and 2.125
```

The Integrator returns to −3 at both crossings. At 0.75 and 2.25 seconds
its value is already −2.75. Use `reference_ob_reset_integrator('ode45', true)`
or `reference_ob_reset_integrator('ode15s', true)` in MATLAB to reproduce
the rising, falling and either-edge traces. The event log includes both
crossings even when only one direction resets the state. A step small
enough to bracket each crossing is still necessary.

#### Enabled child inside a resettable subsystem

A sampled enabled child can keep or restart its discrete state when the
parent detects a reset. Set the child's `execution.states` to `'held'` to
keep the state, or `'reset'` to restart at the next active evaluation.
When the enable signal stays high, that evaluation occurs on the reset hit.
While disabled, the child's `execution.outputs` independently selects
whether each output holds its last value or returns to its initial value.
An output driven by a slow Unit Delay waits for that clock's next hit.

For example, suppose the delay starts at −5, its input starts at 10 and
increases by one each second, and the parent resets at 2 seconds while
the enable signal stays high. At 2 seconds the inherited delay outputs 11
with held states and −5 with reset states. If the delay runs at `[2 1]`,
the parent Outport holds its own initial value until the first hit at
1 second, even if the child has a different initial output.

Run [`reference_ob_reset_enabled`](../tests/reference/reference_ob_reset_enabled.m)
in MATLAB with no argument, then with `'2'` and `'[2 1]'`. Each call
returns eight Simulink traces covering the two state policies, two output
policies and resets while enabled or disabled. `test_ob_advanced_simulink`
checks the same scenarios with zero-crossing detection on and off.

The parent also inherits the child's output clock through a chain of Gain
blocks. For example, with a Gain of 2 and period/offset `[2 1]`, the
parent initially publishes 0 even though the child's initial output is
−9. At 1 second the delay produces −5 and the parent publishes −10.
The Gain propagates the clock without sharing the delay's output buffer.
Run `reference_ob_reset_enabled('[2 1]', 'Enable', 2)` and
`reference_ob_reset_enabled('2', 'Enable', 2)` to reproduce the single-Gain
reference cases in Simulink R2026b.

#### Clock inheritance through enabled wrappers

An enabled wrapper can pass the clock of a nested Unit Delay up to a
resettable parent. Each Outport holds its own initial value until the
first tick. With a delay at `[2 1]`, a child initial output of −9, a
wrapper initial output of −13 and a parent initial output of 0, the
parent publishes 0 at startup and the delay's −5 at 1 second.

An ancestor reset reaches enabled descendants through a held wrapper.
Each descendant still applies its own state and output policies. If the
wrapper itself disables between ticks and has reset outputs, it publishes
its initial value at the next contributing tick.

Use `reference_ob_reset_enabled('[2 1]', 'Enable', 'nested')` and
`reference_ob_reset_enabled('2', 'Enable', 'nested')` to reproduce the
16 Simulink R2026b traces with an always-enabled wrapper. The additional
wrapper-disable test uses an analytical expectation. Octave and generated
C use the same descendant clock paths for publication and disabled resets.

#### Sums of clocked child outputs

A Sum in a resettable parent can combine several enabled child outputs.
The parent publishes when any contributing clock fires. A constant adds
no clock. A changing parent Inport makes the Sum follow the parent rate.
The parent holds its own initial output until the first publication.

On a parent reset, a child's reset-policy output returns to its initial
value before any coincident child execution. A faster reader can see that
change immediately. The child's state still follows its separate state
policy. For example, take a child delay with period 2, offset 1, initial
state −5, held state and reset output −9. Its parent resets at 2 seconds.

| Parent expression | 0 s | 1 s | 2 s |
| --- | ---: | ---: | ---: |
| Child + 3 | 0 | −2 | −2 |
| Child + input starting at 10 and rising by 1 each second | 1 | 6 | 3 |
| Child + second delay with period 2, offset 0 and initial state −7 | −16 | −12 | 1 |

Reproduce these rows with column 3 of
`reference_ob_reset_enabled('[2 1]', 'Enable', operand)` in MATLAB.
Use `'constant'`, `'input'` and `'2'` respectively. The second delay has
held state and output. The tests also cover sibling clocks `'[2 1]'`,
`'[4 1]'` and `'1'` with zero-crossing detection on and off.

#### Triggered and resettable children

A sampled resettable parent can contain a triggered or resettable child.
Use `rising`, `falling` or `either` for the trigger and `reset_rising`,
`reset_falling` or `reset_either` for a reset port.

* A triggered child executes only on a trigger. With the default Simulink
  trigger initialization (`initial_control = 'compatibility'`), a parent
  reset preserves the edge history and the last published output. A
  coincident trigger executes with the reset state. Otherwise a Unit Delay
  publishes its initial condition at the next trigger. Blocks inside this
  child must inherit the trigger clock.
* A resettable child continues executing at its own hits. Either reset
  restores the child's discrete state. A slower Unit Delay keeps its clock
  phase and publishes the initial condition on its next hit.

To reproduce the Simulink R2026b comparisons, run
`reference_ob_reset_enabled('-1', 'Trigger')` and
`reference_ob_reset_enabled('-1', 'Reset')`. Columns 1–3, 4–6 and 7–9
cover rising, falling and either edge. Each group varies the parent reset
time from 3 to 5 seconds. For the two slower Reset examples use
`'2'` and `'[2 1]'` as the first argument.

An always-enabled intermediate wrapper changes which state restarts.
With `states = 'held'`, the triggered or resettable child keeps running
as if the outer reset had not occurred. With `states = 'reset'`, the
same child behaves as it does directly inside the resettable parent.
For example, a delay starting at −5 captures 11 on a rising trigger at
1 second. If the next rising trigger coincides with the outer reset at
3 seconds, the held wrapper publishes 11 and the reset wrapper publishes
−5. Both recognize the trigger.

Use `reference_ob_reset_enabled('-1', 'Trigger', 'nested', 'held')` in
MATLAB. Substitute `'Reset'` for `'Trigger'` and `'reset'` for `'held'`
to cover all four combinations. Each call returns nine traces. These
comparisons cover inherited delays and an always-enabled wrapper.

For a wrapper that switches off at 3 seconds and back on at 6 seconds,
run `reference_ob_reset_enabled('-1', 'Trigger', 'switched', 'held')`.
With a rising trigger, the held wrapper publishes 11 at 6 seconds.
Changing the last argument to `'reset'` gives −5. With either edge
selected, the corresponding outputs are 12 and −5. The output stays
at its last published value throughout the disabled interval in both
cases. Moving the parent reset between 3, 4 and 5 seconds leaves these
traces unchanged.

Substitute `'Reset'` for `'Trigger'` to reproduce the resettable child.
For a falling reset, the held wrapper resumes at 12 and the reset
wrapper at −5. The regression suite checks all three edge settings
with zero-crossing detection on and off for a parent reset at 4 seconds.

To reset the wrapper output while disabled, run
`reference_ob_reset_enabled('2','Reset','switched','held','reset')`.
Column 5 uses a falling child reset and resets the parent at 4 seconds.
The wrapper switches off at 3 seconds. Its output changes to −13 at
4 seconds, when the delay clock next ticks. At 6 seconds, the held
state produces 12. Changing the fourth argument to `'reset'` gives −5.
With the shifted clock `'[2 1]'`, the output instead resets at 3 seconds
and stays at −13 through 6 seconds. The first active tick is at 7 seconds.

#### Combined Enable and Trigger inside a resettable subsystem

A sampled combined child accepts a trigger while enabled and keeps its
edge history across a parent reset. Its `states` policy determines whether
to restart at the next accepted trigger. Its `outputs` policy independently
determines which ports return to their initial values on the parent reset.
An accepted trigger at that instant publishes after the reset. See the
[timing example and reference cases](COMBINED_CONTROLS.md#sampled-parent-reset).

#### Continuous child controls inside a resettable subsystem

Set the child's `execution.control` to `'continuous'` and run with
`zero_crossings` enabled. A child Enable, Trigger or Reset port can
change between the parent's samples. The solver also tracks both control
ports of a combined child. A child crossing alone does not advance
inherited discrete state in the parent. A triggered body still requires
its descendants to inherit its execution clock.

For an Integrator starting at −3 with derivative 2, suppose the child
enables at 0.625 seconds, the parent resets at 1.5 seconds and the child
disables at 2.125 seconds. With held outputs the final value is 0 for
held states and −1.75 for reset states. With reset outputs the final
value is the Outport's initial value, −9 in this example.

Run [`reference_ob_reset_child_control('ode45','Enable')`](../tests/reference/reference_ob_reset_child_control.m)
in MATLAB for the four state and output combinations. Use `'Trigger'`,
`'Reset'` or `'Combined'` for the other traces. Both `ode45` and `ode15s`
were checked in Simulink R2026b. The combined example keeps Enable high
while Trigger crosses zero twice. With `'Switched'`, Enable rises at 1.25
seconds. The first edge at 0.625 seconds is ignored and the second edge
at 2.125 seconds captures the current time. [The Octave fixtures](../tests/ob_reset_child_cases.m)
also check a continuously varying parent reset at 1.5625 seconds against
the analytical solution.

Use `reference_ob_reset_child_control('ode45','Coincident')` or replace
`ode45` with `ode15s` to reproduce six Simulink R2026b traces. Columns
1–3 use identical linear Enable and Trigger signals. Columns 4–6 negate
Enable. Each group tests rising, falling and either edge in that order.
Only columns 1 and 3 capture the clock at 0.625 seconds and hold it
through the parent reset. The other four stay at zero. In Octave Blocks,
when both signals rise from negative values to exactly zero, Enable is
still inactive. The move into positive values can fire the trigger once.
The reference samples are 0.25 seconds apart, so they establish the
output after each crossing, without sampling the exact root.

For a quarter-second pause at zero, run the same six cases with this
waveform in MATLAB. Both solvers capture 0.875 seconds in columns 1 and 3
and 2.375 seconds in columns 5 and 6. Columns 2 and 4 stay at zero.

```matlab
w = [0 -1.25; .625 0; .875 0; 1.375 1; 2.125 0; 2.375 0; 3 -1.25];
y = reference_ob_reset_child_control('ode45', 'Coincident', w);
```

For the falling trigger with rising Enable, Octave Blocks and generated C
distinguish a pause from the numerical delay in locating a zero crossing
using a time tolerance of `1e-11 * max(1, abs(t))` seconds. Shorter pauses
can be treated as a single crossing. Very short pauses and large time
offsets have not been compared with Simulink.

Current limitations include clock propagation through feedback paths and
unverified combinations of nested triggered and resettable bodies,
broader event classes beyond registered primitive and continuous-control
guards, and data feedback across a conditional boundary in native models
(treated as a direct dependency; the R2026b command profile accepts
[loops broken by a state](#feedback-through-a-subsystem)). Full sample-time propagation remains a gap.
See [nested Enable state policies](COMBINED_CONTROLS.md) for the reset
precedence rules.

Conditional C generation uses recursive typed child contexts and numeric
output proxies. The same sampled mode, reset/hold, and inherited-interval rules
apply; inactive children stay unevaluated and nested failures roll back the
parent context. Static shapes and the existing C builtin-function subset are
required, including inside inactive children. Enabled continuous bodies share
the parent's RK4 stages in generated C, including nested active states, matrix
states, current parent stage inputs, and endpoint output snapshots. The C
exporter preserves a separate major-hit snapshot for discrete Delay/Euler
captures. Host-input errors and nonfinite derivatives roll back the entire
parent/child context. With `zero_crossings=true`, RK4 C generation also locates
registered primitives and explicitly continuous enable/trigger controls in
active enabled descendants. Accepted lifecycle changes preserve clock phase;
trial stages cannot commit child execution. Generated contexts retain event
counts/latest time rather than an unbounded event log. Continuous controls
require the event option. Conditional exports support RK4, adaptive
`ode45` and [stiff `ode15s`](CODEGEN.md#stiff-ode15s-export). See [CONTINUOUS_CONTROLS.md](CONTINUOUS_CONTROLS.md)
for initialization, plateau and event-search limits.
Unsupported models are rejected
before replacing an existing source. See [CODEGEN.md](CODEGEN.md) for metadata
and API details. The broader milestone remains open in
[COMPATIBILITY_GAPS.md](COMPATIBILITY_GAPS.md).

### Atomic subsystems

In the R2026b command profile, `Ports & Subsystems/Atomic Subsystem` adds a
subsystem with `TreatAsAtomicUnit` set to `on`; `set_param` changes the same
setting on an ordinary subsystem. With the inherited `SystemSampleTime` of
`-1` it gives the same signals as a virtual subsystem. With a period, or
`[period offset]`, the whole subsystem runs only at those times, holds its
outputs between them, and outputs zero before the offset:

```octave
ob_simulink_setup ();
ob_simulink ('compatibility', 'R2026b');
new_system ('periodic');
add_block ('simulink/Sources/Clock', 'periodic/Time');
add_block ('simulink/Ports & Subsystems/Atomic Subsystem', 'periodic/Unit', ...
           'SystemSampleTime', '[.5 .25]');
add_block ('simulink/Sinks/Out1', 'periodic/Out1');
add_line ('periodic', 'Time/1', 'Unit/1');
add_line ('periodic', 'Unit/1', 'Out1/1');
out = sim ('periodic', 'StopTime', '2', 'Solver', 'ode4', 'FixedStep', '.125');
```

Blocks inside must inherit that clock or repeat it, so continuous states are
not allowed; `sim` raises `ob_simulink:ActionSampleTime` otherwise. The
[atomic subsystem comparison](../tests/audit/test_ob_atomic_subsystems.m)
runs in both products.

### Feedback through a subsystem

In the R2026b command profile a signal may leave an enabled, action or
periodic atomic subsystem and return to one of its inputs when a state
inside breaks the loop. A subsystem runs as one unit after all its inputs,
so the executable model gets hidden helper blocks: a copy of the blocks that
compute each output in the loop from the states, those states, and a copy of
the blocks that compute their next values. All helpers follow the control
and clock of the subsystem, which stays in the model and gives its other
outputs. Saving keeps the helpers and `load_system` removes them, so the
diagram does not change. `ob_simulink ('get_model', name)`, the accelerator
and C export use the same executable model.

The state can be a Unit Delay, Delay, Integrator, Discrete-Time Integrator
or another library block made of these. The loop is still rejected as an
algebraic loop when:

- an output in the loop depends directly on an input in it, or the loop
  passes through the enable or action signal. Simulink solves such a loop
  through an enabled or atomic subsystem numerically;
- the subsystem is triggered, or enabled and triggered. Simulink rejects
  these loops too, and those through an action subsystem that has any
  direct path from the fed-back input;
- the subsystem is resettable, or lies inside another conditional or
  periodic atomic subsystem;
- the body computes the output from a Transport Delay, a limited Integrator,
  a nested conditional subsystem or a Function with several outputs;
- the states reset on enabling, the solver is variable-step, and the state
  is an Integrator, or a Discrete-Time Integrator without a sample time.

An Integrator that resets on enabling is reproduced to rounding error, not
bit for bit. Native models built without the command profile keep the
conservative rule. The
[feedback comparison](../tests/audit/test_ob_unit_feedback.m) runs in both
products.

### Function-call subsystems

In the R2026b command profile, a `Function-Call Generator` runs
`Function-Call Subsystem` blocks at its `SampleTime`, a period or
`[period offset]`. Each called subsystem runs as one unit, holds its outputs
and states between calls, and outputs zero before the first call, even with a
nonzero `InitialOutput`. Calls are counted [from time zero](MULTIRATE.md#sample-hits-in-the-command-api), not from `StartTime`. A
`Function-Call Split` calls several subsystems at the same instant, output 1
first:

```octave
ob_simulink_setup ();
ob_simulink ('compatibility', 'R2026b');
new_system ('calls');
add_block ('simulink/Sources/Clock', 'calls/Time');
add_block ('simulink/Ports & Subsystems/Function-Call Generator', 'calls/Caller', ...
           'SampleTime', '[.5 .25]');
add_block ('simulink/Ports & Subsystems/Function-Call Subsystem', 'calls/Task');
add_block ('simulink/Sinks/Out1', 'calls/Out1');
add_line ('calls', 'Time/1', 'Task/1');
add_line ('calls', 'Caller/1', 'Task/Trigger');
add_line ('calls', 'Task/1', 'Out1/1');
out = sim ('calls', 'StopTime', '2', 'Solver', 'ode4', 'FixedStep', '.125');
```

- **Wiring.** Connect the generator directly to the `Trigger` port of a
  subsystem, or to a split, in the same diagram. Function-call lines cannot
  branch. Other connections raise `ob_simulink:FunctionCallConnection`, as
  does a subsystem without a caller, which Simulink accepts and never runs.
- **Inherited generators.** `SampleTime` `-1` takes the common clock of the
  data that the called subsystems read. Continuous data give the fixed step.
  Variable-step solvers need a positive `SampleTime`.
- **Bodies.** Blocks inside must inherit their sample time (−1). Continuous
  blocks, explicit periods and a Memory block with `InheritSampleTime` off
  raise `ob_simulink:ActionSampleTime`,
  even if the period equals the generator's. The verified blocks with states
  are Unit Delay, Memory, Delay, Discrete-Time Integrator, the discrete filters and
  State-Space, Discrete PID (with one input, forward Euler methods and the
  filter on), Relay and Backlash. Others are refused.
  Discrete-Time Integrators with an `Integration` method publish their
  initial condition at the first call, because no time has elapsed.
- **Nesting.** Bodies can contain virtual, enabled, triggered, resettable, If, Switch
  Case and function-call subsystems. An integrator or PID in a conditional
  subsystem of the body is refused, because its step depends on skipped
  calls. Generators run inside virtual, atomic, enabled and function-call
  subsystems; inside an enabled one they need a positive `SampleTime`.
- **Feedback.** The inputs of a call cannot depend on its own outputs in the
  same step. This holds for all subsystems of one generator together, even
  when a delay inside a body breaks the path. Such loops raise
  `ob_simulink:FunctionCallLoop`; put a delay outside the subsystems.

`sim` raises `ob_simulink:UnsupportedFeature` for these settings, which
Simulink runs:

- a subsystem that directly reads the output of one called after it
- `NumberOfIterations` above 1 with a body that has states or conditional
  subsystems; without them the setting has no effect on the results
- the generator's enable port, a vector `NumberOfIterations` and `periodic`
  Trigger ports
- function calls from triggered, resettable or action subsystems

A Merge block does not accept function-call subsystems. Simulink also rejects
two that share a generator or run at different sample times. Set
`StatesWhenEnabling` on the Trigger port to `held` or `reset`; the results
are the same because a generator without an enable port never disables its
subsystems. The
[function-call comparison](../tests/audit/test_ob_function_calls.m) runs in
both products.

### Stateless bodies between solver steps

An Integrator fed by an enabled or resettable subsystem needs the body's
output at every solver stage. Bodies that contain a continuous state are
evaluated there. In native models a body without one holds its output during
the step, which leaves a first-order error in the Integrator. The R2026b
command profile evaluates those bodies at every stage as well, as Simulink
does. For the same result in a native model, place the stateless blocks
outside the subsystem or add an Integrator inside it.

### Located controls

With a variable-step solver, the R2026b command profile locates the instant
at which a continuous signal enables, disables, triggers or resets a
subsystem. A triggered body then runs at the edge itself, and an enabled
subsystem that stops holds the value of that instant, not the value of the
last output time:

```octave
ob_simulink_setup ();
ob_simulink ('compatibility', 'R2026b');
new_system ('edges');
add_block ('simulink/Sources/Clock', 'edges/Time');
add_block ('simulink/Sources/Sine Wave', 'edges/Wave', 'Frequency', '4');
add_block ('simulink/Ports & Subsystems/Triggered Subsystem', 'edges/Body');
add_block ('simulink/Sinks/Out1', 'edges/Out1');
add_line ('edges', 'Time/1', 'Body/1');
add_line ('edges', 'Wave/1', 'Body/Trigger');
add_line ('edges', 'Body/1', 'Out1/1');
out = sim ('edges', 'StopTime', '3', 'SaveFormat', 'Array');
out.yout(end)     % pi/2, the last rising edge
```

This covers root subsystems, those inside virtual, enabled, action and
resettable subsystems, and the branches of a Merge. A body below a triggered
subsystem runs only when its parent does. A control with a sample time still
changes only at its own hits.

- **Settings.** `ZeroCross` of the Enable, Trigger or Reset port turns
  location off for one subsystem and `ZeroCrossControl` `DisableAll` for the
  model. The control is then tested at output times; Simulink tests it at
  every solver step. `EnableAll` overrides the port setting. An enabled and
  triggered subsystem runs at its trigger edges, so only the Trigger port's
  setting matters. When both controls cross zero at the same instant, Octave
  Blocks runs the body and Simulink does not if it locates either crossing.
- **Unsupported blocks.** A model with a Transport Delay or Limited
  Integrator tests its controls at output times, because those blocks do
  not support event location. `sim` then warns with
  `ob_simulink:UnlocatedControls`. Closer `OutputTimes` reduce the error. The
  [adaptive Transport Delay runs](MULTIRATE.md) locate some controls
  themselves. `EnableAll` raises `octave_blocks:unsupported_block` instead.
- **Pulses.** When a Pulse Generator disables a subsystem, Octave Blocks
  holds the value at the falling edge. Simulink holds the value of the last
  solver step before it, up to one `MaxStep` earlier.
- **Time.** Event location makes interpreted runs several times slower. Use
  a looser tolerance, a larger `MaxStep` or the accelerator for long runs.

Native models keep their explicit
[control timing](CONTINUOUS_CONTROLS.md). The
[located control comparison](../tests/audit/test_ob_control_crossings.m)
runs in both products.

### If and Switch Case subsystems

In the R2026b command profile, an If or Switch Case block chooses which
action subsystem runs. This model doubles the input while it is positive
and halves it otherwise:

```octave
ob_simulink_setup ();
ob_simulink ('compatibility', 'R2026b');
library = 'simulink/Ports & Subsystems/';
new_system ('choose');
add_block ('simulink/Sources/Sine Wave', 'choose/Input', 'Frequency', '4');
add_block ([library 'If'], 'choose/If');
add_line ('choose', 'Input/1', 'If/1');
gains = {'2', '0.5'};
for k = 1:2
  body = sprintf ('Body%d', k);
  add_block ([library 'If Action Subsystem'], ['choose/' body]);
  delete_line (['choose/' body], 'In1/1', 'Out1/1');
  add_block ('simulink/Math Operations/Gain', ['choose/' body '/Gain'], 'Gain', gains{k});
  add_line (['choose/' body], 'In1/1', 'Gain/1');
  add_line (['choose/' body], 'Gain/1', 'Out1/1');
  add_line ('choose', 'Input/1', [body '/1']);
  add_line ('choose', sprintf ('If/%d', k), [body '/Ifaction']);
  add_block ('simulink/Sinks/Out1', sprintf ('choose/Out%d', k));
  add_line ('choose', [body '/1'], sprintf ('Out%d/1', k));
end
out = sim ('choose', 'StopTime', '3');
```

- **Conditions.** `IfExpression` and the comma-separated
  `ElseIfExpressions` are tested in order, and only the first true one is
  active. They accept `u1`, `u2` and so on, elements
  of a vector input such as `u1(2)`, numbers, scalar workspace
  variables, comparisons, `&`, `|`, `&&`, `||`, `~`, `+ - * /`, `abs` and
  parentheses. `CaseConditions` is a cell array such as `{1, [2 -1]}`. The
  Switch Case input is truncated toward zero before the comparison.
- **Timing.** An action subsystem runs at the clock of the block that
  activates it, not at the clock of its data. Behind an If block sampled at
  `[.5 .25]` it executes at 0.25, 0.75 and 1.25 s and reads its inputs only
  then. Blocks inside must inherit that clock or repeat it. Otherwise `sim`
  raises `ob_simulink:ActionSampleTime`, as Simulink rejects such models.
- **States and outputs.** `InitializeStates` on the Action Port holds or
  resets states when the subsystem is activated again. Each Outport's
  `OutputWhenDisabled` holds or resets its output.
- **Variable-step solvers.** The solver locates the instant at which a
  continuous choice changes. Set the block's `ZeroCross` to `off` or the
  model's `ZeroCrossControl` to `DisableAll` to test the choice only at
  output times. Models with a Transport Delay or Limited Integrator always
  do so, since those blocks do not support event location.

These subsystems use the same execution as enabled subsystems, so they run
in the interpreter, the per-model accelerator and C export. The
[action subsystem comparison](../tests/audit/test_ob_action_subsystems.m)
runs in Octave and in Simulink.

A Merge block joins the branches into one signal: it outputs the branch that
ran last, and its own `InitialOutput` before any branch has run. In the
example above, replace the two Outport blocks:

```octave
for k = 1:2
  delete_line ('choose', sprintf ('Body%d/1', k), sprintf ('Out%d/1', k));
  delete_block (sprintf ('choose/Out%d', k));
end
add_block ('simulink/Signal Routing/Merge', 'choose/Merge');
add_line ('choose', 'Body1/1', 'Merge/1');
add_line ('choose', 'Body2/1', 'Merge/2');
add_block ('simulink/Sinks/Out1', 'choose/Out1');
add_line ('choose', 'Merge/1', 'Out1/1');
out = sim ('choose', 'StopTime', '3');
```

A Merge block also joins enabled and triggered subsystems, in any mixture.
Each input must be the unbranched, held output of a different subsystem, and
action subsystems must be branches of one If or Switch Case block. Anything
else raises `ob_simulink:ActionConnection`. Only one enabled or triggered
input may run in a step. When two do, `sim` raises
`ob_simulink:MergeConflict` with the block and the time, even if both
values are equal. The check follows the run, so a conflict does not stop the
simulation early, and with widely spaced output times the reported time can
be a later conflict than the first. Exported C and models run with `ob_run`
do not make this check: they output the later input.

The branches must also have one sample time, or `sim` raises
`ob_simulink:InconsistentSampleTimes`. An enabled subsystem counts with the
clock of its output, and a triggered one with the clock of its trigger. An
enabled subsystem that only constants feed follows the other branches, or the
control input of the first branch when all are like that.
The [Merge comparison](../tests/audit/test_ob_merge.m) runs in both products.

Current limits: Merge inputs of unequal width and activation wires that cross
a subsystem boundary are not supported. Before the first hit of a clock with
a positive offset, subsystem outputs are zero even with a nonzero Outport
`InitialOutput`, as in Simulink.
A Merge block works in models run or saved by the command API. One placed
in the editor cannot run until the model is saved, loaded with
`load_system` and run with `sim`.

Saved models contain a few extra blocks, such as `Solver stages` and
`Atomic subsystem control`, that the runtime needs. `load_system` removes
them. The editor shows them; leave them connected.
A diagram with action or function-call subsystems or Merge blocks that `sim`
refuses can still be saved. Running that file with `ob_run` stops with the
reason.

### For Each subsystems

In the R2026b command profile, a `For Each Subsystem` runs its body once per
partition of its inputs and joins the results. Every iteration has its own
states, which start from the same initial conditions. This model delays three
signals separately:

```octave
ob_simulink_setup ();
ob_simulink ('compatibility', 'R2026b');
new_system ('channels');
add_block ('simulink/Sources/Constant', 'channels/In', 'Value', '[1 2 3]');
add_block ('simulink/Ports & Subsystems/For Each Subsystem', 'channels/Each');
delete_line ('channels/Each', 'In1/1', 'Out1/1');
add_block ('simulink/Discrete/Unit Delay', 'channels/Each/Delay', 'SampleTime', '.5');
add_line ('channels/Each', 'In1/1', 'Delay/1');
add_line ('channels/Each', 'Delay/1', 'Out1/1');
add_block ('simulink/Sinks/Out1', 'channels/Out1');
add_line ('channels', 'In/1', 'Each/1');
add_line ('channels', 'Each/1', 'Out1/1');
out = sim ('channels', 'StopTime', '2', 'Solver', 'ode4', 'FixedStep', '.25');
```

Set these parameters on the `For Each` block inside. The first five are cell
arrays with one text value per Inport or Outport, and they follow the ports
that you add or delete.

| Parameter | New port | Meaning |
| --- | --- | --- |
| `InputPartition` | `off` (`on` for the first) | Split this input. Other inputs reach every iteration whole. |
| `InputPartitionDimension` | `1` | Split along rows (1) or columns (2). A vector counts as one column. |
| `InputPartitionWidth` | `1` | Elements, rows or columns per iteration |
| `InputPartitionOffset` | `0` | Elements skipped between partitions; a negative value makes them overlap |
| `OutputConcatenationDimension` | `1` | Join the results along rows (1) or columns (2) |
| `SpecifiedNumIters` | `-1` | Number of iterations. By default the partitions must cover the input exactly; a given number uses the first partitions and ignores the rest. |
| `ShowIterationIndex` | `off` | Give the block an output with the iteration number, from 0 |

- **Input sizes** must be known before the run and give the same number of
  iterations for every partitioned input. Otherwise `sim` raises
  `ob_simulink:InvalidParameter`, or `ob_simulink:RoutingShape` if it cannot
  find the size. An open or grounded partitioned input gives zeros.
- **Bodies** can contain blocks with states, virtual, conditional and other
  For Each subsystems. The subsystem can itself be inside a virtual or
  conditional subsystem, and its output can feed back through a Unit Delay
  inside it.
- **Files and C export.** `get_model`, saved files and exported C contain one
  copy of the body per iteration, so their size grows with the number of
  iterations. `load_system` restores the single body.

These cases differ from Simulink:

- The iteration number is a double and the block has no
  `IterationIndexDataType` parameter. Simulink gives an `int32` by default.
- Partitioned mask parameters, dimension 3 with several iterations, and Scope,
  To Workspace, From Workspace and nonlocal Goto blocks in the body are
  refused.
- An output that depends only on Constants in the body has its value from the
  start. In Simulink it is zero until the first hit of an offset input.
- `CompiledPortDimensions` of a block in the body describes the first
  iteration.

The [comparison](../tests/audit/test_ob_for_each.m) runs in both products.

### For and While Iterator subsystems

In the R2026b command profile, a `For Iterator Subsystem` or `While Iterator
Subsystem` runs its body several times at each hit. All iterations happen at
the same instant, and a Unit Delay hands its value to the next iteration. This
loop computes the factorial of 5:

```octave
ob_simulink_setup ();
ob_simulink ('compatibility', 'R2026b');
new_system ('factorial');
add_block ('simulink/Ports & Subsystems/For Iterator Subsystem', 'factorial/Loop');
delete_line ('factorial/Loop', 'In1/1', 'Out1/1');
delete_block ('factorial/Loop/In1');
set_param ('factorial/Loop/For Iterator', 'IterationLimit', '5', 'ResetStates', 'reset');
add_block ('simulink/Math Operations/Product', 'factorial/Loop/Times');
add_block ('simulink/Discrete/Unit Delay', 'factorial/Loop/Last', ...
           'SampleTime', '-1', 'InitialCondition', '1');
add_line ('factorial/Loop', 'For Iterator/1', 'Times/1');
add_line ('factorial/Loop', 'Last/1', 'Times/2');
add_line ('factorial/Loop', 'Times/1', 'Last/1');
add_line ('factorial/Loop', 'Times/1', 'Out1/1');
add_block ('simulink/Sinks/Out1', 'factorial/Out1');
add_line ('factorial', 'Loop/1', 'Out1/1');
out = sim ('factorial', 'StopTime', '1', 'Solver', 'ode4', 'FixedStep', '.25');
out.yout(end)    % 120
```

Set these parameters on the `For Iterator` or `While Iterator` block inside:

| Parameter | Default | Meaning |
| --- | --- | --- |
| `IterationLimit` (For) | `5` | Number of iterations, zero or more |
| `IterationSource` (For) | `internal` | `external` takes the number from an input of the block. It must come from a scalar Constant; a fraction is cut off, and a negative number means none. |
| `IndexMode` (For) | `One-based` | First iteration number: 1, or 0 with `Zero-based` |
| `MaxIters` (While) | `5` | Largest number of iterations |
| `WhileBlockType` (While) | `while` | `while` tests the initial condition input `IC` before the first iteration. `do-while` has no such input and always runs once. |
| `ResetStates` | `held` | `held` continues with the states of the last hit. `reset` starts each hit from the initial conditions. |
| `ShowIterationPort` | `on` (For), `off` (While) | Give the block an output with the iteration number |

- **Condition.** The first input of a While Iterator is tested after each
  iteration. Any value except zero continues the loop. Both conditions must be
  scalars, and `IC` must come directly from an Inport of the subsystem.
- **No iterations.** The output keeps its last value. Before that it shows
  `InitialOutput` of the Outport, or zero for `[]`.
- **Clock.** The subsystem runs at every hit of any of its inputs, as an
  atomic unit. Blocks in the body need the sample time -1.
- **Nested subsystems.** `ResetStates` also resets the states of virtual and
  atomic subsystems in the body. Inner loops, enabled subsystems and action
  subsystems keep theirs.
- **Blocks that need time to pass**, such as Discrete-Time Integrator, Clock,
  continuous blocks and Memory with `InheritSampleTime` `off`, are refused, as
  in Simulink. Stop Simulation blocks are refused too.
- **Files and C export.** `get_model`, saved files and exported C contain one
  copy of the body per iteration, so their size and the run time grow with the
  largest number of iterations. `load_system` restores the single body.

These cases differ from Simulink:

- The iteration number is a double. The data type parameters only check that
  the limit fits.
- `MaxIters` -1 (no limit), `ExternalIncrement`, a limit that changes during
  the run, and these blocks in the body are refused: For Each, triggered,
  resettable and function-call subsystems, enabled or action subsystems that
  reset, Discrete FIR Filter, a Delay with an external initial condition,
  Scope, To Workspace and From Workspace.
- With a variable-step solver and no sampled input, Simulink runs the loop at
  every step that the solver chooses, so held states, and the output that
  remains when a loop stops, depend on those steps. Here they advance at the
  output times, and `sim` warns with
  `ob_simulink:SolverStepStates`.

The [comparison](../tests/audit/test_ob_iterators.m) runs in both products.

### Data that is slower than the control input

In the R2026b profile, the outputs of an enabled or resettable subsystem
follow the clocks of the blocks inside it:

- The control input is tested at its own hits. A pause between two hits of
  the data is noticed: with `StatesWhenEnabling` `reset`, the states restart.
- Each output changes only at the hits of the block that drives it. For
  example, take a Gain with a 0.5 s input in a subsystem that is enabled at
  0.25 s. Its output starts at 0.5 s.
- The output also keeps its last value until its next hit when the subsystem
  is disabled. With `OutputWhenDisabled` `reset`, it returns to its initial
  output at that hit.
- A reset of a resettable subsystem between two hits acts on the states at
  once, and the output shows it at the next hit.

A part of the subsystem that only constants feed, such as a counter, has no
clock of its own. It takes the fastest one among the control input and the
other blocks in the subsystem, and the earliest offset among equal periods.
A block that reads the state directly, inside or outside the subsystem,
takes precedence: a counter that feeds a 1 s Unit Delay counts once per
second. An inherited state in a loop around the subsystem takes the clock of
the signals that enter the loop.

These rules do not apply to an output of a partly continuous subsystem whose
control input is also continuous. Such a subsystem is switched at every
solver step.

Zero-Order Holds named after the block they follow, such as `Gain first hit`,
apply these rules in the executable model. Saving keeps them and the clock of
the control input, and `load_system` removes both, so the diagram does not
change. The [comparison](../tests/audit/test_ob_enabled_clocks.m) runs in both
products.

### Outputs and controls without a setting

In the R2026b profile:

- **`InitialOutput` `[]`.** Before its subsystem first runs, the output shows
  the value of a Constant that reaches the Outport through lines, virtual
  subsystems, Goto/From, Mux, Demux or Selector blocks. It takes the initial
  output of a conditional subsystem or Merge in the same way. Anything else
  gives zero.
- **`OutputWhenDisabled` `reset`.** The output needs an `InitialOutput` to
  reset to. With `[]`, `sim` raises `ob_simulink:InvalidParameter`. Triggered
  and resettable subsystems ignore the setting.
- **Open control ports.** The subsystem never runs, and its output stays at
  the initial output. A resettable subsystem runs without resets. The model
  parameter `UnconnectedInputMsg` decides whether this is reported; an open
  action port never is.
- **Open data inputs** read zero, like a Ground block. An open Merge input
  never supplies the output. A Ground block on a Merge or function-call input
  means the same as no line.

`get_model` and the C exported from its result include the zeros. A saved
file keeps the input open, so `sim` runs it after `load_system`, but `ob_run`
on the file stops at the open input.
The [comparison](../tests/audit/test_ob_open_inputs.m) runs in both products.
Native mode still rejects open inputs.

## MATLAB and Simulink evidence

Simulink 26.2 (MATLAB R2026b Update 1) is now installed and licensed. The
earlier [environment probe](../tests/reference/matlab-environment.json), which found no
`load_system`, predates the installation. The reference harnesses had never
produced a trace before: R2026b rejects a From Workspace block with
`Interpolate='off'` and the default extrapolation after the final value. Each
harness now sets `OutputAfterFinalValue='Holding final value'`. This is neutral
because every harness stops at its last data time.

Four MATLAB producers build unsaved temporary models, close them without
saving, and write the checked-in references:

| Producer | Reference file | Content |
| --- | --- | --- |
| [reference_ob_conditional.m](../tests/reference/reference_ob_conditional.m) | `simulink-conditional-reference.json` | Enabled and trigger-only policies, 6 records |
| [reference_ob_combined.m](../tests/reference/reference_ob_combined.m) | `simulink-combined-reference.json` | Enabled and Triggered policy matrix and initial states, 18 records |
| [reference_ob_nested_reset.m](../tests/reference/reference_ob_nested_reset.m) | `simulink-nested-reset-reference.json` | Nested Enable policies, discrete and continuous, 14 records |
| [reference_ob_conditional_probes.m](../tests/reference/reference_ob_conditional_probes.m) | `simulink-conditional-probes-reference.json` | Trigger initial states (72), combined first evaluation (22), nested ancestor cases (64), continuous ode45 triggers (24): 182 records, plus the Trigger block's InitialTriggerSignalState values |

Run each one in MATLAB with its file name and the `reference/` folder as the
current folder (the tests read only `reference/`), for example
`reference_ob_conditional_probes ('simulink-conditional-probes-reference.json')`.
`test_ob_simulink_conditional` rebuilds every record as an Octave Blocks model
(`ob_simulink_conditional_cases`) and compares it sample by sample. Each nested
probe runs twice, with sampled and with continuous outer control. The six
`reference_ob_conditional` records and the continuous nested-reset records run
under rk4 and ode45. The 24 continuous-trigger probes run under ode45 with
zero-crossing location. Their held Clock values are the located crossing
times, and `test_ob_continuous_controls` also runs them under rk4 and ode15s.
All 304 cases match, with no listed differences: discrete traces exactly,
ode45 within 1.3e-13. The six trigger-only `compatibility` records that used
to be excused now match through `initial_control = 'compatibility'`. The
probes behind the rules in this document are also compiled to C by
`test_ob_combined_codegen`, in both C emitters. Those C cases are checked
against the Simulink trace as well as against Octave.

`test_ob_simulink_extended` compares further Simulink 26.2 recordings:
continuous controls under ode45/ode15s, multiple and vector outputs with
per-port `OutputWhenDisabled` and scalar `InitialOutput` expansion, inner
clocks, and [reference_ob_conditional_outputs.m](../tests/reference/reference_ob_conditional_outputs.m)
(`simulink-conditional-outputs-reference.json`): the Outport timing probes
above (mixed rates, inherited Gains, a constant, an inherited Euler, a held
Rate Transition, per-port reset, a continuous body under ode4, a vector
port, a Triggered Subsystem whose `OutputWhenDisabled='reset'` Simulink
ignores, and mixed policies in an Enabled and Triggered Subsystem). The
per-port, expansion, inner-clock timing and shared-buffer cases agree
exactly; the only remaining differences there are the Rate Transition
transfer modes in [MULTIRATE.md](MULTIRATE.md). Function-call
subsystems have [their own comparison](#function-call-subsystems).

MATLAB's native math runtime did run successfully: 26 single-output builtin
Function mappings, 15 two-output cases, signed-zero `atan2`, and rounding ties were recorded and
checked against Octave Blocks. See the [numeric cross-reference](SIMULINK_REFERENCE.md)
for the retained fixture and its tested scope.

REA 6.8.0 performed a bounded read-only inspection of the installed Simulink
support directory. Its [sanitized inspection summary](REFERENCE_EVIDENCE.md#rea-installation-inspection)
records 237 entries and zero runtime candidates. This is installation evidence,
not proof of engine behavior; runtime behavior and unread bytes remain unknown.
