# Compatibility status and remaining work

Status: **active and incomplete**, reviewed for 1.1.0 development. The goal
is to extend Octave Blocks toward full Simulink functionality, including
subsystems, variable-step solvers and code generation. Passing a milestone
does not complete that goal. This ledger describes current scope; dated
entries in [ADVANCED_PLAN.md](https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/ADVANCED_PLAN.md) retain historical
evidence.
[ROADMAP.md](ROADMAP.md) defines what 1.0 requires from this ledger and
which gaps are deferred or out of scope.

The event-export foundation is merged in main. PR #4 integrates the advanced
features below into the native Octave package layout. The combined distribution
is GPL-3.0-or-later, with original MIT grants retained; see [LICENSING.md](LICENSING.md).

## Implemented scope and explicit gaps

| Area | Implemented and tested subset | Remaining compatibility work |
| --- | --- | --- |
| [Adaptive Transport Delay](MULTIRATE.md) | R2026b `ode23` and `ode45` support initial jumps, workspace events, scalar expansion, cascades, short-delay extrapolation and explicit or resolved inherited sample clocks. The interpreter supports external delay feedback through enabled, resettable and triggered bodies with sampled, continuous state or delayed scalar controls. | An ode45 stage near a delayed jump can change the final state by about 1e-4 on some specified grids. Automatic output can differ by an exact-zero row. Conditional C export, delays inside conditional bodies, and unresolved clocks remain outside this path. Automatic rapid accelerator uses the interpreter. Direct native adaptive acceleration requires matching initial values, direct Integrator inputs and no clocks. |
| [Subsystem clocks](MULTIRATE.md#rate-transition) | Nested sampled triggers preserve events across sparse output requests, including late enable and inner Unit Delay state. Automatic Rate Transitions inside virtual, enabled and resettable bodies can combine parent clocks through Sum and Product, including a downstream Gain. Discrete PID integral, filter and output states inherit mixed arithmetic rates across virtual ports. An automatic transfer after the controller follows its output clock. CompiledSampleTime also covers triggered and combined bodies. MATLAB comparisons include transfers inside and downstream of conditional subsystems. | Event-driven bodies have no periodic data clock to inherit. An automatic transfer fed directly by a mixed-rate subsystem output or routing switch can still need an explicit input rate. |
| [Atomic subsystems](CONDITIONAL.md#atomic-subsystems) | In the R2026b profile, inherited atomic subsystems match virtual ones, and `SystemSampleTime` runs a unit at its own period and offset. Comparisons with Simulink cover gains, Unit Delays, nested clocks and rejected body clocks. [State-broken feedback](CONDITIONAL.md#feedback-through-a-subsystem) through enabled, action and periodic atomic subsystems runs. | Direct loops through a unit, which Simulink solves; feedback through resettable, nested or natively built units; and `SystemSampleTime` on conditional subsystems. |
| [If and Switch Case subsystems](CONDITIONAL.md#if-and-switch-case-subsystems) | In the R2026b profile, If (with else-if and else) and Switch Case activate action subsystems at the clock of their input, including offsets, with held or reset states and outputs. Merge joins those branches, or enabled and triggered subsystems. Comparisons with Simulink cover gains, Unit Delays, Discrete-Time Integrators and continuous Integrators, nested and chained selections, and ode45 switching instants. The interpreter, per-model accelerator, C export and saved models agree. | Detecting two Merge inputs that run in one step outside `sim` (such as in exported C), activation across subsystem boundaries, unconnected action ports and the precompiled engine. |
| [Mixed arithmetic](MULTIRATE.md#mixed-rate-arithmetic) | In the R2026b profile, discrete Sum and Product propagate a common clock into inherited Unit Delay states and local automatic Rate Transitions. Comparisons cover zero, shared and different offsets and the output before the first hit. | Multi-task execution. |
| [Inherited clocks and start times](MULTIRATE.md#sample-hits-in-the-command-api) | In the R2026b profile, `sim` counts sample times from zero for any `StartTime`, and blocks output zero before their first hit. [Inherited filters and other states](MULTIRATE.md#inherited-clocks-of-filters-and-other-states) follow discrete, continuous and constant inputs. The [comparison](../tests/audit/test_ob_start_time.m) runs in both products. | Start times in the editor and in native models; Memory at the solver steps between output times; a sampled reset that pauses at zero for one sample, inside another conditional subsystem; an inherited Backlash with continuous input under `ode45`, which differs slightly after its first turn; Rate Transitions with `Deterministic` or `Integrity` off, which need an explicit input rate. |
| [Vector signals](SIMULINK_API.md) | In the R2026b profile, vectors pair element by element whatever their orientation, Bias accepts vectors and matrices, a Selector takes rows and columns, and states and their inputs expand to a common width. The [comparison](../tests/audit/test_ob_vector_states.m) runs in both products. | One-dimensional signals as a separate kind, complex signals, `VectorParams1D`, `gainval`, and infinite or NaN states. |
| [Delay chains](MULTIRATE.md#explicit-and-inherited-delay-chains) | Explicit and inherited positive-length delays hold zero before the first offset hit. Multistage delays accept per-stage dialog history for scalar and column signals. Fixed and [variable delays](MULTIRATE.md#variable-delay-length) accept external per-stage histories and scalar expansion for column signals. | Three-dimensional histories, unknown input widths, clock inference from the length port alone and circular buffer optimization. |
| [Discrete integration](MULTIRATE.md#integration-and-accumulation-methods) | Forward Euler, backward Euler and trapezoidal integration and accumulation with explicit or inherited discrete periods, positive offsets, equal-period clock selection, [automatic fixed-step timing](MULTIRATE.md#automatic-fixed-step-timing), [variable-step timing](MULTIRATE.md#variable-step-timing), [stiff control crossings](MULTIRATE.md#stiff-control-crossings), [cyclic playback with ode15s](MULTIRATE.md#cyclic-playback-with-ode15s), [adaptive stiff output times](MULTIRATE.md#adaptive-stiff-output-times), [adaptive ode45 output times](MULTIRATE.md#adaptive-output-times) for smooth flow between periodic hits including [sampled enables, resets and triggers](MULTIRATE.md#sampled-subsystem-controls), [nested event-driven triggers](MULTIRATE.md#triggers-inside-event-driven-parents), [held workspace controls](MULTIRATE.md#held-workspace-controls), [linear control crossings](MULTIRATE.md#linear-control-crossings), [state crossings](MULTIRATE.md#state-dependent-controls), [nested controls, mixed states and linear workspace tables including jumps](MULTIRATE.md#nested-state-crossings) and [workspace inputs](MULTIRATE.md#workspace-inputs-with-ode45) including cyclic sequences, final switches to zero and [repeated timestamps](MULTIRATE.md#repeated-workspace-timestamps), per-channel limits, [sampled reset with independent periodic inputs, continuous and inherited Step sources (including triggers inside enabled and resettable bodies) and irregular workspace signals](MULTIRATE.md#discrete-integrator-reset), [external initialization](MULTIRATE.md#external-initial-conditions) and [Auto or Output initialization](MULTIRATE.md#initial-state-or-initial-output). | Adaptive output timing with unresolved trigger clocks and general zero crossings. |
| [Feedback timing](MULTIRATE.md#feedback-with-an-inherited-unit-delay) | An inherited Unit Delay loop with an external discrete arithmetic input can seed downstream loops. Separate sums with conflicting input clocks produce a diagnostic. | Feedback without an external discrete clock, conditional boundaries within a cycle and continuous inputs. |
| [Compiled port queries](SIMULINK_API.md) | Widths and dimensions for fixed scalar, vector and matrix signals. Batch queries reuse one static check per model. The MATLAB comparison includes a disabled subsystem and a matrix resized between compilations. | Explicit two-dimensional singleton axes, signals of rank above two, variable sizes and models outside the static checker. |
| [Diagram checks](MULTIRATE.md#inspecting-a-signal-inside-a-subsystem) | Fixed shapes for native blocks, supported multi-output functions and nested virtual and conditional subsystems. Direct cycle checks include disabled bodies. Hybrid loop construction runs these checks automatically. The R2026b command profile infers fixed Mux and Demux widths across virtual subsystem boundaries. | Variable-size signals, widths that depend on arbitrary user functions and bidirectional inference from downstream constraints. The strict checker rejects direct cycles even when the interpreter can solve them. |
| [Sampled feedback](MULTIRATE.md#sampled-feedback) | Separate sensor, controller and actuator clocks. Editable PID, RC, series RLC, DC motor with optional load torque and continuous or discrete observers with explicit gains, [pole placement](MULTIRATE.md#design-an-observer-from-desired-poles) or [steady-state Kalman gains](MULTIRATE.md#steady-state-kalman-gains). Continuous observers support [Kalman–Bucy covariance dynamics](MULTIRATE.md#continuous-covariance-dynamics). Sampled Kalman observers offer delayed or current state estimates and [recursive covariance updates](MULTIRATE.md#recursive-covariance-for-sampled-observers). [Input tracking](MULTIRATE.md#track-commands-between-predictor-hits) integrates actuator changes between discrete predictions and removes accumulated forced response. A [scalar input](MULTIRATE.md#change-noise-statistics-during-simulation) blends two joint noise profiles. | Independent matrix-valued noise inputs and conditioning for poorly scaled plants or large growth within a prediction interval. The templates use explicit matrices and SI units. |
| [Selective logging](RUNTIME.md#selective-logging-and-native-execution) | Scalar paths and numbered outputs in nested virtual subsystems, interpreted RK4/ode45/ode15s and optional native scalar RK4/ode45. [Standalone CSV filters](CODEGEN.md#selecting-standalone-csv-output) select flattened blocks and sample stride in both C exporters. | Native ode15s, zero crossings and conditional child contexts. Compact matrix logs and internal conditional child paths. C CSV filters currently select whole blocks. |
| [Function-call subsystems](CONDITIONAL.md#function-call-subsystems) | In the R2026b profile, Function-Call Generators and Splits run subsystems at a period and offset or an inherited clock. Comparisons with Simulink cover call order, held outputs, states, feedback through delays, If and Merge in the body, nesting, start times and rejected wiring. | Other callers, generator enable ports, reads of a later call's previous output, repeated calls of bodies with states, periodic Trigger ports, and inherited callers under variable-step solvers. |
| Subsystems | Numbered ports, virtual flattening, nested editing/persistence, multiple outputs; sampled enabled/triggered contexts; continuous enabled states and explicit continuous controls; combined enable-and-trigger modes and child Enable reset precedence; all four Simulink trigger initial states, including `compatibility`; per-port OutputWhenDisabled; scalar InitialOutput expansion, also nested and before a delayed first execution (in Octave by static shape propagation in `ob_expand_initial_outputs`, with ports fed by blocks whose shape is known only by evaluation, such as Function blocks and lookup tables, expanded from their first value at runtime; in C by the conditional exporter's own `ob_c_conditional_unit`); Outports of enabled bodies with inner clocks that update at their sources' rates, with clocked blocks sharing the buffer of the Outport they drive; [sampled and continuous Reset ports with continuous Integrators, inner clocks and enabled, triggered, combined or resettable children](CONDITIONAL.md#resettable-subsystems) with [nested enabled wrappers](CONDITIONAL.md#clock-inheritance-through-enabled-wrappers) and [Gain and Sum clock inheritance from enabled children](CONDITIONAL.md#sums-of-clocked-child-outputs), and per-port structural feedthrough diagnostics. All recorded Simulink traces of these features agree. | Live traces for resettable subsystems beyond workspace playback, clocked Unit Delays, sampled child controls, constant-derivative Integrators and [nested continuous ports](CONDITIONAL.md#continuous-child-controls-inside-a-resettable-subsystem), clock inheritance through feedback paths and [mixed trigger/reset hierarchies](CONDITIONAL.md#triggered-and-resettable-children) with independently clocked wrappers or asynchronous controls, very short shared zero plateaus on Enable and Trigger; the Outport buffer of an inherited-rate block (e.g. a Gain of a slow delay) read by faster blocks, and of a clocked block that drives no Outport, before it executes (not probed); vector controls; use of feedthrough analysis in atomic scheduling; broader structural editing. |
| Variable-step simulation | Octave `ode45` and `ode15s`, tolerances/max-step settings, explicit source/clock boundaries, shared enabled states and registered guard localization. With double settings, `ode45` runs through a copy of Octave 11.3's Dormand–Prince code without per-call option handling on every Octave version, the algorithm C export also uses. In the R2026b profile, variable-step runs [locate enable, trigger and reset instants](CONDITIONAL.md#located-controls) by default, including nested bodies and Merge branches. | Solver-state continuity across output intervals; general reset/event classes; implicit/stiff DAEs; robust multiple/tangential crossing policies. Controls beside a Transport Delay or Limited Integrator are tested at output times; with location off, controls are not tested at the intermediate solver steps that Simulink takes. |
| Code generation | Supported static real-double C99 subset, RK4 including registered guard/continuous-control events, hierarchy, root input callbacks, independent clocks, transactional contexts and selected builtin Function mappings; Transport Delay and Limited Integrator on the flat path; adaptive [`ode45`](CODEGEN.md#adaptive-ode45-export) for flat models and conditional hierarchies with shared continuous states, [registered events](CODEGEN.md#event-enabled-c-export) and double solver settings. [ode15s](CODEGEN.md#stiff-ode15s-export) with SUNDIALS IDA on both paths. | General event classes; user `.m` Functions in standalone C; broader Function/multi-output signatures; configurable namespaces, parameter tuning, deployment targets and integration. Arbitrary Octave translation remains open. |
| Generated Octave loop | Generated RK4, ode23 and ode45 loops schedule repeating input samples and handle final switches to zero. Adaptive ode23 and ode45 support scalar, vector and matrix Integrators, including mixed shapes. Tests compare decay and delayed steps through nested virtual subsystems across solver switches with the interpreter. | Scalar expansion of delay initial values with adaptive array states, explicit sample clocks, conditional bodies and persistent command API step controllers require interpretation. |
| Accelerator mode | Cached compiled C (MEX) runs through `ob_run` option `accelerate`, `ob_accelerate` or `SimulationMode`: `rk4` and `ode45` for flat models and models with conditional subsystems, multiple-output Functions, zero crossings or continuous controls, and user `.m` Functions in flat models (called back into Octave). Numerical outputs match interpreted runs. Conditional cores expose only their outputs; delay histories are enlarged automatically on overflow; `'auto'` falls back to interpretation outside the subset. `ode15s` with SUNDIALS IDA on both paths. | In models that need the typed exporter (conditional subsystems, multiple-output Functions, zero crossings): user Functions, Transport Delays and Limited Integrators; algebraic loops. Nonfinite values from C-mapped blocks fail accelerated runs (also with `'auto'`). No separate Rapid Accelerator or standalone executable packaging (`rapid-accelerator` runs the same accelerator). The MEX gateway is verified on Windows and on Linux (POSIX threads); macOS is unverified. |
| Scheduling | Explicit periods/offsets, deterministic simultaneous hits, enabled inner clocks, inherited control-clock unions and sample-and-hold Rate Transitions; Simulink's Integrity/Deterministic Rate Transition modes between explicit rates with `ob_rate_transition` (29 recorded Simulink cases agree). The command API exposes those modes with a positive `OutPortSampleTime` and an explicit input rate or `OctaveInputSampleTime` = `auto` for direct clocks and paths through Gain, Sum and Product; its inherited-rate default and the editor's native block remain sample-and-hold. Unprotected (integrity-off) continuous transfers give direct Integrators, Limited Integrator data ports and continuous Gain/Sum/Product a major-step value, in Octave, C export and the accelerator (C export refuses such a hold together with continuous subsystem controls and zero crossings); the recorded Simulink traces agree. | Full automatic sample-time propagation; propagation through additional algebraic blocks and subsystem ports (Outports of enabled bodies with inner clocks already follow their sources' rates); the builder needs explicit rates and the API needs a known or inferable source clock or an explicit input rate; discrete-to-continuous and inherited (−1) output rates are not covered; unprotected continuous transfers refresh their consumers at scheduled boundaries only, and only in the same diagram: consumers reached through a virtual subsystem port, and arithmetic whose clock stays unresolved (for example with a Step, Sine Wave, Ramp, root Inport or Function input; only Clock, Integrator, Limited Integrator and From Workspace with `SampleTime` 0 count as continuous sources), keep the output-rate hold ([MULTIRATE.md](MULTIRATE.md#unprotected-continuous-transfers)); asynchronous/multitasking scheduling and preemption guarantees. |
| Linearization and analysis | `ob_linearize` (linmod; central differences by default, and `'Method','v5'` follows `linmod(...,'v5')`'s perturbation rule), `ob_findop` (trim with hard constraints), `ob_bode` (frequency response, margin/allmargin) and `ob_stepinfo` (stepinfo), checked against Simulink 26.2 linmod/trim and Simulink step and sine traces. | Continuous Integrator/Limited Integrator states only: discrete, delay, rate-transition and conditional states raise `ob_linearize:unsupported` (Simulink's `linmod` instead drops a Transport Delay at its default Pade order 0 and freezes discrete states with a warning); no Simulink Control Design (`linearize`/`findop` operating-point specifications, linearization I/O points); trim's "as close as possible" targets and DX0/IDX; MATLAB bode/margin/stepinfo comparisons (Control System Toolbox not installed). See [ADVANCED_EXTENSIONS.md](ADVANCED_EXTENSIONS.md#linearization-and-analysis). |
| Algebraic systems | Smooth fixed-shape real-double components, warm starts, matrix signals (in native models with `algebraic_initial`; command-API loops are scalar only), virtual boundaries and finite/residual diagnostics. | Broader loop blocks and atomic hierarchy analysis; sparse/analytic Jacobians and large-loop performance; implicit DAEs. C export rejects algebraic loops. |
| Signals and blocks | Real numeric matrix signals, common math/control primitives, multiple Function outputs, [advanced builders](ADVANCED_EXTENSIONS.md) for PID, linear systems, lookup tables, sampled slew limiting and sampled relay hysteresis (analytic tests only for those two sampled builders), plus Transport Delay and the Limited Integrator (output limits, sampled external reset including level and level hold) in the Octave runtime and flat C export, checked against Simulink 26.2 traces. Since 0.3.0, native-primitive builders for Backlash, Quantizer, MinMax, Saturation and Dead Zone Dynamic, Sign, Coulomb & Viscous Friction, Relational and Logical Operators, Mux/Demux with declared widths, Multiport Switch with contiguous or grouped numeric indices, time- and sample-based Pulse Generator, Chirp Signal, `Integrator, Second-Order` and first-order filters, each checked against Simulink 26.2 traces, strict C99 export and the accelerator. Per-channel Backlash widths, single-input MinMax and logical reductions run in Octave, standalone C and MEX. Experimental FIR and sliding moving-average builders are checked against Octave filter, C99 and acceleration. | Boolean signals (Relational/Logical Operators output double 0/1); Relational `isInf`/`isNaN`/`isFinite`; Multiport Switch diagnostics by default (`sim` applies `DiagnosticForDefault` to recorded samples in root and virtual diagrams only with the opt-in model parameter `OctaveMultiportDiagnostics`), during execution or inside conditional bodies, enumerated indices and NaN controls; general signal-width propagation beyond fixed forward inference in the R2026b profile; `Integrator, Second-Order` options and its Limited variant; exponential averaging, run-time changes to FIR tap counts or frame sizes (R2026b infers fixed dimensions and per-channel history orientation before simulation, native builders require explicit sizes) and Bus Creator/Selector blocks; Transport Delay and Limited Integrator in zero-crossing runs, conditional bodies and the conditional/event C exporter; event-located integrator resets; zero or per-element Transport Delay times; bus signals and additional data types; broader libraries and diagnostics. |
| Models and ecosystem | Octave Blocks model files and resumable MAT contexts, examples, editor configuration and undo/redo; a [Simulink-style command API](SIMULINK_API.md) (`new_system`, `add_block`, `add_line`, `set_param`, `get_param`, `find_system`, `sim`, ...) accepting the exact Simulink R2026b library paths and `built-in/<BlockType>` forms listed in SIMULINK_API.md, with Simulink's BlockType, parameter names and defaults checked against live Simulink 26.2 (the Discrete FIR Filter, Discrete and Commonly Used Delay, Memory and From Workspace defaults in `simulink-edge-cases-reference.json`); `SimulationMode` normal/accelerator/rapid-accelerator; `SaveFormat` `Dataset` with Dataset-like `yout`/`logsout` structs (`getElement`, `getElementNames`, `numElements`) whose layout was recorded in Simulink 26.2 (the access handles resolve through the public `ob_simulink`, so Octave binary/text save and load work; MAT files need the handles removed and `ob_simulink ('dataset', s)` to rebuild them). | `Simulink.SimulationData.Dataset`, `timeseries` and `Simulink.SimulationOutput` objects (structs stand in for them); line names and port signal logging; per-signal logging rates; To Workspace `Timeseries`; model references, subsystem variants, Simulink `.slx`/`.mdl` import/export, library/toolbox compatibility, Stateflow, Simscape and other product integrations. |

Existing limits are documented in [README.md](../README.md),
[CONDITIONAL.md](CONDITIONAL.md), [CONTINUOUS_CONTROLS.md](CONTINUOUS_CONTROLS.md),
[ZERO_CROSSINGS.md](ZERO_CROSSINGS.md), [ALGEBRAIC.md](ALGEBRAIC.md),
[MULTIRATE.md](MULTIRATE.md) and [CODEGEN.md](CODEGEN.md). These subsets are not
a claim of file, block, solver or generated-code parity with Simulink. The
latest gate results are in [VALIDATION.md](VALIDATION.md).

## Event C evidence (2026-11-14)

On 2026-11-14, the integrated experimental path passed:

- `Test-EventCodegen.ps1 -ExperimentalTyped`: 43 analytical numeric models and
  two API harnesses compiled/executed with `-std=c99 -O2 -Wall -Wextra -Werror`.
  All 392 numeric channels matched Octave; worst scaled error 0.
- `Test-EventCodegenEdges.ps1 -ExperimentalTyped`: six independent numeric
  edge models and one guard-overflow API harness passed the same strict gate.
  All 30 numeric channels matched Octave; worst scaled error 0.

Local logs are `../archive/test-runs/octave-blocks-validation/event-c-20261114-integration.log` and
`../archive/test-runs/octave-blocks-validation/event-c-20261114-edges.log`. Generated artifacts are in
the corresponding directories without `.log`; they are ignored by Git. These
results preceded activation of the public route. The final registered check
set then passed through public `ob_codegen`: 21 Octave suites, 25 BIST checks,
235 strict C99 cases (219 numerical models, sixteen API harnesses), and expanded
Qt checks. Worst observed numerical scaled error was 0. This includes eleven
nested models/three metadata APIs and two exact editor exports. The main gate's
execution handle became unavailable after Qt callbacks; its completed stages
were retained, and the final Qt/C stage and BIST were rerun with exit 0. See
[VALIDATION.md](VALIDATION.md) for precise logs and verification scope.

## Next acceptance milestones

1. **Event-enabled RK4 C export: implemented and verified.** Public routing,
   active/dormant nested descendants, source jumps, coincidence, plateau/equality,
   metadata, finite failures, instance isolation, rollback/retry and editor export
   have acceptance coverage. Invalid/unsupported exports preserve caller files;
   the ordinary event-off C cases still pass. This closes the named milestone,
   not all event classes, all possible models or live Simulink trace parity.
   [Runtime contract and commands](EVENT_CODEGEN_DEVELOPMENT.md).
2. **Conditional semantic variants and atomic dependencies.** Specify and test
   combined enable/trigger/reset behavior, initialization and nested policy
   precedence. Derive boundary feedthrough per output; accept state-broken
   feedback and reject genuine unsupported loops without adding artificial
   delays. Exercise Octave, C, persistence and editor configuration consistently.
3. **Adaptive execution and emission.** Flat and conditional models export
   with `ode45`. Registered events restart integration from the located
   crossing. The [event tests](CODEGEN.md#event-enabled-c-export) cover
   state guards, two crossings between outputs and continuous enable changes.
   `ode15s` exports and accelerates through SUNDIALS IDA
   ([CODEGEN.md](CODEGEN.md#stiff-ode15s-export)). Remaining work includes
   preserving adaptive solver state across output requests while respecting
   source, clock and event boundaries.
   DAE constraints require their own initialization/residual acceptance.
4. **Broader libraries, scheduling and tooling.** Implement the open items in
   the table as documented milestones with executable examples, independent
   references, meaningful failure tests, editor/file roundtrips where relevant,
   and explicit supported/unsupported contracts. No ecosystem item is marked
   complete merely because the present regression suite does not exercise it.

## MATLAB, Simulink and REA reference limits

[REFERENCE_EVIDENCE.md](REFERENCE_EVIDENCE.md) records the development probes and
their limits. Simulink 26.2 (MATLAB R2026b Update 1) is installed and licensed:
`reference_ob_environment.m` builds and simulates a model and records the result
in `matlab-environment.json`. An earlier probe that reported no Simulink relied
on a license test alone. Recorded Simulink traces now verify:

- the sampled conditional, combined and nested-reset semantics, including
  Simulink's default `compatibility` trigger state (`test_ob_simulink_conditional`:
  all 304 cases match);
- continuous controls and primitive crossings under ode45/ode15s, multiple
  outputs, inner clocks and Outport timing (`test_ob_simulink_extended`: all 88 recorded cases agree,
  including protected and unprotected Rate Transition traces);
- Transport Delay and Limited Integrator behaviour
  (`test_ob_simulink_delay_integrator`: 22 agree, 29 documented differences);
- the command API (`test_ob_simulink_api_reference`, 199 checks, including
  the 0.3.0 library blocks and the `Dataset` layout);
- the 0.3.0 builders and their later extensions (`test_ob_nonlinear_builders`:
  55 recorded cases, including per-channel Backlash and single-input
  reductions;
  `test_ob_routing_builders`: 90 recorded cases, including grouped Multiport
  Switch indices) and analysis functions
  (`test_ob_analysis`: Simulink linmod/trim and step/sine traces);
- the nine shared benchmark cases (`test_ob_simulink_benchmarks`: 4 agree,
  5 documented differences, interpreted and accelerated).

Recorded MATLAB builtin numeric comparisons cover their named operations only.

The two bounded REA scans observed 237 filesystem entries each, read **zero
file payloads/bytes**, and found no runtime candidates. They provide installation
metadata, not simulation algorithms or observed engine behavior. Further MATLAB
or REA work should answer a specific unresolved compatibility question and retain
reproducible evidence; static inspection cannot substitute for runtime results.

Live traces cover only the recorded scenarios. Unverified cases include
very short shared zero plateaus under continuous
controls, large time offsets on Enable and Trigger, and generated C
compared with Simulink Coder. The edge-case file
(`simulink-edge-cases-reference.json`, 175 cases of limits, non-finite
values, time grids, solvers, data types, algebraic loops, sampled
conditional plateaus and linearization, recorded on 2026-12-16 with MATLAB R2026b) is compared strictly by `test_ob_simulink_edge_cases`: 115 cases agree on the same operation, 4 compare different rounding blocks, 4 check Simulink alone, 7 are rejected by both, and 45 are documented differences with
Simulink's outcome pinned (most in [LIMITATIONS.md](LIMITATIONS.md#other-gaps-and-workarounds));
none is pending. The five library blocks it records (Discrete and Commonly
Used Delay, Memory, From Workspace, Discrete FIR Filter) agree on every
dialog value Octave Blocks exposes.
Regenerate a reference with its `reference_ob_*.m` producer
in MATLAB before making a new claim, and keep those evidence gaps distinct from
missing runtime, editor or code-generation functionality.
