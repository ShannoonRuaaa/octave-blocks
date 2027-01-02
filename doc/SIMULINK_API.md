# Simulink-style command API

## Experimental extensions in 1.1.0

After `pkg load octave-blocks`, call `ob_simulink_setup ()` to opt into the
command names and namespaces. In a checkout use `ob_setup ('simulink')`.
These names may shadow functions in other packages.

```octave
new_system ('plant');
add_block ('simulink/Sources/Constant', 'plant/C', 'Value', '2');
add_block ('simulink/Sinks/Out1', 'plant/Y');
add_line ('plant', 'C/1', 'Y/1');
input = Simulink.SimulationInput ('plant');
input = input.setBlockParameter ('plant/C', 'Value', '3');
result = sim (input, 'StopOnError', 'on');
assert (result.yout(end) == 3);
close_system ('plant', 0);
```

The extensions cover diagram queries and editing, configuration sets,
linearization, parameter sweeps, signal comparisons, buses, dictionaries,
masks, templates, dependency inspection and simulation control.

- `parsim` and `batchsim` execute locally and synchronously. The
  `Simulation` controller replays from the start on each step.
- `slbuild` compiles the loaded model, saved or not, for accelerator mode
  and runs one step. It returns `ModelName`, `Checksum`, `Accelerated`,
  `BuildTime` and `Note`. If the model cannot be built, it raises the
  error of [`ob_accelerate`](CODEGEN.md#error-identifiers).
- `Simulink.BlockDiagram.getChecksum` returns four `uint32` values that
  identify the structure and settings of the loaded model. The numeric
  values of Gain, Constant, Saturation and Dead Zone blocks are tunable
  and do not change it. Do not compare them with values from Simulink.
- The SDI subset is headless. Time tolerance must be zero. Missing signals
  and incomplete time coverage fail comparison.
- Dictionaries and templates use Octave serialization even with `.sldd`
  and `.sltx` extensions. Keep them separate from MathWorks files.
  Only use trusted files and expressions.
- The `coder` helpers support interpreted execution. See [C export](CODEGEN.md)
  for the separate code generator and its supported model subset.

See the [audit instructions](../tests/audit/README.md) for numerical checks.

### Design data and analysis

With the command wrappers enabled, create a type descriptor and evaluate
an expression in an independent workspace.

```octave
format_spec = fixdt (1, 16, 12);
assert (format_spec.Slope == 2^-12);
ws = Simulink.ModelWorkspace ();
ws.assignin ('kp', 2.5);
assert (ws.evalin ('kp * 2') == 5);
```

Numeric types, aliases, value types, breakpoints, lookup tables, sample times,
variant controls, configuration references and coder settings describe data.
They do not enable fixed-point execution or change the simulation engine.
`Simulink.defineIntEnumType` places metadata in an `OB_ENUM_<name>` base
workspace variable. `Simulink.findVars` scans common numeric block
parameters for base workspace names. Use trusted expressions only.

For a loaded model, `linearize (name)` returns a struct with A, B, C and D.
`sldiscmdl (name, 0.1, 'zoh')` computes zero-order hold matrices with a
0.1 second period. `modeladvisor (name).run ()` checks for algebraic loops
and empty diagrams. `find_mdlrefs` and `libinfo` cover standalone diagrams
only. External model references and linked libraries remain unsupported.

To verify these extensions from a checkout in a fresh Octave session, run
`ob_setup ('tests'); ob_simulink_setup (); addpath ('tests/audit'); audit_design_data ()`.
Run `pwsh -File tests/audit/Compare-DesignData.ps1` with MATLAB and Octave on
the path to compare ten additional design data records at printed precision.

**Trust model files as you would scripts.** Loading a MAT file restores parameter text. Opening, saving or simulating a model may evaluate it in the base workspace. Only `SrcWorkspace='base'` is supported. Saving preserves command parameters including solver names, automatic steps and external input expressions. Workspace variables themselves are not bundled. Equal start and stop times give one initial sample.

Octave Blocks can be built and run from scripts with Simulink's programmatic
commands. The commands produce ordinary Octave Blocks models, so the editor,
all three solvers, save/load and the supported C exporter work on them.

```octave
pkg load octave-blocks;  % installed package
ob_simulink_setup ();    % or, in a source checkout: ob_setup ('simulink')
new_system ('loop');
add_block ('simulink/Sources/Step', 'loop/Ref');
add_block ('simulink/Math Operations/Subtract', 'loop/Err');
add_block ('simulink/Continuous/PID Controller', 'loop/PID', 'P', '2', 'I', '1');
add_block ('simulink/Continuous/Transfer Fcn', 'loop/Plant', 'Denominator', '[1 3 2]');
add_block ('simulink/Sinks/Out1', 'loop/y');
add_line ('loop', 'Ref/1', 'Err/1');   add_line ('loop', 'Plant/1', 'Err/2');
add_line ('loop', 'Err/1', 'PID/1');   add_line ('loop', 'PID/1', 'Plant/1');
add_line ('loop', 'Plant/1', 'y/1');
out = sim ('loop', 'StopTime', '10');
plot (out.tout, out.yout);
```

The Simulink-named functions live in the package's `simulink/` folder
(`inst/simulink/` in a source checkout) and are only
visible after `ob_simulink_setup ()`, which adds that folder to the path. In
an installed package, call it after `pkg load octave-blocks`; in a source
checkout, `ob_setup ('simulink')` adds the package folders and then calls it.
The wrappers deliberately take precedence over same-named functions already
on the path. They are thin wrappers around `ob_simulink (command, ...)`, which
can be called directly instead without enabling them.

## Optional R2026b compatibility

The Discrete Filter, Transfer Fcn First Order and Second-Order Limited
Integrator library paths require this profile. The corresponding Octave
builders are available regardless of the selected profile.

The default is `native`. The following sections describe that mode unless
specified otherwise. To compare models with Simulink R2026b, select the
profile before opening a system or building routing subsystems.

```octave
ob_simulink ('compatibility', 'R2026b');
ob_simulink ('new_system', 'demo');
ob_simulink ('add_block', 'simulink/Sinks/To Workspace', 'demo/Log');
ob_simulink ('get_param', 'demo/Log', 'SaveFormat')  % Timeseries
ob_simulink ('close_system', 'demo', 0);
ob_simulink ('compatibility', 'native');
```

Call `ob_simulink ('compatibility')` to read the current setting. It applies
to the entire Octave session and is separate from the model file. Close
all command systems before changing it. Select the same profile again
before reopening a saved model.

- R2026b enables inherited discrete PID periods, the indexed Fcn
  expression, a two-dimensional built-in lookup default, zero-length
  Delay and a Timeseries view implemented as an Octave struct.
- Mux and Demux accept row and column vectors. A count uses the connected
  signal widths. A vector can mix fixed widths with `-1` for inherited
  ports. With five components, Demux `Outputs = '[1 -1]'` produces
  widths 1 and 4, while `Outputs = '2'` gives 3 and 2. Earlier inherited
  ports receive any extra components. The executable copy resolves widths
  again after binding workspace inputs, so changing a source leaves the
  original parameter text intact. This requires statically known widths.
  The profile does not infer dimensions from downstream consumers or
  change signal sizes during a run. Uneven inherited splits issue an
  `ob_simulink:NonuniformDemux` warning with the resulting widths.
- Vectors combine element by element in Sum, Product, elementwise Gain,
  Bias, Switch and two-input math blocks, also when one is a row and the
  other a column. Different lengths raise `ob_simulink:InvalidParameter`.
  A vector `InitialCondition` of a Unit Delay, Memory, Delay,
  Discrete-Time Integrator or Integrator sets the width of a block with a
  scalar input, and a scalar one expands to a vector input. For a Delay
  with several steps, a vector holds the history of one channel, oldest
  first; use one row per channel for a vector input. The
  [vector comparison](../tests/audit/test_ob_vector_states.m) runs in both
  products. Unlike Simulink, a `1`-by-`N` matrix signal also combines with
  an `N`-by-`1` one, because signals have no separate one-dimensional
  form here; the [blocks that depend on it](#signal-conversion-shape-and-selection)
  keep track of it. Complex signals, initial conditions with more than two
  dimensions and infinite or NaN initial conditions are not supported.
- Deterministic protected
  Rate Transition can target a continuous output from a discrete input.
- Fixed-step runs use grid-aligned times, stage-local integrator limits
  and linear delay history. FixedStepAuto can use the third-order
  Bogacki–Shampine method for continuous models without event location.
  In the R2026b profile, select `ode1`, `ode2`, `ode3` or `ode5` explicitly
  to run that method in normal, accelerator or rapid-accelerator mode.
  The profile enables [fixed-step C generation](CODEGEN.md#additional-fixed-step-solvers)
  for these methods.
  Adaptive delay and level-reset policies cover a subset of continuous
  models and require interpretation. See `inst/private/ob_simulink_flow_policy.m`
  for the eligibility checks. This profile does not guarantee identical
  results for arbitrary diagrams.
- For saturation linearization, `ob_simulink ('linmod', name)` uses unity
  incremental gain, including beyond the limits. Pass `'v5'` for the
  alternative finite-difference calculation. See
  [Function-call subsystems](CONDITIONAL.md#function-call-subsystems) for
  the supported callers and bodies.

## Commands

| Command | Behavior |
| --- | --- |
| `new_system(name)`, `bdIsLoaded(name)` | Create or query a system in the session registry. |
| `load_system(file)`, `save_system(name[, file])` | Read/write Octave Blocks `.mat` models with their run settings (times, solver, tolerances; `MaxStep` `auto` stays `auto`) and `OctaveMultiportDiagnostics` `on`. `.slx`/`.mdl` are rejected. `save_system` clears the dirty flag. Like Simulink, it saves a model that is still being wired: an `InitialOutput` naming an undefined variable, or a Rate Transition `OctaveInputSampleTime` `auto` whose input rate cannot be inferred yet, does not stop it. |
| `open_system(name)` | Open the system in the Octave Blocks editor. Like `save_system`, it opens a model that is still being wired; `sim` reports what is missing. |
| `close_system(name[, save])`, `bdclose(name)`, `bdclose('all')` | Unload systems. Like Simulink, `close_system(name)` errors on a modified (dirty) system; `close_system(name, 0)` discards the changes, `close_system(name, 1)` saves them first (to the system's file, or `name.mat`), and `close_system(name, file)` saves to `file`. `bdclose` always discards. `close_system('sys/Block')` closes only that block's window, so the system stays loaded. |
| `add_block(source, dest, 'Param', value, ...)` | Add a library block (exact paths below) or copy a block from a loaded system. `'MakeNameUnique','on'` is supported. |
| `delete_block(path)` | Remove a block and its lines. Deleting an In1/Out1 renumbers the remaining ports and the parent's wires, as Simulink does. |
| `add_line(sys, 'A/1', 'B/2')`, `delete_line(...)` | Connect numbered ports. Subsystem control inputs are named `Enable`, `Trigger` or `Reset`. |
| `set_param(obj, 'Param', value, ...)` | Model configuration or block dialog parameters, plus `Name` and `Position`. Setting an In1/Out1 `Port` renumbers the other ports like Simulink; the parent's lines stay on their port numbers. `set_param(sys, 'Dirty', 'off')` clears the dirty flag. Errors leave the system unchanged. |
| `get_param(obj, 'Param')` | Parameters as text, plus `BlockType`, `MaskType`, `Mask`, `Name`, `Parent`, `Position`, `Ports`, `DialogParameters`, and for a system `Dirty` (`'on'`/`'off'`). |
| `find_system(sys, 'Param', value, ..., 'SearchDepth', n)` | Paths of matching blocks, including Enable/Trigger/Reset blocks. |
| `sim(name, ...)` | Run the system. Accepts `[start stop]`, an output-time vector, name/value configuration overrides, or a parameter struct. |
| `ob_simulink('library_paths')`, `ob_simulink('library_block', path[, name], 'Param', value, ...)` | Octave Blocks extras: the `simulink/...` paths `add_block` accepts, and `[block, params, rate]`, the realized block `add_block` would create (with its dialog parameters and `sample_times` row) for insertion into another model. The editor's **Library...** button uses them. Built-in aliases and virtual Bus Creator and Bus Selector commands are available through `add_block` only. Standalone library insertion defers inherited clock resolution until wiring is available. In1, Out1, the subsystem control blocks and From Workspace depend on their diagram and raise `ob_simulink:UnsupportedFeature`. |

Every command that changes a system (`add_block`, `delete_block`,
`add_line`, `delete_line`, `set_param`) marks it dirty; failed commands and
`sim` do not.

`get_param(block, 'Ports')` returns Simulink's ten-element vector
`[in out enable trigger state lconn rconn ifaction reset event]`, where
`in` counts data inputs only: an enabled subsystem with one In1 reports
`[1 1 1 0 0 0 0 0 0 0]`, a Resettable Subsystem `[1 1 0 0 0 0 0 0 1 0]`,
and sinks (Scope, To Workspace, Out1, ...) have no outputs.

`get_param(block, 'CompiledPortWidths')` checks a fresh executable copy
of the diagram without starting a simulation. `Inport` and `Outport`
contain element counts in port order. A Demux splitting five elements
into two outputs reports `Inport = 5` and `Outport = [3 2]`. Absent ports
return empty arrays. Query the parent subsystem for its separate
`Enable`, `Trigger` and `Reset` fields. Configure workspace inputs first.
This query requires a complete diagram supported by the static checker,
including a dependency order free of direct algebraic cycles. Octave
compiles on demand, so no separate compile or terminate command is needed.

`CompiledPortDimensions` reports the shape of each port as its rank
followed by the size of each dimension. The entries appear in port order.
For example, a Demux with one scalar output and one three-element vector
reports `Outport = [1 1 1 3]`. A 2-by-3 matrix reports `[2 2 3]` and
has width 6. A scalar enable input appears separately as `Enable = [1 1]`.
Both row and column vectors use the default one-dimensional convention.
Explicit two-dimensional singleton axes and higher-rank signals are
outside this representation. Use `ob_check_diagram` to see the native
Octave orientation of a row or column vector.

Both queries accept a cell array of paths and preserve its shape. Each
model compiles once per call. A later query picks up parameter changes.

```octave
ports = get_param ({'plant/Join', 'plant/Split'}, 'CompiledPortDimensions');
disp (ports{1}.Outport);
disp (ports{2}.Inport);
```

`get_param(block, 'CompiledSampleTime')` reports a single `[period offset]`
pair or a column cell array of distinct pairs for a multirate block.
An inherited single-input discrete PID follows the clock at its input,
including when the signal comes from a virtual subsystem output.
In the R2026b profile, Sum and Product with synchronous discrete inputs
report their [common clock](MULTIRATE.md#mixed-rate-arithmetic).
An inherited Unit Delay or positive-length Delay follows that clock even
on a finer solver grid. See [initial outputs and delay chains](MULTIRATE.md#explicit-and-inherited-delay-chains).
The [Discrete-Time Integrator](MULTIRATE.md#discrete-time-integrator-clocks)
uses the inherited period for integration. See the
[integration and accumulation methods](MULTIRATE.md#integration-and-accumulation-methods).
For example, a sampled hold receiving a continuous Clock and emitting
every 0.5 s reports `{[0 0]; [.5 0]}`. Query a virtual subsystem for
the clocks inside it, or pass a cell array of block paths to inspect
individual clocks with one compilation. Unknown clocks raise
`ob_simulink:UnresolvedClock`. This query covers explicitly clocked
sources, supported inherited paths and virtual diagrams. A sampled
enabled subsystem reports the union of its enable and internal clocks.
Its data ports retain their own clocks. A triggered subsystem reports
the trigger clock at its boundary and `[-1 -1]` inside, including on the
Trigger block. This also applies to combined enabled and triggered
subsystems, where both control blocks report `[-1 -1]`. A sampled
resettable subsystem reports the union of the reset and data clocks.
Its Reset block reports the reset signal's own clock. In the R2026b
profile, a For Iterator or While Iterator subsystem without a sampled input
reports the step of a fixed-step solver. With a variable-step solver it
reports `[0 0]` or `[Inf 0]` where Simulink reports `[0 1]`. Blocks inside
the loop report the clock of the loop; Simulink reports `[-1 -1]`. Arbitrary
functions remain outside this query.

### Simulation output

`sim` returns a struct (Simulink returns a `Simulink.SimulationOutput`
object) with:

- `tout`, and `yout` with the root Out1 ports in port order, in the model's
  `SaveFormat`: `'Array'` (the Octave Blocks default) is a matrix with one
  column per signal element, like Simulink's Array format (ports carrying
  matrices fall back to a cell per port); `'Structure'` and
  `'StructureWithTime'` give Simulink's `yout.time` and
  `yout.signals(k).values/dimensions/label/blockName` layout; `'Dataset'`
  gives a Dataset-like struct (see [Dataset output](#dataset-output)). `yout`
  is `[]` (an empty Dataset with `'Dataset'`) when the model has no root Out1.
- one field per **To Workspace** variable, in the block's `SaveFormat`:
  `'Structure With Time'` (the Octave Blocks default; Simulink's layout
  `time`, `signals.values/dimensions/label`, `blockName`), `'Structure'`
  (empty `time`) or `'Array'` (values only).
- `logsout` entries for Scope blocks, an Octave Blocks extension in the same
  layout; with `SaveFormat` `'Dataset'`, `logsout` is a Dataset-like struct
  with one element per Scope. Display and Terminator log nothing, like
  Simulink.
- `who`: the sorted names of the logged variables (`tout`, `yout` when there
  are root Out1 ports, To Workspace variables, and `logsout` when a Scope
  was logged), like `SimulationOutput.who`.
- `ErrorMessage`, and `SimulationMetadata` with the Octave Blocks fields
  (`ModelName`, `Solver` = the Octave Blocks solver that ran,
  `IntegrationSteps`, `Events`) plus Simulink's `ModelInfo.ModelName`,
  `ModelInfo.StartTime/StopTime`, `ModelInfo.SolverInfo.Type/Solver/
  MaxStepSize` (or `FixedStepSize`), with Simulink solver names, and
  `TimingInfo` (wall-clock timestamps and elapsed seconds). `ModelInfo.SimulationMode` is
  the requested mode; `Accelerated` (an Octave Blocks field) tells whether
  the compiled accelerator ran, and `ExecutionInfo.WarningDiagnostics(k).
  Diagnostic.message` explains a fallback to interpretation. As in Simulink,
  `SolverInfo.Solver` is `FixedStepDiscrete` (fixed-step) or
  `VariableStepDiscrete` (variable-step) for a model without continuous
  states, whatever solver was chosen; otherwise it is the chosen solver,
  with `FixedStepAuto` reported as `ode4` and `VariableStepAuto` as `ode45`.
  In the R2026b profile, `ExecutionInfo` also has `StopEvent`
  (`ReachedStopTime`, or `ModelStop` after a
  [Stop Simulation](#stop-simulation) block), `StopEventTime`,
  `StopEventSource` and `StopEventDescription`. The source is the path of
  the block as text, where Simulink gives a `BlockPath` object.
- `result`, the full `ob_run` result.

### Dataset output

With `set_param(name, 'SaveFormat', 'Dataset')` (or `sim(name, 'SaveFormat',
'Dataset')`), `out.yout` and `out.logsout` follow
`Simulink.SimulationData.Dataset`. Octave Blocks has no classdef objects for
them, so they are structs whose fields give the same access syntax:

```octave
set_param ('loop', 'SaveFormat', 'Dataset');
out = sim ('loop');
out.yout.numElements              % number of elements (a field, not a method)
out.yout.getElementNames ()       % names, one per element (column cell)
e = out.yout.getElement (1);      % by index; also getElement ('name'), get (1)
plot (e.Values.Time, e.Values.Data);
```

| Field | Content |
| --- | --- |
| `Name` | `'yout'` or `'logsout'`, like the Dataset's `Name` |
| `numElements` | element count |
| `Elements` | struct array of the elements (Octave Blocks only; Simulink keeps them internal) |
| `getElement(k)`, `get(k)` | element `k`; an index outside 1..`numElements` errors with Simulink's message ("To access an element by index, use a scalar numeric integer from 1 to N.") |
| `getElement('name')` | the element with that name; a Dataset of every match when names repeat; `[]` with Simulink's warning ("Did not find any Dataset element using 'name'.", identifier `ob_simulink:DatasetElementNotFound`) when none matches |
| `getElementNames()` | column cell of element names |

Each element is a `Simulink.SimulationData.Signal`-like struct with `Name`,
`PropagatedName`, `BlockPath`, `PortType`, `PortIndex` and `Values`, and
`Values` a `timeseries`-like struct with `Name`, `Time` (column), `Data`,
`IsTimeFirst` and `Length`. `BlockPath` is the block's path as text (Simulink
returns a `BlockPath` object whose `getBlock(1)` is that text). `Data` has
Simulink's layout: N-by-1 for a scalar, N-by-n for a vector (row or column),
and r-by-c-by-N (time last, `IsTimeFirst` false) for a matrix.

- `yout` elements are the root Out1 ports in port order: `BlockPath` is the
  Out1 path (`'loop/y'`), `PortType` `'inport'`, `PortIndex` 1, and `Name`
  (and `Values.Name`) the name of the line, which is always `''` because
  Octave Blocks lines have no names, as Simulink reports for unnamed lines.
  As in Simulink, `getElement('y')` does not find an Out1 by its block name.
- `logsout` elements are the Scopes anywhere in the virtual hierarchy, with
  the layout Simulink uses for a logging Scope: `BlockPath` is the Scope path
  (`'loop/Sub/Scope'`), `PortType` `'inport'`, `PortIndex` 1. Since lines
  have no names, `Name` is the Scope's own name, so `getElement('Scope')`
  finds it (Simulink names the element after the signal line, `''` when it
  is unnamed, and puts Scope logging in a separate `ScopeData` variable).
- To Workspace blocks keep their own `SaveFormat` (Timeseries is still not
  available).

The layout, access functions and messages were recorded in Simulink 26.2 by
`reference_ob_simulink_api.m` (scenario `dataset`) and are checked by
`test_ob_simulink_api_reference`. The function handles capture the elements
when `sim` returns, so editing `Elements` afterwards does not change what
`getElement` returns. Indexing with braces (`out.yout{1}`) and the function
forms `numElements(ds)` or `getElement(ds, k)` are not available.

The `getElement` and `get` handles call the public
`ob_simulink ('dataset_element', ...)`, so a Dataset keeps working after
`clear functions` and after Octave's `-binary` or `-text` `save` and `load`.
MAT files (`-v7`, `-v6`) cannot hold function handles: remove them before
saving and rebuild them after loading with `ob_simulink ('dataset', s)`:

```matlab
plain = rmfield (out.yout, {'getElement', 'get', 'getElementNames'});
save ('-v7', 'run.mat', 'plain');
s = load ('run.mat');
yout = ob_simulink ('dataset', s.plain);   % Name and Elements -> full Dataset
```

As in Simulink, the legacy `[t, x, y] = sim(...)` form needs
`ReturnWorkspaceOutputs` `'off'` (as a model parameter or in the options
struct) and the `sim(name[, timespan[, options]])` form; otherwise it errors
with "Too many output arguments". With `ReturnWorkspaceOutputs` `'off'`, a
single output is `t`. The name/value form always returns the struct.

Block parameters are Octave expressions evaluated in the base workspace at
`set_param` and again at `sim`, so workspace variables can be changed between
runs.

### External input data

With `LoadExternalInput` `'on'`, `sim` evaluates `ExternalInput` in the base
workspace when it starts. It may be a `[t u1 u2 ...]` matrix (times in the
first column, then one column per root In1 port in port order) or a
structure with `time` and `signals(k).values` (one entry per In1 port).
Scalar and vector signals use one row per time, with an optional scalar
`dimensions` specifying the width. Matrix signals use `dimensions = [M N]`
and an M-by-N-by-T array with time last, following the
[Simulink input structure layout](https://www.mathworks.com/help/simulink/ug/load-data-to-root-level-input-ports-1.html).
For a single time point, supply one M-by-N matrix. Each From
Workspace block evaluates its `VariableName` in the same forms; all data
columns of a `[t u]` matrix form one column-vector signal. Root input tables
are numbered after the In1 ports. [Nested workspace sources](INPUTS.md#from-workspace-inside-a-subsystem)
use private execution ports, leaving the subsystem's public wiring unchanged.

By default both become root-input tables `ob_input_signal (t, u, shape, 'linear')`
([INPUTS.md](INPUTS.md)): between samples the value is interpolated
linearly, as with Simulink's Interpolate data. Before the first sample and
after the last, Simulink extrapolates linearly from the two nearest samples;
`sim` adds one knot at the start and stop times on that line, so a
single-sample table stays constant. From Workspace with
`OutputAfterFinalValue` `'Holding final value'` holds the last sample
instead. `'Setting to zero'` preserves the final sample at its timestamp
and supplies zeros afterward. With `Interpolate` set to `'off'`, select
`'Holding final value'` or `'Setting to zero'`.
The source then supplies zeros before its first sample and holds each value
until the next data point. A positive scalar `SampleTime` samples either
table on its own clock and holds the result between hits. A row vector
`[T offset]` delays the first hit by `offset`, with `0 <= offset < T`.
The source outputs zero until then. Both the period and offset contribute
to automatic fixed-step selection in discrete models. See the
[sampling example](INPUTS.md#from-workspace-sampling).
`get_model` returns the model with these tables and any required Rate Transition blocks, so `ob_run`,
`ob_codegen` and the accelerator use the same data.

Input times must be nondecreasing. [Repeated timestamps](INPUTS.md#jumps-at-repeated-timestamps)
encode jumps for both From Workspace and `ExternalInput`.
From Workspace also accepts [untimed sequences](INPUTS.md#repeating-a-sequence-without-timestamps)
with `time = []`, a discrete clock and interpolation off.
Only these sequences support `'Cyclic repetition'`.
`SampleTime` set to `'-1'` [inherits the trigger or a common downstream clock](INPUTS.md#inherited-sample-time-and-triggers)
across virtual subsystem ports.
Triggered subsystems require this setting.
`Dataset`, `timeseries` and untimed structures for root `ExternalInput` are
rejected with `ob_simulink:UnsupportedFeature`; a wrong number of data
columns or an expression that cannot be evaluated raises
`ob_simulink:InvalidParameter`. `save_system` preserves
`LoadExternalInput` and `ExternalInput`, and saved models hold no workspace
data. Checked by `test_ob_external_inputs`.

## Model configuration

| Parameter | Mapping |
| --- | --- |
| `StartTime`, `StopTime` | Simulation interval. |
| `Solver` | `ode4`/`FixedStepAuto` → RK4; `ode45`/`VariableStepAuto` → ode45; `ode15s` → ode15s. `ode23` uses Bogacki–Shampine 2(3). `ode113` runs on ode45, `ode23s`, `ode23t` and `ode23tb` on ode15s, as the nearest available solvers. Other Simulink solvers are rejected. |
| `FixedStep` | Output interval and RK4 step. `auto` is the fundamental sample time (GCD of every explicit discrete period and offset, including those inside library-built blocks) for a model without continuous states, and otherwise (stop − start)/50 bounded by `MaxStep`. A Rate Transition in a transfer mode counts its `OutPortSampleTime`, also when the deterministic slow-to-fast builder holds only its slower input rate (since 1.1.0; 1.0.0 left that output rate out). The Rate Limiter's Octave-only `OctaveSampleTime` does not count, because Simulink's Rate Limiter has no discrete rate of its own. |
| `RelTol`, `AbsTol` | Adaptive solver tolerances (`AbsTol` `auto` → 1e-6). |
| `MaxStep` | Largest internal step. `auto` (the default) leaves `ode45` and `ode15s` unbounded, except in a model where an Integrity-off Rate Transition with a continuous input feeds an Integrator, a Limited Integrator's data port or continuous Gain/Sum/Product in the root diagram or a virtual subsystem: there `sim` uses (stop − start)/50, following Simulink (since 1.1.0; see [MULTIRATE.md](MULTIRATE.md#unprotected-continuous-transfers)). `save_system` keeps `auto`, so the bound follows `StopTime`. |
| `ZeroCrossControl` | `EnableAll` turns on event localization and `DisableAll` runs without it. `UseLocalSettings` (the default) also runs without it in native mode. In the R2026b profile it locates, with a variable-step solver, the switching instants of [If and Switch Case blocks](CONDITIONAL.md#if-and-switch-case-subsystems) and the [enable, trigger and reset instants](CONDITIONAL.md#located-controls) of subsystems whose `ZeroCross` is `on`. Event location then covers the whole model, including Switch and Saturation blocks. Models without such a subsystem, or with a Transport Delay or Limited Integrator, still run without it. |
| `SaveFormat` | `Array` (default), `Structure`, `StructureWithTime` or `Dataset` for `yout` (and, with `Dataset`, `logsout`). Simulink defaults to `Dataset`; the Octave Blocks default stays `Array`, as in 0.2. |
| `ReturnWorkspaceOutputs` | `on` (default) or `off`, which enables the legacy `[t, x, y] = sim(...)` outputs. |
| `LoadExternalInput`, `ExternalInput` | `off` (default) or `on`; with `on`, `sim` evaluates `ExternalInput` (default `[t, u]`) in the base workspace and feeds the root In1 ports (see [External input data](#external-input-data)). Also `sim` name/value options. |
| `UnconnectedInputMsg` | `warning` (default), `none` or `error`: what the R2026b profile does about an [input without a line](CONDITIONAL.md#outputs-and-controls-without-a-setting), which reads zero. Native mode always rejects one. |
| `OctaveMultiportDiagnostics` | Octave Blocks extension (1.1.0): `off` (default) or `on`, case-insensitive and stored in lower case. With `on`, `sim` applies each Multiport Switch's `DiagnosticForDefault` after the run (see [Differences from Simulink](#differences-from-simulink)); with `off` the default port is routed silently, as in 1.0.0. Any other value raises `ob_simulink:InvalidParameter` ("OctaveMultiportDiagnostics must be on or off") from `set_param` and `sim`. Also a `sim` name/value option, which applies to that run only. `save_system` stores `on` (in the model field `simulink_params`) and `load_system` restores it; files without it, including every 1.0 file, load as `off`. 2.0 is planned to make `on` the default ([ROADMAP.md](ROADMAP.md#after-10)). |
| `SimulationMode` | `normal` (default) interprets the model. `accelerator` and `rapid-accelerator` run it as compiled C through `ob_accelerate` (`ob_run` option `accelerate`; see [CODEGEN.md](CODEGEN.md)); a model outside the accelerator's subset, or a missing compiler, runs interpreted instead and `SimulationMetadata.ExecutionInfo.WarningDiagnostics` says why. Values are case-insensitive and stored in lower case, as in Simulink. Also a `sim` name/value option. |

## Library blocks

`add_block` accepts exactly the Simulink R2026b library paths below, plus
`built-in/<BlockType>` for every BlockType listed except DiscreteFir. Runs
of whitespace, including the newlines inside Simulink library names, compare
as one space.
Any other path errors like Simulink ("There is no block named ..."); a few
known Simulink blocks that cannot be realized (Signal Builder,
Integrator, Second-Order Limited, ...) report that they are
not supported instead, as do Bus Creator, Bus Selector and Stop Simulation
outside the [R2026b profile](#virtual-buses). `get_param`
returns the BlockType and MaskType Simulink reports, and parameter names and
defaults are Simulink's (checked by `test_ob_simulink_api_reference`; the
Discrete FIR Filter path, added after 0.9.0, and the Discrete and Commonly
Used Delay, Memory and From Workspace defaults are checked against
`simulink-edge-cases-reference.json` by `test_ob_simulink_edge_cases`).
Parameter names are case-insensitive. The enumerated parameters of the
0.3.0 blocks (MinMax `Function`, Logical and Relational `Operator`, Pulse
Generator `PulseType`/`TimeSource`, Multiport Switch `DataPortOrder`,
`DataPortForDefault` and `DiagnosticForDefault`, Sign `ZeroCross`, Mux and
Demux `DisplayOption`, and the `Integrator, Second-Order` options) are also
case-insensitive and stored with Simulink's spelling (`'MAX'` reads back as
`'max'`, `'nxor'` as `'NXOR'`, as recorded in Simulink 26.2).

| Library paths | BlockType | Parameters (default) | Octave Blocks realization |
| --- | --- | --- | --- |
| `Sources/Constant`, `Commonly Used Blocks/Constant` | Constant | `Value` (1); `SampleTime` (`inf`, 0, −1, a period or `[period offset]`) in the R2026b profile | Constant |
| `Sources/Clock`; `Sources/Ground`, `Commonly Used Blocks/Ground` | Clock; Ground | — | Time; Constant 0 |
| `Sources/Step` | Step | `Time` (1), `InitialValue` (0), `FinalValue` (1), `SampleTime` (0; also −1, both continuous-time; a period or `[period offset]` needs the R2026b profile); `Before`/`After` are accepted aliases, as in Simulink | Step |
| `Sources/Sine Wave` | Sin | `Amplitude`, `Bias`, `Frequency` (rad/s), `Phase`; `SampleTime` (0, −1, a period or `[period offset]`) in the R2026b profile | Virtual subsystem of native blocks |
| `Sources/Ramp` | SubSystem, MaskType `Ramp` | `slope` (1), `start` (0), `InitialOutput` (0) | Virtual subsystem of native blocks |
| `Math Operations/Gain`, `Commonly Used Blocks/Gain` | Gain | `Gain` (1), `Multiplication` (`Element-wise(K.*u)`; also `Matrix(K*u)`, `Matrix(u*K)`, `Matrix(K*u) (u vector)`) | Gain for scalar K or `Matrix(K*u)`; otherwise a subsystem: Constant K into a `times` Function (K.*u), a Product (u*K), or a `vec` Function before the Gain (K*u(:)) |
| `Math Operations/Sum`, `Commonly Used Blocks/Sum` (`|++`); `Math Operations/Add`, `built-in/Sum` (`++`); `Math Operations/Subtract` (`+-`) | Sum | `Inputs` (`'+-+'`, `'|++'`, or a count) | Sum, or a virtual subsystem of Gain(−1) and Sum blocks |
| `Math Operations/Product`, `Commonly Used Blocks/Product`; `Math Operations/Divide` | Product | `Inputs` (2; `*/`), `Multiplication` (`Element-wise(.*)`) | Element-wise `times`/`rdivide` Functions; `Matrix(*)` with two inputs uses Product |
| `Math Operations/Abs`, `Sqrt`, `Math Function`, `Trigonometric Function` | Abs, Sqrt, Math, Trigonometry | `Operator` | Function block calling the Octave function of that name; an operator without one (`reciprocal`, `pow`, `hermitian`, `10^u`, `magnitude^2`) is refused (`ob_simulink:InvalidParameter`), and so is Math `square` (Simulink's u.^2 is not the signal package's square wave; a file saved before 1.1.0 with such a block still calls `square` under `ob_load_model`/`ob_run` and in the editor, so reopen it with `load_system` and set another operator). Domain results follow Octave. Sqrt of −0 and atan2 at the origin return +0 ([LIMITATIONS.md](LIMITATIONS.md#other-gaps-and-workarounds)) |
| `User-Defined Functions/MATLAB Fcn`, `Interpreted MATLAB Function`; `User-Defined Functions/Fcn` | MATLABFcn; Fcn | `MATLABFcn` (sin); `Expr` (`sin(u)`) | Function block; the expression must be `name` or `name(u)` |
| `Continuous/Integrator`, `Commonly Used Blocks/Integrator`; `Continuous/Integrator Limited` | Integrator | `InitialCondition`, `LimitOutput`, `UpperSaturationLimit`, `LowerSaturationLimit`, `ExternalReset` (`none`, `rising`, `falling`, `either`, `level`, `level hold`) | Integrator, or Limited Integrator with limits/reset port |
| `Continuous/Transport Delay` | TransportDelay | `DelayTime`, `InitialOutput` | Transport Delay |
| `Discrete/Unit Delay` | UnitDelay | `InitialCondition`, `SampleTime` (−1) | Unit Delay |
| `Discrete/Discrete-Time Integrator`, `Commonly Used Blocks/Discrete-Time Integrator` | DiscreteIntegrator | `InitialCondition`, `InitialConditionSource`, `InitialConditionSetting`, `SampleTime` (−1), `IntegratorMethod`, `LimitOutput`, `LowerSaturationLimit`, `UpperSaturationLimit`, `ExternalReset` | Integration or accumulation with forward Euler, backward Euler or trapezoidal updates, [limits](MULTIRATE.md#discrete-integrator-limits), [sampled reset](MULTIRATE.md#discrete-integrator-reset) and [initial state or output](MULTIRATE.md#initial-state-or-initial-output) |
| `Discrete/Zero-Order Hold` | ZeroOrderHold | `SampleTime` (−1) | a Rate Transition hold at that rate. In the R2026b profile −1 takes the [clock of the input](MULTIRATE.md#inherited-clocks-of-library-blocks). `sim` refuses −1 in the other profiles and 0 in all of them (`ob_simulink:InvalidParameter`) |
| `Discrete/Memory` | Memory | `InitialCondition` (0); in the R2026b profile also `InheritSampleTime` (`off`) | an inherited-rate Unit Delay (one output-schedule step); outside the R2026b profile `sim` refuses it in a model with continuous states (`ob_simulink:UnsupportedFeature`). See [Memory and solver steps](#memory-and-solver-steps) |
| `Sinks/Stop Simulation` (R2026b profile) | Stop | — | A sink that ends the run; see [Stop Simulation](#stop-simulation) |
| `Discrete/Delay`, `Commonly Used Blocks/Delay` | Delay | `DelayLength` (2 for Discrete, 1 for Commonly Used), `InitialCondition` (0), `SampleTime` (−1). R2026b adds `DelayLengthSource` and `InitialConditionSource` (Dialog) and `DelayLengthUpperLimit` (100). | In the legacy profile, a zero or non-integer length is refused (`ob_simulink:InvalidParameter`). The R2026b profile supports zero fixed length, per-stage histories, [external initial histories](MULTIRATE.md#external-delay-initialization) and [variable delay length](MULTIRATE.md#variable-delay-length). Reset remains unsupported. |
| `Signal Attributes/Rate Transition` | RateTransition | `OutPortSampleTime`, `InitialCondition`, `Integrity` (`on`), `Deterministic` (`on`), `OctaveInputSampleTime` (−1; Octave extension: −1, a numeric input rate, or `auto`) | Native hold by default. A numeric input rate, or `auto` (1.1.0; inferred from the driving block's clock, see [MULTIRATE.md](MULTIRATE.md#rate-transition)), with a positive `OutPortSampleTime` selects the `ob_rate_transition` modes |
| `Discontinuities/Saturation`, `Commonly Used Blocks/Saturation`; `Discontinuities/Dead Zone` | Saturate; DeadZone | `UpperLimit`/`LowerLimit`; `LowerValue`/`UpperValue` | Native blocks |
| `Signal Routing/Switch`, `Commonly Used Blocks/Switch` (`u2 > Threshold`); `built-in/Switch` (`u2 >= Threshold`) | Switch | `Criteria` (`u2 >= Threshold`, `u2 > Threshold`, `u2 ~= 0`), `Threshold` (0) | Native Switch for `>=`; the other criteria negate the control (`u2 > T` is `!(−u2 >= −T)`, `u2 ~= 0` is `!(−|u2| >= 0)`) and swap the data inputs of a native Switch, so they export to C |
| `Continuous/Transfer Fcn`, `State-Space`, `Zero-Pole` | TransferFcn, StateSpace, ZeroPole | Simulink coefficient and matrix parameters | `ob_transfer_function`, `ob_state_space`, `ob_zero_pole` |
| `Discrete/Discrete Transfer Fcn`, `Discrete State-Space` | DiscreteTransferFcn, DiscreteStateSpace | as above plus `SampleTime` (−1) | `ob_discrete_transfer_function`, `ob_discrete_state_space` |
| `Discrete/Discrete FIR Filter` | DiscreteFir | `CoefSource` (Dialog parameters or Input port), `Coefficients` ([0.5 0.5]), `InitialStates` (0, scalar or [delay-by-channel history](ADVANCED_EXTENSIONS.md#sampled-fir-filters-development)), `SampleTime` (−1), direct form, sample or frame processing, R2026b inference of coefficient vector length and orientation, the Octave-only `FrameSize` ([]; inferred for frames in R2026b mode) | `ob_discrete_fir` (experimental; no `built-in/DiscreteFir` form; defaults recorded in `simulink-edge-cases-reference.json`) |
| `Continuous/PID Controller`, `Discrete/Discrete PID Controller` | SubSystem, MaskType `PID 1dof` | `P`, `I`, `D`, `N`, `Form`, `TimeDomain`, `SampleTime`, `LimitOutput`, limits; in the R2026b profile also the [states, anti-windup, methods, reset and tracking](#pid-states-and-anti-windup) | `ob_pid_controller` |
| `Lookup Tables/1-D Lookup Table` | Lookup_n-D | `BreakpointsForDimension1`, `Table`, `InterpMethod` (`Linear point-slope` or `Linear Lagrange`), `ExtrapMethod` (`Linear` default, or `Clip`) | `ob_lookup_table_1d` |
| `Lookup Tables/Lookup Table` (legacy) | Lookup | `InputValues`, `Table`, `LookUpMeth` (`Interpolation-Extrapolation` or `Interpolation-Use End Values`) | `ob_lookup_table_1d` |
| `Discontinuities/Rate Limiter` | RateLimiter | `RisingSlewLimit`, `FallingSlewLimit`, `SampleTimeMode` (`inherited`/`continuous`), `InitialCondition`, and the Octave-only `OctaveSampleTime` (0.1) | Sampled `ob_rate_limiter` at `OctaveSampleTime`; the R2026b profile follows the [solver steps](#vector-and-matrix-signals-in-library-blocks) |
| `Discontinuities/Relay` | Relay | switch points, outputs, `SampleTime` (−1) | Sampled `ob_relay` |
| `Sinks/Scope`, `Commonly Used Blocks/Scope`; `Sinks/Display`; `Sinks/Terminator`, `Commonly Used Blocks/Terminator`; `Sinks/To Workspace` | Scope; Display; Terminator; ToWorkspace | `VariableName`, `SaveFormat` (To Workspace) | Scope; Scope and To Workspace are logged by `sim` |
| `Sources/In1`, `Ports & Subsystems/In1`, `Commonly Used Blocks/In1`; `Sinks/Out1`, `Ports & Subsystems/Out1`, `Commonly Used Blocks/Out1` | Inport; Outport | `Port` (automatic when omitted); Outport `OutputWhenDisabled` (`held`; also `reset`) and `InitialOutput` (`[]`, meaning 0) | Inport, Outport; inside a conditional subsystem the Outport parameters set its `execution.outputs` (per port) and `initial_outputs` |
| `Sources/From Workspace` | FromWorkspace | `VariableName` (`simin`), `SampleTime` (-1, 0, positive scalar or `[T offset]`), `Interpolate` (`on` or `off`), `OutputAfterFinalValue` (`Extrapolation`, `Holding final value`, `Setting to zero` or `Cyclic repetition`) | Root, virtual, enabled, triggered and resettable diagrams. Extrapolation requires interpolation. Cyclic repetition requires untimed data. |
| `Ports & Subsystems/Subsystem`, `Commonly Used Blocks/Subsystem`, `Enabled Subsystem`, `Triggered Subsystem`, `Enabled and Triggered Subsystem`, `Resettable Subsystem` | SubSystem | — | Editable subsystem with In1 → Out1 and its control block; `built-in/SubSystem` starts empty, like Simulink |
| `Ports & Subsystems/If`, `Ports & Subsystems/Switch Case` (R2026b profile) | If, SwitchCase | If: `NumInputs` (1), `IfExpression` (`u1 > 0`), `ElseIfExpressions` (empty, comma separated), `ShowElse` (`on`); Switch Case: `CaseConditions` (`{1}`), `ShowDefaultCase` (`on`); both `ZeroCross` (`on`), `SampleTime` (−1) | One activation output per action subsystem; see [If and Switch Case subsystems](CONDITIONAL.md#if-and-switch-case-subsystems) |
| `Ports & Subsystems/If Action Subsystem`, `Ports & Subsystems/Switch Case Action Subsystem` and their `/Action Port` (R2026b profile) | SubSystem, ActionPort | `InitializeStates` (`held`; also `reset`), `PropagateVarSize` (stored only) | Runs while its If or Switch Case output is active. Wire the activation to `Name/Ifaction`; `built-in/ActionPort` turns an ordinary subsystem into an action subsystem |
| `Ports & Subsystems/Atomic Subsystem` (R2026b profile) | SubSystem | `TreatAsAtomicUnit` (`on`), `SystemSampleTime` (−1) | Both parameters also exist on other subsystems, with `TreatAsAtomicUnit` `off`; see [Atomic subsystems](CONDITIONAL.md#atomic-subsystems) |
| `Ports & Subsystems/For Each Subsystem` (R2026b profile) | SubSystem, ForEach | On its `For Each` block: `InputPartition`, `InputPartitionDimension`, `InputPartitionWidth`, `InputPartitionOffset`, `OutputConcatenationDimension` (cell arrays, one entry per port), `SpecifiedNumIters` (−1), `ShowIterationIndex` (`off`) | Runs its body once per input partition; see [For Each subsystems](CONDITIONAL.md#for-each-subsystems) |
| `Ports & Subsystems/For Iterator Subsystem` (R2026b profile) | SubSystem, ForIterator | On its `For Iterator` block: `IterationLimit` (5), `IterationSource` (`internal`; also `external`), `ResetStates` (`held`; also `reset`), `ShowIterationPort` (`on`), `IndexMode` (`One-based`; also `Zero-based`), `IterationVariableDataType` (`int32`), `ExternalIncrement` (`off` only) | Runs its body several times at each hit; see [For and While Iterator subsystems](CONDITIONAL.md#for-and-while-iterator-subsystems) |
| `Ports & Subsystems/While Iterator Subsystem` (R2026b profile) | SubSystem, WhileIterator | On its `While Iterator` block: `MaxIters` (5), `WhileBlockType` (`while`; also `do-while`), `ResetStates` (`held`; also `reset`), `ShowIterationPort` (`off`), `OutputDataType` (`int32`) | Repeats its body while the condition is not zero; see [For and While Iterator subsystems](CONDITIONAL.md#for-and-while-iterator-subsystems) |
| `Ports & Subsystems/Function-Call Generator` (R2026b profile) | FunctionCallGenerator | `SampleTime` (1; also −1 or `[T offset]`), `NumberOfIterations` (1), `DisallowWideOutput` (stored only), `ShowEnablePort` (`off` only) | Calls function-call subsystems at its clock; see [Function-call subsystems](CONDITIONAL.md#function-call-subsystems) |
| `Ports & Subsystems/Function-Call Split` (R2026b profile) | FunctionCallSplit | `NumOutputPorts` (2), `IconShape` (stored only), `OutputPortLayout` (`default` only) | Calls its outputs in port order |
| `Ports & Subsystems/Function-Call Subsystem` (R2026b profile) | SubSystem | Trigger port: `TriggerType` (`function-call`), `StatesWhenEnabling` (`held`; also `reset`), `SampleTimeType` (`triggered` only) | Wire the call to `Name/Trigger` |
| `Signal Routing/Merge` (R2026b profile) | Merge | `Inputs` (2), `InitialOutput` (`[]`, meaning 0), `AllowUnequalInputPortWidths` (`off` only) | Joins action, enabled or triggered subsystems; see [If and Switch Case subsystems](CONDITIONAL.md#if-and-switch-case-subsystems) |
| `Ports & Subsystems/Enable`, `Ports & Subsystems/Trigger`, `Ports & Subsystems/Resettable Subsystem/Reset` | EnablePort, TriggerPort, ResetPort | `StatesWhenEnabling` (`held`; also `reset`), `TriggerType`, `InitialTriggerSignalState` (`compatibility (no trigger on first evaluation)`; also `zero`, `positive`, `negative`), `ResetTriggerType`; all three `ZeroCross` (`on`) | Set the parent subsystem's execution mode; `StatesWhenEnabling` sets its `states`, `InitialTriggerSignalState` its `initial_control` (`'compatibility'`, 0, 1, −1) |
| `Discontinuities/Backlash` | Backlash | `BacklashWidth` (1), `InitialOutput` (0), `SampleTime` (−1; also T or [T offset]) | `ob_backlash` |
| `Discontinuities/Quantizer` | Quantizer | `QuantizationInterval` (0.5), `SampleTime` (−1; also T or [T offset]) | `ob_quantizer` |
| `Math Operations/MinMax` | MinMax | `Function` (`min`; also `max`), `Inputs` (1), `SampleTime` (−1) | `ob_minmax` compares ports elementwise for multiple inputs and reduces all elements for one input |
| `Discontinuities/Saturation Dynamic`; `Discontinuities/Dead Zone Dynamic` | SubSystem, MaskType `Saturation Dynamic`; `Dead Zone Dynamic` | — (ports `up`, `u`, `lo`) | `ob_saturation_dynamic`; `ob_dead_zone_dynamic` |
| `Math Operations/Sign` | Signum | `ZeroCross` (`on`), `SampleTime` (−1) | `ob_sign` (Switches with zero-crossing guards); `ZeroCross` `off` gives a guard-free Function `sign` |
| `Discontinuities/Coulomb & Viscous Friction` | SubSystem, MaskType `Coulombic and Viscous Friction` | `offset` (`[1 3 2 0]`), `gain` (1) | `ob_coulomb_viscous_friction` |
| `Logic and Bit Operations/Relational Operator`, `Commonly Used Blocks/Relational Operator` | RelationalOperator | `Operator` (`<=`; also `==`, `~=`, `<`, `>=`, `>`), `SampleTime` (−1) | `ob_relational_operator` (double 0/1 output) |
| `Logic and Bit Operations/Logical Operator`, `Commonly Used Blocks/Logical Operator` | Logic | `Operator` (`AND`; also `OR`, `NAND`, `NOR`, `XOR`, `NXOR`, `NOT`), `Inputs` (2; ignored for `NOT`, which has one port as in Simulink), `SampleTime` (−1) | `ob_logical_operator` (double 0/1 output) |
| `Signal Routing/Multiport Switch` | MultiPortSwitch | `Inputs` (3), `DataPortOrder` (`One-based contiguous`; also `Zero-based contiguous` or `Specify indices`), `DataPortIndices` (`{1,2,3}`; used with `Specify indices`, one group per data port), `DataPortForDefault` (`Last data port`; also `Additional data port`), `DiagnosticForDefault` (`Error`; also `Warning` or `None`; applied only when the model's `OctaveMultiportDiagnostics` is `on`), `SampleTime` (−1) | `ob_multiport_switch` (control truncated toward zero, as Simulink does); with `Specify indices` the number of data ports is the number of groups in `DataPortIndices` |
| `Sources/Pulse Generator` | DiscretePulseGenerator | `PulseType` (`Time based`; also `Sample based`), `TimeSource` (`Use simulation time` only), `Amplitude` (1), `Period` (10), `PulseWidth` (5, percent; samples when sample based), `PhaseDelay` (0), `SampleTime` (1, used when sample based) | `ob_pulse_generator`; a sample-based pulse is the time-based pulse with edges at `Period*SampleTime`, `PulseWidth*SampleTime` and `PhaseDelay*SampleTime`, sampled and held at `[SampleTime 0]` by a native Rate Transition, so it has Simulink's discrete rate for `FixedStep` `auto` and for inherited blocks downstream (in the R2026b profile it counts its samples, and `SampleTime` can be −1); `PulseWidth` is 1 to `Period` samples (`Period` holds `Amplitude`), as in Simulink |
| `Sources/Chirp Signal` | SubSystem, MaskType `chirp` | `f1` (0.1), `T` (100), `f2` (1) | `ob_chirp` |
| `Signal Routing/Mux`, `Commonly Used Blocks/Mux`, `Signal Routing/Demux`, `Commonly Used Blocks/Demux` | Mux, Demux | `Inputs` (2) / `Outputs` (2) as a count or vector of widths. `DisplayOption` (`bar`, cosmetic) | Native mode uses declared column widths and a count means scalar signals. The R2026b profile resolves counts and inherited widths from connected vectors. Incompatible declarations raise `ob_simulink:MuxWidth` or `ob_simulink:DemuxWidth`. |
| `Continuous/Integrator, Second-Order` | SecondOrderIntegrator | `ICX` (0.0), `ICDXDT` (0.0); `ICSourceX`/`ICSourceDXDT` (`internal`), `LimitX`/`LimitDXDT` (`off`), `WrapX` (`off`), `ExternalReset` (`none`) and `ShowOutput` (`both`) only at these values | `ob_second_order_integrator` (outputs x and dx/dt) |

All library paths start with `simulink/`. Simulink has no
`simulink/Ports & Subsystems/Reset` block: the Reset block comes from inside
the Resettable Subsystem or as `built-in/ResetPort`. `built-in/<BlockType>`
blocks use Simulink's BlockType defaults, which can differ from the library
block's (for example `built-in/UnitDelay` has `SampleTime` 1, `built-in/Step`
has −1, `built-in/TransferFcn` has Denominator `[1 2 1]`, `built-in/ToWorkspace`
writes `simulink_output` as an Array, `built-in/RelationalOperator` uses
`>=`, `built-in/Mux` and `built-in/Demux` have 4 ports, and
`built-in/DiscretePulseGenerator` is a sample-based pulse with `Period` 2
and `PulseWidth` 1). All are recorded by
`reference_ob_simulink_api.m` and checked by `test_ob_simulink_api_reference`.
The exception is `built-in/Lookup_n-D`: Simulink's BlockType default is a
multi-dimensional table with three inputs, and only the 1-D configuration is
supported, so it uses the 1-D Lookup Table defaults. Ramp and the
PID Controllers are masked subsystems in Simulink, so `built-in/Ramp` does
not exist.

Library-built linear, controller and structural subsystems behave like
masked blocks: their contents are generated from the parameters and cannot
be edited by path.

The Trigger block's `InitialTriggerSignalState` behaves as in Simulink. Its
default is `compatibility (no trigger on first evaluation)`, so a library
Triggered Subsystem never executes at its first evaluation. Values are
case-insensitive, and plain `compatibility` is accepted. These rules were
recorded by `reference_ob_conditional_probes.m` and are checked by
`test_ob_simulink_api_reference`. The value sets the subsystem's
`initial_control`: `'compatibility'`, 0, 1 or −1 (see
[CONDITIONAL.md](CONDITIONAL.md#initial-trigger-control)). Simulink 26.2
traces confirm all four values for sampled triggers and for continuous
triggers under ode45. Deleting the Trigger block clears a `'compatibility'`
setting.

Inside a conditional subsystem, each Outport's `OutputWhenDisabled` and
`InitialOutput` and the Enable block's `StatesWhenEnabling` behave as in
Simulink (see [CONDITIONAL.md](CONDITIONAL.md#states-and-outputs)). The
policies are per Outport; `held`/`reset` are case-insensitive and stored in
lower case; any other value is an "Invalid setting" error. `InitialOutput`
is evaluated when the model is simulated or saved, as Simulink evaluates it
when compiling, so it may name a variable defined later; `[]` (the default)
means 0, and a scalar widens to a vector or matrix port: `sim` expands it
by static shape propagation before the run (`ob_expand_initial_outputs`),
so the port has its full width from the start, even when its subsystem
first runs later. A Triggered or
Resettable Subsystem accepts `OutputWhenDisabled` but keeps its outputs held,
as Simulink does. Native Outports (not added with `add_block`) report the
values their subsystem's execution holds. These rules are recorded by
`reference_ob_conditional_outputs.m` (`simulink-conditional-outputs-reference.json`)
and checked by `test_ob_simulink_api_reference`.

Models saved by earlier versions keep loading with unchanged behaviour:
their Step `Before`/`After`, Ramp `Slope`/`Start` and Rate Limiter
`SampleTime` parameters are renamed, and their Gains keep `Matrix(K*u)`.
Multiport Switches saved by 1.0.0 gain `DataPortIndices` `{1,2,3}`, the
library default, after `Inputs`, so `get_param`, `set_param` and
`DataPortOrder` `Specify indices` work on them.

### Signal conversion, shape and selection

In the R2026b profile these blocks find their sizes from the signals that
reach them:

| Library path | BlockType | Parameters |
| --- | --- | --- |
| `Signal Attributes/Data Type Conversion`, `Commonly Used Blocks/Data Type Conversion` | DataTypeConversion | `OutDataTypeStr` (inherited, which gives `double`; also `double`, `boolean`, `int8`, `uint8`, `int16`, `uint16`, `int32`, `uint32`), `RndMeth` (`Floor`; also `Ceiling`, `Convergent`, `Nearest`, `Round`, `Simplest`, `Zero`), `SaturateOnIntegerOverflow` (`off`, which wraps) |
| `Signal Attributes/Signal Specification` | SignalSpecification | `Dimensions` (−1; also a length or `[rows columns]`), `SampleTime` (−1; also T or [T offset]) |
| `Signal Attributes/Signal Conversion` | SignalConversion | `ConversionOutput` (`Signal copy`; also `Virtual bus`, which requires a [bus](#virtual-buses) at the input) |
| `Signal Attributes/Bus to Vector` | BusToVector | none; a vector or scalar that is not a bus passes through |
| `Signal Attributes/Width` | Width | none that change the result |
| `Math Operations/Reshape` | Reshape | `OutputDimensionality` (`1-D array`; also `Column vector (2-D)`, `Row vector (2-D)`, `Customize`, `Derive from reference input port`), `OutputDimensions` (`[1,1]`) |
| `Math Operations/Permute Dimensions` | PermuteDimensions | `Order` (`[2,1]`) |
| `Math Operations/Squeeze` | Squeeze | none |
| `Math Operations/Vector Concatenate` (also under Signal Routing and Commonly Used Blocks) | Concatenate | `NumInputs` (2), `Mode` (`Vector`; also `Multidimensional array`), `ConcatenateDimension` (1; also 2) |
| `Math Operations/Matrix Concatenate` | Concatenate | The same, with `Mode` `Multidimensional array` and `ConcatenateDimension` 2 |
| `Signal Routing/Selector` | Selector | `NumberOfDimensions` (1; also 2), `IndexMode` (`One-based`; also `Zero-based`), `IndexOptions`, `Indices`, `OutputSizes`, `InputPortWidth` (−1, any width) |

The Selector parameters `IndexOptions`, `Indices` and `OutputSizes` have
one entry per dimension, separated by commas. An index option is `Select
all`, `Index vector (dialog)`, `Index vector (port)`, `Starting index
(dialog)` or `Starting index (port)`. `IndexOptionArray`, `IndexParamArray`
and `OutputSizeArray` set the same entries as cell arrays; `get_param` returns
them as text. Each port option adds an input. An index that arrives there
loses its fractional part, and one outside the range stops `sim` with
`ob_simulink:IndexOutOfRange`. Exported C does not make this check and
selects the nearest element. The defaults of `Indices` (1) and
`InputPortWidth` (−1) are those of the native profile, not Simulink's
`[1 3]` and 3.

```octave
add_block ('simulink/Signal Routing/Selector', 'loop/Pick', ...
           'NumberOfDimensions', '2', 'OutputSizes', '1,2', ...
           'IndexOptions', 'Index vector (dialog),Starting index (port)', ...
           'Indices', '[3 1],1');
```

Simulink distinguishes a vector with one dimension from a row or column
with two. Matrix Concatenate treats the first kind as a column, and a
two-dimensional Selector treats it as a row unless its indices need a
column. The profile follows this distinction from its source: a Constant
gives one dimension unless `VectorParams1D` is `off`, and a part of a
matrix has two. `yout` still stores each kind with one row per sample.

Signals are double here, also after a conversion to an integer type.
Simulink would compute with such a signal in its integer type, so
`sim` rejects a model in which one reaches an arithmetic block, with
`ob_simulink:UnsupportedFeature`; convert it back to `double` first.
Routing blocks, delays, displays, index ports and block conditions accept it.
The types `single`, `int64` and `fixdt`, a sample time of the Data Type
Conversion and Selector blocks, indices that change the output size and
results with more than two dimensions are not supported.
The [checks](../tests/audit/test_ob_signal_blocks.m) run in both products.

### Virtual buses

In the R2026b profile, a Bus Creator gathers signals under names and a Bus
Selector takes them out by name:

| Library path | BlockType | Parameters |
| --- | --- | --- |
| `Signal Routing/Bus Creator`, `Commonly Used Blocks/Bus Creator` | BusCreator | `Inputs` (2; also a list of names), `DisplayOption` (`bar`, cosmetic), `NonVirtualBus` (`off` only), `OutDataTypeStr` (`Inherit: auto` only), `InheritFromInputs` (`on`, stored without effect) |
| `Signal Routing/Bus Selector`, `Commonly Used Blocks/Bus Selector` | BusSelector | `OutputSignals` (`signal1,signal2`), `OutputAsBus` (`off`) |

```octave
ob_simulink_setup ();
ob_simulink ('compatibility', 'R2026b');
new_system ('car');
add_block ('simulink/Sources/Sine Wave', 'car/Speed');
add_block ('simulink/Sources/Constant', 'car/Wheels', 'Value', '[1 2 3 4]');
add_block ('simulink/Signal Routing/Bus Creator', 'car/Bus');
line = add_line ('car', 'Speed/1', 'Bus/1');
set_param (line, 'Name', 'speed');
ports = get_param ('car/Wheels', 'PortHandles');
set_param (ports.Outport(1), 'Name', 'wheels');
add_line ('car', 'Wheels/1', 'Bus/2');
add_block ('simulink/Signal Routing/Bus Selector', 'car/Pick', ...
           'OutputSignals', 'wheels');
add_line ('car', 'Bus/1', 'Pick/1');
```

**Names.** An element has the name of the line at its input, or `signal1`,
`signal2` and so on by position. An unnamed line passes on the name that
reaches it through a subsystem port, a Goto and From pair, a Signal
Specification or a Bus Selector. A dot in a name becomes `:` and a comma
`;`, because both separate names in `OutputSignals`. When two inputs of a
Bus Creator have the same name, all its elements get a suffix, such as
`speed (signal 1)`. Simulink also warns about these two changes; Octave
Blocks does not. `get_param` returns the line names at a block as
`InputSignalNames` and `OutputSignalNames`. A list of names in `Inputs`
requires exactly these names, in this order.

Names belong to output ports and stay when a line is deleted. Deleting the
source block removes the name; Simulink keeps it on the open line. `PortHandles`
and `LineHandles` have the fields that Simulink has, and the handles accept
`Name`, `Type`, `Parent`, `PortType` and `PortNumber`. Simulink returns a
handle from `add_line`; Octave Blocks returns text that `get_param` and
`set_param` accept in the same way.

**Selection.** `OutputSignals` is a list separated by commas. Write
`inner.speed` for an element of a nested bus. The same element can appear
more than once, and selecting a nested bus gives a bus. With `OutputAsBus`
`on`, the selected elements leave as one bus; a single one leaves as it is.

**Where a bus can go.** Bus Creator, Bus Selector, Signal Conversion, Goto
and Terminator blocks accept a bus, and so do the data ports of virtual,
atomic, enabled, triggered, resettable, action, function-call, For Iterator
and While Iterator subsystems. Other blocks do one of two things, as in
Simulink with the default settings of a new model:

- These blocks pass a bus on and work on each element by itself, at its own
  sample time: Unit Delay, Memory, Delay, Zero-Order Hold, Rate Transition,
  Signal Specification, Switch, Manual Switch, Multiport Switch and Merge. A
  Bus Selector after them finds the same names. A scalar initial condition
  applies to every element. The blocks with more than one data input do this
  only when each of those inputs is a bus with the same names.
- Most other blocks read the bus as a vector, without a message: its elements
  in order, with those of a nested bus in its place. The block then runs at
  the rate of the fastest element, as it does after a Mux. This includes the
  blocks above when they have an initial condition that is not a scalar, or
  data inputs that are not such buses. A bus with a matrix, or with both a row
  and a column, does not fit in a vector and raises `ob_simulink:BusInput`. A
  bus with one signal passes as it is. The Bus to Vector block makes the
  conversion visible in the diagram.

These blocks refuse a bus with more than one signal
(`ob_simulink:BusInput`): State-Space, Transfer Fcn, Zero-Pole and their
discrete forms, Tapped Delay, PWM and Coulomb & Viscous Friction; the control
inputs of the switches and of Index Vector; and Dead Zone Dynamic and
Saturation Dynamic when more than one input is a bus.

**Logged buses.** A root Out1 block stores a bus as a vector with
`SaveFormat` `Array`, `Structure` or `StructureWithTime`. In a `Dataset`, the
`Values` of its element is a structure with a field for each element of the
bus, nested like the bus. Each field holds the timeseries of that element,
with a sample at each of its own sample hits. To Workspace does the same with
`SaveFormat` `Timeseries` and stores a vector in the other formats. Characters
that a field name cannot have become `_`. Scope always stores a vector.

`sim` replaces each bus line by one line for each signal before it runs the
model. Elements therefore keep their widths and sample times, a loop through
one element does not involve the others, and `get_model`, the accelerator and
exported C see ordinary signals. Saved diagrams have only the blocks that you
added. `CompiledPortWidths` gives the total width of a bus, and
`CompiledPortDimensions` gives −2, the number of signals and the dimensions
of each, as in Simulink. Blocks that read the bus as a vector report a
vector.

**Not supported:**

- Bus objects, nonvirtual buses and arrays of buses.
- A structure as the initial condition of a block that passes a bus on, and
  `Dimensions` other than −1 in a Signal Specification with a bus. Simulink
  accepts a structure with the names of the elements, and the total width.
- A Merge block for buses with different names, which Simulink merges as
  vectors (`ob_simulink:ActionConnection`).
- A bus at a control port of a subsystem, and into If, Switch Case, Hit
  Crossing, Combinatorial Logic, Unit Delay Enabled and Unit Delay Resettable
  blocks.
- A bus with a matrix into To Workspace, which Simulink stores when
  `SaveFormat` is `Timeseries`.
- Data types. Simulink refuses to make a vector of elements with different
  data types; Octave Blocks makes a `double` vector.
- Logging a bus line itself, and the model parameters that change these
  rules (`StrictBusMsg`, `NonBusSignalsTreatedAsBus`).
- A bus that enters or leaves a For Each subsystem, which Simulink also
  rejects.
- Simulink's repair of a wrong path: when `OutputSignals` names an element
  under the wrong nested bus, Simulink can select the one with the same last
  name and warn. Octave Blocks raises `ob_simulink:BusElementNotFound`.
- In Bus and In Bus Element blocks, and Bus Assignment.

`CompiledSampleTime` of a block with a bus lists the sample times of the
signals at its ports. Simulink omits some of them, for example constants in
some nested buses. Two details of `CompiledPortDimensions` differ: Mux and To
Workspace report a vector at their inputs, where Simulink reports the bus, and
a block whose bus is read as a vector by another block still reports the bus
at its output, where Simulink reports the vector.

The [checks](../tests/audit/test_ob_buses.m) run in both products.

### Vector and matrix signals in library blocks

In the R2026b profile, the library blocks above work on each element of a
vector or matrix input. Blocks that combine elements, such as Dot Product,
Sum of Elements and a Sum, Product or MinMax with one input, give a scalar.

- A parameter can have one value per element. It also widens a scalar input.
  A row parameter fits a one-dimensional vector or a row, and a column
  parameter a one-dimensional vector or a column. Other sizes raise
  `ob_simulink:InvalidParameter`.
- This covers the limits of Saturation, Dead Zone and the integrators, the
  `Threshold` of a Switch, the parameters of Relay, Backlash, Rate Limiter,
  Wrap To Zero, Interval Test, Quantizer, Shift Arithmetic, Sine Wave
  Function and Transport Delay, the initial conditions, poles and zeros of
  the discrete blocks, and the parameters of the sources. A Step with
  vector parameters cannot inherit its sample time: `SampleTime` must be 0
  or a period.
- Gains of a PID Controller, `gainval` of a Discrete Derivative and the pole
  and zero of a Transfer Fcn Lead or Lag must be scalars.
- Transfer Fcn, State-Space and Zero-Pole take an input with one element per
  input channel. A numerator with several rows gives one output element per
  row.
- A Product or Gain that multiplies matrices reads a one-dimensional vector
  as a column. It does not accept a scalar in place of a matrix.

Some blocks follow other rules than in native mode:

- A Derivative divides the change since the last step of the solver by the
  time of that change. `CoefficientInTFapproximation` is `inf`. A finite
  value does not change this with a fixed-step solver. With a variable-step
  solver and continuous states it selects the native filter; `inf` is then
  refused.
- A Rate Limiter starts at its input and then moves at every step. With a
  discrete input it moves at the samples of that input, and with a constant
  one at the [clock of a state with a constant
  input](MULTIRATE.md#inherited-clocks-of-filters-and-other-states).
  `OctaveSampleTime` is −1 by default; a period selects the sampled limiter
  of native mode.
- A Backlash moves from its output at the last step, also in the minor
  stages of a fixed-step solver.
- When x of an Integrator, Second-Order Limited reaches a limit, dx/dt goes
  to zero, and it stays there while the input points beyond the limit. A
  variable-step solver cannot do this: `sim` then raises
  `ob_simulink:UnsupportedFeature` when x reaches a limit.
- A reset input of a MinMax Running Resettable that is not zero gives the
  initial value, without the input of that step.
- `ICPrevScaledInput` of a Discrete Derivative is the scaled input.
  `InitialStates` of a Discrete Filter belong to its direct form II delays.
- Shift Arithmetic shifts by `BitShiftNumber` bits. A positive number shifts
  to the right with `Bidirectional`, and `BinPtShiftNumber` moves the binary
  point.
- Index Vector counts from zero. With one data port, it and the Multiport
  Switch select an element of that port. An index outside the range raises
  `ob_simulink:IndexOutOfRange` after the run. Exported C does not make this
  check.
- Prelookup and Interpolation Using Prelookup extrapolate by default, and
  the 2-D Lookup Table does too. The interpolation block takes tables with
  one or two dimensions.
- Math Function `rem`, `mod` and `hypot` and Trigonometric Function `atan2`
  have two inputs. `rem` and `mod` are not available in exported C.
- In the expression of a Fcn block, `u` alone is the first element of the
  input.

Defaults follow Simulink where the native library block has others: Wrap To
Zero `Threshold`, Interval Test `lowlimit`, Shift Arithmetic, Prelookup,
Interpolation Using Prelookup, Index Vector, Repeating Sequence Interpolated
and Integrator, Second-Order Limited.

Differences that remain:

- `coefs` of a Polynomial is `[1 0]` by default, which passes the input
  through. Simulink starts from another polynomial, so set `coefs`.
- `yout` stores a row or column with one row per sample. Simulink logs a
  two-dimensional row or column as a 1-by-n-by-samples array.
- `CompiledSampleTime` of a block behind a block that runs at the steps of a
  variable-step solver, or behind a Relay, is `[0 0]`; Simulink gives the
  rate of the steps. Relational Operator, Sign, Compare To Constant and
  Compare To Zero also report `[0 0]` there instead of `[0 1]`.
- `CompiledPortDimensions` gives `[1 1]` for the scalar that a block makes of
  a matrix, where Simulink gives `[2 1 1]`. It is not available for `rem`,
  `mod` and `transpose`.
- A continuous Integrator with a vector reset signal is refused, and so is one
  that reads a vector initial condition from an input port.
- `CompiledSampleTime` of a time-based Pulse Generator lists `[0 0]` and `[Inf 0]`, and
  that of a Width block its input rate. It is not available for a Rate
  Transition with the default settings and a continuous input.

The [checks](../tests/audit/test_ob_vector_blocks.m) run in both products.

### Stop Simulation

In the R2026b profile, a Stop Simulation block ends the run after the first
step at which any element of its input is not zero. The sign and the size do
not matter, and NaN counts as not zero:

```octave
ob_simulink ('compatibility', 'R2026b');
new_system ('fall');
add_block ('simulink/Sources/Constant', 'fall/Speed', 'Value', '-2');
add_block ('simulink/Continuous/Integrator', 'fall/Height', 'InitialCondition', '1');
add_block ('simulink/Logic and Bit Operations/Compare To Constant', 'fall/Ground', ...
           'relop', '<=', 'const', '0');
add_block ('simulink/Sinks/Stop Simulation', 'fall/Stop');
add_line ('fall', 'Speed/1', 'Height/1');
add_line ('fall', 'Height/1', 'Ground/1');
add_line ('fall', 'Ground/1', 'Stop/1');
out = sim ('fall', 'StopTime', '10');
out.tout(end)                                                 % 0.5
out.SimulationMetadata.ExecutionInfo.StopEventDescription     % Stop requested by fall/Stop
```

**The last row.** `tout`, `yout` and the logged signals end at the time of
the stop, with the values of that step. A fixed-step solver stops at one of
its steps. A variable-step solver first locates the instant at which the
condition changes, as the [next section](#memory-and-solver-steps) describes.
If `OutputTimes` asks for specified times only, the time of the stop is not
added to them.

**Where it can be.** In the top diagram and in virtual, atomic, enabled,
triggered, function-call, resettable and action subsystems. Inside a
conditional subsystem it acts only while the subsystem runs. Several blocks
can be used, and the first one that gets a nonzero input ends the run. The
bodies of For Each and iterator subsystems refuse it
(`ob_simulink:UnsupportedFeature`).

**Other ways to run the model.** `ob_run` ends at the stop and returns
`stop_path` and `stop_time`, and `ob_runtime_step` does not go past it. The
accelerated modes interpret the model and say so in
`ExecutionInfo.WarningDiagnostics`. `ob_codegen` (`ob_codegen:Unsupported`),
`ob_run_logged` (`ob_native:Unsupported`) and `ob_accelerate`
(`octave_blocks:accelerate_unsupported`) refuse it.

### Memory and solver steps

In the R2026b profile, a Memory block outputs its input of the previous
solver step, in models with and without continuous states. With
`InheritSampleTime` `on` and a sampled input, it runs at the sample hits of
that input instead. In triggered, function-call, iterator and periodic atomic
subsystems, `InheritSampleTime` must be `on`.

With a fixed-step solver the steps are those of Simulink. With a
variable-step solver the result depends on the steps that the solver takes.
Models with a Memory or Stop Simulation block therefore follow these rules,
which were measured in Simulink:

- No step is longer than `MaxStep`, which is a fiftieth of the run time when
  it is `auto`. A model with sampled blocks only steps from hit to hit
  unless `MaxStep` is set.
- Every sample hit and every requested output time ends a step.
- A step ends just before and at the instant at which a comparison, sign,
  absolute value, limit, dead zone, switch, relay, minimum or maximum, If or
  Switch Case condition, step or ramp changes, or at which a subsystem or
  integrator is enabled, triggered or reset. Setting `ZeroCross` of the block
  to `off`, or `ZeroCrossControl` to `DisableAll`, turns this off.

Where `MaxStep` limits the steps, they agree with Simulink. Where the error
control limits them, as with a large `MaxStep` or a fast state, they can
differ, and so can the values of a Memory block. A time located on a curved
signal can differ within the tolerance of the solver. Use a fixed-step solver
or a Unit Delay with a sample time when the delay itself matters. `ob_run`
does not follow these rules: for a model from `get_model`, it takes the
output times as the steps.

The Stop Simulation [checks](../tests/audit/test_ob_stop_simulation.m) and the
Memory [checks](../tests/audit/test_ob_memory_steps.m) run in both products.

### PID states and anti-windup

In the R2026b profile the PID Controller, Discrete PID Controller and PID
Controller (2DOF) blocks have these parameters:

| Parameter | Values |
| --- | --- |
| `Controller` | `PID` (default), `PI`, `PD`, and for one input also `P` and `I`. A term that is left out has no state. |
| `InitialConditionForIntegrator`, `InitialConditionForFilter` | Finite scalar or vector, default `0`. A vector gives one controller state per element. With `LimitOutput` on, a state that `Controller` uses must start within the limits. |
| `AntiWindupMode` | `none` (default), `back-calculation` or `clamping`. Used only with `LimitOutput` on. |
| `Kb` | Back-calculation gain, default `1`, a finite scalar |
| `IntegratorMethod`, `FilterMethod` | `Forward Euler` (default), `Backward Euler` or `Trapezoidal`, for a discrete controller |
| `UseFilter` | `on` (default), or `off` for the unfiltered difference of the input in a discrete controller. `N` is then not used. |
| `DifferentiatorICPrevScaledInput` | With `UseFilter` off: the value of `D` times the input, divided by the sample period, before the first hit. Finite scalar or vector, default `0`. |
| `ExternalReset` | `none` (default), `rising`, `falling`, `either` or `level`. Adds an input port after the data ports. The signal returns the states to their initial values and must be a scalar. |
| `TrackingMode`, `Kt` | `on` adds a last input port, TR. The integrator then also receives `Kt` times the difference between TR and the limited output. `Kt` is a finite scalar, default `1`. |

As in Simulink, a continuous controller ignores the two methods and
`UseFilter`, and a term that `Controller` leaves out ignores its settings:
`P` has no reset port, and only controllers with an integrator have the
tracking port.

A state whose gain is zero keeps its initial value and still adds to the
output. The ideal form multiplies both states, the back-calculation signal and
the tracking signal by `P`. Clamping sets the integrator input to zero while
the output is beyond a limit and that input pushes it further out. (With
`Controller` `I` in the ideal form the direction is reversed: the integrator
stops while its input leads back to the limits. This is what Simulink does.)
A discrete controller tests this at each sample hit. A continuous one under a
fixed-step solver uses the test of the previous step, as Simulink does. In
discrete time `SampleTime` must be a scalar, because these blocks take no
offset.

With backward Euler and trapezoidal integration, and with these filter methods
or without the filter, the output depends on the input at the same hit. A loop
that has no other state is then an algebraic loop. Simulink tries to solve it;
Octave Blocks refuses it with `ob_execution_order:AlgebraicLoop`. Anti-windup
and tracking do not add one: with these integrator methods they use the
integrator state from before the hit, as Simulink does.

A change of a reset signal from negative to zero or from zero to positive is
rising, and the reverse is falling. Two hits in a row count as one such change.
The integrator and the forward Euler filter of a discrete controller only tell
positive values from the others. `level` resets while the signal is not zero
and at the first hit after that.

```octave
add_block ('simulink/Continuous/PID Controller', 'loop/Limited', ...
           'P', '2', 'I', '3', 'InitialConditionForIntegrator', '0.5', ...
           'LimitOutput', 'on', 'UpperSaturationLimit', '3', ...
           'LowerSaturationLimit', '-3', 'AntiWindupMode', 'clamping');
add_block ('simulink/Discrete/Discrete PID Controller', 'loop/Sampled', ...
           'P', '2', 'I', '3', 'D', '0.1', 'SampleTime', '0.01', ...
           'IntegratorMethod', 'Trapezoidal', 'FilterMethod', 'Backward Euler', ...
           'ExternalReset', 'rising');
```

A discrete controller with `SampleTime` −1 takes the common sample time of its
inputs. When a faster reset or tracking signal determines it, Simulink refuses
most controllers with a derivative or runs their parts at different rates.
Such models are refused here, except for a faster reset signal with a forward Euler
filter. They need an explicit `SampleTime`. So do models in which no input has
the common sample time. In a function-call subsystem only the settings that need
no sample period work: one input, forward Euler methods, the filter on, and no
reset or tracking.

These parts are not supported: a vector reset signal or `Kt`, `N` of zero or
below, external initial conditions, external gains, saturation limits or
derivative inputs, limits on the integrator alone, external anti-windup, and
`UseKiTs`. A continuous controller with a reset signal cannot be in a
conditional subsystem. All of these are refused.

Under a variable-step solver, Octave Blocks tests the clamping condition
continuously.
Simulink tests it one solver step late, so its result depends on the step
size and can differ visibly while the output is limited.
The checks of the [states](../tests/audit/test_ob_pid_states.m) and of the
[methods, reset and tracking](../tests/audit/test_ob_pid_methods.m) run in both
products.

## Error identifiers

Every error the command API raises carries one of these identifiers, so a
script can catch a class of rejection with `err.identifier` instead of
matching message text. Messages keep naming the command and the offending
block, parameter or value. `test_ob_error_identifiers` fails on any
unidentified `error` call in `ob_simulink`, in the `ob_multiport_switch`
and `ob_rate_transition` builders it realizes blocks with, in the model
compiler shared by `ob_run`, `ob_codegen` and `ob_accelerate`, and in the
C export and accelerator checks, and on any identifier missing from the
tables below or from [CODEGEN.md](CODEGEN.md#error-identifiers).

| Identifier | Raised when |
| --- | --- |
| `ob_simulink:UnsupportedBlock` | `add_block` names a library path Octave Blocks does not provide, or a block has an unsupported BlockType |
| `ob_simulink:UnknownParameter` | a block, model or `sim` parameter name does not exist (`add_block`, `set_param`, `get_param`, `sim`) |
| `ob_simulink:OutputTimesOutOfBounds` | With `OutputOption` set to `SpecifiedOutputTimes`, the requested `OutputTimes` extend outside `StartTime` to `StopTime`. Use a strictly increasing vector inside that interval. |
| `ob_simulink:InvalidParameter` | a parameter value is invalid or outside what Octave Blocks supports (for example a discrete Step `SampleTime` outside the R2026b profile, an unsupported Gain `Multiplication`, an unevaluable expression) |
| `ob_simulink:UnsupportedFeature` | a combination the engine does not implement (for example Reset with Enable or Trigger ports, a matrix Product of more than two inputs, a Product whose first input divides) |
| `ob_simulink:UnsupportedSolver` | The active profile does not support the selected solver, for example `ode8`. Explicit `ode1`, `ode2`, `ode3` and `ode5` require the R2026b profile. So do `FixedStepDiscrete` and `VariableStepDiscrete`, which also raise this error for a model with continuous states. |
| `ob_simulink:UnsupportedSimulationMode` | `SimulationMode` is SIL, PIL or external |
| `ob_simulink:UnsupportedFile` | a `.slx`/`.mdl` file is loaded, or a model is saved to a file other than `.mat` |
| `ob_simulink:NotFound` | a system, block, port or line does not exist or is not an editable subsystem |
| `ob_simulink:NameInUse` | a system or block name is already taken |
| `ob_simulink:InvalidName` | a system name is not a valid identifier |
| `ob_simulink:UnsavedChanges` | `close_system` without a save flag on a changed model |
| `ob_simulink:ActionConnection` | An If or Switch Case output does not drive the action port of exactly one action subsystem, an action port is driven by another block, or a Merge input is not the unbranched, held output of a different conditional subsystem. Connect them directly within one diagram. |
| `ob_simulink:ActionSampleTime` | A block inside an action subsystem has a different sample time from the If or Switch Case block that activates it, or a block inside an atomic subsystem has a different one from its `SystemSampleTime`. Use an inherited sample time (−1), or the same period and offset. Inside a function-call subsystem only inherited sample times are allowed. A Memory block in a triggered, function-call or periodic atomic subsystem needs `InheritSampleTime` `on`. |
| `ob_simulink:InputNotConnected` | An input has no line and `UnconnectedInputMsg` is `error`. With `warning` it is the identifier of the warning. Connect the input or set the parameter to `none`. |
| `ob_simulink:FunctionCallConnection` | A Function-Call Generator or Split output branches or drives something other than a function-call input, or a function-call input is wired to something other than its caller. Use a Function-Call Split to call several subsystems. |
| `ob_simulink:FunctionCallLoop` | An input of a function-call subsystem depends on the outputs of the same call. Put a delay outside the subsystem. |
| `ob_simulink:InconsistentSampleTimes` | In the R2026b profile, inherited clocks conflict in a feedback loop, the branches of a [Merge block](CONDITIONAL.md#if-and-switch-case-subsystems) have different sample times, or the weights of an inherited [Discrete FIR Filter](MULTIRATE.md#inherited-fir-clocks) run ahead of its data. Specify the block's sample time. |
| `ob_simulink:IndexOutOfRange` | In the R2026b profile, an index at a port of a [Selector](#signal-conversion-shape-and-selection) was outside the range of its input at an output time of the run. |
| `ob_simulink:MergeConflict` | In the R2026b profile, two inputs of a Merge block ran in the same step. Make sure that only one of its [enabled or triggered subsystems](CONDITIONAL.md#if-and-switch-case-subsystems) runs at a time. |
| `ob_simulink:RoutingShape` | The R2026b profile cannot infer a routing width or FIR input shape. Connect fixed-size data and use a row or column vector for external FIR weights. |
| `ob_simulink:Usage` | a command is called with the wrong arguments or outputs |
| `ob_simulink:MultiportDefault` | with the model parameter `OctaveMultiportDiagnostics` `on` (1.1.0), a recorded Multiport Switch control selects the default port after truncation: an error for `DiagnosticForDefault` `Error`, a warning with this identifier for `Warning` |
| `ob_simulink:MuxWidth`, `ob_simulink:DemuxWidth`, `ob_simulink:RoutingWidth` | a Mux or Demux width does not match its signals |
| `ob_simulink:BusElementNotFound` | `OutputSignals` of a [Bus Selector](#virtual-buses) names an element that its input bus does not have |
| `ob_simulink:BusExpected` | The input of a Bus Selector, or of a Signal Conversion with `ConversionOutput` `Virtual bus`, is not a bus |
| `ob_simulink:BusInput` | A bus enters a block that cannot use it, or a bus with a matrix enters a block that reads it as a vector. Add a Bus Selector before it. |
| `ob_simulink:BusNameMismatch` | `Inputs` of a Bus Creator lists names that differ from those of its input lines |
| `ob_simulink:DatasetIndex` | a Dataset element index is out of range |

Library builders (`ob_backlash`, `ob_mux`, ...) use `ob_<name>:` identifiers
in the style of `validateattributes`. The Multiport Switch and Rate
Transition builders, which the command API also calls when it realizes
those blocks (so `add_block`, `set_param` and `sim` can raise them), and the
model compiler identify every error they raise (1.1.0). Errors from
`validateattributes` checks keep Octave's own identifiers.

| Identifier | Raised when |
| --- | --- |
| `ob_multiport_switch:InvalidIndices` | `Specify indices` groups are invalid: a group count other than the number of data ports, fewer than two groups, a group that is not a nonempty vector of finite real integers, a magnitude at or above `flintmax`, an index repeated within or across groups, or nonempty indices with a contiguous `data_port_order` |
| `ob_multiport_switch:InvalidOrder` | `data_port_order` is not `One-based contiguous`, `Zero-based contiguous`, `Specify indices` or a logical scalar |
| `ob_multiport_switch:InvalidDefault` | `default_port` is not `Last data port` or `Additional data port` |
| `ob_rate_transition:Usage` | fewer than the two required rates are given |
| `ob_rate_transition:InvalidRate` | a rate is malformed, inherited (−1), a continuous output rate or has an offset outside `0 <= offset < Ts`, or the two rates have no common base period |
| `ob_rate_transition:Deterministic` | a deterministic transfer has a nonzero offset or periods that are not integer multiples (also from an inferred `OctaveInputSampleTime` `auto` rate) |
| `ob_rate_transition:InvalidSize` | `signal_size` is not a width or `[rows cols]`, or does not match a nonscalar `initial_condition` |
| `ob_rate_transition:InvalidFlag` | `deterministic` or `integrity` is not a logical scalar |
| `octave_blocks:UnprotectedTransfer` | `ob_run`, `ob_codegen`, `ob_accelerate` or `sim` compile an unprotected Rate Transition subsystem (`ob_rate_transition (0, T, ...)` with integrity off) that feeds an Integrator or continuous arithmetic, but whose blocks or wiring were edited after it was built, or whose output clock is not positive |
| `octave_blocks:InvalidGotoTag` | a `Goto` or `From` block has an empty or non-string tag |
| `octave_blocks:DuplicateGotoTag` | two local `Goto` blocks in the same diagram share a tag |
| `octave_blocks:MissingGotoTag` | a `From` block references a tag with no local `Goto` writer in the same diagram |
| `octave_blocks:AlgebraicLoop` | local `Goto`/`From` tags form a direct cycle without state, or a virtual bus contains itself |

## Differences from Simulink

A live comparison against Simulink 26.2 (MATLAB R2026b) found the following
remaining differences; each is either an intended limitation or recorded
as an explicit exception in `test_ob_simulink_api_reference`.

**Files, handles and objects**

- Systems are Octave Blocks models, not `.slx`/`.mdl` files: `load_system`
  rejects `.slx`/`.mdl` even when the file exists, and `save_system` writes
  `.mat` files (which Simulink rejects). `save_system` keeps the run
  settings, output format, workspace output preference and simulation mode. A file saved by `ob_save_model` with
  `accelerate = 'octave'` (1.1.0, [RUNTIME.md](RUNTIME.md#generated-octave-runs))
  loads as `normal` mode, since the generated Octave loop has no
  `SimulationMode`, so `save_system` writes it back with
  `accelerate = false`. A file saved with `accelerate = 'engine'` (1.1.0)
  loads as `accelerator` mode, like every other accelerated setting: the
  command API runs it with the per-model accelerator (`accelerate = 'auto'`)
  and `save_system` writes it back that way. Commands
  return paths rather than numeric handles. The files keep each
  conditional subsystem's execution settings but not its Enable, Trigger
  and Reset blocks. `load_system` rebuilds those blocks from the settings,
  under Simulink's default names (`Enable`, `Trigger`, `Reset`), so their
  parameters, including `StatesWhenEnabling` and
  `InitialTriggerSignalState`, survive the round trip but renamed blocks
  get their default names back. Outport parameters are kept with the
  Outports.
- `SimulationMode` accepts `normal`, `accelerator` and `rapid-accelerator`;
  Simulink's `software-in-the-loop (sil)`, `processor-in-the-loop (pil)`
  and `external` are rejected. The "Invalid setting" message for
  `StatesWhenEnabling` names the Enable block, where Simulink gives its
  full path.
- `sim` returns a struct, not a `Simulink.SimulationOutput`; with
  `SaveFormat` `Dataset`, `yout` and `logsout` are Dataset-like structs
  (fields and function handles, see [Dataset output](#dataset-output)), not
  `Simulink.SimulationData.Dataset` objects, and To Workspace never logs a
  `timeseries`. The model default stays `Array` (Simulink's is `Dataset`)
  and To Workspace defaults to `Structure With Time` (Simulink's is
  `Timeseries`, which errors). Every logged signal is sampled on `tout`;
  Simulink logs each Dataset signal at its own rate (one sample, at the
  start time, for a constant; a 0.2 s Unit Delay at 0.2 s). With `Array`,
  matrix-valued Out1 ports give a cell of per-port arrays, where Simulink
  stops with an error. `sim` rejects `OutputOption`/`OutputTimes`; pass an output-time
  vector instead. Output times beyond StopTime extend the run to the last
  time; Simulink's `OutputTimes` outside [StartTime StopTime] is an error
  (`Simulink:ConfigSet:OutputTimesOutOfBounds`, edge case
  `grid_output_times_beyond`).
- Scope blocks are logged into `logsout` (Simulink logs a Scope only when
  its `DataLogging` is on, into `ScopeData`), so `who` also lists `logsout`.
  Line names, signal logging (`DataLogging` on ports) and
  `SignalLoggingName` are not available.
- `SimulationMetadata` is a struct; its `Solver` field (absent in Simulink,
  which keeps the solver in `ModelInfo.SolverInfo.Solver`) names the Octave
  Blocks solver that ran.
- The legacy `[t, x, y] = sim(...)` form returns an empty `x` (Simulink
  returns the states), on the output grid rather than at solver steps.
- `get_param(..., 'DialogParameters')` and the model's `ObjectParameters`
  return structs of current values, not Simulink's descriptor structs
  (`Prompt`, `Type`, `Enum`, `Attributes`), and list only the supported
  parameters. Since 1.1.0 `ObjectParameters` also lists the Octave Blocks
  model parameter `OctaveMultiportDiagnostics`.
- `find_system` returns the same paths as Simulink but in creation order
  (Enable/Trigger/Reset blocks last); Simulink sorts each diagram.
- `set_param` accepts numeric values (for example `StopTime` 2) and stores
  them as text; Simulink requires character vectors for model parameters.

**Blocks and parameters**

- Only the blocks and parameters above are recognized; anything else is an
  error that names the supported parameters. There are no
  [buses](#virtual-buses) in native mode, and no bus objects, Stateflow, model reference or variant support (Mux and Demux need
  declared widths), and no Signal Builder
  (which Simulink still adds, as a deprecated masked subsystem). Unsupported Simulink
  parameters include Gain/Sum/Product data types,
  Sine and Constant `SampleTime` and a discrete Step `SampleTime` outside the
  R2026b profile, a `SampleTime` of `[0 1]`, Sine `SineType`,
  Transport Delay buffer/Padé options, `ZeroCross` settings of blocks
  other than those listed above, Rate
  Transition `Integrity` or `Deterministic` `off` with an inherited input
  rate (use `OctaveInputSampleTime` = `auto` or an explicit input rate
  and a positive `OutPortSampleTime`), the PID [states, anti-windup,
  methods, reset and tracking](#pid-states-and-anti-windup) outside the R2026b
  profile and its external parameters, legacy Discrete-Time Integrator `Compatibility` initialization,
  Discrete Transfer Fcn initial states and reset, and the Integrator's
  `InitialConditionSource`, `WrapState`, `ShowStatePort`,
  `ShowSaturationPort`, `IgnoreLimit` and `AbsoluteTolerance`.
- The Fcn block defaults to `sin(u)`: Simulink's default
  `sin(u(1)*exp(2.3*(-u(2))))` indexes a second input element, which a
  Function block (`name` or `name(u)`) cannot express.
- The Discrete PID Controller defaults to `SampleTime` 1 and rejects −1
  (inherited), which Simulink accepts: the discrete PID builder needs an
  explicit period.
- In native mode, Rate Limiter and Relay are sampled. The Rate Limiter has no Simulink
  sample-time parameter (Simulink's `SampleTimeMode` `inherited` follows the
  driving block), so it samples at the Octave-only `OctaveSampleTime`
  (default 0.1): on a 0.05 s fixed step it rises 0.1 per 0.1 s where Simulink
  rises 0.05 per step. `OctaveSampleTime` is not counted by `FixedStep`
  `auto`, so a model whose only "rate" is a Rate Limiter gets Simulink's
  (stop − start)/50 grid, but the limiter still updates at its own 0.1 s
  hits (after a unit step at t = 1 it reads 0.1, 0.3, 0.5, ... on a 0.2 s
  grid; Simulink's inherited limiter updates once per 0.2 s step). The
  Relay's `SampleTime` −1 samples on the output grid in native mode and at
  the clock of a discrete input in the R2026b profile.
- Switch `u2 > Threshold` is realized as `!(−u2 >= −Threshold)`; Octave
  Blocks rejects non-finite signals, so the two forms always agree.
- A Gain with `Multiplication` `Matrix(K*u)` multiplies the signal as
  stored: Octave Blocks vectors are rows, so use `Matrix(K*u) (u vector)`
  for K*u(:). That mode uses a C-mapped `vec` Function.
- Enable, Trigger and Reset blocks belong inside a subsystem: an Enable at
  the model root (an enabled referenced model in Simulink) is rejected.
- When a port disappears (deleting a block or an Enable/Trigger/Reset
  block, or setting an Integrator's `ExternalReset` to `none`), its lines
  are deleted; Simulink keeps them as unconnected lines. Native mode also
  requires every input to be connected. The R2026b profile reads an
  unconnected input as 0, like Simulink. An open Function-Call Split input
  is still an error.
- In native mode, inherited (−1) sample times run on the output grid
  (`FixedStep`), and blocks without a clock of their own (Gain, Sum,
  Product, ...) are evaluated at every output time. Before the first hit of
  an offset rate they output their value from the inputs' initial values,
  where Simulink outputs 0. The R2026b profile propagates the
  [clocks of inputs](MULTIRATE.md#inherited-clocks-of-filters-and-other-states)
  and outputs 0 before the first hit; see
  [LIMITATIONS.md](LIMITATIONS.md#other-gaps-and-workarounds) for the
  differences that remain.
- In native mode, sample hits are counted from `StartTime`. The R2026b
  profile counts them [from time zero](MULTIRATE.md#sample-hits-in-the-command-api),
  as Simulink does.
- An Integrator with `LowerSaturationLimit` equal to `UpperSaturationLimit`
  is accepted: the initial condition is clipped and the output stays at
  the limit. Simulink rejects it (`SimulinkBlocks:Integrator:InvalidParameter`:
  the lower limit must be strictly less than the upper one; edge case
  `int_limit_equal`).
- 0.3.0 blocks: Relational and Logical Operators output double 0/1 (Simulink
  outputs `boolean`; `OutDataTypeStr` and the other data-type parameters are
  not listed); Relational `isInf`, `isNaN` and `isFinite` are not available;
  single-input MinMax and Logical Operator reduce all elements to a scalar
  in Octave, standalone C and MEX. `NOT` remains elementwise. For portability
  use a vector for single-input logical reductions. Simulink R2026b rejected
  the 2-by-3 matrix accepted by Octave Blocks. Backlash accepts scalar or
  vector `BacklashWidth`. A scalar `InitialOutput` expands to a vector width.
  For a vector input with scalar width, supply a matching vector `InitialOutput`.
  The width's orientation must match the input: Mux outputs are columns, so
  write `[0;0.5;1]` for them. A row width with a column input stops the run
  with a Unit Delay shape error, which `sim` reports as
  `ob_simulink:RoutingWidth` in a model with a Mux.
  Inherited Backlash updates on the output grid in native mode and at the
  clock of a discrete input in the R2026b profile. A sampled block outputs
  zero until its first hit, then uses the specified initial play state.
  MinMax, Sign, Relational and Logical Operator and Multiport Switch accept
  only an inherited (−1) or continuous (0) `SampleTime`; Multiport Switch
  controls must be finite, and so must MinMax inputs: a NaN or ±Inf input
  stops the run, where Simulink ignores NaN inputs unless all are NaN. On
  ties between −0 and +0, MinMax `max` keeps the earlier input and its
  scalar expansion adds +0, so `max(+0, −0)` is +0 where Simulink returns
  the later input, −0 (edge cases `minmax_nan_max`, `minmax_zeros_max_rev`). Single-port Index Vector mode needs the R2026b profile.
  `DiagnosticForDefault` keeps Simulink's library default `Error`, but
  Simulink stops (or warns) when the control selects the default port,
  while 1.x by default routes it silently, as 1.0.0 did. Set the model
  parameter `OctaveMultiportDiagnostics` to `on` (or pass it to `sim`) to
  apply the policy: for root and virtual subsystem switches, `sim` then
  checks the recorded output samples after execution in both normal and
  accelerator modes. `Error` raises `ob_simulink:MultiportDefault` at the
  first recorded invalid index. `Warning` warns once per block with the
  same identifier and records the message in
  `SimulationMetadata.ExecutionInfo.WarningDiagnostics`. `None` routes
  silently. Checks do not interrupt execution, inspect intermediate solver
  steps or cover conditional bodies. Direct builders and standalone C
  always route silently. With
  `Specify indices`, each numeric group in `DataPortIndices` defines a port.
  For example, `{[-3 2],0,[-1 4]}` sends −3 and 2 to the first port,
  0 to the second, and −1 and 4 to the third. Unlisted integers use the
  selected default. Fractional controls truncate toward zero. Enumerated
  types are unsupported. Pulse
  Generator `TimeSource` must be simulation time and its edges are exact in
  downstream integrators only with `ZeroCrossControl` `EnableAll`; Mux and
  Demux need declared widths (`Inputs` −1 is rejected) and column-vector
  signals: a Mux with a count fed Constant `[1 2]` stops with
  `ob_simulink:MuxWidth` where Simulink outputs `[1 2 3]` (recorded,
  scenario `followup`); write `[1;2]` and declare `Inputs` `[2 1]`; `Integrator, Second-Order` covers only its default options;
  `Integrator, Second-Order Limited` follows the [steps of a fixed-step
  solver](#vector-and-matrix-signals-in-library-blocks) in the R2026b profile. Rate Transition uses
  the native hold by default. Set a positive `OutPortSampleTime` and use
  `OctaveInputSampleTime` = `auto` for a declared clock or a clock inferred
  through Gain, Sum, Product, Abs, Saturate, DeadZone, MinMax, Switch or
  MultiPortSwitch in the same diagram. Clock inference also follows
  virtual subsystem ports and arithmetic paths. Alternatively, give
  the input rate explicitly to use the Integrity/Deterministic modes
  described in [MULTIRATE.md](MULTIRATE.md#rate-transition). `sim` and
  `get_model` raise `ob_simulink:InvalidParameter` when an `auto` rate
  cannot be inferred; `save_system`, `close_system` with a save,
  `open_system` and port renumbering keep such a block as the native hold
  with its `auto` setting. With `Integrity` off and a continuous input,
  only Integrators, Limited Integrator data ports and continuous
  Gain/Sum/Product in the same diagram see Simulink's major-step value;
  other consumers see the output-rate hold
  ([MULTIRATE.md](MULTIRATE.md#unprotected-continuous-transfers)).

**Solvers and numerics**

- `ode113`, `ode23s`, `ode23t` and `ode23tb` are mapped to the
  nearest available solver rather than implemented; other Simulink solvers
  (ode1, ode2, ode3, ode5, ode8, ode14x, ode1be, ...) are rejected. With
  `FixedStepAuto` Octave Blocks runs RK4 (reported as `ode4` when the model
  has continuous states), where Simulink chooses its own solver (`ode3` at
  the same step for 1/(s+1), edge case `solver_fixedstepauto`). When
  such a run integrates continuous states, `sim` raises the warning
  `ob_simulink:SolverSubstituted` naming the solver that ran.
- Fixed-step runs end exactly at StopTime: when `FixedStep` does not divide
  the interval, `sim` adds a shorter last step. Simulink ends at the last
  multiple of `FixedStep` not after StopTime (StopTime 1.05 with h = 0.1:
  Simulink ends at 1; h = 0.3 on [0 1]: at 0.9; h = 2 on [0 1]: only
  t = 0). Common samples agree. Equal start and stop times produce one sample.
- Variable-step runs report outputs on the `FixedStep` grid rather than at
  every solver step (Simulink's default `Refine` output). Output times are
  built with different rounding and can differ from Simulink's by about
  1e-15, so a value sampled exactly at a delay or step time can differ by a
  rounding residue.
- `FixedStep` `auto` uses (stop − start)/50 for a model that has both
  continuous states and discrete rates; Simulink's choice for such models
  was not compared.
- `MaxStep` `auto` leaves `ode45` and `ode15s` unbounded, where Simulink
  uses (stop − start)/50. Octave Blocks applies that bound only in models
  where an unprotected Rate Transition feeds a direct continuous consumer
  (1.1.0), so the results of other models stay as in 1.0. Set `MaxStep`
  explicitly to match Simulink's step bound in any model.
- With `ode4`, a Step transition exactly on the grid contributes the new
  value to the fourth Runge–Kutta stage, as in Simulink. Native `ob_run`
  uses the left limit by default. A transition inside the step still
  splits the integration interval, unlike Simulink. This also affects Ramp.
- An Integrator with `LimitOutput` on reaches a limit exactly at the RK4
  step that crosses it; Simulink's ode4 gates each stage and arrives one
  step later (0.7083 instead of 0.75 at t = 0.75 for a unit ramp limited to
  0.75 with h = 0.25). Adaptive solvers gate each stage like Simulink, but
  limit hits are not located as events.
- Integrator `ExternalReset` resets are sampled at accepted solver hits
  (output times, sample hits and events). Simulink's variable-step solvers
  locate the reset edge, so a reset between output samples happens later in
  Octave Blocks, and a level pulse that starts and ends between samples is
  missed. Fixed-step runs agree. `level` also resets when the signal
  returns to zero (sampled at the next hit); `level hold` resets to the
  initial condition at every hit while the signal is nonzero, with no reset
  when it returns to zero.
- `ZeroCrossControl` `EnableAll` turns on event localization, which the
  Transport Delay and Limited Integrator do not support; such models must
  use `UseLocalSettings` or `DisableAll`. Both then use sampled resets,
  unlocated limits and controls tested at accepted solver hits, except
  where [adaptive Transport Delay runs](MULTIRATE.md) locate a control.

## Comparison with Simulink

`test_ob_simulink_api()` checks each command against analytical results and
direct Octave Blocks models, including C export of API-built models with the
structural Switch and Gain realizations; `ob_simulink_codegen_case` builds
such a model for the compiled C comparison.
`test_ob_simulink_api_reference()` compares the API with
`simulink-api-reference.json`, recorded in Simulink 26.2 (R2026b) by
`reference_ob_simulink_api.m`: every supported library path, its BlockType,
MaskType, `Ports`, parameter names and default values, the
`built-in/<BlockType>` paths and their defaults, parameter and error probes, the legacy `sim` outputs,
`SolverInfo.Solver`, and the outputs of the scenarios above where the
products agree (to 1e-9 or better, solver tolerance for adaptive runs; the
PID loop to 2e-3). Each
difference listed above that the reference covers is checked to remain the
documented Octave Blocks behaviour. Since 0.3.0 the record also holds the
library and `built-in/<BlockType>` defaults of the nineteen new library
paths, ode4 traces of every new block driven through the API (scenarios
`newnonlinear` and `newrouting`, matched to 1e-12, the sample-based pulse at
Simulink's own 1 s logging times), and the `Dataset` layout, access
functions, warning and error text (scenario `dataset`). Scenario `followup`
records the sample-based pulse feeding an inherited Unit Delay (with default
solver settings `tout` is 0:1:10 and the delay is one 1 s sample; also ode4
at 0.2 s), the sample-based `PulseWidth` limits, a Mux with a count fed a row
vector, and how `set_param` stores enumerated values typed in another case.
