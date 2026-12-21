# Public API and stability policy

The inventory below covers every installed function. **Stable** functions
are the 1.x public API. **Experimental** functions and example topologies
may change in any release. The 1.0 release gate is recorded in
`tests/validation/v1.0.0/` of the tagged commit; earlier dated evidence is
in [VALIDATION.md](VALIDATION.md).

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

### `ob_run` result

| Result field | Content |
| --- | --- |
| `t` | output times, a column vector |
| `values` | cell array `values{sample, block}`: the first output of each root block |
| `flat_values` | cell array of every compiled (flattened) block's first output, one row per time |
| `order` | execution order of the compiled blocks |
| `solver` | name of the solver used |
| `solver_options` | normalized options (`solver`, `reltol`, `abstol`, `maxstep`, `zero_crossings`, `accelerate`) |
| `integration_steps` | integration intervals, summed across solver restarts |
| `signal_map` | struct array mapping hierarchy paths to `flat_values` columns |
| `block_paths` | hierarchy path of each compiled block |
| `compiled_model` | the flattened model that ran |
| `inputs` | normalized root input tables |
| `sample_hits` | discrete hit times of each compiled block |
| `sample_times` | `[period offset]` of each compiled block |
| `events` | located zero-crossing events (empty unless `zero_crossings`) |
| `accelerated` | true when compiled C produced the result |
| `accelerate_fallback` | empty, or the `identifier` and `message` of the accelerator error after `accelerate = 'auto'` interpreted the model |

`ob_scope_data (result, path, port)` returns a numeric matrix with one row
per output time; a matrix signal's elements become columns in Octave column
order. `path` is a root block index or a hierarchy path such as `[1 2]`
(block 2 inside root subsystem 1); `port` defaults to 1.
`ob_signal_values` returns the same samples as a cell column.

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
| `ob_c2d_state_space` | stable | `inst/` |
| `ob_chirp` | stable | `inst/` |
| `ob_codegen` | stable | `inst/` |
| `ob_connect` | stable | `inst/` |
| `ob_coulomb_viscous_friction` | stable | `inst/` |
| `ob_dead_zone_dynamic` | stable | `inst/` |
| `ob_demux` | stable | `inst/` |
| `ob_disconnect` | stable | `inst/` |
| `ob_discrete_fir` | experimental | `inst/` |
| `ob_discrete_state_space` | stable | `inst/` |
| `ob_discrete_transfer_function` | stable | `inst/` |
| `ob_edges` | stable | `inst/` |
| `ob_findop` | stable | `inst/` |
| `ob_first_order_filter` | stable | `inst/` |
| `ob_input_signal` | stable | `inst/` |
| `ob_input_value` | stable | `inst/` |
| `ob_linearize` | stable | `inst/` |
| `ob_load_model` | stable | `inst/` |
| `ob_logical_operator` | stable | `inst/` |
| `ob_lookup_table_1d` | stable | `inst/` |
| `ob_minmax` | stable | `inst/` |
| `ob_model_at` | stable | `inst/` |
| `ob_moving_average` | experimental | `inst/` |
| `ob_multiport_switch` | stable | `inst/` |
| `ob_mux` | stable | `inst/` |
| `ob_pid_controller` | stable | `inst/` |
| `ob_pulse_generator` | stable | `inst/` |
| `ob_quantizer` | stable | `inst/` |
| `ob_rate_limiter` | stable | `inst/` |
| `ob_rate_transition` | stable | `inst/` |
| `ob_relational_operator` | stable | `inst/` |
| `ob_relay` | stable | `inst/` |
| `ob_run` | stable | `inst/` |
| `ob_runtime_init` | stable | `inst/` |
| `ob_runtime_outputs` | stable | `inst/` |
| `ob_runtime_step` | stable | `inst/` |
| `ob_saturation_dynamic` | stable | `inst/` |
| `ob_save_model` | stable | `inst/` |
| `ob_scope_data` | stable | `inst/` |
| `ob_scope_paths` | stable | `inst/` |
| `ob_second_order_integrator` | stable | `inst/` |
| `ob_set_model_at` | stable | `inst/` |
| `ob_sign` | stable | `inst/` |
| `ob_signal_values` | stable | `inst/` |
| `ob_simulink_setup` | stable | `inst/` |
| `ob_simulink` | stable | `inst/` |
| `ob_state_space` | stable | `inst/` |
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
| `ob_oscillator` | experimental | `inst/examples/` |
| `ob_scalar_initial_example` | experimental | `inst/examples/` |
| `ob_staggered_enables_example` | experimental | `inst/examples/` |
| `ob_subsystem_example` | experimental | `inst/examples/` |
| `ob_tutorial` | experimental | `inst/examples/` |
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
| `new_system` | stable | `inst/simulink/` |
| `open_system` | stable | `inst/simulink/` |
| `save_system` | stable | `inst/simulink/` |
| `set_param` | stable | `inst/simulink/` |
| `sim` | stable | `inst/simulink/` |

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
| `octave_blocks:PortShape` | A root dataset or a signal entering a subsystem Inport differs from the shape declared in `port_shapes`. |

This list is not an exhaustive error contract. Some operations still raise
unidentified errors. `sim` warns with `ob_simulink:SolverSubstituted` when
it runs a model with continuous states on a substitute solver
([limitations](LIMITATIONS.md)).
