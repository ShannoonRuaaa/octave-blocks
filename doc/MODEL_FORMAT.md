# Model file format

Octave Blocks saves MATLAB v7 binary MAT files with `ob_save_model` or the
command API's `save_system`.

Open only trusted files. Model expressions and callbacks can execute code.
The optional `model.simulink_params` structure retains command API settings.
The native loader records the initial settings so that an unchanged field
does not overwrite a command API expression during a later save.

## Top-level variables

| Variable | Meaning |
| --- | --- |
| `format_version` | New saves write numeric scalar `1`. Absence identifies a legacy unversioned file. |
| `model` | Required model struct, checked by model validation. See [API.md](API.md). |
| `config` | Optional `[start stop output_interval]`, normalized and validated; default `[0 10 0.1]`. |
| `options` | Optional solver-options struct, normalized by the runtime; default RK4 settings. |

Options include `solver` (`rk4`, `ode45`, `ode15s`), `reltol`, `abstol`,
`maxstep`, `zero_crossings` and `accelerate` (`false`, `true`, `'auto'`).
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
the reference for 1.x, is saved with the release
([fixtures](../tests/fixtures/models/README.md)).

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
