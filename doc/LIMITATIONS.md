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

`ob_codegen` supports real-double static-shape models: fixed-step `rk4`,
`ode1`, `ode2`, `ode3` and `ode5`, plus adaptive `ode23` and `ode45`, for
flat and supported conditional/event models.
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
| Buses and broader signal types | The R2026b command profile has [virtual buses](SIMULINK_API.md#virtual-buses). Bus objects, nonvirtual buses and arrays of buses are unsupported, and some blocks refuse a bus: put a Bus Selector before them. Native mode has no buses; use Mux/Demux there. Relational/logical builders produce double 0/1. |
| Fixed-step `ode1`/`ode2`/`ode3`/`ode5` | Interpreted by default. Set [`fixed_step_codegen`](CODEGEN.md#additional-fixed-step-solvers) to true for C99 export, per-model MEX or the precompiled engine's flat models. |
| Other solver names | `FixedStepDiscrete` and `VariableStepDiscrete` need the R2026b profile and a model without continuous states, as in Simulink. `ode113` maps to `ode45`, `ode23s`/`ode23t`/`ode23tb` to `ode15s`, and `FixedStepAuto` to RK4; with continuous states `sim` raises `ob_simulink:SolverSubstituted` naming the solver that ran. Simulink R2026b picks `ode3` for `FixedStepAuto` with continuous states, at the same step (1/(s+1) over [0 2]: step 0.04, outputs 1.0e-6 apart; RK4 is 8e-9 from the exact solution, Simulink's `ode3` 1.0e-6). Choose a supported solver to avoid the substitution. |
| Rate Transition modes | The command API's Rate Transition is a native sample-and-hold by default (`OctaveInputSampleTime` −1), because sample times are not propagated. Transfer modes need a positive `OutPortSampleTime` and an explicit input rate, or `OctaveInputSampleTime = 'auto'`, which follows Gain, Sum and Product within one diagram; conflicting discrete clocks, constant-only paths, Step, Sine Wave, Ramp, root Inport and Function sources and user subsystem boundaries need an explicit rate. `ob_rate_transition` always needs both rates. With integrity off and a continuous input, only direct Integrators, Limited Integrator data ports and continuous Gain/Sum/Product in the same diagram see major-step values, refreshed at outputs, sample hits and `maxstep` boundaries but not at solver-internal steps; other consumers see the output-rate hold. `sim` bounds the automatic `MaxStep` for such models; set `options.maxstep` for `ob_run`, `ob_codegen` and `ob_accelerate` ([MULTIRATE.md](MULTIRATE.md#rate-transition)). C export refuses such a hold in a model with continuous subsystem controls and `zero_crossings`. |
| Multiport Switch default-port diagnostics | Off by default: `sim` routes a control outside the data ports to the default port silently, although `DiagnosticForDefault` stores Simulink's default `Error`. Set the model parameter `OctaveMultiportDiagnostics` to `on` to apply it to recorded samples of root and virtual-subsystem switches ([SIMULINK_API.md](SIMULINK_API.md#differences-from-simulink)). Checks never stop a run early, and do not cover conditional bodies, direct builders or standalone C. |
| Function-call and broader subsystem families | R2026b command profile only: function calls come from a Function-Call Generator, with the limits in [CONDITIONAL.md](CONDITIONAL.md#function-call-subsystems). Calls from Stateflow, S-functions or triggered subsystems are not implemented. Sampled/continuous enable, trigger and supported reset modes cover only their documented cases. |
| Fcn expressions and the MATLAB Function block | An Fcn `Expr` must be a function name or `name(u)`, and MATLAB Fcn names a function; general expressions and MATLAB Function block code are unsupported. Write the expression as an `.m` function on the Octave path (C export maps only supported builtins). Fcn calls any Octave function, including ones Simulink's Fcn block rejects (`round`, `fix`: `Simulink:blocks:FcnBlkSyntaxErr`); such a model does not load in Simulink, where the Rounding Function block does that. |
| Zero-Order Hold and Memory | Outside the R2026b profile a Zero-Order Hold needs an explicit `SampleTime` (Simulink's inherited default is refused by `sim`). `SampleTime` 0 is refused in every profile. In native mode, Memory runs only in models without continuous states; use a Rate Transition or Unit Delay with an explicit period otherwise. In the R2026b profile, Memory gives the input at the [previous solver step](SIMULINK_API.md#memory-and-solver-steps). With a variable-step solver this agrees with Simulink only as far as the steps do. |
| Stop Simulation | Only in the R2026b profile, in [interpreted runs](SIMULINK_API.md#stop-simulation). The accelerated modes fall back to interpretation and say so. `ob_codegen`, `ob_run_logged`, `ob_accelerate` and the Raspberry Pi programs refuse a model with the block, and so do the bodies of For Each and iterator subsystems. |
| External input data | `ExternalInput` and From Workspace take `[t u]` matrices or structures with time, including [matrix samples](INPUTS.md) and [jumps at repeated timestamps](INPUTS.md#jumps-at-repeated-timestamps). From Workspace supports [discrete sampling](INPUTS.md#from-workspace-sampling), [cyclic repetition](INPUTS.md#repeating-a-sequence-without-timestamps), [virtual, enabled and resettable subsystems](INPUTS.md#from-workspace-inside-a-subsystem) and [triggered playback and multirate inheritance](INPUTS.md#inherited-sample-time-and-triggers). Remaining gaps include `Dataset` and `timeseries` objects, rate inference through conditional boundaries and inherited states and untimed root `ExternalInput` (refused; Simulink plays such a structure one sample per step when the Inport's `Interpolate` is off, and rejects it, as Octave Blocks does, when it is on). |
| Discrete FIR and moving average (experimental) | `ob_discrete_fir`, `ob_moving_average` and the `Discrete/Discrete FIR Filter` path support direct form with a tap count fixed before simulation, sample or frame input (frames need an explicit `FrameSize`) and dialog or input-port coefficients. They are checked against Octave's `filter`, strict C99 and the accelerator, not against recorded Simulink traces. Exponential averaging, changing tap counts and automatic frame-size or coefficient-width inference are unsupported, and large frames use dense convolution matrices. See [ADVANCED_EXTENSIONS.md](ADVANCED_EXTENSIONS.md#sampled-fir-filters-development). |
| Stateless enabled subsystem before an Integrator (native mode) | The body holds its output during each solver step, so the Integrator has a first-order error. See [stateless bodies](CONDITIONAL.md#stateless-bodies-between-solver-steps); the R2026b command profile evaluates every stage. |
| Output held by a disabled continuous body, fixed-step solvers | Octave Blocks holds the output at the end of the last active step. Simulink holds the value of the solver's last stage, which differs by the solver error of that step. |
| PID `clamping` under variable-step solvers | Octave Blocks tests the clamping condition continuously, Simulink one solver step late. See [PID states](SIMULINK_API.md#pid-states-and-anti-windup). |
| PID inputs with different sample times and `SampleTime` -1 | Refused when a reset or tracking signal is faster than the input, except for a reset with a forward Euler filter and for controllers without a derivative. Simulink refuses most of these models too and runs the others at several rates. Set `SampleTime` instead. See [PID states](SIMULINK_API.md#pid-states-and-anti-windup). |
| Continuous Integrator reset signal that passes through zero | When the signal is negative, zero and positive (or the reverse) at three steps in a row, a `rising`, `falling` or `either` reset acts twice under a fixed-step solver in native models. The R2026b profile resets once, as Simulink does. |
| Atomic subsystems | R2026b command profile only. `SystemSampleTime` on a conditional subsystem is rejected; see [Atomic subsystems](CONDITIONAL.md#atomic-subsystems). |
| Feedback through a subsystem | R2026b command profile only, for enabled, action and periodic atomic subsystems whose states break the loop; see [the accepted loops](CONDITIONAL.md#feedback-through-a-subsystem). |
| For Each subsystems | R2026b command profile only. Mask parameters cannot be partitioned, and the iteration number is a double; see [For Each subsystems](CONDITIONAL.md#for-each-subsystems). |
| Enabled and resettable subsystems with slow data | R2026b command profile only. When both the control input and one output are continuous, a slower output can change as soon as the control input does; see [Data that is slower than the control input](CONDITIONAL.md#data-that-is-slower-than-the-control-input). |
| Integer signals | R2026b command profile only. A Data Type Conversion rounds and limits a value to its integer type, but signals stay double, so an integer signal cannot enter an arithmetic block; see [Signal conversion, shape and selection](SIMULINK_API.md#signal-conversion-shape-and-selection). |
| Iterator subsystems (For Iterator, While Iterator) | R2026b command profile only. The largest number of iterations must be fixed before the run, and some blocks cannot be in the loop; see [For and While Iterator subsystems](CONDITIONAL.md#for-and-while-iterator-subsystems). |
| Sample times with a nonzero `StartTime` | `sim` in the R2026b profile counts sample hits from zero, as Simulink does ([start times](MULTIRATE.md#sample-hits-in-the-command-api)). The model returned by `get_model`, and C exported from it, do the same when they run from `config(1)`. Native mode and the editor count them from the start of the run. With a start of 1.25 and period 0.5 they sample at 1.25 and 1.75 instead of 1.5 and 2. Results agree when the start is a multiple of every period. |
| If and Switch Case subsystems, Merge | R2026b command profile only, with the limits in [CONDITIONAL.md](CONDITIONAL.md#if-and-switch-case-subsystems). In native mode use enabled subsystems. |
| Unconnected required inputs | Native mode rejects them with the block and port named; connect an explicit input such as a Constant or Ground. In the R2026b profile they [read zero](CONDITIONAL.md#outputs-and-controls-without-a-setting) with a warning. |
| Nonfinite signals | The interpreter passes NaN and Inf through arithmetic and Math Function blocks to Scopes, but Saturation, Dead Zone, Switch, MinMax and Multiport Switch stop with "input N must be a nonempty finite real numeric matrix" (MinMax also on ±Inf, which its scalar expansion turns into NaN, and its error names an internal Switch). Simulink propagates NaN through Saturation and Dead Zone, clamps ±Inf to the limits in Saturation, passes −Inf through Dead Zone, selects input 3 of a Switch with `u2 >= Threshold` for a NaN or −Inf control, and ignores NaN inputs of MinMax unless all are NaN (the Simulink R2026b edge cases ([REFERENCE_EVIDENCE.md](REFERENCE_EVIDENCE.md#edge-case-producer))). C export and the accelerator stop on a nonfinite C-mapped signal (`octave_blocks:accelerate_runtime`, also under `'auto'`). Keep signals finite before they reach these blocks, or run interpreted. |
| Saturation, Dead Zone and Switch parameters | In native mode, limits and the Switch Threshold must be finite real scalars, with lower <= upper ([CONTROLS.md](CONTROLS.md)). Simulink's `inf`/`-inf` limits (a one-sided Saturation) and vector limits are rejected by validation: use `-realmax`/`realmax`, or one block per channel. A Switch with a vector control needs data inputs of the same shape, where Simulink expands scalar data to the control width. |
| Blocks that follow the solver steps | In the R2026b profile, a Derivative and a Rate Limiter with a continuous input need a fixed-step solver when the model has continuous states. An Integrator, Second-Order Limited needs one when x reaches a limit. Otherwise `sim` raises `ob_simulink:UnsupportedFeature`; see [Vector and matrix signals in library blocks](SIMULINK_API.md#vector-and-matrix-signals-in-library-blocks). |
| Signed zeros | The command API returns +0 for Sqrt of −0 and atan2 at the origin. Native Octave functions retain IEEE signs. MinMax's scalar expansion adds +0 to every input, which turns a −0 input into +0 before the comparison, so MinMax never outputs −0; Simulink returns the later input on ties, so `max(+0, −0)` is −0 there and +0 in Octave Blocks. `max(−0, +0)` and `min(−0, +0)` agree (+0) only because the −0 is erased: keeping −0 in the expansion would also need max to return the later input on ties (it keeps the earlier one; min already returns the later one). The values compare equal; only the sign differs (1/x gives −Inf instead of +Inf). |
| Real domains of math blocks | Sqrt, Math Function (`log`, `log10`) and Trigonometric Function (`asin`, `acos`) call the Octave function, so an input outside the real domain gives a complex signal: `sqrt(-1)` = 0+1i, `log(-1)` = 0+πi, `asin(1.5)` = π/2 − 0.9624i. Simulink keeps the signal real and warns: NaN for sqrt and log, and π/2 for asin(1.5) (Simulink saturates asin and acos inputs to [−1, 1]). Complex signals are outside the 1.x signal model, and the accelerator and C export stop on the value ([CODEGEN.md](CODEGEN.md)), so the interpreter's complex output is a known defect rather than a design choice; whether to make it NaN as in Simulink (a 1.x bug fix) or an opt-in is open. Guard the input (Saturation, Abs) to stay in the domain. |
| Math Function operators | An operator names the Octave function to call. Operators without an Octave function of that name (`reciprocal`, `pow`, `hermitian`, `10^u`, `magnitude^2`) are refused (`ob_simulink:InvalidParameter`), and so is `square` (1.1.0), which could resolve to the signal package's square wave. The Rounding Function block is not supported (`ob_simulink:UnsupportedBlock`). Use Product or Divide for the arithmetic operators, and Fcn `floor(u)` or `ceil(u)` for rounding, which Simulink's Fcn block accepts too; Fcn `round(u)` and `fix(u)` run only in Octave Blocks (see the Fcn row). |
| Non-double data types | Signals are real double. A Constant given an integer or single value (`int8(100)`, `single(1/3)`) is not converted, and blocks compute with Octave's class arithmetic, so integers saturate: `int8(100)*2` is 127 and `uint8(200)+uint8(100)` is 255. Simulink applies its data-type rules: the Gain gives a double 200 and the Sum wraps to uint8 44 with a warning. A logical Constant (`true`) is refused; write 1. Single precision agrees. The accelerator runs such models interpreted. |
| Run interval and fixed-step grid | Equal start and stop times produce one sample. A fixed step that does not divide the interval ends with a shorter step at StopTime, where Simulink stops at the last multiple of the step (see [SIMULINK_API.md](SIMULINK_API.md#differences-from-simulink)); output times beyond StopTime extend the run, where Simulink rejects them. |
| Sample-time inheritance | Native models do not propagate sample times. In the R2026b profile inherited blocks run at the [clock of their input](MULTIRATE.md#inherited-clocks-of-filters-and-other-states) and output zero before its first hit. Under variable-step solvers an inherited Backlash with a continuous input can differ slightly from Simulink under `ode45` after its first turn. |
| Inherited sources under variable-step solvers | Uniform Random Number, Random Number and a Constant with `SampleTime` 0 run at every step of Simulink's variable-step solver when the fastest signal of the model is continuous. Octave Blocks takes other steps, so it refuses them with `ob_simulink:UnresolvedClock`. Simulink itself refuses an inherited Digital Clock or sample-based Pulse Generator there. Set a period. |
| Sample times that are not multiples of `FixedStep` | Simulink refuses a period or an offset that the fixed step does not divide. Octave Blocks runs the block at its own sample hits. |
| Merge and inherited sources | Simulink gives an inherited source in an enabled subsystem before a Merge the clock of the Merge. Octave Blocks gives it the fastest clock of its subsystem. If the branches then have different clocks, `sim` raises `ob_simulink:InconsistentSampleTimes`. Set the sample time of the source. |
| Sine Wave and Step inside event-driven and iterator subsystems | In a triggered subsystem a `SampleTime` of 0 runs like -1, while Simulink refuses it. In an iterator subsystem both blocks are refused, while Simulink accepts -1. |
| `CompiledSampleTime` details | Under a variable-step solver an inherited Step or Constant reports `[0 0]` or a period where Simulink reports `[0 1]`. A Zero-Order Hold of constant data reports `[Inf 0]`; in a conditional subsystem that it drives directly Simulink reports the clock of the subsystem. |
| Discrete Derivative inside triggered and function-call subsystems | Refused, because the block needs the time since its last execution. In iterator subsystems it is refused too. |
| Reset signals that pause at zero | A sampled reset signal that goes from negative through one zero sample to positive resets a [Resettable Subsystem](CONDITIONAL.md#resettable-subsystems) once in `sim` with the R2026b profile, as in Simulink. In native mode, and for a Resettable Subsystem inside another conditional subsystem, it resets twice when the solver step is shorter than the signal's period. |
| Input knots under fixed-step solvers | Octave Blocks splits continuous integration at every `ExternalInput` and From Workspace knot ([INPUTS.md](INPUTS.md#jumps-at-repeated-timestamps)), so an Integrator of the data is exact. Simulink's fixed-step solvers sample the interpolated input at their stage times: at a repeated timestamp on the grid the last RK4 stage sees the later row (+h/6 times the jump, 1/24 for a unit jump with h = 0.25), and a knot off the step grid is smoothed. Simulink needs explicit Inport dimensions for ambiguous matrix input shapes. |
| Algebraic loops | Loops through Saturation, Dead Zone, Switch or Rate Transition are refused ([ALGEBRAIC.md](ALGEBRAIC.md#supported-components)); Simulink solves them. Command-API loops solve only scalar loop signals: `sim` has no counterpart of a block's `algebraic_initial`, so a vector loop (a Gain `[2 1;0 3]` in feedback) stops with "output shape must match algebraic_initial". Use `get_model`, set `algebraic_initial` on every cyclic block, then `ob_run`. |
| Integrator limits and conditional controls | An Integrator with `LowerSaturationLimit` equal to `UpperSaturationLimit` is accepted (the initial condition is clipped and the output stays at the limit), where Simulink rejects it (`SimulinkBlocks:Integrator:InvalidParameter`: the lower limit must be strictly less than the upper one). Keep lower < upper in models meant for Simulink. Enable, Trigger and Reset controls must be finite real scalars: a vector control is refused, where Simulink executes an Enabled Subsystem when any element of a vector enable is positive ([CONDITIONAL.md](CONDITIONAL.md)). Reduce the control to a scalar first. |
| Transport Delay and Delay edge settings | A Transport Delay of 0 and a Delay with `DelayLength` 0 are refused; Simulink treats both as direct feedthrough (the Transport Delay with a warning). Remove the block. Per-element delay times need the R2026b profile. |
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
