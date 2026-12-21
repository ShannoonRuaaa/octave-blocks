# Limitations and workarounds

This page lists the user-facing limits of Octave Blocks 1.1.0. Detailed
feature gaps remain in [COMPATIBILITY_GAPS.md](COMPATIBILITY_GAPS.md);
dated evidence is in [VALIDATION.md](VALIDATION.md).

## Platforms and numerical assumptions

| Platform | Evidence and remaining work |
| --- | --- |
| Windows x86_64 | In runs up to 2026-11-30 (`76e2c22` and earlier, before the post-0.9.0 feature commits), verified with Octave 11.3.0: every gate stage, the editor, the release smoke test and both PowerShell launchers ([VALIDATION.md](VALIDATION.md), release-candidate integration). |
| Linux x86_64 | In the same runs, verified with Octave 11.3.0 (every non-editor stage, smoke test, CI in the pinned official image) and 11.1.0 (smoke test, ode45 agreement and the stages without `ode15s`). The editor is not verified on Linux. |
| macOS | macOS: unverified. No platform claim is made. |

Each release gate is recorded with the release in the tagged commit: the
1.0.0 gate (Windows and Linux with Octave 11.3.0, the smoke test also with
11.1.0 on Linux) in `tests/validation/v1.0.0/`, and the 1.1.0 gate in
`tests/validation/v1.1.0/`
([VALIDATION.md](VALIDATION.md#tested-octave-versions)).

The package depends on GNU Octave 11.1.0 or newer, the oldest version in
[VALIDATION.md](VALIDATION.md#tested-octave-versions). With double settings,
interpreted `ode45` runs the bundled Dormand-Prince implementation (Octave
11.3's algorithm) on every version, the algorithm exported and accelerated C
use; `test_ob_ode45_agreement` compares the three on each tested version.
`ode15s` also needs SUNDIALS IDA in the host Octave build. The editor
requires a desktop Qt session.

## C export and acceleration

`ob_codegen` supports real-double static-shape models: RK4 for flat and
supported conditional/event models, and adaptive `ode45` for the same models.
Flat and conditional `ode15s` models with continuous states also need
double-precision SUNDIALS IDA development headers and libraries for the C
compiler ([CODEGEN.md](CODEGEN.md#stiff-ode15s-export)). This path is
tested on Windows with SUNDIALS 7. On Linux the stiff agreement suite
prints `SKIPPED` instead of failing when IDA or its headers are missing,
unless `OB_REQUIRE_IDA` is set; check [VALIDATION.md](VALIDATION.md) for
whether a Linux run exercised it.
The exporter rejects algebraic loops and arbitrary user `.m` Functions.

The accelerator covers the same solver combinations
and user `.m` callbacks on its flat path. Algebraic loops
and Transport Delay/Limited Integrator inside conditional/event exports
remain gaps. `accelerate='auto'` can fall back on unsupported/unavailable
builds or exhausted delay capacity. C-mapped nonfinite results still fail;
nonfinite user Function results can fall back. Every fallback is recorded:
`ob_run` results carry `accelerated` and `accelerate_fallback` (the error
identifier and message), and command-API simulation also notes it in
`SimulationMetadata.ExecutionInfo`.

`smoke_release` checks only a small installed model set. Skipping MEX with
`OB_SKIP_ACCELERATOR` is reported as a skip, not a tested fallback or a full
backend pass. See [CODEGEN.md](CODEGEN.md) for the detailed supported subsets.

## Other gaps and workarounds

| Feature | Current behavior and workaround |
| --- | --- |
| Simulink `.slx`/`.mdl` files | Unsupported; use Octave Blocks MAT models. |
| Buses and broader signal types | Full bus/type support is absent; use explicit numeric signals and Mux/Demux where appropriate. Relational/logical builders produce double 0/1. |
| Fixed-step `ode1`/`ode2`/`ode3` | Rejected. Use `ode4` (RK4) or supported adaptive solvers. |
| Other solver names | `ode23`/`ode113` map to `ode45`, `ode23s`/`ode23t`/`ode23tb` to `ode15s`, and `FixedStepAuto` to RK4; with continuous states `sim` raises `ob_simulink:SolverSubstituted` naming the solver that ran. Choose a supported solver to avoid the substitution. |
| Rate Transition modes | The command API's Rate Transition is a native sample-and-hold by default (`OctaveInputSampleTime` −1), because sample times are not propagated. Transfer modes need a positive `OutPortSampleTime` and an explicit input rate, or `OctaveInputSampleTime = 'auto'`, which follows Gain, Sum, Product, Abs, Saturation, Dead Zone, MinMax, Switch and Multiport Switch within one diagram; conflicting discrete clocks, constant-only paths, Step, Sine Wave, Ramp, root Inport and Function sources and user subsystem boundaries need an explicit rate. `ob_rate_transition` always needs both rates. With integrity off and a continuous input, only direct Integrators, Limited Integrator data ports and continuous Gain/Sum/Product in the same diagram see major-step values, refreshed at outputs, sample hits and `maxstep` boundaries but not at solver-internal steps; other consumers see the output-rate hold. `sim` bounds the automatic `MaxStep` for such models; set `options.maxstep` for `ob_run`, `ob_codegen` and `ob_accelerate` ([MULTIRATE.md](MULTIRATE.md#rate-transition)). C export refuses such a hold in a model with continuous subsystem controls and `zero_crossings`. |
| Multiport Switch default-port diagnostics | Off by default: `sim` routes a control outside the data ports to the default port silently, although `DiagnosticForDefault` stores Simulink's default `Error`. Set the model parameter `OctaveMultiportDiagnostics` to `on` to apply it to recorded samples of root and virtual-subsystem switches ([SIMULINK_API.md](SIMULINK_API.md#differences-from-simulink)). Checks never stop a run early, and do not cover conditional bodies, direct builders or standalone C. |
| Function-call and broader subsystem families | Not implemented; sampled/continuous enable, trigger and supported reset modes cover only their documented cases. |
| Fcn expressions and the MATLAB Function block | An Fcn `Expr` must be a function name or `name(u)`, and MATLAB Fcn names a function; general expressions and MATLAB Function block code are unsupported. Write the expression as an `.m` function on the Octave path (C export maps only supported builtins). |
| Zero-Order Hold and Memory | A Zero-Order Hold needs an explicit `SampleTime` (Simulink's inherited default is refused by `sim`); Memory runs only in models without continuous states. Use a Rate Transition or Unit Delay with an explicit period otherwise. |
| External input data | `ExternalInput` and From Workspace take `[t u]` matrices or structures with time, including [matrix samples](INPUTS.md) and [jumps at repeated timestamps](INPUTS.md#jumps-at-repeated-timestamps). From Workspace supports [discrete sampling](INPUTS.md#from-workspace-sampling), [cyclic repetition](INPUTS.md#repeating-a-sequence-without-timestamps), [virtual, enabled and resettable subsystems](INPUTS.md#from-workspace-inside-a-subsystem) and [triggered playback and multirate inheritance](INPUTS.md#inherited-sample-time-and-triggers). Remaining gaps include `Dataset` and `timeseries` objects, rate inference through conditional boundaries and inherited states and untimed root `ExternalInput`. |
| Discrete FIR and moving average (experimental) | `ob_discrete_fir`, `ob_moving_average` and the `Discrete/Discrete FIR Filter` path support direct form with a tap count fixed before simulation, sample or frame input (frames need an explicit `FrameSize`) and dialog or input-port coefficients. They are checked against Octave's `filter`, strict C99 and the accelerator, not against recorded Simulink traces. Exponential averaging, changing tap counts and automatic frame-size or coefficient-width inference are unsupported, and large frames use dense convolution matrices. See [ADVANCED_EXTENSIONS.md](ADVANCED_EXTENSIONS.md#sampled-fir-filters-development). |
| Atomic, If/If Action and Switch Case subsystems | Not implemented. Use virtual subsystems, enabled/triggered/resettable subsystems, or Switch and Multiport Switch blocks to select signals. |
| Unconnected required inputs | Rejected with the block and port named; connect an explicit input such as a Constant or Ground. |
| Nonfinite signals | The interpreter passes NaN and Inf to Scopes; C export and the accelerator stop on a nonfinite C-mapped signal (`octave_blocks:accelerate_runtime`, also under `'auto'`). Guard the signal (for example with Saturation) or run interpreted. |
| Options rejected on existing blocks | `set_param` edits only blocks created by `add_block` (edit loaded editor models in the editor), and a subsystem's execution mode changes only by adding Enable, Trigger or Reset blocks. |
| Dataset-like results in MAT files | Function handles must be removed and rebuilt with `ob_simulink('dataset', s)`, or use Octave binary/text serialization. |
| Historical model compatibility | Models saved by 0.2.0-preview.1, 0.2.1-preview.1, 0.3.0 and 0.9.0 load and reproduce their outputs (`tests/fixtures/models`); the 1.0.0 set, saved from the 1.0.0 release preparation, is the 1.x reference, and 1.1.0 adds a set with grouped Multiport Switch indices and automatic and unprotected Rate Transitions ([fixtures](../tests/fixtures/models/README.md)). Models that use `DataPortOrder` `Specify indices` or `OctaveInputSampleTime` `auto` need 1.1.0 or later. |

## Editor

- No zoom or pan: the canvas shows the unit square, so large diagrams need
  their blocks placed within it (or are built and run as scripts).
- **Library...** inserts the command API's library blocks; the `ob_*`
  builder functions (`ob_backlash`, `ob_mux`, ...) themselves are
  script-only. A library or builder block shows as a virtual subsystem.
- A builder's parameters cannot be re-edited in the editor; edit its inner
  blocks, or rebuild it from a script.
- Wires are routed automatically and cannot be shaped by hand.

The 1.x stability and deprecation rules are in [API.md](API.md) and
[RELEASING.md](RELEASING.md#version-numbers). Work deferred beyond 1.0 is
listed in [ROADMAP.md](ROADMAP.md).
