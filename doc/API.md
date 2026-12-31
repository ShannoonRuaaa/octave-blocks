# Public API and stability policy

The inventory below covers every installed function. **Stable** functions
are the 1.x public API. **Experimental** functions and example topologies
may change in any release. **Candidate** functions are proposed additions under evaluation and carry the same compatibility policy as experimental functions. Each release gate is recorded in
`tests/validation/v<version>/` of its tagged commit: the 1.0.0 gate in
`tests/validation/v1.0.0/` of `v1.0.0`, and the 1.1.0 gate in
`tests/validation/v1.1.0/` in the 1.1.0 release preparation. Earlier dated evidence is in
[VALIDATION.md](VALIDATION.md).

Within 1.x, stable functions keep their documented signatures, options and
result fields, and their default numerical results change only for
documented bug fixes recorded in [NEWS](../NEWS). A removal requires a major
release after at least one minor release with an identified deprecation
warning ([RELEASING.md](RELEASING.md#version-numbers)).

## Data structures

These structures are part of the stable API: within 1.x their
documented fields keep their names and meaning (the rules are in
[RELEASING.md](RELEASING.md#version-numbers)). New fields may be added.
`test_ob_api_contract` checks that every field in the tables below exists.

### Model

A model is a struct with `blocks`, a struct array, and `edges`; the file
format around it is in [MODEL_FORMAT.md](MODEL_FORMAT.md).

| Model field | Content |
| --- | --- |
| `blocks` | struct array; each block has `type` (block type name), `value` (its parameter: a number, a struct or a child model for a Subsystem), `name`, and `x`, `y` (editor position in the unit square); Function blocks may add `outputs` (output count) |
| `edges` | N-by-4 `[source source_port target target_port]` rows, or legacy N-by-2 `[source target]` rows (`ob_edges` returns the four-column form) |
| `inputs` | optional cell array of root input signals, one per root Inport number (`ob_input_signal`, including its optional `zero_after` and `repeat_step` fields) |
| `sample_times` | optional N-by-2 `[period offset]` rows, one per block |
| `execution` | in a Subsystem's child model: optional execution settings (mode, states, outputs, initial outputs, control) |

A model may also carry `port_shapes`, an optional cell vector indexed by
Inport number. A nonempty `[rows cols]` entry declares the shape that port
accepts; a root dataset or an incoming signal of another shape raises
`octave_blocks:PortShape` ([details](ADVANCED_EXTENSIONS.md)).
Since 1.1.0 the child model that `ob_rate_transition` returns for an
unprotected transfer (continuous input, integrity off) carries
`unprotected_transfer = true`; models built by 1.0.0 lack it and keep the
output-rate hold ([MODEL_FORMAT.md](MODEL_FORMAT.md#fields-added-in-110)).

### `ob_run` result

| Result field | Content |
| --- | --- |
| `t` | output times, a column vector |
| `values` | cell array `values{sample, block}`: the first output of each root block |
| `flat_values` | cell array of every compiled (flattened) block's first output, one row per time |
| `order` | execution order of the compiled blocks |
| `solver` | name of the solver used |
| `solver_options` | normalized options (`solver`, `reltol`, `abstol`, `maxstep`, `zero_crossings`, `accelerate` (`false`, `true`, `'auto'`, or from 1.1.0 `'octave'` or `'engine'`); from 1.1.0 also `translate_functions`, only when it is true) |
| `integration_steps` | integration intervals, summed across solver restarts |
| `signal_map` | struct array mapping hierarchy paths to `flat_values` columns |
| `block_paths` | hierarchy path of each compiled block |
| `compiled_model` | the flattened model that ran |
| `inputs` | normalized root input tables |
| `sample_hits` | discrete hit times of each compiled block |
| `sample_times` | `[period offset]` of each compiled block |
| `events` | located zero-crossing events (empty unless `zero_crossings`) |
| `accelerated` | true when compiled C produced the result |
| `accelerate_fallback` | empty, or the `identifier` and `message` of the accelerator error after `accelerate = 'auto'` interpreted the model; always empty with `accelerate = 'octave'` (1.1.0), whose result equals the interpreted one (the second output, `info`, says how it ran) |

With `accelerate = 'octave'`, the generated loop supports `ode23` and `ode45`
for eligible Integrators with double tolerances and step bounds. Row vectors,
column vectors and matrices retain their shapes, including in flattened
virtual subsystems. For adaptive array states, give each
Transport Delay an initial output with the same shape as its input. For
example, use `struct ('delay', 0.2, 'initial', zeros (2, 3))` for a 2-by-3
signal. Scalar expansion in this case uses the interpreter.
Generated loops also support repeating zero-order hold inputs and the
`zero_after` option for held or interpolated tables. At the last knot,
the logged signal retains its final sample. Integration after the knot
uses zero. Repeating clocks advance even across sparse output requests.

For example, set `opts = struct ('solver', 'ode23', 'accelerate', 'octave')`
and call `[result, info] = ob_run (model, t, opts)`. Check `info.mode` and
`info.reason` for fallback. Models that carry adaptive controller state
across requested outputs use the interpreter.

From 1.1.0, `[result, info] = ob_run (...)` also returns how the run was
made: `mode` (`'interpreted'`, `'c'`, `'octave'` or `'engine'`), `function` (the
generated function, MEX or engine name), `reused` (session cache hit), `defined`
(the generated Octave function was defined by this call), `generate_time`,
`run_time` (seconds), `reason` (why the run was not accelerated, or
`''`), and `inlined_functions` and `inlined_delays` (indices into
`result.compiled_model.blocks` of the Function blocks and Transport Delays a
generated Octave run evaluated inline; empty otherwise).
`accelerate = 'octave'` is described in
[RUNTIME.md](RUNTIME.md#generated-octave-runs); its results are
bit-identical to interpreted runs. `accelerate = 'engine'` (precompiled engine, opt-in) is
described in [CODEGEN.md](CODEGEN.md#accelerated-simulation); its results are
bit-identical to `accelerate = true` on the same toolchain, and a model outside
its subset raises `octave_blocks:accelerate_unsupported` (no fallback).

For selective logging during simulation, use
[`ob_run_logged (model, t, ids, engine, stride, options)`](RUNTIME.md#selective-logging-and-native-execution).
It returns a compact numeric log with fields `t`, `ids` and `values`.
The following accessors expect the full result from `ob_run`.

`ob_scope_data (result, path, port)` returns a numeric matrix with one row
per output time; a matrix signal's elements become columns in Octave column
order. `path` is a root block index or a hierarchy path such as `[1 2]`
(block 2 inside root subsystem 1); `port` defaults to 1.
`ob_signal_values` returns the same samples as a cell column.

Use `n = ob_scope_csv (result, path, 'trace.csv', 10, port)` to export
the first sample and every tenth one after it. The optional stride and
port both default to 1. The file has no header. Each row contains the
original time followed by the signal elements in the same column order
as `ob_scope_data`. The return value is the row count. The last sample
is included only if it falls on the stride. This reduces export size
without changing the simulation or its in-memory log. Use a new file on
a filesystem supporting hard links so an existing file cannot be replaced.

### `sim` output

`sim` returns a struct (Simulink returns a `SimulationOutput` object); the
complete description, including the Array, Structure and StructureWithTime
formats, is in [SIMULINK_API.md](SIMULINK_API.md#simulation-output).

| Output field | Content |
| --- | --- |
| `tout` | output times |
| `yout` | root Out1 signals in the model's `SaveFormat` (with `Dataset`, a Dataset-like struct) |
| `logsout` | Scope signals (only when a Scope was logged); with `Dataset`, a Dataset-like struct |
| `who` | sorted names of the logged variables |
| `ErrorMessage` | empty after a successful run |
| `SimulationMetadata` | `ModelName`, `Solver`, `IntegrationSteps`, `Events`, `ModelInfo` (`SolverInfo`, `StartTime`, `StopTime`, `SimulationMode`), `TimingInfo`, `Accelerated`, `ExecutionInfo` |
| `result` | the full `ob_run` result |

A Dataset-like `yout` or `logsout` has `Name`, `numElements`, `Elements` and
the access functions `getElement`, `get` and `getElementNames`. Each element
has `Name`, `PropagatedName`, `BlockPath`, `PortType`, `PortIndex` and
`Values`, a timeseries-like struct with `Name`, `Time`, `Data`,
`IsTimeFirst` and `Length` ([SIMULINK_API.md](SIMULINK_API.md#dataset-output)).

## Installed function inventory

Command wrappers in `inst/simulink/` are available only after
`ob_simulink_setup ()`. Implementation in `inst/private/` is not public.
`ob_discrete_fir` and `ob_moving_average`, and the `Discrete FIR Filter`
library mapping built on them, are experimental in 1.0. They are verified
against Octave's `filter`, C export and the accelerator but not yet against
Simulink traces, and their arguments and frame handling may change in a 1.x
release.

| Function | Status | Location |
| --- | --- | --- |
| `ob_accelerate` | stable | `inst/` |
| `ob_atomic_feedthrough` | experimental | `inst/` |
| `ob_backlash` | stable | `inst/` |
| `ob_bode` | stable | `inst/` |
| `ob_bias` | stable | `inst/` |
| `ob_c2d_state_space` | stable | `inst/` |
| `ob_chirp` | stable | `inst/` |
| `ob_codegen` | stable | `inst/` |
| `ob_connect` | stable | `inst/` |
| `ob_coulomb_viscous_friction` | stable | `inst/` |
| `ob_dead_zone_dynamic` | stable | `inst/` |
| `ob_demux` | stable | `inst/` |
| `ob_digital_clock` | stable | `inst/` |
| `ob_disconnect` | stable | `inst/` |
| `ob_discrete_filter` | stable | `inst/` |
| `ob_discrete_fir` | experimental | `inst/` |
| `ob_discrete_state_space` | stable | `inst/` |
| `ob_discrete_transfer_function` | stable | `inst/` |
| `ob_edges` | stable | `inst/` |
| `ob_export_control` | candidate | `inst/` |
| `ob_findop` | stable | `inst/` |
| `ob_first_order_filter` | stable | `inst/` |
| `ob_import_control` | candidate | `inst/` |
| `ob_hit_crossing` | stable | `inst/` |
| `ob_unary_minus` | stable | `inst/` |
| `ob_slider_gain` | stable | `inst/` |
| `ob_polynomial` | stable | `inst/` |
| `ob_dot_product` | stable | `inst/` |
| `ob_reciprocal_sqrt` | stable | `inst/` |
| `ob_signed_sqrt` | stable | `inst/` |
| `ob_sum_of_elements` | stable | `inst/` |
| `ob_product_of_elements` | stable | `inst/` |
| `ob_minmax_running_resettable` | stable | `inst/` |
| `ob_sine_wave_function` | stable | `inst/` |
| `ob_compare_to_constant` | stable | `inst/` |
| `ob_compare_to_zero` | stable | `inst/` |
| `ob_interval_test` | stable | `inst/` |
| `ob_interval_test_dynamic` | stable | `inst/` |
| `ob_detect_change` | stable | `inst/` |
| `ob_detect_increase` | stable | `inst/` |
| `ob_detect_decrease` | stable | `inst/` |
| `ob_detect_rise_positive` | stable | `inst/` |
| `ob_detect_rise_nonnegative` | stable | `inst/` |
| `ob_detect_fall_negative` | stable | `inst/` |
| `ob_detect_fall_nonpositive` | stable | `inst/` |
| `ob_combinatorial_logic` | stable | `inst/` |
| `ob_shift_arithmetic` | stable | `inst/` |
| `ob_counter_free_running` | stable | `inst/` |
| `ob_counter_limited` | stable | `inst/` |
| `ob_wrap_to_zero` | stable | `inst/` |
| `ob_discrete_zero_pole` | stable | `inst/` |
| `ob_transfer_fcn_first_order` | stable | `inst/` |
| `ob_transfer_fcn_lead_or_lag` | stable | `inst/` |
| `ob_transfer_fcn_real_zero` | stable | `inst/` |
| `ob_difference` | stable | `inst/` |
| `ob_discrete_derivative` | stable | `inst/` |
| `ob_tapped_delay` | stable | `inst/` |
| `ob_first_order_hold` | stable | `inst/` |
| `ob_unit_delay_enabled` | stable | `inst/` |
| `ob_unit_delay_resettable` | stable | `inst/` |
| `ob_repeating_sequence_stair` | stable | `inst/` |
| `ob_repeating_sequence_interpolated` | stable | `inst/` |
| `ob_uniform_random_number` | stable | `inst/` |
| `ob_random_number` | stable | `inst/` |
| `ob_band_limited_white_noise` | stable | `inst/` |
| `ob_derivative` | stable | `inst/` |
| `ob_second_order_integrator_limited` | stable | `inst/` |
| `ob_pwm` | stable | `inst/` |
| `ob_vector_concatenate` | stable | `inst/` |
| `ob_assignment` | stable | `inst/` |
| `ob_manual_switch` | stable | `inst/` |
| `ob_index_vector` | stable | `inst/` |
| `ob_prelookup` | stable | `inst/` |
| `ob_interpolation_prelookup` | stable | `inst/` |
| `ob_input_signal` | stable | `inst/` |
| `ob_input_value` | stable | `inst/` |
| `ob_linearize` | stable | `inst/` |
| `ob_load_model` | stable | `inst/` |
| `ob_logical_operator` | stable | `inst/` |
| `ob_lookup_table_1d` | stable | `inst/` |
| `ob_lookup_table_2d` | stable | `inst/` |
| `ob_minmax` | stable | `inst/` |
| `ob_model_at` | stable | `inst/` |
| `ob_moving_average` | experimental | `inst/` |
| `ob_multiport_switch` | stable | `inst/` |
| `ob_mux` | stable | `inst/` |
| `ob_pid_controller` | stable | `inst/` |
| `ob_pid_controller_2dof` | stable | `inst/` |
| `ob_pulse_generator` | stable | `inst/` |
| `ob_quantizer` | stable | `inst/` |
| `ob_rate_limiter` | stable | `inst/` |
| `ob_rate_transition` | stable | `inst/` |
| `ob_relational_operator` | stable | `inst/` |
| `ob_relay` | stable | `inst/` |
| `ob_repeating_sequence` | stable | `inst/` |
| `ob_run` | stable | `inst/` |
| `ob_runtime_init` | stable | `inst/` |
| `ob_runtime_outputs` | stable | `inst/` |
| `ob_raspi_run` | experimental | `inst/` |
| `ob_raspi_example` | experimental | `inst/examples/` |
| `ob_runtime_step` | stable | `inst/` |
| `ob_saturation_dynamic` | stable | `inst/` |
| `ob_save_model` | stable | `inst/` |
| `ob_run_logged` | candidate | `inst/` |
| `ob_scope_data` | stable | `inst/` |
| `ob_scope_csv` | candidate | `inst/` |
| `ob_scope_paths` | stable | `inst/` |
| `ob_second_order_integrator` | stable | `inst/` |
| `ob_selector` | stable | `inst/` |
| `ob_set_model_at` | stable | `inst/` |
| `ob_sign` | stable | `inst/` |
| `ob_signal_generator` | stable | `inst/` |
| `ob_signal_values` | stable | `inst/` |
| `ob_simulink_setup` | stable | `inst/` |
| `ob_simulink_atan2` | experimental | `inst/` |
| `ob_simulink_fcn_builtin` | experimental | `inst/` |
| `ob_simulink_fcn_default` | experimental | `inst/` |
| `ob_simulink_log` | experimental | `inst/` |
| `ob_simulink_log10` | experimental | `inst/` |
| `ob_simulink_asin` | experimental | `inst/` |
| `ob_simulink_acos` | experimental | `inst/` |
| `ob_simulink_reciprocal` | experimental | `inst/` |
| `ob_simulink_lower` | experimental | `inst/` |
| `ob_simulink_upper` | experimental | `inst/` |
| `ob_simulink_sqrt` | experimental | `inst/` |
| `ob_simulink` | stable | `inst/` |
| `ob_state_space` | stable | `inst/` |
| `ob_hybrid_loop` | experimental | `inst/` |
| `ob_check_diagram` | experimental | `inst/` |
| `ob_luenberger_observer` | experimental | `inst/` |
| `ob_rc` | experimental | `inst/` |
| `ob_rlc` | experimental | `inst/` |
| `ob_dc_motor` | experimental | `inst/` |
| `ob_stepinfo` | stable | `inst/` |
| `ob_subsystem_template` | stable | `inst/` |
| `ob_transfer_function` | stable | `inst/` |
| `ob_zero_pole` | stable | `inst/` |
| `octave_blocks` | stable | `inst/` |
| `ob_algebraic_example` | experimental | `inst/examples/` |
| `ob_combined_continuous_example` | experimental | `inst/examples/` |
| `ob_combined_control_example` | experimental | `inst/examples/` |
| `ob_combined_enable_wave` | experimental | `inst/examples/` |
| `ob_combined_trigger_wave` | experimental | `inst/examples/` |
| `ob_conditional_example` | experimental | `inst/examples/` |
| `ob_continuous_control_example` | experimental | `inst/examples/` |
| `ob_control_example` | experimental | `inst/examples/` |
| `ob_demo_function` | experimental | `inst/examples/` |
| `ob_demo_multi_function` | experimental | `inst/examples/` |
| `ob_enabled_continuous_example` | experimental | `inst/examples/` |
| `ob_enabled_multirate_example` | experimental | `inst/examples/` |
| `ob_example` | experimental | `inst/examples/` |
| `ob_function_example` | experimental | `inst/examples/` |
| `ob_gated_outputs_example` | experimental | `inst/examples/` |
| `ob_input_example` | experimental | `inst/examples/` |
| `ob_linear_system_example` | experimental | `inst/examples/` |
| `ob_multioutput_example` | experimental | `inst/examples/` |
| `ob_multirate_example` | experimental | `inst/examples/` |
| `ob_observer_feedback_example` | experimental | `inst/examples/` |
| `ob_oscillator` | experimental | `inst/examples/` |
| `ob_scalar_initial_example` | experimental | `inst/examples/` |
| `ob_staggered_enables_example` | experimental | `inst/examples/` |
| `ob_subsystem_example` | experimental | `inst/examples/` |
| `ob_tutorial` | experimental | `inst/examples/` |
| `ob_two_channel_controller_example` | experimental | `inst/examples/` |
| `ob_zero_crossing_example` | experimental | `inst/examples/` |
| `add_block` | stable | `inst/simulink/` |
| `add_line` | stable | `inst/simulink/` |
| `bdclose` | stable | `inst/simulink/` |
| `bdIsLoaded` | stable | `inst/simulink/` |
| `close_system` | stable | `inst/simulink/` |
| `delete_block` | stable | `inst/simulink/` |
| `delete_line` | stable | `inst/simulink/` |
| `find_system` | stable | `inst/simulink/` |
| `get_param` | stable | `inst/simulink/` |
| `load_system` | stable | `inst/simulink/` |
| `add_param` | experimental | `inst/simulink/` |
| `addterms` | experimental | `inst/simulink/` |
| `attachConfigSet` | experimental | `inst/simulink/` |
| `batchsim` | experimental | `inst/simulink/` |
| `bdIsDirty` | experimental | `inst/simulink/` |
| `bdIsLibrary` | experimental | `inst/simulink/` |
| `bdIsSubsystem` | experimental | `inst/simulink/` |
| `bdroot` | experimental | `inst/simulink/` |
| `delete_param` | experimental | `inst/simulink/` |
| `detachConfigSet` | experimental | `inst/simulink/` |
| `dlinmod` | experimental | `inst/simulink/` |
| `findop` | experimental | `inst/simulink/` |
| `gcb` | experimental | `inst/simulink/` |
| `gcbh` | experimental | `inst/simulink/` |
| `gcs` | experimental | `inst/simulink/` |
| `getActiveConfigSet` | experimental | `inst/simulink/` |
| `getConfigSet` | experimental | `inst/simulink/` |
| `getConfigSets` | experimental | `inst/simulink/` |
| `getfullname` | experimental | `inst/simulink/` |
| `getSimulationJobs` | experimental | `inst/simulink/` |
| `getSimulinkBlockHandle` | experimental | `inst/simulink/` |
| `isSimulinkStarted` | experimental | `inst/simulink/` |
| `linmod` | experimental | `inst/simulink/` |
| `parsim` | experimental | `inst/simulink/` |
| `replace_block` | experimental | `inst/simulink/` |
| `setActiveConfigSet` | experimental | `inst/simulink/` |
| `slbuild` | experimental | `inst/simulink/` |
| `slCharacterEncoding` | experimental | `inst/simulink/` |
| `sldiagnostics` | experimental | `inst/simulink/` |
| `slIsFileChangedOnDisk` | experimental | `inst/simulink/` |
| `sltrace` | experimental | `inst/simulink/` |
| `start_simulink` | experimental | `inst/simulink/` |
| `trim` | experimental | `inst/simulink/` |
| `Simulation` | experimental | `inst/simulink/` |
| `find_mdlrefs` | experimental | `inst/simulink/` |
| `fixdt` | experimental | `inst/simulink/` |
| `libinfo` | experimental | `inst/simulink/` |
| `linearize` | experimental | `inst/simulink/` |
| `modeladvisor` | experimental | `inst/simulink/` |
| `sldiscmdl` | experimental | `inst/simulink/` |
| `slexpr` | experimental | `inst/simulink/` |
| `new_system` | stable | `inst/simulink/` |
| `open_system` | stable | `inst/simulink/` |
| `save_system` | stable | `inst/simulink/` |
| `set_param` | stable | `inst/simulink/` |
| `sim` | stable | `inst/simulink/` |

## Additions in 1.1.0

Stable functions gained optional arguments, outputs and parameters only,
so 1.0 calls keep working ([NEWS](../NEWS) lists every change):

- `[model, keys] = ob_multiport_switch (n, order, default, indices)`:
  `indices` (default `{}`) gives one integer group per data port with
  `order` `'Specify indices'`; `keys` lists the control values that select
  a data port.
- The command API's Multiport Switch has the dialog parameter
  `DataPortIndices` (default `{1,2,3}`) and accepts `DataPortOrder`
  `Specify indices`; its Rate Transition accepts `OctaveInputSampleTime`
  `auto`; the new model parameter `OctaveMultiportDiagnostics` (default
  `off`) opts in to Multiport Switch `DiagnosticForDefault` checks by `sim`
  ([SIMULINK_API.md](SIMULINK_API.md#model-configuration)).
- The `compiled_model` of an `ob_run` result gains `major_holds`, the
  private hold blocks of unprotected Rate Transitions
  ([MULTIRATE.md](MULTIRATE.md#unprotected-continuous-transfers)).
- New identifiers: `ob_simulink:MultiportDefault`, the
  `ob_multiport_switch:` and `ob_rate_transition:` identifiers and
  `octave_blocks:UnprotectedTransfer` (tables below and in
  [SIMULINK_API.md](SIMULINK_API.md#error-identifiers)).

## Saved models

[MODEL_FORMAT.md](MODEL_FORMAT.md) defines the version marker and legacy
normalization; models saved by every earlier release are reloaded and
compared by `test_ob_model_fixtures`. The structures returned by the
implementation are in [Data structures](#data-structures).

## Selected implemented diagnostic identifiers

Every rejection of the command API, C export and the accelerator carries an
identifier; the complete lists are in
[SIMULINK_API.md](SIMULINK_API.md#error-identifiers) and
[CODEGEN.md](CODEGEN.md#error-identifiers). Others:

| Identifier | Meaning |
| --- | --- |
| `octave_blocks:QtUnavailable` | No Qt toolkit is available in the current build/session. |
| `ob_load_model:InvalidPath` | File path is not a nonempty character row. |
| `ob_load_model:FileNotFound` | The requested file does not exist. |
| `ob_load_model:MissingModel` | The file has no model variable. |
| `ob_load_model:InvalidFormatVersion` | Schema marker is not a positive numeric integer scalar. |
| `ob_load_model:UnsupportedFormatVersion` | Schema marker is newer than the supported version. |
| `ob_save_model:InvalidPath` | Destination path is not a nonempty character row. |
| `ob_save_model:WriteFailed` | Replacing the destination with the temporary save failed. |
| `ob_run:ode15sUnavailable` | Octave was built without the required SUNDIALS IDA backend. |
| `octave_blocks:accelerate_unsupported` | Model or options are outside the accelerator subset. |
| `octave_blocks:accelerate_unavailable` | Compiler, build, cache or MEX loading is unavailable. |
| `octave_blocks:accelerate_capacity` | Compiled delay history exceeded all retried capacities. |
| `octave_blocks:accelerate_runtime` | The compiled model reported a runtime failure. |
| `octave_blocks:accelerate_engine_program` | The precompiled engine (`accelerate = 'engine'`) was given a program that fails its validation (internal error; 1.1.0). |
| `octave_blocks:InvalidOption` | The solver option `translate_functions` is not a scalar 0 or 1, or `accelerate` is not `false`, `true`, `'auto'`, `'octave'` or `'engine'` (1.1.0; raised by every function that normalizes solver options: `ob_run`, `ob_accelerate`, `ob_codegen`, `ob_save_model`, `ob_load_model`, `ob_runtime_init`, the command API and the editor). |
| `octave_blocks:PortShape` | A root dataset or a signal entering a subsystem Inport differs from the shape declared in `port_shapes`. |
| `octave_blocks:UnprotectedTransfer` | `ob_run`, `ob_codegen` or `ob_accelerate` compiles an unprotected Rate Transition subsystem that feeds an Integrator or continuous arithmetic but whose block list or wiring differs from what `ob_rate_transition` built, or whose internal hold has no positive output clock (1.1.0). |
| `ob_multiport_switch:InvalidIndices` | `ob_multiport_switch` `indices` are invalid for `'Specify indices'`, or given with a contiguous order (1.1.0). |
| `ob_multiport_switch:InvalidOrder` | `ob_multiport_switch` `data_port_order` is not an accepted value (1.1.0). |
| `ob_multiport_switch:InvalidDefault` | `ob_multiport_switch` `default_port` is not an accepted value (1.1.0). |
| `ob_rate_transition:Usage` | `ob_rate_transition` is called without both rates (1.1.0). |
| `ob_rate_transition:InvalidRate` | An `ob_rate_transition` rate is malformed, inherited or a continuous output rate, or the rates have no common base period (1.1.0). |
| `ob_rate_transition:Deterministic` | A deterministic `ob_rate_transition` has offsets or periods that are not integer multiples (1.1.0). |
| `ob_rate_transition:InvalidSize` | `ob_rate_transition` `signal_size` is invalid or disagrees with `initial_condition` (1.1.0). |
| `ob_rate_transition:InvalidFlag` | `ob_rate_transition` `deterministic` or `integrity` is not a logical scalar (1.1.0). |
| `octave_blocks:InvalidGotoTag` | A `Goto` or `From` block has an empty or non-string tag (1.1.0). |
| `octave_blocks:DuplicateGotoTag` | Two local `Goto` blocks in the same diagram share a tag (1.1.0). |
| `octave_blocks:MissingGotoTag` | A `From` block references a tag with no local `Goto` writer in the same diagram (1.1.0). |
| `octave_blocks:AlgebraicLoop` | Local `Goto`/`From` tags form a direct cycle without state (1.1.0). |

This list is not an exhaustive error contract. Some operations still raise
unidentified errors, and `validateattributes` checks in the builders keep
Octave's own identifiers. `sim` warns with `ob_simulink:SolverSubstituted`
when it runs a model with continuous states on a substitute solver
([limitations](LIMITATIONS.md)), and, with the model parameter
`OctaveMultiportDiagnostics` `on`, with `ob_simulink:MultiportDefault` when
a Multiport Switch whose `DiagnosticForDefault` is `Warning` selects its
default port.
