# Resumable Octave execution

## Selective logging and native execution

For a numeric log of selected outputs, use `ob_run_logged`.

```octave
m = ob_oscillator ();
t = 0:0.01:20;
[r, info] = ob_run_logged (m, t, [1 2], 'native', 5);
plot (r.t, r.values);
legend ('Position', 'Velocity');
```

Each column of `r.values` corresponds to one block in `r.ids`, in request
order, including repeated IDs. Numeric IDs select the first output port
of each root block. Each selected signal must carry a real
numeric scalar. The log stores doubles. A stride of 5 records samples
1, 6, 11 and so on, using their original times. All intervals still run.
Only the retained samples have a signal history. Solver state and the
time grid still use memory. For full metadata, port selection after a
run or matrix signals, keep using `ob_run`.

For nested virtual blocks or numbered outputs, supply a struct vector
instead. Here the first column records block 2 inside subsystem 1 and
the second records the root Scope. Both selectors use output port 1.

```octave
m = ob_subsystem_example ();
ids = struct ('path', {[1 2], 4}, 'port', {1, 1});
opts = struct ('solver', 'ode45', 'reltol', 1e-8, 'abstol', 1e-10);
r = ob_run_logged (m, 0:0.1:2, ids, 'interpreted', 2, opts);
[fast, info] = ob_run_logged (m, 0:0.1:2, ids, 'native', 2, opts);
assert (max (abs (fast.values(:) - r.values(:))) < 1e-8);
```

The default engine is `'interpreted'` with stride 1 and RK4. It uses the
usual scheduler including discrete updates. The sixth argument accepts
`ob_run` solver settings including `ode45`, `ode15s` (requires SUNDIALS
IDA) and zero-crossing localization. Use the engine argument to select
execution. Acceleration and Function translation options are rejected.
Only paths in the flattened signal map can be selected. For conditional
subsystems select the exposed outputs, not internal child state.

The optional `'native'` engine accepts diagrams of Constant,
Time, Gain, Sum, Product, Integrator and Scope blocks with finite real
double scalar parameters. Virtual subsystems may nest and use numbered
Inports and Outports. Both Sum and Product take two inputs. Unit Delay,
Discrete Integrator and Rate Transition support explicit periods and
offsets or inherited hits. Solver intervals split at clock hits even
between logged rows. Simultaneous delays commit together before sampling.
Unsupported features include
external inputs, algebraic loops, conditional subsystems, user functions,
event localization and `ode15s` are outside this engine's subset.
Unsupported models raise an error.

Native execution defaults to RK4. Select `ode45` for adaptive Dormand–Prince
integration with double-precision `reltol`, `abstol` and `maxstep`.
The solver advances to every requested time even when a stride suppresses
that row. Both engines report `info.integration_steps`, the total number
of accepted integration steps, including those between logged rows.
The native solver uses the same stage arithmetic and step controller as
standalone C. Differences in floating-point summation can affect adaptive
step choices. Native `ode45` raises `ob_native:StepFailed` if an interval
cannot reach its endpoint.

Native execution requires a working Octave `mkoctfile` and C++ compiler
on first use. On distributions that split development files, install the
matching Octave development package. The compiled module is cached under
`OB_ACCELERATOR_CACHE` or the user cache, keyed by source, platform and
Octave version and generated adaptive solver code. Only the last validated model plan is kept in memory.
`info.plan_reused` indicates a match and `info.build_time` reports seconds
spent building the module, zero for a cached build.

Use `'auto'` as the fourth argument to `ob_run_logged` to try native
execution first. Unsupported models and native build failures fall back
to the interpreter. Check `info.engine` for the engine used. Solver failures
and invalid signal selections still raise errors.

For parameter sweeps on flat models, `info.structure_reused` also covers
changes to finite real double scalar Constant, Gain and Integrator values.
The plan keeps its validated order and updates the numerical arguments.
The C++ solver evaluates only derivative dependencies at trial stages.
On models without discrete clocks, it also skips output-only branches at
unlogged steps. It evaluates the full graph for retained samples and
scheduled clock updates. The time grid and solver steps stay unchanged.

For accelerated `ob_run` calls, `log_signals = 'scopes'` skips conversion
to per-sample cells. All signals remain readable through `ob_scope_data`
and `ob_signal_values`. Use `log_signals = 'compact-scopes'` to retain only
Scope rows after the gateway returns. Reading a discarded signal raises
an error. Peak gateway memory still includes all rows.
Event records, conditional subsystems and multiple-function cores can
require full logging.

