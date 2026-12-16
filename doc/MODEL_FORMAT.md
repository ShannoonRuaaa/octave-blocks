# Model file format

Octave Blocks saves MATLAB v7 binary MAT files with `ob_save_model` or the
command API's `save_system`.

Only open, save or run trusted files. These operations can evaluate expressions or call functions specified by the model. The command API preserves parameter text in `model.simulink_params` alongside the numeric configuration. Workspace variables remain external. A zero-duration configuration requests one sample.

## Top-level variables

| Variable | Meaning |
| --- | --- |
| `format_version` | New saves write numeric scalar `1`. Absence identifies a legacy unversioned file. |
| `model` | Required model struct, checked by model validation. See [API.md](API.md). |
| `config` | Optional `[start stop output_interval]`, normalized and validated; default `[0 10 0.1]`. |
| `options` | Optional solver-options struct, normalized by the runtime; default RK4 settings. |

Options include `solver` (`rk4`, `ode45`, `ode15s`), `reltol`, `abstol`,
`maxstep`, `zero_crossings`, `accelerate` (`false`, `true`, `'auto'`, and
from 1.2.0 `'octave'` and `'engine'`) and, from 1.2.0, `translate_functions`, which the
normalized options hold, and `ob_save_model` writes, only when it is true
(files saved with the default load in 1.0 and 1.1; a file that holds it, or
`accelerate = 'octave'` or `'engine'`, needs 1.2.0 or later).
The schema marker is independent of the package version. 1.0.0 writes
marker 1, and a model saved by any 1.x release loads in every later 1.x
release ([RELEASING.md](RELEASING.md#version-numbers)).

## Loading and legacy normalization

`[model, config, options, version] = ob_load_model(file)` reports the source
file's marker as its optional fourth output. It returns `version = 0` for
an unversioned file and `version = 1` for a current file. Existing callers
that request up to three outputs keep their interface.

Legacy files are validated and missing settings are filled in memory. The
loader never rewrites the source. Re-saving the returned model and settings
writes marker 1. Files with malformed markers are rejected with
`ob_load_model:InvalidFormatVersion`. Markers greater than 1 are rejected
with `ob_load_model:UnsupportedFormatVersion` before the model is inspected.

Models saved by every earlier release load and reproduce their outputs:
`tests/fixtures/models/` holds editor, conditional, multirate and `ode45`
models saved by `v0.2.0-preview.1`, `v0.2.1-preview.1`, `v0.3.0` and the
0.9.0 release candidate (plus a command-API model saved with `save_system`
by 0.3.0 and 0.9.0), each with the Scope traces its release computed, and
`test_ob_model_fixtures` compares them on every gate run (1e-12 relative
for rk4 and discrete models, 10·RelTol for adaptive ones). The 1.0.0 set,
the reference for 1.x, was saved from the 1.0.0 release preparation
commit, and 1.1.0 adds a set with the content below
([fixtures](../tests/fixtures/models/README.md)).

## Fields added in 1.1.0

1.1.0 keeps marker 1: the additions are optional fields that earlier 1.x
files lack, and a file without them loads with the 1.0.0 behaviour
described here.

| Field | Written by | Meaning |
| --- | --- | --- |
| `unprotected_transfer` | `ob_rate_transition`, in the child model (the `value` of the Subsystem block) of a transfer with continuous input and integrity off | Logical `true`. The compiler gives the transfer's direct continuous consumers a major-step hold ([MULTIRATE.md](MULTIRATE.md#unprotected-continuous-transfers)). Subsystems built by 1.0.0 lack it and keep the output-rate hold until the transfer is rebuilt; `sim` rebuilds command-API blocks on every run. |
| `simulink_params` | `save_system`, in the model struct | Command API model parameters as text. `load_system` restores known fields, with native settings and defaults for fields missing from older files. |
| `block.simulink.Params.DataPortIndices` | the command API, for Multiport Switch blocks | Simulink's `DataPortIndices` text (default `{1,2,3}`), used with `DataPortOrder` `Specify indices`. Multiport Switches saved by 1.0.0 lack it; loading adds the default after `Inputs`. |
| `block.simulink.Params.OctaveInputSampleTime` | the command API, for Rate Transition blocks | May now be `auto`. Such a block is saved realized when its input rate can be inferred, and otherwise as the native hold; `sim` infers the rate again on every run. |
| `block.simulink.TransferRate` | the command API, for Rate Transition blocks | `[period offset]` output rate of the transfer, used by clock inference and by `FixedStep` `auto`. Recomputed from the parameters when the block is realized. |
| `block.simulink.SwitchKeys` | the command API, for Multiport Switch blocks | The control values that select a data port, for the `OctaveMultiportDiagnostics` check. Recomputed from the parameters when the block is realized. |

Models that use `DataPortOrder` `Specify indices` or
`OctaveInputSampleTime` `auto` need Octave Blocks 1.1.0 or later. 1.x
promises that later releases read earlier files, not the reverse.

## Save replacement and limits

Model, configuration and options validation precedes writing. The saver
creates a temporary MAT file beside the destination, then replaces the
destination with `movefile(..., 'f')` after a successful save. A failed
replacement raises `ob_save_model:WriteFailed`; temporary files are cleaned
up. Validation failure preserves an existing destination.

This design does not establish atomic replacement or crash durability on
every operating system or filesystem, including network and synchronized
folders. MAT files containing arbitrary result objects or function handles
are outside this model-file schema. Dataset result serialization has its
own [limits](SIMULINK_API.md#dataset-output).
