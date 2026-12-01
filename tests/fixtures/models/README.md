# Model fixtures

Models saved by earlier releases, with the outputs those releases computed.
`test_ob_model_fixtures` (release-contract stage) reloads each one with the
current code and compares its Scope traces: 1e-12·max(1,|y|) for rk4 and
discrete models, 10·RelTol·max(1,|y|) for adaptive solvers.

| Folder | Saved by | Models |
| --- | --- | --- |
| `0.2.0-preview.1` | tag `v0.2.0-preview.1` | editor example, oscillator (rk4 and ode45), conditional, multirate |
| `0.2.1-preview.1` | tag `v0.2.1-preview.1` | the same set |
| `0.3.0` | tag `v0.3.0` | the same set and a command-API model saved with `save_system` |
| `0.9.0` | release candidate commit `7c9c534` (to be tagged `v0.9.0`) | the same set |

Each `<name>.mat` is the saved model file; `<name>.expected.mat` holds the
times, Scope paths and traces, solver and release. They were made on
2026-11-30 with GNU Octave 11.3.0 on Windows by running
[make_fixtures.m](make_fixtures.m) in a fresh Octave with only that tag's
code on the path (and its `inst/private` for 0.2.1 and later), for example:

```octave
addpath ('/path/to/checkout-of-v0.3.0'); ob_setup ();
addpath ('/path/to/checkout-of-v0.3.0/inst/private');
addpath ('tests/fixtures/models');
make_fixtures ('tests/fixtures/models/0.3.0', 'v0.3.0', true);
```

The 0.9.0 set was saved from the release-candidate commit with this
repository's own code; 1.0.0 re-saves it as the reference for 1.x (doc/ROADMAP.md, "Versioned model files").
