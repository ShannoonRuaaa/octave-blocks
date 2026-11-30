# Public API inventory and proposed stability policy

**Development draft: not a 1.0 release or a frozen API contract.** The 1.0
candidate's verification is recorded in [VALIDATION.md](VALIDATION.md); the
choice of which candidates become stable is still open.

The inventory below covers every installed function. A **candidate** is
proposed for stability at a future 1.0 release; it remains a development API
until the roadmap's compatibility and validation gates are satisfied.
**Experimental** functions and example topologies may change.

The proposed 1.x policy is to preserve documented signatures, options and
result fields, and change default numerical results only for documented
bug fixes recorded in [NEWS](../NEWS). Removal would require a major release
after at least one minor release with an identified deprecation warning.
This describes the target policy, not evidence of completed compatibility
verification.

## Data structures

These structures are part of the proposed stable API: within 1.x their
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
| `inputs` | optional cell array of root input signals, one per root Inport number (`ob_input_signal`) |
| `sample_times` | optional N-by-2 `[period offset]` rows, one per block |
| `execution` | in a Subsystem's child model: optional execution settings (mode, states, outputs, initial outputs, control) |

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

| Function | Status | Location |
| --- | --- | --- |
| `ob_accelerate` | candidate | `inst/` |
| `ob_atomic_feedthrough` | experimental | `inst/` |
| `ob_backlash` | candidate | `inst/` |
| `ob_bode` | candidate | `inst/` |
| `ob_c2d_state_space` | candidate | `inst/` |
| `ob_chirp` | candidate | `inst/` |
| `ob_codegen` | candidate | `inst/` |
| `ob_connect` | candidate | `inst/` |
| `ob_coulomb_viscous_friction` | candidate | `inst/` |
| `ob_dead_zone_dynamic` | candidate | `inst/` |
| `ob_demux` | candidate | `inst/` |
| `ob_disconnect` | candidate | `inst/` |
| `ob_discrete_state_space` | candidate | `inst/` |
| `ob_discrete_transfer_function` | candidate | `inst/` |
| `ob_edges` | candidate | `inst/` |
| `ob_findop` | candidate | `inst/` |
| `ob_first_order_filter` | candidate | `inst/` |
| `ob_input_signal` | candidate | `inst/` |
| `ob_input_value` | candidate | `inst/` |
| `ob_linearize` | candidate | `inst/` |
| `ob_load_model` | candidate | `inst/` |
| `ob_logical_operator` | candidate | `inst/` |
| `ob_lookup_table_1d` | candidate | `inst/` |
| `ob_minmax` | candidate | `inst/` |
| `ob_model_at` | candidate | `inst/` |
| `ob_multiport_switch` | candidate | `inst/` |
| `ob_mux` | candidate | `inst/` |
| `ob_pid_controller` | candidate | `inst/` |
| `ob_pulse_generator` | candidate | `inst/` |
| `ob_quantizer` | candidate | `inst/` |
| `ob_rate_limiter` | candidate | `inst/` |
| `ob_rate_transition` | candidate | `inst/` |
| `ob_relational_operator` | candidate | `inst/` |
| `ob_relay` | candidate | `inst/` |
| `ob_run` | candidate | `inst/` |
| `ob_runtime_init` | candidate | `inst/` |
| `ob_runtime_outputs` | candidate | `inst/` |
| `ob_runtime_step` | candidate | `inst/` |
| `ob_saturation_dynamic` | candidate | `inst/` |
| `ob_save_model` | candidate | `inst/` |
| `ob_scope_data` | candidate | `inst/` |
| `ob_scope_paths` | candidate | `inst/` |
| `ob_second_order_integrator` | candidate | `inst/` |
| `ob_set_model_at` | candidate | `inst/` |
| `ob_sign` | candidate | `inst/` |
| `ob_signal_values` | candidate | `inst/` |
| `ob_simulink_setup` | candidate | `inst/` |
| `ob_simulink` | candidate | `inst/` |
| `ob_state_space` | candidate | `inst/` |
| `ob_stepinfo` | candidate | `inst/` |
| `ob_subsystem_template` | candidate | `inst/` |
| `ob_transfer_function` | candidate | `inst/` |
| `ob_zero_pole` | candidate | `inst/` |
| `octave_blocks` | candidate | `inst/` |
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
| `add_block` | candidate | `inst/simulink/` |
| `add_line` | candidate | `inst/simulink/` |
| `bdclose` | candidate | `inst/simulink/` |
| `bdIsLoaded` | candidate | `inst/simulink/` |
| `close_system` | candidate | `inst/simulink/` |
| `delete_block` | candidate | `inst/simulink/` |
| `delete_line` | candidate | `inst/simulink/` |
| `find_system` | candidate | `inst/simulink/` |
| `get_param` | candidate | `inst/simulink/` |
| `load_system` | candidate | `inst/simulink/` |
| `new_system` | candidate | `inst/simulink/` |
| `open_system` | candidate | `inst/simulink/` |
| `save_system` | candidate | `inst/simulink/` |
| `set_param` | candidate | `inst/simulink/` |
| `sim` | candidate | `inst/simulink/` |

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

This list is not an exhaustive error contract. Some operations still raise
unidentified errors. The proposed `ob_simulink:SolverSubstituted` warning
is not implemented; see [limitations](LIMITATIONS.md). No 1.0 readiness claim
follows from the inventory or the focused contract tests.
