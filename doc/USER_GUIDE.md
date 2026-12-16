# Octave Blocks user guide

Octave Blocks is an Octave-native block diagram editor and simulator.
Function blocks call ordinary `.m` functions on Octave's path with `feval`,
so block logic uses Octave's language. Models run interpreted, compiled
through the accelerator, or as exported standalone C99.

The combined project is [GPL-3.0-or-later](../COPYING), with original MIT
grants retained; see [licensing](LICENSING.md). It is an independent
implementation, and full Simulink compatibility remains unfinished: see
[COMPATIBILITY_GAPS.md](COMPATIBILITY_GAPS.md) and the
[command API differences](SIMULINK_API.md#differences-from-simulink).
[VALIDATION.md](VALIDATION.md) records the latest verification results.

Contents:

1. [Install](#install)
2. [First model in the editor](#first-model-in-the-editor)
3. [First model from a script](#first-model-from-a-script)
4. [Results](#results)
5. [C export](#c-export)
6. [The accelerator](#the-accelerator)
7. [Upgrade and uninstall](#upgrade-and-uninstall)
8. [Troubleshooting](#troubleshooting)
9. [Reference](#reference): editor, models and blocks, solvers, subsystems,
   inputs, multirate, controls, zero crossings, Function blocks, library
   builders, the runtime API

Developer material (the test suites, the stage runner and audits) is in
[tests/README.md](../tests/README.md) and [REVIEW_GUIDE.md](REVIEW_GUIDE.md).

## Install

Octave Blocks needs **GNU Octave** 11.1.0 or newer (verified in runs up to
2026-11-30, before the post-0.9.0 feature commits, with 11.3.0 on Windows
and Linux and 11.1.0 on Linux; see
[VALIDATION.md](VALIDATION.md#tested-octave-versions)). The editor needs
Octave's Qt graphics toolkit; the simulator, C export and command API also
run without a GUI (`octave-cli`). C export and the accelerator need a C
compiler: Octave's `mkoctfile` and its compiler.

### Windows

1. Install GNU Octave for Windows. It bundles Qt and a MinGW `gcc`, so the
   editor, the accelerator and C compilation work without other tools.
2. Start the Octave GUI once and finish its "Welcome to GNU Octave" wizard
   (see [Troubleshooting](#troubleshooting)).
3. Download `octave-blocks-1.1.0.tar.gz` from the
   [1.1.0 release](https://github.com/ShannoonRuaaa/octave-blocks/releases/tag/v1.1.0)
   and install it in Octave:

   ```octave
   pkg install '/path/to/octave-blocks-1.1.0.tar.gz';
   pkg load octave-blocks;
   octave_blocks ();
   ```

Or run from a source checkout or source ZIP without installing. With
PowerShell 7 in the extracted folder:

```powershell
./Launch-Blocks.ps1
./Launch-Blocks.ps1 -SelfTest
```

The launcher finds Octave in the standard per-user or Program Files GNU
Octave folders; pass `-OctaveHome 'C:\path\to\Octave-11.3.0'` for another
installation. In Octave, from the checkout folder, `ob_setup ();
octave_blocks ();` does the same.

### Linux

1. Install GNU Octave with `mkoctfile` and `gcc` (on Debian and Ubuntu the
   `octave` and `liboctave-dev` packages, plus `build-essential`). The
   editor needs an Octave built with Qt (`octave --gui`). `ode15s` needs an
   Octave built with SUNDIALS IDA; Ubuntu 26.04's `octave` package lacks it
   ([tests/README.md](../tests/README.md) describes a source build). The
   other solvers do not need it.
2. Install and load the package as on Windows:

   ```octave
   pkg install /path/to/octave-blocks-1.1.0.tar.gz
   pkg load octave-blocks
   ```

The Linux gate (all non-editor stages) passes on WSL 2 Ubuntu with Octave
11.3.0 built from source; see [VALIDATION.md](VALIDATION.md). The editor is
verified on Windows.

### After installing

`pkg describe -verbose octave-blocks` lists the public functions by category.
The examples in `inst/examples` (`ob_oscillator`, `ob_tutorial`, ...) are
on the path after `pkg load`. The Simulink-style commands are opt-in because
they take precedence over same-named functions: enable them with
`ob_simulink_setup ()` after `pkg load`, or `ob_setup ('simulink')` in a
source checkout. Without them, `ob_simulink (command, ...)` provides the same
commands. See [PACKAGE_LAYOUT.md](PACKAGE_LAYOUT.md) for the folders.

## First model in the editor

Start the editor with `octave_blocks ()`. The initial diagram is
Time → Gain → Scope.

1. Click **Run**. A figure plots the Scope (the time signal doubled), and the
   complete result is in the workspace as `ob_last_result`.
2. Select the Gain (click its face, label, a port or a port number) and click
   **Edit**. Enter `-3` and click **Run** again.
3. Add a block with the buttons on top, for example **Integrator** with
   initial value `0`. Drag it into place.
4. Click **Disconnect**, then the Gain, then the Scope, to remove that wire.
   Click **Connect**, then the Gain, then the Integrator, and connect the
   Integrator to the Scope the same way.
5. **Settings** sets start, stop, the output interval, the solver (`rk4`,
   `ode45` or `ode15s`) and tolerances. **Run** plots the integral.
6. **Save** writes an Octave Blocks `.mat` model; **Load** reads it back.

**Oscillator**, **Nested Demo**, **Input Demo**, **Rate Demo** and
**Control Demo** load complete examples. **Undo** and **Redo** recover up to
50 edits. The [editor reference](#editor) describes every button.

## First model from a script

Models are Octave structs: a `blocks` struct array and an `edges` matrix
with one `[source source_port target target_port]` row per wire. The
tutorial example builds a first-order lag, where a unit Step drives
x' = (u − x) / τ:

```octave
[model, result] = ob_tutorial ();            % tau = 0.5 s, t = 0:0.05:3
x = ob_scope_data (result, 6);               % the Scope is block 6
plot (result.t, x, result.t, 1 - exp (-result.t / 0.5), '--');
octave_blocks (model);                       % open the same diagram
```

Open `ob_tutorial.m` to see the three steps: blocks (type, value, name and
editor position), wires, and `ob_run (model, t)`. A test runs it and checks
x(t) = 1 − e^(−t/τ) at every output time.

The same model with the Simulink-style commands (after
`ob_simulink_setup ()`):

```octave
new_system ('lag');
add_block ('simulink/Sources/Step', 'lag/Input', 'Time', '0');
add_block ('simulink/Math Operations/Sum', 'lag/Error', 'Inputs', '+-');
add_block ('simulink/Math Operations/Gain', 'lag/K', 'Gain', '2');
add_block ('simulink/Continuous/Integrator', 'lag/State');
add_block ('simulink/Sinks/Out1', 'lag/Out1');
add_line ('lag', 'Input/1', 'Error/1');  add_line ('lag', 'State/1', 'Error/2');
add_line ('lag', 'Error/1', 'K/1');      add_line ('lag', 'K/1', 'State/1');
add_line ('lag', 'State/1', 'Out1/1');
out = sim ('lag', 'StopTime', '3', 'FixedStep', '0.05');
plot (out.tout, out.yout);                   % SaveFormat Array (default)
```

See the [command API](SIMULINK_API.md) for every command, library path and
parameter.

## Results

`ob_run (model, t, options)` returns a struct with the output times `t` and:

- `values{sample, block}`: the first output of each root block;
- `ob_scope_data (result, path, port)`: a numeric trace (one row per sample;
  matrix elements become columns in Octave column order). A path such as
  `[1 2]` names block 2 inside root subsystem 1;
- `ob_signal_values (result, path, port)`: the cell samples of any output
  port;
- `flat_values`, `block_paths`, `signal_map` and `compiled_model`: the
  flattened execution graph;
- `solver`, `solver_options`, `integration_steps` (integration intervals
  summed across restarts), `sample_hits`, `sample_times` and `events`
  (located zero crossings).

After a run in the editor the same struct is `ob_last_result`; a failed run
leaves the previous one:

```octave
plot (ob_last_result.t, cell2mat (ob_last_result.values(:, 3)));
```

`sim` returns a Simulink-like output with `tout`, `yout`, `logsout` and
`SimulationMetadata`. With `SaveFormat` `Dataset`, `yout` and `logsout` are
Dataset-like structs with access functions (`getElement`, `get`,
`getElementNames`) and a `numElements` field. Those function handles cannot
be saved in a MAT file: remove
them before `save`, and rebuild the Dataset after `load` with
`ob_simulink ('dataset', s)`. See
[SIMULINK_API.md](SIMULINK_API.md#dataset-output).

Save and load a model with its settings and solver options:

```octave
options = struct ('solver', 'ode45', 'reltol', 1e-8, 'abstol', 1e-10, 'maxstep', 0.2);
ob_save_model ('adaptive.mat', ob_oscillator (), [0 10 0.5], options);
[model, settings, options] = ob_load_model ('adaptive.mat');
```

Model files are Octave Blocks `.mat` files, not Simulink `.slx` or `.mdl`
files. A model is validated before it is saved or loaded; an invalid file
leaves the current model unchanged, and saving writes a temporary file and
renames it.

## C export

`ob_codegen (model, 'model.c', config, options)` (or **Export C** in the
editor) generates standalone C99 for supported fixed-size real-double
models: matrices, state blocks, nested subsystems, selected builtin Function
blocks, Conditional Subsystems as typed child contexts, and, with zero
crossings enabled, located events of registered primitives and continuous
controls. Choose `rk4`, `ode45` or `ode15s` for [event handling](CODEGEN.md#event-enabled-c-export),
including continuous states inside enabled and resettable subsystems.
[Continuous ode15s export and acceleration](CODEGEN.md#stiff-ode15s-export) require SUNDIALS.

The source has a reusable C API and an optional CSV runner. Compile it with
the same strict flags the tests use:

```sh
gcc -std=c99 -O2 -Wall -Wextra -Werror -DOB_STANDALONE model.c -lm -o model
./model > model.csv
```

The editor stores the export metadata in `ob_last_export`. A model outside
the C subset is refused with an identified error. [CODEGEN.md](CODEGEN.md)
documents the supported operations, the C API, return codes and limits.

## The accelerator

The accelerator runs the same C as a cached MEX file inside Octave, like
Simulink's Accelerator mode:

```octave
result = ob_run (model, 0:0.01:10, struct ('accelerate', true));
result = ob_run (model, 0:0.01:10, struct ('accelerate', 'auto'));
[result, info] = ob_accelerate (model, 0:0.01:10);   % with build details
```

`true` requires the compiled path and raises an identified error when the
model is outside the C subset or no compiler works. `'auto'` falls back to the
interpreter in those cases. The first call compiles (a few seconds); later
calls with the same model reuse the build. The result has the same fields
and shapes as an interpreted run. In the command API, `SimulationMode`
`accelerator` or `rapid-accelerator` uses it. The cache and its
diagnostics are described in [CODEGEN.md](CODEGEN.md#accelerated-simulation)
and below.

A Function block that calls your own `.m` file is evaluated by Octave at
every call, which dominates the run time of models such as Mackey-Glass.
The opt-in option `translate_functions` compiles such a function to C when
its file holds a single scalar assignment (`y = 0.2 * z ./ (1 + z.^10);`)
using arithmetic, powers and the math builtins that Function blocks support;
any other function keeps the Octave call. Results may differ from Octave in
the last bits, as for builtin Functions:

```octave
[result, info] = ob_accelerate (model, t, struct ('translate_functions', true));
info.translated_functions   % Functions compiled to C
```

The rules are in [CODEGEN.md](CODEGEN.md#accelerated-simulation) (translated
user Functions).

From 1.2.0, `accelerate = 'engine'` (opt-in) runs the model on one
precompiled engine instead of compiling it: the engine is built once per
Octave version and compiler, the first time it is needed, and every later
model and session reuses it, so a new model pays no compile. Its results are
bit-identical to `accelerate = true` on the same toolchain. It covers flat
rk4 and ode45 models of Constant, Time, Step, Gain, Sum, Product,
Saturation, Dead Zone, Switch, builtin Functions, user Functions (your own
`.m` functions, which Octave evaluates during the run exactly as for
`accelerate = true`, or, with `translate_functions = true`, computed from
the same translated C expression as the per-model build), Integrator,
Limited Integrator, Unit Delay, Discrete Integrator, Rate Transition,
Transport Delay, Scope, Inport and Outport blocks (virtual subsystems,
sample times and root input tables included). Any other model is refused
with `octave_blocks:accelerate_unsupported`, before anything is built (one
rare case, a constant power that this C library computes differently from
the compiler, is found when the engine starts); there
is no automatic fallback, so catch it and run with `'auto'`:

```octave
try
  result = ob_run (model, t, struct ('accelerate', 'engine'));
catch err
  if (! strcmp (err.identifier, 'octave_blocks:accelerate_unsupported'))
    rethrow (err);
  endif
  result = ob_run (model, t, struct ('accelerate', 'auto'));
end_try_catch
```

The subset, including the rule that refuses some C library functions of
constant operands, of a state or of a root input alone (`sin (x)` of an
Integrator output `x`; `sin (x + t)` is accepted) and the rule that
refuses a translated Function raising to a power whose exponent may be
-1, 0, 1 or 2 at compile time (a translated `u.^2` is refused; without
`translate_functions` the same Function runs in Octave and is accepted), is in [CODEGEN.md](CODEGEN.md#accelerated-simulation)
(precompiled engine).

## Upgrade and uninstall

**Upgrade.** Install the new release over the old one; `pkg install`
replaces the installed version:

```octave
pkg install '/path/to/octave-blocks-<new version>.tar.gz';
pkg load octave-blocks;
```

Close open editor windows first, or run `clear octave_blocks` before
starting a new one, so Octave does not keep callbacks from the old version.
Models saved by earlier versions keep loading: files without solver options
load with the RK4 default, and models built with older command-API parameter
names keep their behaviour ([SIMULINK_API.md](SIMULINK_API.md#library-blocks)).
`NEWS` lists every change between versions.

**Uninstall.** `pkg uninstall octave-blocks` removes the package;
`pkg unload octave-blocks` first if it is loaded in the session. Unloading
also removes the command-API wrappers from the path.

**Accelerator cache.** Compiled models are kept per Octave version and
platform in:

- Windows: `%LOCALAPPDATA%\octave-blocks\accelerator\<version>-<platform>`
- Linux: `$XDG_CACHE_HOME/octave-blocks/accelerator/<version>-<platform>`
  (by default `~/.cache/octave-blocks/...`)

If that folder is not writable, Octave's temporary folder is used. Set the
environment variable `OB_ACCELERATOR_CACHE` to choose the folder. The cache
can be deleted at any time (close Octave first on Windows, which keeps
loaded MEX files open); it is rebuilt on the next accelerated run. It is not
removed by `pkg uninstall`.

## Troubleshooting

**Octave shows "Welcome to GNU Octave" and waits.** A fresh Octave
installation opens a first-run wizard before running anything. Start the
Octave GUI once and finish it; it saves `%APPDATA%\octave\octave-gui.ini` on
Windows. The launcher and the editor test stage stop with this instruction
instead of waiting.

**The editor does not open, or reports no Qt.** The editor needs Octave's
Qt graphics toolkit: start Octave with its GUI (`octave --gui`, or the GNU
Octave (GUI) Start menu entry), not `octave-cli`, and check that
`available_graphics_toolkits ()` lists `qt`. Simulation, C export and the
command API work without it.

**C export compiles, but the accelerator says no compiler.** The
accelerator calls `mkoctfile --mex` (after the first build in a cache it
runs the compiler commands mkoctfile used directly, and falls back to
mkoctfile when they fail; `OB_ACCELERATOR_DIRECT=0` always uses
mkoctfile, see [CODEGEN.md](CODEGEN.md#accelerated-simulation)). On
Windows it uses Octave's bundled `gcc`; on Linux install `mkoctfile`
(`liboctave-dev`) and `gcc`. With
`accelerate` `'auto'` the run falls back to the interpreter; `sim` in an
accelerator mode explains the fallback in
`SimulationMetadata.ExecutionInfo`.

**Compiled models fail to load on Windows (Smart App Control).** Windows
Smart App Control or another application-control policy can block unsigned
MEX files in the accelerator cache. The accelerator then reports that it
cannot load the build and suggests a writable local cache. Run interpreted
(`accelerate` `false` or `'auto'`), or allow the cache folder under your
policy. The test suites honour `OB_SKIP_ACCELERATOR` on such machines
([tests/README.md](../tests/README.md)).

**Stale or broken accelerator cache.** Delete the cache folder (see
[Upgrade and uninstall](#upgrade-and-uninstall)), or point
`OB_ACCELERATOR_CACHE` at an empty writable folder.

**An old editor keeps old behaviour.** Close the window, run
`clear octave_blocks`, and start `octave_blocks` again.

## Reference

### Editor

Click a block face, label, port, or port number to select its box; drag it to
move. Box edges have a small click tolerance. Add blocks with the buttons,
then click **Connect** and click source and destination blocks.
**Disconnect** removes a connection by the same two-click sequence. The
editor prevents duplicate connections and reports full inputs. **Edit**
changes the selected block's parameter. **Settings** sets simulation start,
stop, output interval, solver, and error tolerances. Choose `rk4` for
fixed-step simulation, `ode45` for adaptive nonstiff simulation, or `ode15s`
for stiff ODEs. **Run** plots scalar, vector, and matrix signals through Scope
blocks and places the complete result in the Octave workspace as
`ob_last_result`. If the fixed step does not divide the simulation interval,
the last step is shortened to reach the exact stop time. **Oscillator** loads
a continuous feedback example. **Save** and **Load** use a MATLAB-compatible
`.mat` file. **New** starts a blank diagram. **Undo** and **Redo** recover up
to 50 edits, including block moves, connections, parameters, settings, and
diagram replacement. An asterisk in the window title indicates unsaved
changes; the editor asks before discarding them. Undo history is kept for the
current editor session.

**Library...** adds a block from the command API's library: choose one of
the `add_block` library paths (each block once; ports, subsystems and From
Workspace have their own buttons or need `sim`), then edit its dialog
parameters, which start at Simulink's defaults. The block is built by
`ob_simulink ('library_block', ...)`, so it is the block `add_block` would
create, for example a Transfer Fcn, a PID Controller or a Sum with signs
`+-` ([SIMULINK_API.md](SIMULINK_API.md#library-blocks)).

Signals have explicit source and destination port numbers. Connect prompts for
ports when either block has multiple ports; a destination port can receive one
wire, and a source port can branch to several destinations (including different
ports on the same block). Disconnect identifies the wire automatically when
there is only one between the selected blocks, otherwise it asks for ports.
The editor routes wires automatically as horizontal and vertical segments.
Wires of different signals never share a segment: parallel runs take separate
lanes, and feedback wires go around blocks through free space. Branches of one
source port share their common trunk. While a block is dragged its own wires
follow it; dropping it routes the whole diagram again. Routes are not saved.

Save, Load, New, Settings, and Run apply to the whole model. Run includes scopes
inside subsystems. Edits inside a subsystem are saved in the root model and are
covered by undo/redo. Undo/redo returns to the root view. After renumbering
ports, check the parent connections since wires stay on numbered sockets.
Measured editor responsiveness is in [UI_PERFORMANCE.md](UI_PERFORMANCE.md).

### Models and blocks

A model has `blocks` (a struct array with `type`, `value`, `name`, `x` and
`y`) and `edges`. An explicit edge row is `[source source_port target
target_port]`. Older `[source target]` rows remain supported and assign target
ports in wire row order. `ob_edges(model)` returns the canonical four-column
representation. A destination port receives at most one wire.

Constant, Gain, Step, and initial state values must be finite real numeric
values. Gain and Product use matrix multiplication (`*`); Sum uses `+`.
Scope samples must keep the same shape; matrix elements become separate traces
in Octave column order. Choose initial state dimensions to match the signal.
Validation errors name the block and port they concern.

Unit Delay, continuous Integrator (RK4, ode45, or ode15s), and Discrete
Integrator (forward Euler) hold state and permit feedback loops. Known Step
transitions and external input knots split continuous integration intervals
so jumps do not smear into the preceding interval. Discrete blocks update on
their configured or inherited clocks and hold their state during continuous
integration. Each primitive block has one output; Function blocks and
subsystems can have several.

Smooth numeric algebraic feedback is solved during simulation, including loops
through virtual subsystem boundaries. Matrix loops use explicit initial signal
guesses; nonsmooth or lifecycle-containing loops remain unsupported, and C
export rejects algebraic loops. See [ALGEBRAIC.md](ALGEBRAIC.md) and try
`octave_blocks(ob_algebraic_example())`.

### Solvers

Supported solver options are `solver` (`rk4` by default), `reltol` (1e-6),
`abstol` (1e-9), `maxstep` (Inf), `zero_crossings` (false), `accelerate`
(false) and `translate_functions` (false; see [the accelerator](#the-accelerator)). Tolerances must be positive finite scalars; `maxstep` may also be
Inf. Tolerances apply to adaptive solvers. Maximum step also bounds
zero-crossing search segments, including event-enabled RK4. RK4 subdivides
output intervals at scheduled discrete hits and known source transitions.
Variable-step simulation uses Octave's built-in ODE solvers; output sample
times are independent of the solver's internal steps:

```octave
options = struct ('solver', 'ode45', 'reltol', 1e-8, ...
                  'abstol', 1e-10, 'maxstep', 0.2);
result = ob_run (ob_oscillator (), [0 0.5 4 10], options);
plot (result.t, ob_scope_data (result, 4));
```

Solver options are saved with the model and included in undo/redo. Older model
files load with the RK4 default. Adaptive solvers restart at requested output
times, known Step transitions, and external input knots; continuous state is
preserved across restarts. `ode15s` solves the explicit ODEs represented by
Integrator blocks, without mass matrices or DAE constraints.

### Subsystems

**Subsystem** adds an editable subsystem containing Inport 1 → Gain → Outport 1.
Select it and use **Enter** to edit its contents; **Up** returns to its parent.
The status line shows the current path. **Edit** changes its name and execution
settings. Modes include virtual, enabled, and rising/falling/either trigger;
conditional modes add a last control input and support held initial outputs.
Control timing defaults to sampled. Choose continuous in **Edit** and enable
zero crossings in **Settings** to locate gate events between output requests;
see [CONTINUOUS_CONTROLS.md](CONTINUOUS_CONTROLS.md).
See [CONDITIONAL.md](CONDITIONAL.md) for state/output policies, sample clocks,
matrix shapes, and current restrictions.
**Inport** and **Outport** add numbered interface blocks. Use **Edit** to
move a port within its numbered list. The other ports shift to make room.
Parent wires stay on their numbered sockets, so moving a port can change
which signal reaches it. Shape declarations and output policies move with
the blocks. **Delete** removes the port's parent connections and shifts
later sockets and their wires down together. At the root, saved datasets
move with their input blocks and are removed when those blocks are deleted.
**Undo** restores the previous diagram.

Ports may carry scalar or matrix signals. **Nested Demo** loads an
oscillator with both states inside subsystems.

A Subsystem block stores its child model in `block.value`; Inport and Outport
blocks store their port number there:

```octave
model = ob_subsystem_example ();
result = ob_run (model, 0:0.1:10, struct ('solver', 'ode45'));
plot (result.t, ob_scope_data (result, [1 2])); % state inside subsystem 1
child = ob_model_at (model, 1);
child.blocks(2).value = 2;                    % change its initial condition
model = ob_set_model_at (model, 1, child);
```

Virtual subsystems are flattened before dependency sorting and simulation, so
their states share the root solver while preserving each inner block's
explicit clock. Conditional subsystems retain separate contexts and explicit
sampled/continuous control timing. Enabled continuous bodies share the parent
solver stages and freeze while disabled; their enable gates default to
sampled. See [CONDITIONAL.md](CONDITIONAL.md) and
`ob_enabled_continuous_example`. Generated C supports the same enabled
continuous bodies using joint RK4 stages. Octave enabled bodies also support
independent inner clocks; `ob_enabled_multirate_example` demonstrates their
phase across disabled intervals, and generated C supports the same inner
clocks and skipped-hit behavior. `ob_continuous_control_example` returns a
model and event-enabled options for an enable interval between sparse output
requests. Nesting is limited to 32 levels.

### External inputs

Root **Inport** blocks can receive external sampled signals. Use **Inputs** to
configure each numbered root port's times, sample rows, matrix shape, and `zoh`
or `linear` interpolation. **Input Demo** loads an input-driven integrator.
Data is saved with the model and participates in Undo/Redo. Nested Inports
receive their enclosing subsystem connections. See [INPUTS.md](INPUTS.md) for
matrix packing, endpoint holds, and examples.

### Multirate

**Rate Transition** adds a sampled hold block. Select a Unit Delay, Discrete
Integrator, or Rate Transition and use **Sample Time** to set its period and
offset. A period of 0 retains the output-schedule clock. **Edit** changes its
initial value. **Rate Demo** loads a sampled Time signal feeding a continuous
Integrator and sets the run interval to 0–1 seconds. Discrete blocks with
explicit sample times update on independent clocks; blocks with `[0 0]`
sample-time rows retain output-time updates, and their outputs hold between
hits. Independent numerical clocks and single-thread sample/hold rate
transitions are supported; asynchronous tasks and target-specific transfer
policies remain compatibility work. See [MULTIRATE.md](MULTIRATE.md).

### Controls

**Saturation** clamps a signal to `[lower upper]` limits. **Dead Zone** emits
zero within those limits and the excess outside them. **Switch** routes
input 1 or input 3 according to whether input 2 is greater than or equal to
its scalar threshold. **Control Demo** loads a connected example. These blocks
preserve matrix shapes and support C export. See [CONTROLS.md](CONTROLS.md)
for port order, shape requirements, and solver limitations at crossings.

### Zero crossings

**Settings → Locate zero crossings** enables event localization for Switch,
Saturation, and Dead Zone with RK4, ode45, or ode15s. It defaults to 0. Set it
to 1 to split integration at computed signal crossings; the maximum-step
setting also bounds the RK4 event search. Events appear in
`ob_last_result.events`. C export with RK4, ode45 or ode15s accepts this
option and stores cumulative event count/latest time in each generated
context; it does not keep an unbounded event log. Continuous controls require
the option. See [CODEGEN.md](CODEGEN.md#event-enabled-c-export).

```octave
options = struct ('zero_crossings', true);
result = ob_run (ob_zero_crossing_example (), [0 1], options);
assert (abs (ob_scope_data(result, 6)(end) - 1.25) < 1e-8);
disp (result.events); % Switch crossing near t = 0.35
```

See [ZERO_CROSSINGS.md](ZERO_CROSSINGS.md) for initial-zero behavior, matrix
channels, event history, sampling rules, and remaining limitations.

### Function blocks

`ob_demo_function.m` is an example of a custom Function block. Add your own
`.m` file to Octave's path, add a Function block, and enter the function name
without `.m`. Each incoming connection supplies an argument in destination-port
order. Add/Edit also sets the output count; returned values feed their numbered
output ports. Missing output metadata preserves one output in older models.
`ob_multioutput_example` demonstrates maximum values and their indices, and
`ob_demo_multi_function` is an ordinary three-output `.m` function. See
[MULTIOUTPUT.md](MULTIOUTPUT.md) for shapes, routing, and the C subset.
Functions should be deterministic and avoid side effects: continuous
integration evaluates them at intermediate solver times as well as output
times. Arbitrary Octave functions are not translated to C.

```octave
custom = ob_function_example ();
result = ob_run (custom, 0:0.1:10);
plot (result.t, ob_scope_data (result, 3));
```

### Library builders and analysis

Continuous state-space and proper SISO transfer-function builders are available
as `ob_state_space` and `ob_transfer_function`. Their virtual diagrams work in
the editor and C exporter; try `ob_linear_system_example`. See
[LINEAR_SYSTEMS.md](LINEAR_SYSTEMS.md) for equations and initial-state conventions.

Builders for common Simulink library blocks: `ob_backlash`, `ob_quantizer`,
`ob_minmax`, `ob_saturation_dynamic`, `ob_dead_zone_dynamic`, `ob_sign`,
`ob_coulomb_viscous_friction`, `ob_relational_operator`,
`ob_logical_operator`, `ob_mux`, `ob_demux`, `ob_multiport_switch`,
`ob_pulse_generator`, `ob_chirp`, `ob_second_order_integrator`,
`ob_rate_transition`, `ob_first_order_filter` and the experimental sampled
filters `ob_discrete_fir` and `ob_moving_average`
([ADVANCED_EXTENSIONS.md](ADVANCED_EXTENSIONS.md#sampled-fir-filters-development)).
Each returns a virtual subsystem model for the `value` of a Subsystem block,
built from primitives that export to C. For example, a sign-driven friction
force on a sine:

```octave
m.blocks = struct ('type', {'Time', 'Function', 'Subsystem', 'Scope'}, ...
                   'value', {[], [], ob_coulomb_viscous_friction(2, 0.5), []}, ...
                   'name', {'t', 'sin', 'Friction', 'F'}, ...
                   'x', {0.1, 0.3, 0.6, 0.9}, 'y', {0.5, 0.5, 0.5, 0.5});
m.edges = [1 1 2 1; 2 1 3 1; 3 1 4 1];
result = ob_run (m, 0:0.05:10, struct ('zero_crossings', true));
```

The same blocks are available by their Simulink library paths in the
[command API](SIMULINK_API.md#library-blocks). `ob_linearize`, `ob_findop`,
`ob_bode` and `ob_stepinfo` linearize models, find operating points and
measure responses; see
[ADVANCED_EXTENSIONS.md](ADVANCED_EXTENSIONS.md#linearization-and-analysis).

### Runtime API

For stepping and checkpointing from Octave host code, use `ob_runtime_init`,
`ob_runtime_step`, and `ob_runtime_outputs`. Each context owns its states and
clocks; copies can continue independently and failed steps preserve the prior
context. See [RUNTIME.md](RUNTIME.md) for hierarchy-aware reads and MAT
checkpoint examples. `ob_run` collects samples using this same scheduler;
runtime execution caches immutable routing and conditional metadata (see
[RUNTIME_PERFORMANCE.md](https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/RUNTIME_PERFORMANCE.md)
in the repository).
