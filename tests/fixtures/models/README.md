# Model fixtures

Models saved by earlier releases, with the outputs those releases computed.
`test_ob_model_fixtures` (release-contract stage) reloads each one with the
current code and compares its Scope traces: 1e-12·max(1,|y|) for rk4 and
discrete models, 10·RelTol·max(1,|y|) for adaptive solvers. It checks every
folder here, so a new set needs no change to the test.

| Folder | Saved by | Models |
| --- | --- | --- |
| `0.2.0-preview.1` | tag `v0.2.0-preview.1` | editor example, oscillator (rk4 and ode45), conditional, multirate |
| `0.2.1-preview.1` | tag `v0.2.1-preview.1` | the same set |
| `0.3.0` | tag `v0.3.0` | the same set and a command-API model saved with `save_system` |
| `0.9.0` | release candidate commit `7c9c534` (tag `v0.9.0` is the next commit, `21ae5ec`, which adds this folder) | the same set |
| `1.0.0` | release preparation commit `43e2b33` (the release commit adds this folder) | the same set and the 1.x reference cases below |
| `1.1.0` | release preparation commit `079aca7` (the release commit adds this folder) | the 1.0.0 set and the three 1.1.0 command-API cases |

Each `<name>.mat` is the saved model file; `<name>.expected.mat` holds the
times, Scope paths and traces, solver and release. The sets up to 0.9.0
were made on 2026-11-30 with GNU Octave 11.3.0 on Windows by running
[make_fixtures.m](make_fixtures.m) in a fresh Octave with only that
release's code on the path (and its `inst/private` for 0.2.1 and later),
for example:

```octave
addpath ('/path/to/checkout-of-v0.3.0'); ob_setup ();
addpath ('/path/to/checkout-of-v0.3.0/inst/private');
addpath ('tests/fixtures/models');
make_fixtures ('tests/fixtures/models/0.3.0', 'v0.3.0', true);
```

The 0.9.0 set was saved with the release candidate's own code and stays as
tagged.

## The 1.0.0 set

The 1.0.0 set is the reference set for 1.x (doc/ROADMAP.md, "Versioned
model files"). It was saved on 2026-12-14 on the desktop test machine with
GNU Octave 11.3.0 for Windows, whose SUNDIALS IDA the `ode15s` case needs,
in a fresh clone of the release preparation commit `43e2b33`, the commit
just before the release commit. The fixtures therefore come from the code
that is released, and the release commit changes only
`tests/fixtures/models/` (doc/RELEASING.md). From a folder without
`ob_setup.m`:

```octave
addpath ('/path/to/clone'); ob_setup ();
addpath ('/path/to/clone/inst/private');
addpath ('/path/to/clone/tests/fixtures/models');
make_fixtures ('/path/to/clone/tests/fixtures/models/1.0.0', '1.0.0', true, true);
```

Besides the 0.9.0 set, the last argument added a root input table, an
`ode15s` oscillator, a discrete-only command-API model with Zero-Order
Hold, Memory and Delay, the command-API lag with a substituted solver, an
`ExternalInput` model, a From Workspace source sampled at `[0.5 0.125]`,
Sum `'+-'`, PID Controller and Transfer Fcn inserted as the editor's
Library... action does, a moving average (Discrete FIR), per-channel
Backlash widths and a resettable subsystem around a sampled enabled child.
make_fixtures.m lists the case names.

- `save_system` stores the solver a run uses, so
  `command_api_substituted.mat` records `ode45` and reproduces
  `command_api_lag`; the historical fixture used `ode23`. Regeneration uses `ode113`, which
  still runs as ode45.
- `save_system` does not store `ExternalInput` or From Workspace data, so
  those two models are saved with `ob_save_model` as
  `ob_simulink ('get_model', ...)` returns them, input tables included.
- All 16 cases ran, and with `OB_REQUIRE_IDA=1` `test_ob_model_fixtures`
  then reproduced all 38 models from the five sets (worst 9.4e-09 of the
  tolerance). A future set that fails is fixed or dropped in make_fixtures.m
  in a new preparation commit and saved again from that commit.
- Where Octave lacks SUNDIALS IDA, `test_ob_model_fixtures` prints a
  `SKIPPED` line for `ode15s` fixtures. It fails instead when
  `OB_REQUIRE_IDA` is set, as `tests/Run-Tests.ps1` does.

## The 1.1.0 set

1.1.0 saved a further set, so that later 1.x releases also reproduce the
model content that 1.1.0 adds. Like the 1.0.0 set, it was saved on
2026-12-14 on the desktop test machine with GNU Octave 11.3.0 for Windows,
whose SUNDIALS IDA the `ode15s` case needs, in a fresh clone of the release
preparation commit `079aca7`, the commit just before the release commit.
The fixtures therefore come from the code that is released, and the
release commit changes only `tests/fixtures/models/` (doc/RELEASING.md). From a folder without
`ob_setup.m`:

```octave
addpath ('/path/to/clone'); ob_setup ();
addpath ('/path/to/clone/inst/private');
addpath ('/path/to/clone/tests/fixtures/models');
make_fixtures ('/path/to/clone/tests/fixtures/models/1.1.0', '1.1.0', true, true);
```

The set holds the 16 cases of the 1.0.0 set and three cases that
make_fixtures.m adds for any release of 1.1.0 or later, all written by
`save_system`:

- `command_api_multiport_indices`: a ramp from −3 drives a Multiport
  Switch with `DataPortOrder` `Specify indices`, `DataPortIndices`
  `{[-3 2],0,[-1 4]}` and `DiagnosticForDefault` `None` (ode4, 0.25 s
  steps, 8 s).
- `command_api_auto_rate`: Clock → Gain 2 → Sum with a Constant 1 → Rate
  Transition with `OctaveInputSampleTime` `auto`, a 0.25 s output and
  initial condition 5, so the saved file holds the inferred transfer
  (ode4, 0.05 s steps, 2 s).
- `command_api_unprotected_rate`: Clock → Rate Transition with
  `OctaveInputSampleTime` 0, a 0.25 s output and `Integrity` off →
  Integrator, the unprotected transfer whose Integrator reads major-step
  values (ode4, 0.05 s steps, 2 s).

- All 19 cases ran, and with `OB_REQUIRE_IDA=1` `test_ob_model_fixtures`
  then reproduced all 57 models from the six sets (worst 9.4e-09 of the
  tolerance).
- Sets of releases before 1.1.0 are produced exactly as before; the
  three cases depend only on the release name passed to make_fixtures.m.