## Editor navigation and library presets

Scroll over the canvas to zoom around the pointer. Use the arrow keys
to pan and Home to restore the full diagram. During continuous dragging,
wires follow the ports with temporary bends. The block title and port
markers move with the block. Release to restore port numbers and route
around obstacles. Press Ctrl+L for categories or use Library for the full list.

```octave
ob_simulink ('register_preset', 'User/Control/Double', ...
             'simulink/Math Operations/Gain', 'Gain', '2');
b = ob_simulink ('library_block', 'User/Control/Double', 'Controller');
assert (b.value == 2);
ob_simulink ('clear_presets');
```

Presets are session-local shortcuts for the editor and `library_block`.
They use existing block dialogs and save as the underlying built-in block.
Use unique `User/Category/Name` paths. Clearing functions also clears presets.

## Resuming a simulation

The Octave engine exposes an independent execution context. `ob_run` uses this
same scheduler to collect a sequence of output samples. A host can instead
request one output at a time, copy a context to explore another continuation,
or save and restore it between steps.

```octave
runtime = ob_runtime_init (ob_multirate_example (), 0);
runtime = ob_runtime_step (runtime, 0.1);
checkpoint = runtime;
runtime = ob_runtime_step (runtime, 1);
assert (abs (ob_runtime_outputs(runtime, 4) - 0.375) < 1e-12);

branch = ob_runtime_step (checkpoint, 0.5);
assert (abs (ob_runtime_outputs(branch, 4) - 0.0625) < 1e-12);
assert (checkpoint.time == 0.1);
```

| Operation | Behavior |
| --- | --- |
| `ob_runtime_init(model, start_time=0, options=struct())` | Validate and compile the model, initialize all states/clocks, and evaluate the first output. Supports the same solver options as `ob_run`. |
| `ob_runtime_step(runtime, next_time)` | Return a new context at a finite time strictly after the current one, processing every hidden clock hit and integration boundary along the way. |
| `ob_runtime_outputs(runtime)` | Return a row cell array containing the first output of each root block. |
| `ob_runtime_outputs(runtime, path, port=1)` | Return one scalar/matrix signal at a hierarchical block path and numbered output port. |

Always assign the returned step context. Contexts use Octave value semantics;
stepping one copy does not change another. An error leaves the caller's
previous context intact, including its time, states, pending discrete updates,
clock counters, and cached outputs. Reads of `ob_runtime_outputs` return the
cached sample and do not execute Function blocks or advance sample hits.

The public diagnostic fields are `time`, `start_time`, `integration_steps`,
`sample_hits`, `signal_map`, and `block_paths`. `current` contains one cached
value per compiled leaf block. Other fields are implementation details; do not
edit context fields to change model parameters, input data, states, or clocks.
Initialize a new context when changing the model or its settings.

## Save and resume

```octave
save ('-mat7-binary', 'checkpoint.mat', 'runtime');
restored = load ('checkpoint.mat');
runtime = ob_runtime_step (restored.runtime, 2);
```

Checkpoints contain the compiled model, fixed external-input tables, solver
settings, numerical state, and scheduling information. Restoring a checkpoint
requires a compatible Octave Blocks implementation and the same custom `.m`
Function implementations on Octave's path. It does not save function source,
external files, or mutable global state. The current context schema is
`octave-blocks-runtime-v1`; future schema migration is not yet provided.

For equivalent results to `ob_run`, request the same output-time sequence.
Output times determine inherited discrete updates and RK4 integration
intervals. Adding output requests can therefore change the numerical solution
or inherited-clock behavior; explicit clocks keep their original start-time
origin and period across checkpoints. Adaptive solvers restart at each
requested output, hidden discrete hit, or known source boundary while retaining
their continuous state.

Failed Octave evaluation cannot roll back side effects performed by a custom
Function block. As with ordinary simulation, functions must be deterministic
and avoid external side effects. There is no concurrency or shared-state
guarantee for external resources used by such functions.

The generated C model already provides its own per-instance initialization,
stepping, and output API; see [CODEGEN.md](CODEGEN.md). Octave MAT checkpoints
are not a C memory-image format.

Supported algebraic feedback is solved at scheduled evaluations and continuous
solver stages. Accepted numeric solutions are stored as per-context guesses;
trial iterations never consume discrete hits or change trigger history. Cached
output reads do not solve the constraints again. See [ALGEBRAIC.md](ALGEBRAIC.md)
for supported blocks, matrix guesses, convergence checks, and failure behavior.

