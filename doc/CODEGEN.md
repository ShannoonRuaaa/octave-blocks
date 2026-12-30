# Standalone C generation

Adaptive ode45 and continuous ode15s exports include GPL-3.0-or-later solver
support code and retain upstream attribution; ode15s exports also link a
separately installed SUNDIALS IDA library (BSD-3-Clause). See [licensing
and provenance](LICENSING.md) before distributing generated source or
compiled output.

Event-runtime architecture and focused regression commands are described in
[EVENT_CODEGEN_DEVELOPMENT.md](EVENT_CODEGEN_DEVELOPMENT.md). Current verification
status is recorded in [VALIDATION.md](VALIDATION.md).

Use **Export C** in the editor or call the exporter directly in Octave:

```octave
info = ob_codegen (ob_subsystem_example (), 'model.c', [0 10 0.1]);
```

The export uses the whole root model, including nested subsystems, and supports
`rk4`, [adaptive ode45](#adaptive-ode45-export) and
[stiff ode15s](#stiff-ode15s-export).
It produces one C99 source file with a callable
model API. Define `OB_STANDALONE` when compiling to add a CSV runner using the
requested start/stop/output interval. Source generation requires Octave;
compiling/running the exported model does not require the Octave interpreter
or Octave libraries. Existing output files are replaced only after successful
validation and source generation. The editor places export metadata in
`ob_last_export`.

## Selecting standalone CSV output

By default the standalone runner writes every time and numeric signal.
For a smaller CSV, compile a wrapper such as `runner.c` alongside the
generated `model.c`. This example keeps the first and last flattened
blocks and records samples 1, 6, 11 and so on.

```c
#define OB_STANDALONE
#define OB_LOG_STRIDE 5
#define OB_LOG_BLOCK(b) ((b) == 0 || (b) + 1 == OB_BLOCK_COUNT)
#include "model.c"
```

Compile the wrapper alone with the link flags from the generated file.
`OB_LOG_STRIDE` must be a positive integer. `OB_LOG_BLOCK` takes a
zero-based index into `ob_block_path`. Use a side-effect-free predicate,
since the runner evaluates it for both the header and data rows. All
elements of each selected matrix are written in column order. The time
column is always present. Filtering affects only CSV output. Every
requested step runs, including discrete updates between retained rows.

## Supported models

| Feature | Generated behavior |
| --- | --- |
| Constant, Time, Step | Real numeric sources; Step transitions split continuous integration intervals. |
| Root Inport | Sampled root signals with declared matrix shapes, ZOH or linear interpolation, endpoint holds, or host C input providers. |
| Gain, Product | Scalar scaling and matrix multiplication with statically checked dimensions. |
| Sum | Addition with scalar, row, or column expansion using Octave's two-dimensional broadcasting rules. |
| Saturation, Dead Zone | Elementwise clamp or dead-zone excess with fixed scalar lower/upper limits; input shape preserved. |
| Switch | Input 1 where input 2 is greater than or equal to its scalar threshold, otherwise input 3; data shapes must match and control must be scalar or match them. |
| Unit Delay | Previous input on its explicit clock, or on requested output times when inherited. |
| Discrete Integrator | Forward Euler on its explicit clock, or using the next output interval when inherited. |
| Rate Transition | Samples its current input at its configured hit and holds it between hits; no extra Unit Delay. |
| Integrator | RK4, [adaptive ode45](#adaptive-ode45-export) or [stiff ode15s](#stiff-ode15s-export) integrates all active continuous states together. Discrete states are held during intermediate stages. |
| Limited Integrator | RK4 with saturation decided from each step's initial state, clamping, and sampled rising/falling/either/level/level hold resets (see [below](#transport-delay-and-limited-integrator)). |
| Transport Delay | Bounded input history reproducing `ob_run` exactly: left/right samples, cubic Hermite interpolation, delayed jumps as solver boundaries (see [below](#transport-delay-and-limited-integrator)). |
| Subsystem, Inport, Outport | Virtual boundaries are flattened; explicit ports, branches, hierarchy, and multiple subsystem outputs are retained in metadata. |
| Conditional Subsystem | Sampled or explicitly continuous enabled/rising/falling/either and combined enabled_rising/enabled_falling/enabled_either control with typed nested contexts and lazy initialization (see [combined controls](COMBINED_CONTROLS.md)). Enabled bodies support held/reset state/output policies, continuous states and inherited or independent inner clocks. Continuous controls require `zero_crossings=true`. |
| Registered zero crossings | With `zero_crossings=true`, localize Switch/Saturation/Dead Zone guards and declared continuous controls under RK4, ode45 or ode15s, including active enabled descendants. |
| Scope | Signals remain available as numeric channels in the API and CSV output. |
| Selected builtin Function blocks | Elementwise unary math and supported binary operations below, with statically checked arity and broadcasting. |
| Two-output Function calls | Actual builtin size, max, or min with one scalar/matrix input; dimensions or first-occurrence value/index pairs. |

Parameters and initial states must be full, finite, real `double` scalars,
vectors, or matrices. State inputs must have the same shape as their initial
conditions. Matrix elements use Octave's column order. Generated code uses
standard C `double` arithmetic and checks all block outputs for nonfinite
values. Different compilers/math libraries may produce small rounding changes;
cross-platform bit-for-bit equivalence is not promised.

Supported unary Function names: `sin`, `cos`, `tan`, `asin`, `acos`, `atan`,
`sinh`, `cosh`, `tanh`, `exp`, `log`, `log10`, `sqrt`, `abs`, `floor`, `ceil`,
`round`, `sign`, `uminus`.

`vec` stacks columns in order. Unary `min`, `max` and `sum` reduce along
the first nonsingleton dimension. A matrix gives one result per column.
The single-input MinMax and Logical Operator builders place `vec` before
the reduction to produce a scalar. `NOT` preserves the input shape.

Supported binary names: `power`, `atan2`, `hypot`, `plus`, `times`, `minus`,
`rdivide`, `min`, `max`. These are elementwise operations with scalar/row/column expansion.
For example, Function `times` is elementwise multiplication, while the Product
block uses matrix multiplication. Only the actual Octave builtin is mapped;
a user function shadowing that name is rejected.

Functions declared with two outputs also support one-input `size`, `max`, and
`min`. These use fixed shapes; reductions operate on the first nonsingleton
dimension and return the first matching index starting at 1. Other signatures
and arbitrary multi-output `.m` translation are not yet supported. See
[MULTIOUTPUT.md](MULTIOUTPUT.md) for the exact subset and MATLAB comparisons.

Enabled/triggered Subsystems use generated child contexts embedded by value.
Independent clocks inside enabled bodies share a root-owned clock inventory.
Ticks advance while disabled children skip execution. Child initialization
and reset preserve global phase; missed hits are not replayed. Explicit
control samples and inner hits dispatch separately, and inherited enabled
controls also sample at the union of descendant hits.
Inactive children are not initialized or evaluated. Discrete-only children
retain held output buffers between their hits; in event mode that includes
the reconciliations between them (input and Step boundaries, located
crossings, accepted control changes), as in the interpreter. Active enabled continuous bodies
share the solver stages with their parent. Each child receives current stage
inputs and exposes instantaneous outputs. Nested active Integrator states use
one shared derivative vector, with zero derivatives while an ancestor is
disabled. Stage copies preserve activation and discrete sample histories.
Separate major-hit value snapshots supply inherited Delay/Euler updates, so
minor-stage values cannot alter their timing. Nested Step transitions and root
input events split integration intervals with left-limit endpoint evaluation.

Each active event receives current data,
absolute time, and the inherited execution interval; nested enabled Euler state
therefore freezes across a disabled ancestor. Parent transaction copies include
child states and trigger history, so a nested failure preserves the entire
previous context. Child input buffers are passed directly without retained
pointers into parent or stack storage. See [CONDITIONAL.md](CONDITIONAL.md).

Conditional exports follow the same Outport rules as the interpreter:
per-port OutputWhenDisabled; scalar initial outputs expanded to the port
shape; and, in enabled bodies with inner clocks, Outports that update only
when one of their clocked sources executes, clocked blocks that share the
buffer of the Outport they drive, and per-port reset at the port's own clock
(CONDITIONAL.md; `private/ob_conditional_gating.m`,
`private/ob_conditional_c_gate.m`). In event mode an inherited enabled
control is also sampled at its body's inner clock hits (`ob_emit_c_event_root`).

See [CONTROLS.md](CONTROLS.md) for nonlinear block equations and solver limits.
Switch evaluates both data branches; it does not gate execution of upstream
blocks. Registered event behavior and search limits are described below;
arbitrary event registration is not supported.

Arbitrary `.m` Function blocks (except in accelerated builds, which call
Octave for them; see [Accelerated simulation](#accelerated-simulation)),
complex/integer/single/sparse/N-D parameters, changing
signal shapes, and unsupported block types are rejected before replacing an
output file. Functions whose runtime inputs leave
their real finite domain (for example `power(-1, 0.5)` or division by zero)
produce an explicit C runtime error. Octave may represent some of these results
as complex values; generated code supports real finite signals only.

## Compile and verify

With a C99 compiler on PATH:

```sh
cc -std=c99 -O2 -DOB_STANDALONE model.c -lm -o model
./model > model.csv
```

On Windows, the verified toolchain is the GCC bundled with Octave 11.3.0. Its
`mingw64\bin` directory must be on the child process PATH so GCC can load its
support tools. `Test-Codegen.ps1` sets and restores that PATH automatically:

```powershell
./tests/Test-Codegen.ps1
./tests/Test-Codegen.ps1 -OctaveHome 'C:\path\to\Octave-11.3.0'
./tests/Test-Codegen.ps1 -Compiler 'C:\path\to\gcc.exe' -OutputDirectory './c-verification'
./tests/Test-EventCodegen.ps1
./tests/Test-EventCodegenEdges.ps1
./tests/Test-EventCodegenHierarchy.ps1
```

The script generates fixtures and Octave references, compiles with
`-std=c99 -O2 -Wall -Wextra -Werror`, runs each executable, and compares every
CSV signal channel against Octave (scaled error below 1e-11, or below the
case's manifest `tolerance`, typically 1e-9 for ode45 exports). Separate conditional, event and combined suites use their own limits of 1e-8 or 2e-8. It also exercises the
C API's independent instances and error handling. It retains sources,
binaries, references, CSVs, and a manifest in the reported artifact
directory. `Launch-Blocks.ps1 -SelfTest` includes these compiled-code checks
as well as the Octave test suites.

## Accelerated simulation

Like Simulink's Accelerator mode, a model can run as compiled C from Octave
(`accelerate = 'octave'` instead generates Octave code with bit-identical
results and no compiler; see
[RUNTIME.md](RUNTIME.md#generated-octave-runs)):

```octave
result = ob_run (model, 0:0.01:10, struct ('solver', 'rk4', 'accelerate', true));
[result, info] = ob_accelerate (model, 0:0.01:10);   % same, with build details
```

`ob_accelerate` exports the model with `ob_codegen` (without the CSV runner,
with Transport Delay histories sized for the requested times), appends a MEX
gateway and compiles it as `mkoctfile --mex` does (flags `-O2
-ffp-contract=off`; see Builds below). The C code initializes at `t(1)`,
steps through every requested time exactly as `ob_run` does, and returns all
values at once. The
result has the same fields, field order and value shapes as an interpreted
run: `t`, root `values`, `flat_values`, `integration_steps`, `sample_hits`
and `events`, plus the static fields (`order`, `signal_map`, `block_paths`,
`compiled_model`, `inputs`, `sample_times`) taken from an initialized
interpreted context. `test_ob_accelerate` compares fields and values against
interpreted runs, including rectangular matrix states, nested subsystems,
user Functions and a delay feedback model that needs a capacity retry.
See the [validation history](VALIDATION.md) for dated results.

**Result memory.** The MEX gateway writes one column per sample. Assembly
reshapes each block's slice directly, avoiding an extra transpose of the
entire numeric history. For a model with 480 numeric components and 20,000
samples this removes a 76.8 MB temporary array of doubles. Both execution
paths share the cell storage for `values` and `flat_values` when the root
outputs map one-to-one in compiled order. Octave copies on write, so editing
one view leaves the other unchanged. For a subsystem, `values` exposes the
first output and leaves a cell empty when the block has no output.

**Sample hits.** `sample_hits` is rebuilt from the root clock schedule
(`private/ob_accelerate_hits.m`), which is the same in both runs: explicit
root clocks hit at their ticks, inherited blocks at every output time, and
an inherited enabled Conditional Subsystem with sampled control also
whenever one of its inner clocks is due, as in `ob_run`. The schedule
replays the engine's rule that every clock whose tick lies within the clock
tolerance of an event is processed there, so a tick that nearly coincides
with an earlier tick of another clock (3*0.1 and 0.3) carries the earlier
time. The tick counts of explicit clocks are checked against the compiled
counters.

**Cache.** Compiled files are stored per user, never in the repository:
`$OB_ACCELERATOR_CACHE` if set, otherwise
`%LOCALAPPDATA%\octave-blocks\accelerator\<Octave version>-<platform>` on
Windows and `$XDG_CACHE_HOME` (or `~/.cache`)`/octave-blocks/accelerator/...`
elsewhere. Each build is named `ob_accel_<key>`, where the key is a SHA-1 of
the generated source, the gateway, the compiler flags and the Octave version,
so any change to the model, its parameters, inputs or settings, or to the
generator gives a new build, and repeated runs reuse it. The source is kept
next to the binary. Builds are compiled under a private name and then given
their cache name with a hard link, which fails instead of replacing a file
that another session stored (and may have loaded) first; where links are
unavailable, the existence check and `movefile` of earlier versions are
used. So concurrent sessions can share the cache. The cache directory is
appended to the end of the Octave path. Within a session, exports are also
remembered by
a digest of the model, options, times and how each Function name currently
resolves (builtin or file), so a repeated run skips export and interpreted
initialization (`info.reused_export`; `clear ob_accelerate` forgets them).
Shadowing a C-mapped builtin with a user file, or removing that file, gives a
new export. With `translate_functions = true` the remembered exports are also
keyed by the path and text of every user Function file and by how the
builtins it calls resolve (see translated user Functions below). A
remembered export fixes the output shapes of user Functions; if an edited
function returns another shape, the export is regenerated once. Delete the
cache directory to remove all builds.

**Builds.** The first build with a toolchain in a cache runs `mkoctfile
--mex --verbose` in the cache folder, with mkoctfile's temporary files in a
private subfolder, and records the commands it echoes: the compile of the
source, the compile of mkoctfile's MEX version source (which defines
`__octave_mex_soversion__`) and the link. The record
(`ob_toolchain_<key>.txt`) and mkoctfile's compiled MEX version object
(`ob_toolchain_<key>.o`) are kept in the cache. Later builds, also in later
sessions, run the recorded compile and link commands with their own file
names in one shell call in the cache folder (`info.compiler` is `'direct'`),
which skips the mkoctfile process, its MEX version compile, the `cd`,
`movefile` and `rehash` calls of the mkoctfile path and their process
starts. The compiler, flags, include and library options and link order are
mkoctfile's own, so the compiled code and the results are the same. The key
is a SHA-1 of the Octave version and platform, the `mkoctfile` function and
driver (path, time stamp and size), the libraries and every environment
variable mkoctfile reads (with `PATH`, which finds the compiler), so a
changed toolchain is recorded again. A new build is found without a
`rehash`: Octave rescans a load-path folder whose time stamp changed when a
name is not found, and `ob_accelerate` calls `rehash` and retries only if
that still misses the new file.

mkoctfile is used, exactly as before, whenever the direct commands are not
available: `OB_ACCELERATOR_DIRECT=0` in the environment, a cache path
containing `%` or `!` on Windows, a toolchain whose echoed commands are not
exactly those three (`info.compiler_note` says why), a mkoctfile that deletes
its MEX version object and source (on Windows it leaves the object behind;
where it deletes both, as expected on Linux, builds stay on mkoctfile, whose
process starts are cheap there), or a recorded command that fails (mkoctfile
then builds the file, and the record and its MEX version object are dropped
and recorded again in the next session; the compiler's messages from the
failed commands are discarded, mkoctfile's build shows them). The first
build's mkoctfile run also retries without `-lsundials_core` for SUNDIALS 6,
as the mkoctfile path always has. Its errors
(`octave_blocks:accelerate_unavailable`) are unchanged. The record holds
commands that the shell runs; like the compiled files beside it, the cache
must only be writable by its user. On Linux and macOS a record is therefore
used, or written, only when the cache folder and the record are owned by the
user and writable by no other user (group write only for the user's own
group); otherwise builds stay on mkoctfile. On the 7700X (Windows), the mkoctfile
path spent 0.2-0.7 s of a 0.53-0.96 s first-call compile outside the
compiler (process starts, `cd` and `rehash`); a direct build runs only the
source compile, the link and one shell.

**Supported subset.**

| Model | Exporter | Solvers |
| --- | --- | --- |
| Flat models: the blocks in the table above, including Transport Delay and Limited Integrator, root inputs, explicit clocks and virtual subsystems | flat `ob_codegen` | `rk4`, `ode45`, `ode15s` |
| Sampled conditional subsystems and multiple-output Functions without continuous states or events | typed `ob_codegen_conditional` | `rk4`, `ode45`, `ode15s` (clock scheduling only) |
| Continuous states in sampled conditional hierarchies without events | typed `ob_codegen_conditional` | `rk4`, `ode45`, `ode15s` |
| `zero_crossings=true` or continuous controls | typed `ob_codegen_conditional` | `rk4`, `ode45`, `ode15s` |
| Function blocks whose function has no C mapping (user `.m` functions, shadowed builtins), in flat models only | flat, through `ob_external_call` | `rk4`, `ode45`, `ode15s` |
| One-assignment scalar user Functions with `translate_functions = true` ([translated](#accelerated-simulation)), in flat models only | flat, compiled to C | `rk4`, `ode45`, `ode15s` |

Adaptive integration with `reltol`, `abstol` or `maxstep` of a class
other than double (`ob_run` then runs Octave's `ode45` in that class), user
Functions anywhere in a typed model (inside or next to a conditional
subsystem, with `zero_crossings=true`, or as a multiple-output Function),
Transport Delays and Limited Integrators in typed models and algebraic loops raise
`octave_blocks:accelerate_unsupported` before anything is compiled; a
missing or failing compiler raises `octave_blocks:accelerate_unavailable`.

**Precompiled engine (`accelerate = 'engine'`, 1.1.0, opt-in).** With
`accelerate = 'engine'` (an `ob_run` and `ob_accelerate` option value)
nothing model-specific is compiled. `private/ob_engine_program` turns the
model into a program of op records, and one model-independent engine MEX
file (`ob_engine_<key>`, C source in `private/ob_engine_source.m`) runs it.
The engine is compiled once per Octave version, platform, MEX extension,
compiler identity and engine source, with the same flags (`-O2
-ffp-contract=off`, plus `-pthread -DOB_ACCEL_PTHREAD` outside Windows) and
the same build machinery as the per-model files (recorded direct commands
with the same toolchain record, or mkoctfile, `OB_ACCELERATOR_DIRECT=0`,
publication by hard link), into the same cache, and reused by every later
model and session. A refused model never builds it. The engine is bound to
its name with `autoload` rather than by adding the cache to the path
(`addpath` rescans every path folder, about 0.15 s), so an engine run leaves
the path unchanged. Old engines are never deleted automatically.

- *Subset (Stages 1 and 2).* Flat models of
  Constant, Time, Step, Gain, Product, Sum, Saturation, Dead Zone, Switch,
  builtin Functions with a C mapping (the unary, binary and array functions
  of the table above), user Functions without a C mapping (evaluated by
  Octave, see *User Functions* below, or with `translate_functions = true`
  computed from their translated C expression, see *Translated Functions*
  below), Integrator, Limited Integrator (bounds, every reset
  mode), Unit Delay, Discrete Integrator, Rate Transition, Transport Delay,
  Scope, Inport and Outport blocks and root Inports (External Input blocks reading the
  `model.inputs` tables: `zoh`, `linear`, `zero_after` and `repeat_step`,
  scalar or matrix, several ports), with virtual subsystems flattened,
  under `rk4`, `ode45` or the [opt-in fixed methods](#additional-fixed-step-solvers)
  (double tolerances for `ode45`). Step times and input knots
  split integration intervals exactly as in the per-model C. Explicit sample
  times (with offsets, several rates, the clock tick counters of
  `ob_c_schedule_lines`), inherited Unit Delays and Discrete Integrators,
  inherited Rate Transition output holds and major-step holds (an
  unprotected Rate Transition into continuous blocks, which bounds every
  `ode45` interval by `maxstep` as `ob_c_major_step` does) are covered.
  Transport Delays (scalar or matrix, a scalar initial output repeated to
  the width) keep the per-model ring-buffer histories, sized exactly as
  `ob_codegen` sizes them (`ob_c_delay_capacity` for the output times, four
  times larger under `ode45`, the same 2^28-byte limit and
  `ob_codegen:CapacityExceeded` message, which `ob_accelerate` words as
  for `accelerate = true`).
- *Capacity reruns.* A run that ends with `OB_DELAY_OVERFLOW` is repeated
  with every history doubled, up to `retries` times (`ob_accelerate`'s
  fourth argument, default 8) and the export size limit, exactly as
  `accelerate = true` regenerates its source; only the program is rebuilt
  (the engine never is), and the enlarged program is remembered for the
  session. `info.delay_capacity` and `info.capacity_retries` equal
  `accelerate = true`'s, and so do the capacity error (after the last
  enlargement, or "cannot be enlarged further (export size limit)") and
  the segment-count error (`OB_DELAY_SEGMENTS`).
- *Contract.* Compiler constant folding can differ across builds. The engine checks known unsupported expressions and its differential suite compares accepted cases. On the tested toolchains the engine targets bit identity with
  `accelerate = true`'s (`isequaln` and the same bit patterns, so `-0`
  and NaN payloads count, in the same field order), except
  `result.solver_options.accelerate` (`'engine'`). Each engine routine is a
  hand port of the C the flat exporter emits (evaluation, `ob_multiply`,
  the input broadcasts, the static-table branch of `ob_read_inputs` and
  `ob_next_input_boundary` from `ob_c_input_lines` (`ob_repeat_tick`,
  `ob_input_upper_bound` with the same `bsearch`, `ob_sample_input`; the
  input-provider branch is unreachable from `ob_accelerate`, whose gateway
  always calls `ob_model_init`, and is not ported), RK4 with and without
  Limited Integrators, the
  Dormand-Prince kernel and its adapter (clamping and level resets),
  `ob_time_close`, `ob_tick_time`, `ob_process_hits`, the reset lines,
  `ob_model_outputs`, init and step with its clock and major-step bounds,
  and the Transport Delay support of `ob_c_delay_lines`: history output,
  record, prune and merge, the delay interval with its jump candidates,
  Step, input and jump splits and segments no longer than the shortest
  delay, the RK4 segment integrator seeded with the segment's initial
  values, the `ode45` adapter that records accepted interior points, and
  the success-path commit of the histories), operation by operation; the Dormand-Prince tables are spliced from
  `ob_c_ode45_lines`, and a program without user Functions runs on a new
  worker thread exactly like the gateway's, so the floating-point
  environment is the same (for one with user Functions see below).
  `test_ob_engine` checks the identity on its corpus and fails when an
  emitter section the engine mirrors changes (digest gate).
- *Compiler identity.* The engine key includes the C compiler (mkoctfile's
  `CC`, the file its program resolves to on `PATH`, and its
  `-dumpfullversion` or `-dumpversion` and `-dumpmachine`, run with `CC`'s
  own arguments such as `gcc -m64` or `ccache gcc`). For a `CC` that is a
  single program the probe runs once per toolchain; its result is kept in
  `ob_engine_compiler_<key>.txt` in the cache (keyed like the toolchain
  record) and reused while the compiler file's time stamp and size are
  unchanged. A `CC` with arguments is probed again in each session (a
  wrapper's time stamp says nothing about the compiler behind it), with the
  same identity, so its engine is still reused. If the compiler cannot be
  identified, the engine is keyed to the session (`OB_ENGINE_SESSION`),
  never reused by a later session, and the warning
  `octave_blocks:accelerate_engine_compiler` says so once. Identity is
  claimed for the toolchain that built both files: per-model files in the
  cache are not keyed by the compiler version, so after an in-place
  compiler upgrade, clear the cache.
- *Private cache (outside Windows).* The engine's name is the same for
  every model and can be computed by anyone with the same toolchain, so a
  file planted under it in a shared folder would be loaded. Outside Windows
  the engine is therefore looked up, built and loaded only when the cache
  folder is owned by the user and not writable by other users, every folder
  above it (before and after resolving symbolic links) is the user's or
  root's and not writable by others unless sticky (like `/tmp`), any
  symbolic link on the way belongs to the user or root, and the engine file
  is private to the user (a compiler record that is not is ignored and
  probed again). Otherwise the run raises
  `octave_blocks:accelerate_unavailable` naming the offending folder or
  file (set `OB_ACCELERATOR_CACHE` to a private folder). This covers the
  `/tmp/octave-blocks/...` fallback used when `~/.cache` is not writable
  and a shared `OB_ACCELERATOR_CACHE`.
- *Program validation.* The engine checks every program before it runs:
  classes and sizes of the tables, every offset and count against the
  value, state and constant sizes (64-bit arithmetic), single assignment
  in execution order (each value written once, read only after it is
  computed, all computed), the initial-state table (disjoint ranges
  covering every state), the continuous table (disjoint ranges; Limited
  Integrator entries with bounds in the constant pool and a reset entry
  for a level reset), the clocks and inherited discrete states (blocks
  increasing, known kinds, finite positive periods, offsets in [0,
  period), the `ob_time_close` bound exactly when there is a clock, finite
  and nonnegative: it is 0 when `min (periods) / 16` underflows, as in the
  per-model C), the
  holds (a major-step hold needs a clock), the resets (known modes) and
  the input tables (knots and values inside the constant pool, knots
  finite and nondecreasing, values finite, flags 0 or 1, a repeating table
  `zoh` without `zero_after` with a finite positive step; input records
  inside the input buffer) and the Transport Delays (widths of 1 to 2^27,
  an input width of 1 or the width, source and initial output inside the
  values and the constant pool, capacities of at least 2 whose histories
  follow each other, at most 2^28 history bytes, finite positive delays
  and `delay_shortest` their minimum; delay records naming a delay of
  their width) and the user Functions (`ext` entries naming a block, with
  at least one argument (the call scratch is sized from the widest
  Function) and a nonnegative output shape, one `ext_args` column
  per argument inside the values, one valid function name each; external
  records naming an entry, with its output size, whose arguments are
  computed before them) and the translated Functions (translated records
  with one value, naming an `ext` entry with a 1x1 output and 1x1
  arguments computed before them, and a `vm` range whose code has known
  ops, literals inside the constant pool, inputs among the arguments, C
  calls 1 to 18, arguments 0 where an op has none, no stack underflow, at
  most 256 stack slots and one value at the end; `folds` rows of the
  translated power, 1, with no NaN). A
  bad program raises `octave_blocks:accelerate_engine_program`; it is
  never run.
- *Refusals.* Every model `accelerate = true` refuses is refused too, with
  the same identifier, and with the same message when its block types are
  in the subset (the shared front end: algebraic loops, shapes, Function
  arity, non-double adaptive tolerances). The engine also refuses, with
  `octave_blocks:accelerate_unsupported` and a message that starts
  "ob_accelerate: model is outside the accelerate='engine' subset:",
  models that need the typed exporter (conditional subsystems,
  multiple-output Functions, `zero_crossings = true`, continuous
  controls); `ode15s`; any other block
  type (defensive: `ob_accelerate_plan` refuses them first) and an explicit sample time on a block other
  than a Unit Delay, Discrete Integrator or Rate Transition (defensive); a Function
  whose C expression the engine does not know (a guard against emitter
  changes); a translated Function whose C expression is outside the
  engine's expression grammar (a guard against translator changes); more
  than 2^27 signal values; a block with an empty output (a user Function
  that returns an empty matrix); and models that break the constant-libm rule
  or the translated-power rule below. The table lists every reason in the
  order the builder checks them (the first one met is raised); each
  message starts with the prefix above.

  | Code | Reason |
  | --- | --- |
  | R1 | "conditional subsystems, multiple-output Functions, zero_crossings = true and continuous controls need the typed exporter, which the engine does not cover yet" |
  | R2 | "solver ode15s is not supported (rk4 and ode45 only)" |
  | R3 | retired (user Functions run from Stage 2 increment D) |
  | R4 | "block <path> type <type> is not supported yet" (also "... with an explicit sample time ..."; defensive) |
  | R5, R6, R7 | retired (root input tables, explicit sample times, Rate Transition holds run from Stage 2) |
  | R8 | "Function '<name>' (block <path>) maps to the C expression <expression>, which the engine does not implement" |
  | R9 | "Function '<name>' (block <path>) would call the C library on a value that is constant at compile time, or constant on some paths, in the per-model C (from block <path>); GCC may evaluate that call itself, so the engine could differ from accelerate=true in the last bit (constant-libm rule)" |
  | R10 | "the model has <n> signal values, more than the engine's limit of 134217728" |
  | R14 | "block <path> (<type>) has an empty <rows>x<cols> output; the engine needs signals with at least one element" (a user Function that returns an empty matrix, and the blocks it feeds; the first in execution order) |
  | R11 | "Function '<name>' (block <path>) was translated to the C expression <expression>, which the engine does not implement" |
  | R12 | "Function '<name>' (block <path>) raises to a power in its translated C where the exponent may be -1, 0, 1 or 2 (or: the base may be 1 and the exponent is not constant) at compile time in the per-model C; GCC may then replace the C library call by an expansion that the library does not match, so the engine could differ from accelerate=true in the last bit (translated-power rule; translate_functions = false avoids it)" |
  | R13 | "Function '<name>' (block <path>) raises <a> to the power <b> in its translated C, which GCC may evaluate exactly as <value> in the per-model C, but this C library returns <value>; the engine could differ from accelerate=true in the last bit (constant-libm rule)" |

  The shared front end comes first (the same identifier and message as
  `accelerate = true`): `ob_accelerate_plan` and the class and shape check
  of user Function values at `t(1)`. The builder then checks R1, R2, R4,
  the shapes of `ob_c_shapes` (`accelerate = true`'s message), R10, R14,
  the Transport Delay size limit (`accelerate = true`'s message), and R8,
  R9, R11 and R12 per block in execution order. R13 is the documented exception: the
  engine decides it after its lookup (which may build the
  model-independent engine once) and before it runs anything, and the
  program is not remembered.
- *Constant-libm rule.* The per-model C knows Constant, Step, Saturation,
  Dead Zone and Switch parameters at compile time, and GCC may evaluate a C
  library call on a constant operand itself, correctly rounded, where the
  engine calls the library at run time, whose result may differ in the last
  bit. Each value is classified as constant, constant on some path of the
  per-model C (Integrator, Step, Saturation and Dead Zone outputs, the
  state-like outputs of Limited Integrators, Unit Delays, Discrete
  Integrators and Rate Transitions, root inputs (a static knot table: a
  table literal for a single knot, before the first and after the last
  knot, 0 under `zero_after`), Transport Delay outputs (the literal
  initial output while the history is empty or before start + T), `sign`,
  Switch with a constant data input, `min`/`max` with a constant operand,
  arithmetic on such values; Time as well when the model has a Step block
  or a root input table, see below), or dynamic (Time otherwise, user
  Function outputs and what depends on them on every path; the output
  times are a run-time argument, and Octave computes a user Function at
  run time). Time is constant on some path when a literal time reaches the
  evaluation: a Step's `left && time == T` branch and its split ends
  (`time = T`), and an input table's knots (the one-knot and `zero_after`
  comparisons, knot split ends such as the first knot). GCC threads the
  evaluation along such a branch and folds a C library call on time there:
  in a reduced fuzzer model (three Integrators `x' = g x + tanh (t)`, a
  Switch of `x1` and `t`, a Step at `0.77705892005121802` connected to
  nothing, `rk4`) the per-model C stored the folded `tanh (T)`
  (`0x3fe4d51e2a7164d9`; the library gives `...d8`) on the Step branch,
  and `x2` differed in the last bit at `t = 0.82736645829487565`. A C
  library call on time, or a translated power of it, is then refused (R9
  or R12, from the first Step or External Input block); one on a user
  Function of time is not. State-like
  outputs count as constant on some path because on the initialization
  path (`ob_model_init_inputs`) every state is the literal initial
  condition (a Limited Integrator's clipped one), and a Rate Transition
  without a hit outputs its literal initial value: in small models GCC
  inlines the evaluation there and folds the
  call (on Windows with MinGW-w64 gcc 15.2, `x' = sin (x)` with `x(0) =
  0.45096773443085603` gave a different first sample), and whether it
  inlines depends on the model's size. So a C library call on a state
  alone (`sin (x)`) is refused, while one on a state combined with time
  (`sin (x + t)`) is not. `sin`, `cos`, `tan`, `asin`, `acos`, `atan`,
  `sinh`, `cosh`, `tanh`, `exp`, `log` and `log10` of a constant or
  path-constant value, and `power`, `atan2` and `hypot` with such an
  operand, are refused. `sqrt`, `abs`, `floor`, `ceil`, `round`, `sign`,
  `uminus`, the arithmetic operators, `min`, `max`, `sum` and `vec` are
  exact (or correctly rounded in both cases) and never refused. Evidence
  (Octave 11.3.0, MinGW-w64 gcc 15.2, `-O2 -ffp-contract=off`): a model
  Time, then a seed block whose output starts at `0.45096773443085603`,
  then `sin`, gave the GCC-folded first sample `0.43583672396457523` (the
  library gives `0.43583672396457518`) with `accelerate = true` for an
  Integrator and for an inherited Unit Delay or Discrete Integrator, but
  the library's value for an explicit one, a Transport Delay, a Limited
  Integrator and an External Input: GCC's inliner decides, which the
  program cannot predict, so every state-like output is constant on some
  path. The folded and the library values also differ in the last bit for
  `cos (0.43198688006462294)`, `atan (0.43870136278481109)`,
  `tanh (-1.0012397478936106)` and `exp (-1.9710700247059649)` (a literal
  versus a volatile C probe); `test_ob_engine`'s probes keep these cases.
  GCC's sign and absolute-value rewrites (`cos (-x)` to `cos (x)`,
  `-sin (x)` and `sin (-x)`, `pow (-x, 2k)`, `hypot (-x, y)`, `cos (fabs
  (x))`) are not refused: on this C library `sin`, `tan`, `asin`, `atan`,
  `sinh` and `tanh` are exactly odd, `cos` and `cosh` exactly even,
  `pow (-x, 2|4|10)` equals `pow (x, ...)`, `hypot` ignores both signs and
  `atan2 (-y, x)` is `-atan2 (y, x)` (4e6 random inputs over all ranges,
  no exception), and the engine's `'probe'` entry checks the odd and even
  relations on every platform.
- *Translated Functions (Stage 2 increment E).* With `translate_functions
  = true`, a user Function that `ob_function_translate` turns into a C
  expression, with 1x1 inputs and output in the compiled model, is
  computed by the engine as the per-model C computes it: the builder parses
  the exact expression `ob_codegen` compiles (`ob_function_translate`'s
  grammar: fully parenthesized `(A op B)` and `(-A)`, `%.17g` literals
  (each must print back to its own text), `ob_in[k]`, `sin` ... `round`
  calls, the `sign` template with three identical operands, `atan2` and
  the helpers `ob_tr_pow`, `ob_tr_min`, `ob_tr_max` and `ob_tr_hypot`)
  into postfix code for a stack machine (`vm`, 2 x L {op, arg}: 1 literal
  (a pool offset), 2 input k, 3 to 6 `+ - * /`, 7 negation, 8 C call 1 to
  18 (`sin cos tan asin acos atan sinh cosh tanh exp log log10 sqrt fabs
  floor ceil round` and the `sign` template), 9 `ob_tr_pow`, 10
  `ob_tr_min`, 11 `ob_tr_max`, 12 `ob_tr_hypot`, 13 `atan2`; at most 256
  stack slots), in the C operands' left-to-right order. A translated
  record evaluates it on the block's sources and, when the value is NaN or
  Inf, calls the Octave function through the host with the same
  arguments, as the per-model block does (the same calls in the same
  order). The helpers are `ob_codegen`'s, verbatim. A text outside that
  grammar is refused (R11). `info.translated_functions` and
  `info.external_functions` then equal `accelerate = true`'s. Every node
  of the expression is classified as above: a literal is constant, an
  input has its source's class, `+ - * /`, negation, `sqrt`, `fabs`,
  `floor`, `ceil`, `round` and `sign` keep the class of their operands,
  `min` and `max` are constant on some path when either operand is, and
  the C calls 1 to 12, `atan2` and `hypot` on an operand that is not
  dynamic are refused (R9, from that operand's block, or the Function
  block for a literal).
- *Translated-power rule.* GCC `-O2` expands `pow (x, c)` for a visible
  integer constant `c` in -1 to 2 (`x * x`, `1 / x`, `x`, `1.0`;
  `gimple_expand_builtin_pow`) and folds `pow (1, y)` and `pow (x, 0)` to 1
  whenever the constant is visible to it (after inlining the static
  `ob_tr_pow` or by constant propagation, which the program cannot
  predict), and the library does not match those expansions: `pow (x, 2)`
  differs from `x * x` for 10281 and `pow (x, -1)` from `1 / x` for 10200
  of 2e7 uniform `x` in [-10, 10] (`pow (x, 1)`, `pow (x, 0)` and
  `pow (1, y)` matched in all). Other exponents (3, 10, 0.5, 1.5, -2, ...)
  are not rewritten without `-funsafe-math-optimizations`. So the builder
  keeps, for every value that is constant (on some path), the set of
  values it may have there (Constant values, Step levels, initial
  conditions of the state-like blocks, a Limited Integrator's bounds, an
  External Input table with 0 under `zero_after`, a Rate Transition's
  initial value and its input's set, copied through Scope, Inport, Outport
  and `vec`; a constant expression node has its own value; any other
  constant-on-some-path value has an unknown set), and an `ob_tr_pow (a,
  b)` is refused (R12) when `b` is not dynamic and may be -1, -0, 0, 1 or
  2 (or its set is unknown), or when `a` is not dynamic and may be 1 (or
  its set is unknown) while `b` is dynamic. When neither is dynamic, every
  pair of their sets must be an exact power (otherwise R9): an integer
  exponent `k` with `|k| <= 2147483646` outside -1 to 2, a base that is
  not NaN, and either a zero or infinite base (C99 Annex F) or a base
  `s * m * 2^e` (`m` odd) with `k >= 3` and `m^k < 2^53`, or `k <= -2` and
  `m = 1`, the exact value a finite normal double. GCC folds such a power
  to that exact value, so the program lists each pair as a fold row
  (`folds`, 4 x F {1, a, b, exact value}, without duplicates), and before
  it runs anything the engine computes every fold row with its own
  `ob_tr_pow` and compares the bits: a library that differs stops the run
  with status 11 (the row and the library's value), which `ob_accelerate`
  raises as R13. The mackey benchmark's term `0.2 * z ./ (1 + z.^10)` with
  `z` a Transport Delay output (initially 0.5) has the fold row
  `[1 0.5 10 0.0009765625]` (the library returns exactly `0x1p-10`).
  Builtin (not translated) Functions keep the constant-libm rule: `power`,
  `atan2` and `hypot` with any operand that is not dynamic are refused.
- *No fallback.* A refused model is an error (`ob_run` rethrows it, as for
  `accelerate = true`); `'auto'` never uses the engine. To fall back, catch
  the identifier and run again with `'auto'` (per-model C, then
  interpretation):

  ```octave
  try
    r = ob_run (m, t, struct ('accelerate', 'engine'));
  catch err
    if (! strcmp (err.identifier, 'octave_blocks:accelerate_unsupported'))
      rethrow (err);
    endif
    r = ob_run (m, t, struct ('accelerate', 'auto'));
  end_try_catch
  ```

- *Errors at run time* (nonfinite signals, ode45 step failure, more than
  1e6 delay segments in one output interval, an error inside a user
  Function) raise `octave_blocks:accelerate_runtime` with the per-model
  message; a history that still overflows raises
  `octave_blocks:accelerate_capacity` as above, and a user Function value
  of another class or shape, or a nonfinite one, raises
  `octave_blocks:accelerate_unsupported` with `accelerate = true`'s
  message.
- *User Functions (Stage 2 increment D).* A Function block without a C
  mapping (the plan's `ids`, in plan order) is evaluated by Octave, as in
  the per-model build: before the program is built, the model is
  initialized in an interpreted context (`ob_accelerate_statics`, which
  calls each user Function once at `t(1)`), and each block's value there
  fixes its output shape, with `accelerate = true`'s check and message
  (`ob_accelerate_shapes`: a real double matrix). The program lists the
  Functions (`ext`: block, arity, output rows and columns; `ext_args`:
  value offset, rows and columns of each argument, the block's sources in
  port order; `names`) and an external record evaluates one. The engine's
  host is the gateway's (`ob_accel_serve`, ported with only the table
  substitutions): each argument is copied into a new array, a non-scalar
  one again through `private/ob_accelerate_call.m` into storage Octave
  owns. Calls go through the helper under the trap flag so an error
  is captured on the first invocation. An error raises
  `OB_EXTERNAL_ERROR` (`octave_blocks:accelerate_runtime`, "Function
  '<name>' failed (OB_EXTERNAL_ERROR): <message>"); another class, a
  complex value or another shape `OB_EXTERNAL_SHAPE`, and a NaN or Inf
  element `OB_EXTERNAL_NONFINITE` (both `octave_blocks:accelerate_unsupported`
  with the gateway's text and the time and sample); the first failing
  Function is reported. A program remembered in this session that meets
  `OB_EXTERNAL_SHAPE` (the function may have been edited) is rebuilt once
  from a fresh initialization, at the same Transport Delay capacity, as
  `accelerate = true` regenerates its source. The engine takes the helper
  as a third argument exactly when the program has user Functions.
- *Threads and callbacks.* Octave code may run only on Octave's thread. The
  gateway runs small models there and posts each call from its worker
  thread to Octave's thread in larger ones (more than 256 KB of estimated
  stack); the engine keeps nothing model-sized on its stack, so it runs
  every program with user Functions (translated ones included) on Octave's thread (the trap flag set
  first; every buffer is allocated before the run, so a failed call never
  unwinds through the simulation) and every other program on the worker
  thread as before. Either way, every call is made on Octave's thread, in
  the same order with the same inputs (`test_ob_engine` compares the call
  sequences bit for bit, rejected `ode45` steps included). The arithmetic
  is the same on both threads: the MXCSR control bits (rounding, flush to
  zero, denormals are zero, exception masks) are equal on Octave's thread
  and on a new thread (on Windows the two registers differ only in a status
  flag), the x64 C library does not depend on the x87 control word (which
  differs), and the C library gave identical results for 16 functions on
  2e5 inputs on both threads. The engine's diagnostic entry
  `s = ob_engine_<key> ('probe', x)` (`x` a real double row) keeps this
  checked on every platform: it returns the results of `sin`, `cos`, `tan`,
  `asin`, `acos`, `atan`, `sinh`, `cosh`, `tanh`, `exp`, `log`, `log10`,
  `sqrt`, `pow (x, 3)`, `pow (x, 10)`, `atan2 (x, 0.7)` and `hypot (x, 0.7)`
  computed on Octave's thread (`main`, 17 x `numel (x)`) and on a worker
  thread created as the gateway creates it (`worker`), the rounding mode
  (`fegetround`) and the MXCSR control bits (`_mm_getcsr` without the six
  status flags; -1 outside x86) of both (`round_main`, `round_worker`,
  `control_main`, `control_worker`); `test_ob_engine` requires identical
  bits over more than 1e5 inputs and the odd and even symmetries of those
  functions.
- *Refusal codes.* `tests/ob_engine_cases.m` names the engine's own
  refusals R1 to R14 of the table above. R3 (user Functions) is retired
  with increment D, as R5, R6 and R7 were before it.
- *info.* `ob_accelerate`'s second output has the per-model fields in the
  same order (`mex` is the engine name, `source` its C file, `cache_hit`
  says whether the engine was already built, `reused_export` whether the
  program came from this session, `exporter` is `'engine'`,
  `external_functions` and `translated_functions` as for
  `accelerate = true`,
  `compile_time` covers the engine lookup or build, `delay_capacity` and
  `capacity_retries` as for `accelerate = true`), followed by `mode`
  (`'engine'`), `program_time` (the program builds, 0 when reused) and
  `engine_compiler` (the compiler identity in the key). `ob_run`'s info
  reports mode `'engine'` and the engine name as `function`.

**Typed models.** The gateway drives the typed exporter's public root API
(`ob_model_init`, `ob_model_step`, `value`, `tick`) exactly like the flat one.
Two things `ob_run` reports are not kept by that exporter, so
`ob_accelerate` instruments its generated source (and rejects a source
whose shape it does not recognize): a root `integration_steps` counter,
incremented for every RK4 segment with active continuous states (the
`ob_shared_rhs` activity guards) and every accepted zero-crossing flow, and
an event log. Each record the C context counts is logged with `ob_run`'s
direction (sign of a continuous control's change, outgoing regime of a
plateau departure, sign of a located crossing), and `result.events` is
rebuilt from the exporter's guard inventory (`ob_c_event_inventory`: public
path, type, channel, side, boundary; `private/ob_accelerate_events.m`). The
generated crossing loop already applies `ob_run`'s `origin_departures` rule.
Each zero-crossing search step is numbered (a call at the start of each pass
of `ob_integrate_events`' loop), and every record carries its step: within
one step the C records continuous-control changes before plateau departures
while `ob_run` lists the departures first, so the records of each step are
ordered departures, changes, crossings, the crossings in time order (a
departure from zero at the search origin before another guard's crossing
bisected just after it; the C counts them in guard order and keeps the
latest time as `last_event_time`); records of different steps keep
their order (a change that ends one step stays before a departure that the
next step finds at the same instant). `test_ob_accelerate` has a model of
each kind. The C counters are never changed. Exporter hooks that would replace this
instrumentation are proposed for the conditional track. A `Multiple
Function` core in `flat_values` is the cell of its outputs, as in `ob_run`.
A `Conditional Subsystem` core is the interpreted child context in
`ob_run`; the compiled child context stays in C, so the accelerated core is
`struct ('outputs', {...})`, the held outputs (equal to the interpreted
context's `outputs`, and to the Conditional Output proxies).

**User Functions.** For a Function block without a C mapping the export
calls `ob_external_call (index, inputs, output)` (accelerated builds only;
standalone exports keep rejecting such blocks). Its output shape is the
block's value at `t(1)` in the initialized interpreted context, which must
be a real double matrix. Only Octave's main thread may evaluate Octave code,
so a model whose estimated stack need is at most 256 KB runs on the main
thread (a thread handshake per call cost several times the call itself);
larger models keep the simulation thread, which posts each call and waits.
Octave lends a non-scalar `mexCallMATLAB` argument's buffer to the function,
so each non-scalar input is first copied into an array Octave owns (through
the same helper). The gateway invokes `private/ob_accelerate_call.m` once per
evaluation to return either the value or the error message. The result must be a real double matrix of the compiled
shape. An error inside the function fails the run with that message
(`OB_EXTERNAL_ERROR`, `octave_blocks:accelerate_runtime`, as `ob_run`
fails); a result of another class, a complex value or another shape
(`OB_EXTERNAL_SHAPE`), or one with a NaN or Inf element
(`OB_EXTERNAL_NONFINITE`: `ob_run` keeps such values, for example in a Scope,
but the compiled model stops on any nonfinite signal) raises
`octave_blocks:accelerate_unsupported`, so `accelerate='auto'` reruns it
interpreted. User Functions are accelerated in flat models only: the typed
exporter maps every Function to C math (`ob_c_function`), so a user Function
in a model that needs it is unsupported. An interrupt (Ctrl-C) inside the function
unwinds out of the MEX file; on the simulation-thread path the waiting
thread then stays blocked, harmlessly, until Octave exits.

**Translated user Functions (opt-in).** With the solver option
`translate_functions = true` (default `false`; 1.1.0), an accelerated run
compiles simple user Functions to C instead of calling Octave, which removes
the per-call cost that dominates models such as Mackey-Glass:

```octave
[result, info] = ob_accelerate (model, t, struct ('translate_functions', true));
info.translated_functions   % Function blocks computed in C
info.external_functions     % Function blocks evaluated by Octave at every evaluation
```

A Function block is translated when all of the following hold; otherwise it
silently keeps the Octave call described above, so the option never makes a
model fail to build:

- its name resolves (as `ob_runtime_eval` resolves it: by name, from
  `inst/private`) to a user `.m` file outside the package: not a builtin,
  command-line, compiled (`.oct`, `.mex`), private, class or package
  function, and no `@double` method of that name is on the path (Octave
  would call the method for double inputs);
- the file's only code is the header with one output and at least one plain
  input name (no `varargin`, `varargout`, `~` or defaults) and one
  assignment `OUT = EXPR;` ending with a semicolon, optionally followed by
  `end` or `endfunction`; comments, block comments and blank lines are
  allowed, while subfunctions, `persistent`, `global`, control flow,
  further statements, strings, transposes and `...` continuations are not;
- `EXPR` uses only decimal literals (no imaginary, hexadecimal, binary or
  `d` exponent forms), the input names (not indexed), binary `+ - * / .*
  ./ ^ .^`, unary `-` and `+`, parentheses and calls of the builtins that
  Function blocks map to C (the unary and binary names above, `min` and
  `max` with two arguments) with matching arity, each of them the builtin
  itself: not shadowed by a file on the path, by a command-line function,
  by a `private` function next to the user file, or by a `@double` method;
  `nargin`, `pi`, `Inf` and other names are not translated;
- the block has as many inputs as the function declares, and every input and
  the output are 1x1 in the compiled model (checked in the export), so matrix
  and element operators are the same operation.

The C expression follows Octave's precedence and associativity
(`oct-parse.yy`): `+ -` below `* / .* ./`, below unary minus and plus,
below `^ .^`, every binary operator left-associative. So `-2^2` is -4,
`2^3^2` is 64, `a/b/c` is `(a/b)/c` and `2^-1` is 0.5; a signed
exponent followed by another power (`2^-1^2`) is not translated. The C is
fully parenthesized in Octave's evaluation order, literals round-trip
(`%.17g`) and calls use the mapped C functions; powers (`^`, `.^`,
`power`), two-argument `min` and `max` and `hypot` use small helpers of
the export (`ob_tr_pow`, `ob_tr_min`, `ob_tr_max`, `ob_tr_hypot`) that
equal `pow`, Octave's `min` and `max` and `hypot` but return NaN for a
NaN operand (`ob_tr_pow` also for a negative base with a non-integer
exponent), so that no NaN inside the expression becomes a finite value.
`ob_bench_mackey_term` (`y = 0.2 * z ./ (1 + z.^10);`) becomes
`((0.20000000000000001 * ob_in[0]) / (1.0 + ob_tr_pow(ob_in[0], 10.0)))`.
Arithmetic is the same IEEE double arithmetic, but the C library's `pow`,
`exp`, `atan2` and other functions may round differently from Octave in
the last bits, exactly as for builtin Function blocks mapped to C.

When the C value of a translated block is NaN or Inf, that evaluation calls
the Octave function instead, through the same host call as an untranslated
block. This covers every C domain error where Octave's value is complex
(`sqrt`, `log` or `log10` of a negative number, `asin` or `acos`
outside [-1, 1], a negative base to a non-integer power): `abs (sqrt (x))`
at x = -4 gets Octave's 2, `max (x ./ x, 0)` at x = 0 gets Octave's 0, and
a NaN, Inf or complex Octave value ends the run exactly as without the
option (`OB_EXTERNAL_NONFINITE` or `OB_EXTERNAL_SHAPE`, raised as
`octave_blocks:accelerate_unsupported`, so `'auto'` falls back to
interpretation). Only finite C values are used without Octave.
The interpreted initialization still runs as before (static result fields
and Function output shapes). Each translated block's C carries a comment
with the SHA-1 of the file's path and text, so the compiled file's key
changes with them (an edit of a comment recompiles once), and the
session's remembered exports are keyed by the same digests and by whether
each translation succeeded, so editing, moving or shadowing a function, or
shadowing a builtin it calls, is never served a stale translation.
`test_ob_accelerate_translate` checks the Mackey-Glass term (bit-identical
to the Octave call), the fallbacks, these keys and the precedence rules
against Octave's own evaluation, and the NaN cases against the Octave
call. The option applies to flat models only
(user Functions remain unsupported in typed models), has no effect on interpreted runs or on standalone
`ob_codegen` exports (which have no host, so user Functions remain
`ob_codegen:Unsupported`), and is not exposed by the command API (`sim`,
`set_param`) or the editor's settings dialog, which rebuild the options
without it. `ob_save_model` writes it only when it is true. With the
default `false` nothing is read or translated and the generated source,
the build keys and the results are those of earlier releases.

Transport Delay histories have a fixed compiled capacity (see below). If a
run fills one (`OB_DELAY_OVERFLOW`), typically because delayed
discontinuities keep multiplying through feedback, `ob_accelerate` rebuilds
the model with every history doubled and runs it again, up to 8 times and
within the 256 MB export limit (`info.capacity_retries` counts the rebuilds;
the enlarged build is reused for later calls in the session). If the history
still overflows, it raises `octave_blocks:accelerate_capacity`.

With `accelerate='auto'`, `ob_run` falls back to interpretation for exactly
these three errors (unsupported, unavailable, capacity). Other failures of
the compiled model (`OB_NONFINITE`, `OB_DELAY_SEGMENTS`, `OB_STEP_FAILED`,
`OB_EVENT_ERROR`, `OB_EXTERNAL_ERROR`) raise
`octave_blocks:accelerate_runtime` in both modes; the segment limit uses
`ob_run`'s wording. Generated code rejects nonfinite signals, so a model
whose C-mapped blocks produce complex or infinite values (`sqrt(-1)`,
`log(0)`), which an interpreted run may pass to a Scope, fails when
accelerated, also with `'auto'`. Only nonfinite results of user Functions
fall back (see above), also those of translated ones, which Octave then
evaluates.

A fallback is never silent. Every `ob_run` result has `accelerated` (true
when the compiled model produced it) and `accelerate_fallback`: empty, or,
after `'auto'` interpreted the model, a struct with the `identifier` and
`message` of the accelerator error. `sim` in an accelerator mode also notes
the fallback in `SimulationMetadata.ExecutionInfo`.

`info` reports `mex`, `source`, `cache`, `cache_hit`, `reused_export`,
`exporter` (`flat` or `typed`), `external_functions` (the Function blocks
evaluated by Octave at every evaluation, one name per block),
`translated_functions` (those compiled to C by `translate_functions`, one
name per block, which call Octave only for a NaN or Inf C value; empty by
default), `generate_time`
(export and hashing), `compile_time` (the build on the first call, 1.3-1.5 s
with mkoctfile in the measurement below),
`run_time` (the compiled simulation), `assemble_time`, `delay_capacity`,
`capacity_retries`, `compiler` (`'direct'` or `'mkoctfile'` for a new build,
empty when cached) and `compiler_note` (why a build was not direct). The
context is heap-allocated (`mxMalloc`) and the simulation runs on a worker
thread with a 64 MB reserved stack, because evaluation and the integrators
keep value-sized arrays on the stack (small models with user Functions run
on the main thread, see above). On Windows the gateway declares the few
kernel32 thread and event functions it calls
(`CreateThread`, `CreateEventA`, `SetEvent`, `WaitForSingleObject`,
`WaitForMultipleObjects`, `CloseHandle`) with their types and constants,
copied exactly from the mingw-w64 headers, instead of including
`<windows.h>`, whose parsing took about 0.3 s of a first compile. The MEX gateway
is verified with the Octave 11.3.0 MinGW toolchain on Windows and, through
POSIX threads, with gcc on Linux (Octave 11.1.0 and 11.3.0; the accelerator
stage and the release smoke test, [VALIDATION.md](VALIDATION.md)).

`tests/benchmarks/benchmark_ob_accelerator.m` times accelerated against
interpreted runs (interleaved) on the shared benchmark set, reports export
and compile time separately, and adds the recorded Simulink times and
outputs from `tests/reference/simulink-benchmark-reference.json`;
`test_ob_simulink_benchmarks` also checks every accelerated case against
Simulink with the interpreted tolerances and diagnoses.

Measured on 2026-11-30 at commit `3dd5fb8` (the 1.0 candidate) on an AMD
Ryzen 7 7700X (16 logical processors), Windows 11 Home 10.0.26300, GNU Octave
11.3.0 and its gcc 15.2.0, with nothing else running:
`benchmark_ob_accelerator (5)` in five separate Octave processes, combined
by `summarize_accelerator`. Each figure is a median: first-call export and
compile over the five runs, interpreted over 10 runs and warm accelerated
over 35 calls per case. The raw runs, the environment and the summary are in
[tests/benchmarks/accelerator-20261130/](../tests/benchmarks/accelerator-20261130/).
The Simulink columns are Simulink 26.2's recorded medians
(`reference_ob_simulink_benchmarks`, recorded on the MATLAB machine, so
compare them only roughly).

| Case | Interpreted | Accelerated (warm) | C simulation | Export + first compile | Simulink `sim()` | Fast Restart |
| --- | --- | --- | --- | --- | --- | --- |
| `oscillator_rk4` | 1.26 s | 11.5 ms | 0.96 ms | 0.09 + 1.25 s | 112 ms | 43 ms |
| `oscillator_ode45` | 0.98 s | 6.1 ms | 1.0 ms | 0.06 + 1.26 s | 99 ms | 30 ms |
| `dde_rk4` | 0.96 s | 6.2 ms | 1.3 ms | 0.06 + 1.37 s | 105 ms | 30 ms |
| `dde_ode45` | 0.98 s | 6.2 ms | 1.1 ms | 0.07 + 1.43 s | 97 ms | 26 ms |
| `mackey_rk4` | 5.44 s | 94.5 ms | 82 ms | 0.07 + 1.39 s | 113 ms | 36 ms |
| `mackey_ode45` | 4.73 s | 68.3 ms | 65 ms | 0.07 + 1.46 s | 106 ms | 46 ms |
| `conditional_rk4` | 1.53 s | 12.9 ms | 1.0 ms | 0.11 + 1.25 s | 129 ms | 31 ms |
| `linear10_rk4` | 1.07 s | 13.8 ms | 1.4 ms | 0.07 + 1.25 s | 107 ms | 31 ms |

This benchmark predates adaptive event export. Eight of the nine cases
ran compiled and matched their interpreted runs (largest scaled error
8.3e-13), with speedups of 58–161 times. The table has no compiled timing
for `control_zc_ode45`. Apart from Mackey-Glass, warm calls took
6-14 ms, below Simulink's recorded warm Normal-mode `sim()` (97-129 ms) and
its Fast Restart (26-43 ms); most of such a call is Octave-side work (export
digest, result assembly; a Conditional Subsystem's per-sample core structs
are built in one vectorized step), since the compiled simulation itself
takes about 1 ms. The Mackey-Glass cases spend almost all their time in
about 20000 evaluations of the user `.m` Function (`ob_bench_mackey_term`)
in Octave, and are 58-69 times faster than interpreted but take 0.6-0.8
times Simulink's warm `sim()` and 1.5-2.6 times its Fast Restart, since
Simulink computes the term in a compiled block. Their difference from
Simulink is the documented delay interpolation difference
(`test_ob_simulink_benchmarks`). The first call adds 0.06-0.11 s of export
and 1.25-1.46 s of compilation. These are local measurements of one machine
and do not establish a speed guarantee elsewhere.

## Error identifiers

C export and the accelerator refuse what they cannot run with an identified
error instead of substituting another computation.
`test_ob_error_identifiers` fails on any unidentified `error` call in
`ob_codegen`, its subset checks, `ob_accelerate`, the generated Octave
runs (`ob_octave_codegen`), the accelerator front end (`ob_accelerate_plan`,
`ob_accelerate_shapes`), the engine program builder and source
(`ob_engine_build`, `ob_engine_program`, `ob_engine_source`) and the runtime support check, and on any identifier missing from this table or from
[SIMULINK_API.md](SIMULINK_API.md#error-identifiers).

| Identifier | Raised when |
| --- | --- |
| `ob_codegen:Unsupported` | a block, Function or option is outside the C subset |
| `ob_codegen:InvalidShape` | signal, state or parameter shapes do not fit (state input against its initial condition, Switch data and control, matrix products, broadcasts, Outport shapes) |
| `ob_codegen:InvalidOption` | an `ob_codegen` build option or adaptive solver tolerance has the wrong type or value |
| `ob_codegen:InvalidOutput` | the output path is missing, is not a `.c` file, or its folder does not exist |
| `ob_codegen:InvalidBlock` | a Function block has no function name |
| `ob_codegen:EmptyModel` | the model has no blocks |
| `ob_codegen:CapacityExceeded` | Transport Delay histories would exceed the export size limit |
| `ob_codegen:WriteFailed` | the generated source cannot be written |
| `octave_blocks:accelerate_unsupported` | the model is outside the accelerated C subset (`'auto'` falls back) |
| `octave_blocks:accelerate_unavailable` | no compiler, or the compiled model cannot be loaded (`'auto'` falls back) |
| `octave_blocks:accelerate_capacity` | a Transport Delay history outgrew every compiled capacity tried (`'auto'` falls back) |
| `octave_blocks:accelerate_runtime` | the compiled model failed while running, for example on a nonfinite signal (raised also under `'auto'`) |
| `octave_blocks:accelerate_argument` | `ob_accelerate` is called with an invalid model, time vector or retry count |
| `octave_blocks:accelerate_engine_program` | the precompiled engine (`accelerate = 'engine'`) is given a program that fails its validation (an internal error; the program is not run) |
| `octave_blocks:accelerate_engine_compiler` | (warning) the C compiler could not be identified, so the engine is built for this session only |
| `octave_blocks:accelerate` | a compiled accelerator or engine MEX file is called directly with the wrong arguments (no program, or a time vector that is empty, not real double or not dense; an engine program with user Functions without the call helper, one without them with a helper, or a helper that is not a function handle; an unknown engine entry, or a `'probe'` argument that is not a real double row) |
| `octave_blocks:InvalidOption` | the solver option `translate_functions` is not a scalar 0 or 1, or `accelerate` is not `false`, `true`, `'auto'`, `'octave'` or `'engine'` (every function that normalizes solver options: `ob_run`, `ob_accelerate`, `ob_codegen`, `ob_save_model`, `ob_load_model`, `ob_runtime_init`, the command API and the editor; 1.1.0) |
| `octave_blocks:unsupported_block` | `ob_run` or `ob_codegen` meets a block that is not supported inside a conditional subsystem or with `zero_crossings=true` |
| `octave_blocks:PortShape` | a root dataset, or a signal reaching a subsystem Inport, differs from the shape declared in that model's `port_shapes` (also raised by `ob_run`, `ob_save_model`, `ob_load_model` and the editor) |

## C API

Compile without `OB_STANDALONE` and include the generated source in a host
translation unit:

```c
#include "model.c"

int main(void) {
    ob_model model;
    if (ob_model_init(&model, 0.0) != OB_OK) return 1;
    if (ob_model_step(&model, 0.1) != OB_OK) return 2;
    /* Read model.value[] using the metadata arrays below. */
    return 0;
}
```

Each `ob_model` owns its state and outputs. Instances advance independently.
The stiff solver allocates temporary solver storage on the heap. Host
code controls the output schedule by passing a strictly increasing finite
`next_time` to `ob_model_step`. Every step applies the same continuous/discrete
timing as `ob_run` with the corresponding output times. A shortened final
interval is supported. `ob_model_outputs` recomputes outputs at the current time.

Return codes are `OB_OK=0`, `OB_BAD_ARGUMENT=1`, `OB_NONFINITE=2`, and
`OB_INPUT_ERROR=3`. Typed exports additionally define `OB_EVENT_ERROR=4` for
nonsettling/chattering event regimes or exhausted event-progress limits.
Exports with Transport Delay blocks define `OB_DELAY_OVERFLOW=5` for a full
delay history and `OB_DELAY_SEGMENTS=6` when a gap would need more than 1e6
integration segments (where `ob_run` raises an error). Continuous `ode45` and `ode15s` exports define
`OB_STEP_FAILED=7` for solver failure.
Exports made by `ob_accelerate` for user Functions define
`OB_EXTERNAL_ERROR=8`, `OB_EXTERNAL_SHAPE=9` and `OB_EXTERNAL_NONFINITE=10`.
Initialization and stepping commit the context only on success; failures leave
the previous context intact. Initialize before using a context, and check every return code.
Large models use proportionally large context and stack scratch arrays; host
applications must provide sufficient memory. Without Transport Delays,
`ob_model_init_inputs`, `ob_model_set_input_provider` and `ob_model_step`
each keep a rollback copy of `ob_model`. Large flat models (estimated context above 256 KiB) allocate the copy and output scratch on the heap and return `OB_NO_MEMORY` on failure. Solver stages and typed models still require stack space proportional to the model. With Transport
Delays they roll back in place and need only `OB_DELAY_CORE_BYTES` (the
context without its histories) plus a few value arrays; the CSV runner keeps
its context in static storage.

`OB_BLOCK_COUNT`, `OB_VALUE_COUNT`, and `OB_STATE_COUNT` describe the root flat
graph and its numeric value/state arrays. Conditional child state lives in
separate embedded typed contexts and is not part of the root numeric state
array. For each flat block (zero-based C array index), `ob_block_path[]` identifies its
path, `ob_block_rows[]`/`ob_block_cols[]` describe its shape,
and `ob_block_offset[]` identifies its first element in `model.value[]`.
CSV headers follow the same order, e.g. `b1/2_e1` is element 1 of block 2 inside
subsystem 1. All numeric flat blocks are logged, including boundary ports and scopes.
Conditional and multiple-Function core entries have zero rows/columns and no numeric channel. Internal
core/proxy paths contain zero; `info.signal_map` maps ordinary positive model
paths and output ports to numeric proxies. Inner atomic leaf signals are not
included in the root C value array or CSV.

Octave's returned `info` contains the same paths/shapes/zero-based value offsets
plus `signal_map`, whose output entries are one-based flat block IDs. This maps
logical subsystem output ports to their flattened Outport blocks. Parameters
are compiled constants; regenerate the source after changing them. By default
exported symbols use the `ob_` prefix (`OB_` for macros and enumerators); pass
`struct ('symbol_prefix', 'plant_')` as the fifth build-options argument to
`ob_codegen` to namespace both flat and conditional/event exports so multiple
separately compiled models link into one executable without symbol collisions
(verified by `tests/audit/test_ob_codegen_prefix.m`).
Every export includes `info.typed_conditional`; it is true for conditional
children and false for flat, event-only or multi-output models without them.
Every path also includes `info.zero_crossings` and `info.event_guard_count`,
which are false and zero respectively for ordinary event-off exports.
Their private child symbols have separate generated namespaces; the public
root API retains the `ob_` prefix.
Exports with enabled inner clocks define `OB_CLOCK_COUNT`, `ob_clock_period`,
`ob_clock_offset`, and `ob_clock_path` for the explicit clock tree. Their root
context owns `clock_tick`; child resets do not reset it. Export metadata
provides `info.clock_count` and `info.clocks` with path/rate entries. Temporary
`ob_clock_frame` pointers are function arguments, never retained in a context.
Those metadata fields are also present for flat exports. With no explicit
clocks, the count is zero and the inventory is an empty path/rate struct.
Equal rates on different blocks retain separate entries; this is a per-block
inventory, not a count of distinct period/offset pairs.
All export paths report `info.continuous_state_count`, counting continuous
scalar components across the entire context tree. When continuous children
require a shared solve, generated `OB_CONTINUOUS_COUNT` gives that total;
`OB_STATE_COUNT` continues to describe only the root numeric state array.

## External root input API

Configure root input shapes and default sampled data in Octave before export;
see [INPUTS.md](INPUTS.md). The generated CSV runner and ordinary
`ob_model_init` use those compiled tables. Their ZOH, linear interpolation,
endpoint holds, and knot boundaries match `ob_run`. Root input port data is
packed in numbered-port order, with each port's matrix elements in column
order. `OB_INPUT_PORT_COUNT` and `OB_INPUT_VALUE_COUNT` give the number of root
ports and packed scalar values. The zero-based C arrays `ob_input_offset[]`,
`ob_input_rows[]`, and `ob_input_cols[]` describe each numbered input port.
Octave export `info` includes `input_shapes`, zero-based `input_offsets`, and
`input_value_count` as well.

A host application can replace the tables with a time-dependent provider:

```c
typedef int (*ob_input_provider)(double time, int left, double *values,
                                 size_t count, void *user);
typedef double (*ob_input_event)(double after, double before, void *user);

int ob_model_init_inputs(ob_model *model, double start_time,
                         ob_input_provider provider, ob_input_event event,
                         void *user);
int ob_model_set_input_provider(ob_model *model, ob_input_provider provider,
                                ob_input_event event, void *user);
```

The provider must fill every one of `count == OB_INPUT_VALUE_COUNT` packed
values and return `OB_OK`. It is evaluated at output times and intermediate
RK4 stages. If `left` is nonzero, return the left-hand value at an exact
discontinuity; return the ordinary value when the signal is continuous. All
values must be real finite doubles. Callback errors map to `OB_INPUT_ERROR`;
nonfinite or unfilled entries produce `OB_NONFINITE`.

For discontinuous inputs, the optional event callback must return the earliest
boundary in `(after, before]`, or `before` when there is no earlier boundary.
It must return a finite value strictly greater than `after` and no greater
than `before`; otherwise stepping returns `OB_INPUT_ERROR`. This lets RK4 stop
at host signal discontinuities while preserving the requested output schedule.
The default tables automatically split at all their knots. A custom provider
with a NULL event callback is assumed continuous between caller output times;
the caller may also place every discontinuity on an output time explicitly.

For example, a smooth scalar forcing input `u(t) = t` can be supplied as:

```c
static int forcing(double time, int left, double *values,
                   size_t count, void *user) {
    (void)left; (void)user;
    if (count != 1) return 1;
    values[0] = time;
    return OB_OK;
}

/* After exporting a model with one scalar root Inport: */
/* ob_model_init_inputs(&model, 0.0, forcing, NULL, NULL); */
```

`ob_model_set_input_provider` changes an initialized model's provider and
recomputes its outputs at the current time without advancing state. Passing
`NULL, NULL, NULL` restores the compiled tables. Initialization, provider
changes, and steps commit the context only on success. Callbacks must be
deterministic and avoid side effects: they can run several times per interval,
and changes to caller-owned `user` data cannot be rolled back on failure.
Each instance has its own callback pointers and user pointer; host code is
responsible for the lifetime and thread safety of any shared user data.

Additional generation targets,
parameter tuning, arbitrary Octave-to-C compilation, and deployment
integration remain part of the advanced compatibility work.

Octave simulation can solve selected smooth algebraic loops, but C generation
continues to reject cyclic direct-feedthrough components before replacing an
output file. This restriction also appears in MathWorks' documented algebraic
loop limitations. See [ALGEBRAIC.md](ALGEBRAIC.md) for the supported simulation
scope and reference comparison.

## Transport Delay and Limited Integrator

Both blocks export on the flat path, with rk4, ode45 or ode15s (models without
conditional subsystems, multiple-output Functions or zero crossings). Inside a
conditional subsystem, with `zero_crossings=true`, or alongside blocks that
need the typed conditional/event exporter, export fails before replacing the
output file, as simulation does for the first two cases. The C gate compares
34 such models with `ob_run` (30 rk4, worst scaled error 0; 4 ode45, within
the ode45 tolerance below) and checks history overflow and byte-exact
rollback through the C API.

**Transport Delay.** Each delay keeps a ring buffer of accepted input samples
and reproduces `private/ob_transport_delay.m` and the delay segment loop of
`private/ob_runtime_integrate.m` operation by operation:

- Accepted hits record the right limit of the input; the end of every
  integration segment records the left limit, and an interior segment start
  records the right limit. A discontinuity is two samples at one time.
  Samples a few ulps apart (`same_instant`, the engine's time tolerance with
  the delay as spacing) merge into one instant.
- The output is the initial value before `start + T` and at its left limit,
  where `start` is the first recorded time (kept when old samples are
  pruned). Otherwise it is a cubic Hermite interpolation of the history at
  `t - T`, with slopes from the quadratic through each sample and its
  neighbours, never across a stored jump. A query at a sample's shifted time
  reads that sample exactly, including left limits.
- Samples older than `t - T` are pruned, except the two at or before it that
  interpolation needs.
- At the start of each scheduled interval, stored jumps plus `T` and
  `start + T` become segment boundaries, unless they are the same instant as
  an existing boundary (an output or clock time, a Step time, an input knot,
  another delayed jump). Every gap is then divided into equal segments no
  longer than the shortest delay, so RK4 stages only read recorded history.
  More than 1e6 segments in one gap return `OB_DELAY_SEGMENTS`, where
  `ob_run` raises an error.
- A scalar initial output is broadcast to the input's shape from the first
  sample; a scalar input is expanded to a matrix initial output's shape. As
  in `ob_run`, a scalar-initial delay learns its shape while every such delay
  still outputs its scalar initial value; a later change of shape is
  rejected at export.

Scalar `x^2` in the Hermite weights uses `pow()` with an opaque exponent:
Octave evaluates it with `pow`, and a compiler would otherwise substitute
`x*x`, which rounds differently with MinGW's `pow`.

**History capacity and rollback.** Histories are the last members of
`ob_model`. `ob_model_step` works on the context in place. It saves the
context without its histories (`OB_DELAY_CORE_BYTES`, which includes each
history's head and count) and the last two samples of each history, the only
stored samples a step can change in place. Within one step, appends never
reuse a slot that was live when the step began, and unused slots are kept
zero. A failed step is therefore undone byte for byte: the saved part is
restored and the appended slots are cleared. A successful step clears the
slots it pruned. Stack use and per-step cost do not grow with the capacity.
The remaining per-step cost grows with the live history, because each
scheduled interval scans it for delayed jumps, as `ob_run` does.

Capacity is fixed at generation time. It covers one delay window of samples
plus everything one host step records, estimated from the delay, the output
grid (the export `[start stop step]` grid, or the actual times for
`ob_accelerate`) and its longest step, explicit clocks, Step times, input
knots and the shortest delay, with one delayed discontinuity per instant. The
result is rounded up to a power of two (at least 64 samples).
`ob_delay_time[]` and `ob_delay_capacity[]` give each delay's time and
capacity.

The estimate is not a bound. Delayed jumps that feed back through delays,
for example `y = u + a y(t - 1) + b y(t - sqrt(2))`, keep multiplying. A host
whose steps are much finer, or much longer, than the export grid's can also
need more. A record that would overflow returns `OB_DELAY_OVERFLOW` and
leaves the context unchanged. Export with the host's own time grid, or use
`ob_accelerate`, which retries with doubled capacities. Exports whose
histories would need more than 256 MB are rejected.

**Limited Integrator.** The state starts at the initial condition clipped to
the limits, and the output is `min (max (x, lower), upper)` with Octave's tie
and signed-zero choices. Each RK4 step decides saturation from its initial
state: a component at its upper (lower) limit does not integrate upward
(downward), inward motion resumes at once, and the result is clamped.
Infinite limits export as `HUGE_VAL`. Resets are sampled at accepted hits
(output times and clock hits), from one side-effect-free evaluation after
pending discrete updates commit: `rising`, `falling` and `either` compare
the sign of the signal with its previous sample, `level hold` resets while
the signal is nonzero, and fixed-step `level` also resets at the first hit
after the signal returns to zero, as Simulink ode4 does. A nonzero `level`
or `level hold` signal holds the state during the step. The reset signal must
be scalar.

## Stiff ode15s export

For continuous models, install double-precision SUNDIALS headers and
libraries accessible to the C compiler. Generate a model in Octave with

```octave
info = ob_codegen (ob_oscillator (), 'model.c', [0 1 0.1], struct ('solver', 'ode15s'));
disp (strjoin (info.link_flags))
```

The generated file starts with a standalone build command. For a host build,
place the flags from `info.link_flags` after the source or object files.
The MEX accelerator adds them automatically. Ubuntu's SUNDIALS is built
with MPI: its headers include `<mpi.h>` and its libraries need the MPI
library, so a standalone build there compiles with `mpicc` or adds the
flags `mpicc --showme:compile` and `mpicc --showme:link` print (the link
flags after `info.link_flags`). `ob_accelerate` detects `SUNDIALS_MPI_ENABLED 1`
using the configured C compiler and adds those flags automatically off Windows.
If the MPI wrapper lacks Open MPI's query options, it tries `pkg-config mpi-c`.
The resolved flags form part of the compiled model cache key. Restart Octave
after changing the MPI installation. The tested configurations use SUNDIALS 7
with GNU Octave 11.3.0 on Windows and on Ubuntu 26.04. For version 6 omit
`-lsundials_core` (untested).
Purely discrete exports need no solver libraries.

For continuous `ode15s`, `ode23` and `ode45` exports, a C host can collect accepted
integration steps within a single `ob_model_step` call. For example,
include the generated oscillator file in this program and link it with
the flags above. For `ode45`, replace `ob_model_set_ida_observer` with
`ob_model_set_ode45_observer` and link with the math library alone.
Flat `ode45` exports include the callback by default when the standalone
runner is enabled. For an embedded host without the CSV runner, pass
`struct ('standalone', false, 'ode45_observer', true)` as the fifth
argument to `ob_codegen`. Fixed-output accelerator builds omit this
callback so their inner loop stays identical to the precompiled engine.
For `ode23`, use `ob_model_set_ode23_observer` with an `ob_ode23_observer`
callback and link with the math library. To enable it in an embedded flat
export, pass `struct ('standalone', false, 'ode23_observer', true)`.
Earlier hosts can still use the `ode45` setter and callback type with
`ode23` exports. Both setters update the same callback. The explicit
`ode23_observer` flag takes precedence over the legacy `ode45_observer`
flag for this solver. The [ode23 host tests](../tests/audit/test_ob_ode23_observer.m)
check callback cancellation, rollback and both API names.

The [ode45 observer checks](../tests/audit/test_ob_ode45_observer.m)
cover a smooth oscillator, two independently enabled ramps and four
crossings in one host call. This interface observes generated C only.

```c
#include <stdio.h>
#include "model.c"

static int record(double t, const double *x, size_t n, void *user) {
  FILE *stream = user;
  return n != 2 || fprintf(stream, "%.17g,%.17g,%.17g\n", t, x[0], x[1]) < 0;
}

int main(void) {
  ob_model m;
  if (ob_model_init(&m, 0) != OB_OK) return 1;
  if (ob_model_set_ida_observer(&m, record, stdout) != OB_OK) return 1;
  return ob_model_step(&m, 1) != OB_OK;
}
```

Register after initialization. The callback receives the packed
continuous state in block order, with array elements in column order.
Copy values needed after the callback returns. The initial state is
omitted. Segment endpoints are included before scheduled updates.
Return zero to continue or a nonzero value to abort with
`OB_STEP_FAILED`. A failed step restores the model. The host must
discard any partial output itself. Passing `NULL` for the callback
disables observation. The [observer test](../tests/audit/test_ob_ida_observer.m)
checks cancellation, retry and numerical agreement.

For conditional and event-search models, the callback has a fixed width of
`OB_CONTINUOUS_COUNT`. Root integrators come first, followed by each
child in block order, applying the same rule recursively. An inactive
integrator has a `NaN` entry. This keeps sibling columns stable through
pauses and distinguishes an inactive state from a held block output.
When all states are inactive, neither solver sends rows.
At a reset hit the last row of the incoming segment contains the
pre-reset state. The following segment starts from the reset state.

The [conditional observer test](../tests/audit/test_ob_conditional_observer.m)
checks three sibling ramps as one pauses and another resets.

With zero-crossing searches enabled, the generated solver first locates
the next event or scheduled endpoint. When an observer is registered,
it integrates the selected interval again with the same starting state
and mode to report accepted steps in chronological order. This costs
one additional solve per active interval. Input providers must return
consistent values on repeated calls. Search trials and bisection probes
produce no rows. Replay leaves the model's integration count unchanged.
The [event observer test](../tests/audit/test_ob_event_observer.m)
checks both crossings within a single host step, the state at each
reported time, and cancellation between crossings.

The Simulink-style interface enables [compiled adaptive logging](MULTIRATE.md#adaptive-stiff-output-times)
for supported continuous and periodic models. The direct API also accepts
explicit clocks with nonzero offsets. To request adaptive logging directly,
use a two-element span and set the fifth argument to true.

```octave
options = struct ('solver','ode15s','maxstep',.05);
result = ob_accelerate (ob_oscillator (), [0 2], options, 8, true);
plot (result.t, cell2mat (result.values(:,1)))
```

The gateway includes the initial state and evaluates every block at each
accepted time. It stores one column per step in a growing buffer. Memory
use scales with the number of steps times the total signal width plus
one counter per explicit clock per step. The gateway advances to each
clock boundary and replaces the endpoint with the committed values so
that `result.sample_hits` and the signal history agree. The
default call still returns only the requested timestamps.

IDA solves the explicit model equations as a residual `y' - f(t,y)` with
a dense linear solver. Each smooth segment starts a fresh solver, releases
its workspace on exit and uses interpolation at the requested endpoint.
Delay histories include accepted interior points. Use double settings for
`reltol`, `abstol` and `maxstep`. General DAEs remain unsupported.

Sampled and continuously controlled subsystems share the root solver.
Each segment packs the active states in hierarchy order. Disabled children
retain their state and contribute no rows to the dense matrix. A segment
with no active states skips IDA. With zero crossings enabled, the solver
uses local elapsed time and checks registered guards at accepted steps.
A detected crossing ends the trial solve and starts the existing event
localization procedure from the unchanged segment origin.

## Solver selection

The interpreted `ob_run` supports fixed-step `ode1`, `ode2`, `ode3` and
`ode5`. These methods also offer [opt-in C export and MEX acceleration](#additional-fixed-step-solvers).
The precompiled engine supports these four methods with the same option.

For adaptive Bogacki–Shampine integration, select `ode23` in `sim`,
`ob_run` or `ob_codegen`. The per-model C accelerator supports requested
output times and automatic logging with `ode23`, `ode45` and `ode15s`.
The precompiled engine does not support `ode23`.

For continuous Transport Delay feedback, use
`ob_accelerate (model, [0 1], options, 8, true)` with `ode23` or `ode45`.
The generated worker writes accepted Integrator states directly to the
delay buffer and limits each trial to the shortest delay. Each delay must
read an Integrator with a matching initial value. Discrete clocks,
external callbacks and discontinuous histories are outside this native subset.

In the R2026b `sim` interface, the compiled worker also handles arithmetic
inputs, Clock, continuous workspace tables with linear or held values,
cascades, initial jumps and explicit discrete clocks. It preserves
the input on both sides of a clock hit so the delayed output reproduces
the jump at the shifted time. It evaluates all delay inputs before
writing the accepted sample. Trials longer than a delay extrapolate from
committed history. For repeated timestamps and final switches to zero,
the accelerator uses the workspace event schedule even on a specified
output grid. Internal samples update delay history and only requested
rows are returned. See [adaptive output times](MULTIRATE.md#adaptive-output-times)
for the known ode45 difference near a delayed jump.

## Adaptive ode45 export

For automatic output times in accelerator mode, use
`ob_accelerate (model, [0 2], options, 8, true)` with `solver` set to
`ode23` or `ode45`. This selects the [command interface step policy](MULTIRATE.md#adaptive-output-times)
and logs accepted steps in the compiled worker. With [workspace
tables](MULTIRATE.md#workspace-inputs-with-ode45), the worker samples
the input at trial stages without forcing a step at every table row. The
[accelerator check](../tests/audit/test_ob_ode45_accelerator.m) covers
rejected trials, simultaneous and offset clocks, and cache separation.
The regular export below uses Octave's standard step controller.

```octave
options = struct ('solver', 'ode45', 'reltol', 1e-8, 'abstol', 1e-10);
info = ob_codegen (ob_oscillator (), 'oscillator.c', [0 20 0.1], options);
```

Flat models and supported conditional hierarchies, including event handling,
export with an adaptive Dormand-Prince 5(4) integrator
(`ob_c_ode45_lines.m`) that ports Octave's own `ode45` as `ob_run` calls it,
so a compiled run follows the interpreted one step for step:

- **Segments.** Each scheduled interval (output times and clock hits) is
  split at Step times and input knots, and with Transport Delays also at
  delayed jumps and into pieces no longer than the shortest delay, exactly as
  for RK4. Smooth segments use `[begin, end]`. The event search uses
  elapsed time `[0, end - begin]` and restarts at located crossings.
  Both use
  `MaxStep = min (maxstep, end - begin)`, `Refine = 1` and the model's
  `RelTol`/`AbsTol`; stages at or past the segment end are evaluated at the
  end with left limits (`adaptive_segment`/`adaptive_rhs`).
- **Algorithm.** `starting_stepsize` (norms of `y0`, `f(t0, y0)` and a
  difference quotient after one Euler step), Kahan-summed step times (the
  compensation is updated by rejected steps too, as in Octave), the
  `AbsRel_norm` error norm `max |y5 - y4| / max (AbsTol, RelTol max (|y|,
  |y_old|))`, acceptance at `err <= 1`, the step factor `min (1.5, max (0.8,
  0.38^(1/6) (1/(err + eps))^(1/6)))`, `MaxStep`, the `eps (t)` step floor,
  the clipped last step, first-same-as-last stage reuse and the 5000
  consecutive-rejection limit.
- **Arithmetic.** Stage sums `K (h a_k)'` are BLAS products in Octave. The
  generated sums use the order of Octave's OpenBLAS for up to three
  continuous states (one state: `ddot`, left to right; two or three: the
  generic `dgemv` kernel, which adds column pairs), so those models round
  identically. With four or more states OpenBLAS uses CPU-specific FMA
  kernels; the generated plain left-to-right sums agree to rounding.
- **Delays.** Every accepted interior point is kept in the context's
  `ode_t`/`ode_y` scratch, and after the whole segment evaluated and recorded
  (right limits, in order) into the delay histories, as `ob_run` records
  them. A segment with more accepted points than the history capacity
  returns `OB_DELAY_OVERFLOW`. Histories start four times larger than for
  RK4 (several accepted points per output interval at tight tolerances).
- **Limited Integrators** saturate on each evaluation's output and are
  clamped at accepted points; a `level` reset fires only while its signal is
  nonzero (the fixed-step rule that also resets when the signal returns to
  zero applies to `rk4` only), as in `ob_run`.
- **Failure.** If the step size underflows or 5000 consecutive steps are
  rejected before a segment end, `ob_model_step` returns `OB_STEP_FAILED=7`
  and leaves the context unchanged, where `ob_run` raises "ode45 failed to
  reach time ... with finite states".
- `integration_steps` (accelerated builds) counts accepted steps, as
  `ob_run` does; `info.solver` is `'ode45'`.

For example, export a continuous ramp with a sampled enable and compare
the compiled accelerator with the interpreted run.

```octave
m = ob_enabled_continuous_example ();
opts = struct ('solver', 'ode45', 'maxstep', .1);
ob_codegen (m, 'ramp.c', [0 4 .5], opts);
ref = ob_run (m, 0:.5:4, opts);
fast = ob_accelerate (m, 0:.5:4, opts);
assert (ob_scope_data (fast, 4), ob_scope_data (ref, 4), 1e-9);
assert (fast.integration_steps, ref.integration_steps);
```

The parent and active children share one solver vector. At each sample
boundary the scheduler updates the enabled and resettable subsystems.
Disabled states retain their values and contribute nothing to step selection.
The solver skips intervals with no active continuous states. The generated
context counts accepted steps and commits them along with the states only
when the requested output time is reached. A failed call can be retried
from the previous context. Purely discrete models advance by clock hits.

The exporter rejects `ode45` integrations before replacing a file if `reltol`,
`abstol` or `maxstep` is not a double (for example `single (1e-5)`): `ob_run`
takes its Dormand-Prince path, which the C port reproduces, only for double
settings, and otherwise runs Octave's `ode45` in the settings' class.

The C gate (`test_ob_codegen`, `verify_ob_codegen`) includes ten flat ode45
models (oscillator with and without `MaxStep`, unaligned Step, root inputs,
explicit clocks, a tenth-order system, `x' = -x(t - 1)`, a delayed Step and
both Limited Integrator reset kinds) and compares them with `ob_run` at a
documented scaled tolerance of 1e-9, looser than RK4's 1e-11 because a
rounding difference that flipped one accept/reject decision would change
the trajectory at the level of the solver's local error (the cases use
tight tolerances to bound that). On the verified toolchain (Octave 11.3.0,
OpenBLAS 0.3.31 Haswell kernels, its GCC with `-O2`) the measured worst
scaled error is 0 for up to three states and 3.3e-16 for the tenth-order
system (the other 199 compared models in the same gate: 0; final gate of
2026-11-22, 222 compiled cases, 209 compared). The `api_ode45` harness checks
`OB_STEP_FAILED` and rollback for a blow-up `x' = x^2`.

## Event-enabled C export

Pass the same event options used for Octave simulation:

```octave
options = struct ('solver', 'rk4', 'zero_crossings', true, 'maxstep', .1);
info = ob_codegen (ob_zero_crossing_example (), 'events.c', [0 1 1], options);
```

The public exporter selects the typed event runtime even for a model without
conditional children. Its metadata reports `info.zero_crossings=true` and
`info.event_guard_count`, the static registered-guard inventory size. Inactive
descendants may own inventory entries without contributing active guards.
`typed_conditional` describes conditional children, not whether events are on.

Trial stages freeze the incoming Switch/Saturation/Dead Zone regimes while
guards use raw source values. Located crossings settle outgoing modes before
continuing. Accepted continuous gates dispatch lifecycle changes separately
from clock hits; trials cannot commit child state or trigger history. Known
Step/input boundaries and explicit clocks split integration. Coincident clocks
execute once; primitive events do not consume unrelated inherited captures.

`maxstep` bounds search intervals independently of requested output times.
The default `Inf` does not add a bound. Sign-based detection cannot guarantee
all crossings or tangencies between samples; choose a bound appropriate to the
control frequency and dynamics. Localization does not make a coarse nonlinear
RK4 trajectory exact. See [ZERO_CROSSINGS.md](ZERO_CROSSINGS.md) for the model's
registered guards and [CONTINUOUS_CONTROLS.md](CONTINUOUS_CONTROLS.md) for gate
initialization, equality and plateau rules.

Event-enabled `ob_model` contexts contain cumulative `event_count` and
`last_event_time`; the latter is meaningful only when the count is nonzero.
Simultaneous guard records can increase the count more than once at one time.
There is no unbounded C event log and these fields do not replace the detailed
Octave `result.events` records. At a zero plateau ending on a requested stop,
the following advance may first establish and report the outgoing transition
at that previous stop. `ob_model_outputs` does not perform that forward search.

Event failures return `OB_EVENT_ERROR`; finite guard-subtraction overflow returns
`OB_NONFINITE`. Initialization, output evaluation, provider replacement and
steps preserve the complete caller context on failure, including nested states,
clocks and event memory. Callback effects outside the context cannot be rolled
back. A successful provider change recomputes current outputs without advancing
state or replaying past events.

A model declaring `execution.control='continuous'` requires
`zero_crossings=true`; omitting or disabling it fails before file replacement.
For adaptive event handling, use the same options for export and simulation.

```octave
[m, opts] = ob_continuous_control_example ();
opts.solver = 'ode45';
opts.maxstep = .3;
ob_codegen (m, 'window.c', [0 1 1], opts);
r = ob_accelerate (m, [0 1], opts);
assert ([r.events.time], [.2 .7], 1e-9);
assert (ob_scope_data (r, 6)(end), .5, 1e-9);
```

The adaptive search checks guards at accepted steps, even when both
requested outputs have the same guard sign. It integrates in elapsed time
and counts each distinct physical sample time once. On a crossing it
replays the interval from the original state to refine the bracket.
Trial steps do not contribute to the committed count. With no active
integrators the runtime checks the end of each search interval and counts
one flow segment, as Octave does. Set `maxstep` small enough to resolve
short pulses that could fall between these checks.

General events and the broader gaps in
[COMPATIBILITY_GAPS.md](COMPATIBILITY_GAPS.md) remain unfinished.

## Independent sample clocks

Generated models preserve the per-block periods/offsets in `model.sample_times`.
Unit Delay and Discrete Integrator use pending simultaneous state commits;
Rate Transition samples in dependency order at its destination clock. An
explicit clock is independent of the CSV output interval or host step spacing.
Rows `[0 0]` retain caller-output scheduling. See [MULTIRATE.md](MULTIRATE.md)
for the exact first-hit, offset, collision, and held-state rules.

`ob_model_step` processes hidden sample hits before reaching the requested
time, splitting continuous integration as necessary. Input-only knots do not
trigger clock hits. Integer tick counters, pending states, and the clock origin
belong to each model instance and are rolled back if a step fails. C metadata
`ob_sample_period[]` and `ob_sample_offset[]` describes each flat block's
schedule. Export `info.sample_times` contains the same rows.

The kernel and C use the same epsilon-relative collision rule, including the
simulation origin to account for cancellation across zero. C returns
`OB_BAD_ARGUMENT` when a period/offset cannot make representable forward
progress, or a tick counter would lose integer precision. Sample periods are
compiled constants. This is deterministic, single-thread numerical scheduling;
multitasking data-integrity buffers, hardware scheduling, and the full Simulink
Rate Transition latency policies are not yet generated.

For adaptive `ode23`, `ode45` and `ode15s` models with `zero_crossings` enabled,
C export emits `ob_model_set_event_mesh_observer`, and
`ob_accelerate (..., 8, true)` returns the accepted and event-reconciled
mesh rows via a 9th MEX output slot
(`tests/audit/test_ob_event_mesh_accelerator.m`).

### Additional fixed-step solvers

Set the solver option `fixed_step_codegen` to `true` for C99 export and
MEX acceleration with `ode1`, `ode2`, `ode3` or `ode5`. For example,

```octave
model = ob_oscillator ();
opt = struct ('solver', 'ode3', 'fixed_step_codegen', true);
ob_codegen (model, 'plant.c', [0 1 0.1], opt);
result = ob_accelerate (model, 0:0.1:1, opt);
opt.accelerate = 'engine';
engine_result = ob_accelerate (model, 0:0.1:1, opt);
```

The [fixed-step audit](../tests/audit/test_ob_fixed_step_codegen.m) covers
flat models, Limited Integrator with Transport Delay, conditional subsystems
and continuous control events. Without the option, these four methods retain
their interpreted fallback under automatic acceleration.

The [engine audit](../tests/audit/test_ob_fixed_step_engine.m) compares
one shared engine binary with per-model MEX and interpreted results for
scalar and vector decay, oscillation and delayed saturated signals.
Conditional subsystems and continuous control events still require the
per-model exporter.

An unprotected continuous Rate Transition refreshes its direct continuous
consumers at major steps ([MULTIRATE.md](MULTIRATE.md#unprotected-continuous-transfers)).
The C step loop bounds each scheduled interval at `maxstep` from its start,
as `ob_run` does; splits at Step times, input knots and Switch, Saturation or
Dead Zone crossings do not move that bound. With continuous subsystem controls
and `zero_crossings`, `ob_run` also refreshes the hold wherever a control stops
the solver; C export refuses such a model with `ob_codegen:Unsupported`, and
`ob_accelerate` reports it as unsupported.