With `options.zero_crossings = true`, `runtime.events` and `result.events`
contain accepted control-guard events using public block paths and column-major
channel indices. `runtime.event_memory` retains incoming regimes and guard
history at a boundary. Copies and MAT checkpoints preserve this history, and
failed steps preserve the caller's original event list and memory. A plateau
departure at the requested stop may be recognized on the next advance with
that previous stop's timestamp. These internal integration boundaries do not
consume unrelated inherited discrete updates. Conditional gates default to
sampled timing; explicit continuous controls dispatch at accepted events. See
[ZERO_CROSSINGS.md](ZERO_CROSSINGS.md) for the supported scope.

The `execution.control='continuous'` setting separates enable transitions from
inherited child captures, while triggered execution intentionally advances its
own body clock. Primitive-to-gate changes may use an accepted zero-time outgoing
regime reconciliation; that frame skips all ordinary clock rebasing/hits.
See [CONTINUOUS_CONTROLS.md](CONTINUOUS_CONTROLS.md) for timing and initialization.

`model.runtime_info` caches immutable compiled routing, loop membership and
conditional descriptors. Missing/unknown-version metadata falls back to the
legacy path; compatible same-version cache contents are trusted implementation
data. Value/shape checks remain dynamic. See
[RUNTIME_PERFORMANCE.md](https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/RUNTIME_PERFORMANCE.md) for measurements and cache tests.

Conditional children now use these contexts for sampled enable/trigger
execution. Active enabled continuous child states participate in the root
solver vector; their stage evaluations preserve major-hit execution histories.
Reads still return cached outputs without advancing the model.
Root contexts also keep the global clock inventory for enabled descendants,
discovered without executing lazy children. Disabled descendants skip their
events while the root clock phase advances. Nested contexts and checkpoints
retain pending captures; resuming executes the next global hit rather than
catching up through inactive time. Inner `sample_hits` list executed hits;
cached child scheduler fields may remain at their last active sample while the
root inventory continues to advance.
See [CONDITIONAL.md](CONDITIONAL.md) for retained/reset state,
hierarchical snapshots, and the remaining milestone gaps.

## Generated Octave runs

From 1.1.0, `ob_run` option `accelerate = 'octave'` (opt-in) runs the whole
simulation loop in a generated, model-specific Octave function instead of the
scheduler. No compiler is involved, and every result field is bit-identical to
the interpreted run (`isequaln` on every field, including `values`,
`flat_values`, `integration_steps`, `compiled_model` and an empty
`accelerate_fallback`); only `solver_options.accelerate` shows which option
was given. The optional second output says how the run was made.

```octave
[result, info] = ob_run (ob_oscillator (), 0:0.01:20, struct ('accelerate', 'octave'));
info.mode       % 'octave', or 'interpreted' for an unsupported model
```

The generated function performs the interpreter's own operations for this
model: the single-hit step of `ob_runtime_engine`, the packed and flat RK4
branches and the adaptive segments of `ob_runtime_integrate` (with the text of
the package's Dormand-Prince stepper), the boundaries of Step blocks, input
knots and delayed discontinuities, and the block expressions of the
evaluation program, with the same operands in the same order. Controls with
other than finite double scalar inputs, Inport shape checks and Transport
Delays outside the case below call the interpreter's helpers.

- **Inline delay histories.** A Transport Delay whose learned input shape is
  scalar and whose input is always a real double scalar (an Integrator state
  of a scalar model, a Step, Time, a Gain or Sum of such values, an inlined
  Function below) keeps its history in arrays of the generated function and
  runs the interpreter's output interpolation, recording (including the
  merging of samples a few ulps apart and stored jumps), pruning and delayed
  discontinuities as inline code with the same expressions. Pruning moves a
  start index instead of deleting samples, so the samples visible to every
  test are the interpreter's. The history is handed back in the interpreter's
  form when the run ends, and a delay input that is not finite raises the
  interpreter's error at the same record.
- **Inline Function expressions.** A Function block whose file (a plain user
  `.m` file, resolved as the interpreter resolves it, with no `@double`
  method of that name) holds only `OUT = EXPR;`, where `EXPR` uses decimal
  numbers, its declared inputs, `+ - * / .* ./ ^ .^`, unary minus and plus and
  parentheses (the subset `translate_functions` compiles to C, without
  builtin calls), and whose inputs are all statically real double scalars, is
  evaluated as the file's own expression text with the inputs substituted:
  Octave performs the same operations, and on such inputs they cannot fail.
  The Mackey-Glass benchmark's `ob_bench_mackey_term` is evaluated this way.
  Every other Function block is called exactly as often as by the
  interpreter, in the same order, so user Functions with side effects or
  persistent state (which are never a single expression) see the same calls.

`info.inlined_functions` and `info.inlined_delays` list the inlined blocks
(indices into `result.compiled_model.blocks`). Checks are merged only where
nothing between them can fail or call user code: the derivatives of
scalar double states are tested once per RK4 step (or per stage, when a
later stage can fail) and per adaptive right-hand side, and a failure still
raises the error of the first failing Integrator in the interpreter's order.
Models without Step blocks, inputs and delays skip the segment loop, and the
Dormand-Prince error norm is inlined into the stepper.
Integrator derivatives are checked as the interpreter checks them: a
nonfinite, complex or wrongly shaped derivative raises the interpreter's
error at the same evaluation, and a Function that returns single or integer
values into an Integrator gets the interpreter's arithmetic for them (RK4
models whose derivatives are not statically double scalars use the
per-integrator code throughout; both adaptive solvers convert them to double as the
interpreter does). The generated loop never hands part of a run back to the
interpreter. Errors raised inside it (a Function error, a control block's
nonfinite output, an adaptive segment that does not reach its end, a
Transport Delay that needs more than 1e6 segments) have the interpreter's
identifier and message.

Supported models are flat models that the scheduler steps without sample
hits: Constant, Time, Step, Gain, Sum, Product, Saturation, Dead Zone, Switch,
Function (also with multiple outputs), Transport Delay, Integrator, External
Input (including `repeat_step` and `zero_after`), Scope, Inport and Outport
blocks, and subsystems that flatten to them, with solver `rk4`, or `ode23` and `ode45`
with double tolerances and `maxstep`. For scalar-only models, Integrator
states must be real full doubles. For mixed shapes, the adaptive loop packs
each state in column-major order and restores its shape at every stage.
It checks each derivative against that shape before packing. For Transport Delay, the loop
restores each array at every interior accepted step before recording its
history. Adaptive array models that expand a scalar delay initial output
and models that carry step control across output requests use the interpreter. Anything else
(algebraic loops, conditional subsystems, Unit Delay, Discrete Integrator,
Limited or resettable Integrators, Rate Transitions, sample clocks,
`zero_crossings = true`, `ode15s`, more than 2000 evaluated blocks, a
Function named like a package-private function, output times that coincide
once converted to double, or a model holding values the cache key cannot
serialize, such as classdef objects) is interpreted from the start, with the
interpreted result or error; `info.mode` is then `'interpreted'` and
`info.reason` gives the reason. Of the benchmark models, `control_zc_ode45`
(zero crossings) and `conditional_rk4` (a conditional subsystem) are
interpreted this way.

The analysis and generated text are cached for the session, for the 64 most
recently used combinations of model, options, start time, the package's
install folder, the time stamps and sizes of the interpreter sources the
generated code mirrors (`ob_dormand_prince`, `ob_program_eval`,
`ob_runtime_integrate`, `ob_runtime_engine`, `ob_delay_output`,
`ob_transport_delay`, `ob_function_source`, `ob_function_translate`,
`ob_run`), the Octave version, and the resolution, file text and
`@double`-method check of every Function name, so an edited model, Function
file or reinstalled package is never served stale. The function is defined
without a file (`ob_octave_` and a digest of its text, with helper functions
for the error norm and delay slopes when needed); models that differ only in
parameter values share one function. The optional second output of `ob_run`
reports `mode` (`'interpreted'`, `'c'`, `'octave'` or `'engine'`), `function`, `reused`
(cache hit), `defined` (the function was defined by this call),
`generate_time`, `run_time`, `reason`, `inlined_functions` and
`inlined_delays` (empty except for generated runs).

`ob_save_model` saves `accelerate = 'octave'` as given, and such files do not
load in 1.0 or 1.1. The command API (`sim`, `SimulationMode`) does not expose
the option: a model configured through `set_param` runs in `normal` or an
accelerator mode as before, and a file saved with `accelerate = 'octave'`
loads into the command API as `normal` mode, so `save_system` writes it back
with `accelerate = false` ([SIMULINK_API.md](SIMULINK_API.md)). C export
([CODEGEN.md](CODEGEN.md#accelerated-simulation)) remains the faster route
for models in its subset, and `accelerate = 'engine'` runs C without a
per-model compile ([CODEGEN.md](CODEGEN.md#accelerated-simulation)).
