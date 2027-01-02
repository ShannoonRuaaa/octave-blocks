# Roadmap

**1.1.0 is being prepared for release.** The current stable download is
[1.0.1](https://github.com/ShannoonRuaaa/octave-blocks/releases/tag/v1.0.1).
The [earlier validation results](../tests/validation/v1.1.0/) cover the
original routing candidate only. The combined release needs fresh validation.

The 1.1.0 work adds an optional generated Octave loop and optional C
translation of simple Function blocks. See [NEWS](../NEWS) and the
[runtime guide](RUNTIME.md) for model coverage and fallback behavior.

The sections up to "Intermediate releases" record how 1.0 was reached and
what it promises; the promises hold for every 1.x release.

**Exception to the 0.9.0 code freeze.** The plan below accepted only bug and
documentation fixes after 0.9.0. By maintainer decision, 1.0.0 is instead
released from the development line that continued after the `v0.9.0` tag,
so it also ships features added after the freeze:

- sampled Discrete FIR (`ob_discrete_fir` and the
  `Discrete/Discrete FIR Filter` library path) and sliding moving-average
  (`ob_moving_average`) builders, with per-channel histories, frame input
  and time-varying coefficients, experimental in [API.md](API.md);
- From Workspace sample times with offsets and Interpolate off, untimed
  sequences that hold, zero or repeat after the last sample, jumps at
  repeated timestamps, matrix samples, and sources inside virtual, enabled,
  triggered and resettable subsystems ([INPUTS.md](INPUTS.md));
- continuous states, continuous Reset ports and enabled, triggered,
  combined or resettable children inside resettable subsystems
  ([CONDITIONAL.md](CONDITIONAL.md#resettable-subsystems));
- adaptive `ode45` C export and acceleration for conditional and event
  models, and `ode15s` C export and acceleration through SUNDIALS IDA,
  tested on Windows with SUNDIALS 7
  ([CODEGEN.md](CODEGEN.md#stiff-ode15s-export));
- per-channel Backlash widths, with a sampled Backlash output that is zero
  before its first hit, and single-input MinMax and logical reductions in
  Octave, standalone C and the accelerator;
- Inport and Outport renumbering that moves shape declarations, output
  policies and saved root datasets with the port blocks, while parent wires
  stay on their numbered sockets; deleting a port removes its parent
  connections and shifts later sockets down.

These are new simulation semantics, beyond the original 1.0 scope below.
Apart from the experimental FIR builders, they carry the same promises as
the rest of 1.0 once the release gate passes on the release commit. The
Discrete FIR and moving-average results are checked against Octave's
`filter`, strict C99 and the accelerator, not against recorded Simulink
traces ([COMPATIBILITY_GAPS.md](COMPATIBILITY_GAPS.md)). The release line is
tagged before it reaches `main` and is then merged into `main` without
squashing or rebasing, so the tag stays in `main`'s history
([RELEASING.md](RELEASING.md)).

1.0 is a stable, installable and honestly documented release of the
capability subset that exists today, plus a few thin mappings onto
primitives that are already verified. It promises:

- **Stable interfaces.** The public functions, the model-file schema and the
  result structures users script against are documented and frozen, with a
  deprecation rule.
- **Readable models.** A model saved by 1.0 loads in every later 1.x release,
  and files from 0.2.x, 0.3.0 and 0.9.0 load through a tested migration.
- **Stable results.** Within 1.x, the default results of a supported model
  change only for a documented bug fix named in [NEWS](../NEWS). New numerical
  behaviour ships as an opt-in.
- **Agreeing backends.** Within the documented subset, the interpreter, the
  accelerator and strict C99 export agree within stated tolerances, or refuse
  with an identified error. Nothing is silently substituted.
- **Verified platforms.** Windows and Linux are verified. macOS is either
  verified or labelled unverified.
- **Recorded evidence.** One all-pass gate manifest, bound to the commit just
  before the tag, is committed in the release tree.

1.0 does **not** mean full Simulink parity. Apart from the post-0.9.0
features listed at the top of this file, it adds no new simulation
semantics; later semantics ship in 1.x minor releases. Every remaining gap
stays in [COMPATIBILITY_GAPS.md](COMPATIBILITY_GAPS.md), the detailed
ledger, and on one user-facing limitations page.

**Current evidence.** The 1.0.0 gate ran on 2026-12-14 on the release
commit `c29f11e` from fresh clones: all 23 Windows stages and the 21
non-editor Linux stages passed, with `OB_REQUIRE_IDA=1`, and the package
smoke test passed on Windows and Linux. It is recorded in
`tests/validation/v1.0.0/`, which replaces the earlier 2026-11-30 record
of `76e2c22`. The 1.0.0 fixture set, saved from `43e2b33`, is in
`tests/fixtures/models/1.0.0/`. The remaining open criterion is passing CI
runs for the commits `v0.9.0` and `v1.0.0` point at, linked from
[VALIDATION.md](VALIDATION.md); they need the tags to be pushed.

## Release criteria

`[x]` means implemented, with the implementing document or file linked;
the 1.0.0 gate manifest re-confirms each one with run evidence. `[ ]` items
in this section block the release. Each has an acceptance criterion and a
size (S/M/L/XL).

### Validation and evidence

- [x] Stage runner. `tests/Run-Tests.ps1` writes `manifest.json` with the git
  revision, the Octave and PowerShell versions, SHA-256 hashes of the `.m` and
  `.ps1` sources, per-stage logs and exit codes. It marks a run complete only
  when every exit code is 0 and the hashes are unchanged. A clean tree is
  enforced only by the package stage.
- [x] Simulink 26.2 / R2026b reference traces and their MATLAB producer
  scripts are committed under `tests/reference`. The reference suites assert
  the documented differences instead of claiming parity
  ([COMPATIBILITY_GAPS.md](COMPATIBILITY_GAPS.md)).
- [x] One uninterrupted all-pass gate on the release candidate commit
  (`tests/validation/v1.0.0/`, release commit `c29f11e`).
  Acceptance:
  - `Run-Tests.ps1` also records the compiler version (`gcc --version`) and
    the `OB_SKIP_ACCELERATOR` value, refuses to run when that variable is set,
    and hashes `tests/reference/*.json`.
  - Every test added for a release criterion in this file, except the
    portable smoke test, runs in a `Run-Tests.ps1` stage.
  - The gate runs on commit R, where `DESCRIPTION` already says 1.0.0, from a
    fresh clone on the desktop test machine in a signed-in desktop session
    (the editor stage refuses session 0). The manifest has `Complete=true` and
    every stage exit 0. It is committed as R+1 under
    `tests/validation/v1.0.0/`, `git diff --name-only R R+1` lists only that
    directory, and the tag `v1.0.0` points at R+1. The manifest's revision
    equals R, and its source hashes equal the tagged tree.
  - A failed stage means fix, commit and rerun every stage. Partial reruns do
    not count.

  **M**

  Status: `Run-Tests.ps1` records the compiler and `OB_SKIP_ACCELERATOR` in
  the manifest, refuses to run while that variable is set, hashes
  `tests/reference/*.json`, and every release-criterion test except the
  smoke test runs in a stage (`Test-Launcher.ps1` as the `launcher` stage).
  The gate ran on the 1.0.0 release commit `c29f11e` of the post-freeze
  line on 2026-12-14: 23 Windows stages in one uninterrupted run with a
  `Complete` manifest and 21 non-editor Linux stages, all exit 0. The
  tagged commit's `tests/validation/v1.0.0/` holds the manifests, which
  replaced the 2026-11-30 gate of `76e2c22`.
- [x] Performance claims (remeasured 2026-11-30 in
  [CODEGEN.md](CODEGEN.md#accelerated-simulation) with
  `tests/benchmarks/accelerator-20261130/`; RUNTIME_PERFORMANCE.md is archived
  and the older VALIDATION.md figures are marked superseded). Acceptance: every speed or timing figure in
  [CODEGEN.md](CODEGEN.md), [VALIDATION.md](VALIDATION.md) and
  [RUNTIME_PERFORMANCE.md](https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/RUNTIME_PERFORMANCE.md)
  (for example 2.74x
  interpreted, 66–261x accelerated, the warm-call timings) is remeasured with
  the committed benchmark scripts, at least 5 repetitions with the median
  reported and the CPU, OS, Octave and compiler recorded in JSON under
  `tests/benchmarks`. Otherwise it is removed, or the file moves to
  `doc/archive/`. **S**

### Platforms

- [x] Octave version policy ([VALIDATION.md](VALIDATION.md#tested-octave-versions);
  `test_ob_ode45_agreement`). Acceptance: the interpreter always uses the
  ported Dormand–Prince `ode45` path, removing the exact
  `strcmp (OCTAVE_VERSION, '11.3.0')` gate in
  `inst/private/ob_dormand_prince.m`. [VALIDATION.md](VALIDATION.md) gains a
  "Tested Octave versions" table listing at least 11.3.0 (Windows) and the
  Linux smoke-test version. Each listed version passes an interpreted/C
  `ode45` agreement test, plus accelerated where the accelerator is supported
  on that platform, and the `DESCRIPTION` `Depends` lower bound equals the
  oldest listed version. **M**
- [x] Portable smoke test (passes on Windows 11.3.0 and Linux 11.1.0 and
  11.3.0, and in CI in the pinned Octave 11.3.0 image; [VALIDATION.md](VALIDATION.md)).
  Acceptance: `tests/smoke_release.m`, which needs
  no PowerShell, passes on Windows and on Linux with the tested Octave
  version(s), on Linux from a pinned container image or build named in
  [VALIDATION.md](VALIDATION.md). It covers:
  - `pkg install` of a tarball given as an argument (the release tarball, or
    in CI a `git archive` tarball matching what `tools/Package-Release.ps1`
    builds)
  - `ob_oscillator` under rk4 and `ode45`
  - a 3-block command-API model built with `add_block`/`add_line` and run
    with `sim`
  - `ob_codegen` compiled with `-std=c99 -Wall -Wextra -Werror` and compared
    against the interpreter
  - `ob_run` with `accelerate` `'on'` wherever the accelerator is supported,
    compared against the interpreter; elsewhere `'on'` raises the identified
    error and `'auto'` records the interpreter fallback in the result
  - where the accelerator is supported, a model edit that must cause an
    accelerator cache miss (no stale binary)
  - `pkg unload` and `pkg uninstall`, leaving no API on the path

  The Linux run (distro, Octave and compiler versions) is recorded in
  [VALIDATION.md](VALIDATION.md). **M**
- [x] Linux accelerator (the smoke test's `accelerate` `'on'` step passes on
  Linux; [VALIDATION.md](VALIDATION.md)). Acceptance: the POSIX-threads gateway branch in
  `inst/private/ob_accelerate_gateway.m` compiles, loads and matches
  interpreted runs in the smoke test's `accelerate` `'on'` step. If it cannot, `ob_accelerate` raises an
  identified error off Windows, `'auto'` falls back, and the limitations page
  says the accelerator is Windows-only. **M**

  Status: the POSIX-threads gateway already compiles, loads and matches the
  interpreter on Linux: the accelerator stage of `tests/run-tests-linux.sh`
  passes on WSL 2 Ubuntu 26.04.1 with Octave 11.3.0
  ([VALIDATION.md](VALIDATION.md), 2026-11-24; 74 cases, including the
  worker-thread path, in a 2026-11-26 run). The smoke test's `accelerate`
  `'on'` step, with the cache miss after a model edit, passes on Linux with
  Octave 11.1.0 and 11.3.0 (2026-11-30).
- [ ] Continuous integration. Acceptance: a `.github/workflows/` job on
  Ubuntu, with the Octave version pinned as in the smoke test, runs
  `tests/smoke_release.m` and the headless api and builders suites on every
  pull request to main. `OB_SKIP_ACCELERATOR` is set unless the Linux
  accelerator criterion passed, and every suite in those stages honours it
  (today `test_ob_routing_builders`, `test_ob_discrete_blocks`,
  `test_ob_external_inputs` and `test_ob_ode45_agreement` read it; `test_ob_nonlinear_builders`
  and `test_ob_simulink_api` run accelerated cases unconditionally). A passing run on the 0.9.0 and 1.0.0 tag
  commits is linked from [VALIDATION.md](VALIDATION.md); making it a required
  check is recommended. **M–L**

  Status: `.github/workflows/ci.yml` (PR #14, extended on the 1.0 candidate)
  runs `smoke_release.m`, the contract suites and the headless api and
  builders suites in the pinned `ghcr.io/gnu-octave/octave:11.3.0` image on
  every pull request to main, with the accelerated cases enabled (the Linux
  accelerator criterion passes). The workflow runs on pushes to every branch
  and to `v*` tags, on pull requests to `main` and on manual dispatch;
  `main` requires its `linux-smoke` and `windows-launcher` checks. Open: passing runs for the commits `v0.9.0`
  and `v1.0.0` point at (the `v1.0.0` tag push starts one; `v0.9.0` needs a
  `workflow_dispatch` run on that tag), linked from VALIDATION.md.
- [x] macOS decision (unverified, stated in `DESCRIPTION`, the README and
  [LIMITATIONS.md](LIMITATIONS.md)). Acceptance: a recorded passing smoke run on macOS, or
  `DESCRIPTION` `SystemRequirements`, the README and the limitations page
  state "macOS: unverified". **S**
- [x] Launcher and runner requirements (the editor launches from both
  PowerShells; [VALIDATION.md](VALIDATION.md)). Acceptance: `Launch-Blocks.ps1` works
  on Windows PowerShell 5.1 (today it uses `ProcessStartInfo.ArgumentList`),
  or a `.cmd` launcher ships. `tests/*.ps1` and `tools/*.ps1` start with
  `#Requires -Version 7`. The launcher result is recorded in
  [VALIDATION.md](VALIDATION.md). **S**

### Install and first run

- [x] Reproducible package build. `tools/Package-Release.ps1` refuses a dirty
  tree and builds the archives from an exact commit with `git archive`, with
  `SHA256SUMS.txt` ([RELEASING.md](RELEASING.md)).
- [x] Installed-package test. `tests/Test-Package.ps1` installs into an
  isolated prefix, checks that test and private helpers are hidden, runs a
  model, C export, the accelerator and `ob_simulink_setup` with
  `new_system`, unloads, and checks that the API is gone.
- [x] Accelerator diagnostics. Writable-cache fallback and actionable load
  errors are implemented
  ([PROJECT_REVIEW_20261122.md](https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/PROJECT_REVIEW_20261122.md),
  follow-up resolution).
- [x] Editor-stage preflight. `tests/Test-Editor.ps1` fails with an
  explanation in session 0 or before Octave's first-run wizard instead of
  hanging ([tests/README.md](../tests/README.md)).
- [x] Command API documented for installed use. The README,
  [SIMULINK_API.md](SIMULINK_API.md) and [USER_GUIDE.md](USER_GUIDE.md) show
  `ob_simulink_setup ()` after `pkg load`, and `Test-Package.ps1` builds and
  simulates a 3-block `add_block`/`add_line`/`sim` model after `pkg install`
  ([VALIDATION.md](VALIDATION.md), 2026-11-23 entry).
- [x] Qt check (`octave_blocks:QtUnavailable`, asserted headless by
  `test_ob_api_contract`). Acceptance: `octave_blocks` raises an identified error with
  remediation text when Qt graphics are not available, and a headless
  `octave-cli` test asserts the identifier. **S**

### Stability contracts

- [x] Models are validated before loading or saving. An invalid file leaves
  the current diagram intact, and saving writes a temporary file and renames
  it ([RELEASE_PLAN.md](https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/RELEASE_PLAN.md);
  `inst/ob_save_model.m`).
- [x] Versioned model files ([fixtures](../tests/fixtures/models/README.md),
  1.0.0 set saved from `43e2b33`). Acceptance:
  - `ob_save_model` writes `format_version`. `ob_load_model` migrates files
    without the field and rejects newer ones with an identified error.
  - Fixtures under `tests/fixtures/models/`: editor models saved by
    `v0.2.0-preview.1`; editor, conditional, multirate and `ode45` models saved
    by `v0.2.1-preview.1`; the same set plus command-API models (via
    `save_system`) saved by 0.3.0; a set saved by the 0.9.0 release
    candidate (the 0.3.0 models); and a 1.0.0 set covering every shipped 1.0
    target, a discrete-only model, an `ode15s` model and command-API solver
    settings that substitute a solver, as the reference for 1.x.
  - Each fixture stores the outputs its saving release computed. A test
    reloads every fixture with the current release and compares the maximum
    elementwise difference against 1e-12·max(1,|y|) for rk4 and discrete
    models, or ten times the solver's RelTol·max(1,|y|) for adaptive solvers,
    listing any documented intentional change. This same test enforces the
    readable-models and stable-results promises.
  - The schema is documented in `doc/MODEL_FORMAT.md`.

  **M**

  Status: `format_version` and the guarded loader (PR #14), and fixtures from
  `v0.2.0-preview.1`, `v0.2.1-preview.1` and 0.3.0 with their outputs,
  reproduced exactly by `test_ob_model_fixtures` (release-contract stage).
  The 0.9.0 set (`tests/fixtures/models/0.9.0`, saved from `7c9c534`)
  repeats the 0.3.0 models only. The 1.0.0 set, the 1.x reference, is in
  `tests/fixtures/models/1.0.0/`: saved on 2026-12-14 from the release
  preparation commit `43e2b33`, it adds the coverage the 0.9.0 set lacks
  (the 1.0 targets, a discrete-only model, an `ode15s` model and a solver
  substitution), and the 1.0.0 gate reproduced all 38 fixtures from the
  five sets. 1.1.0 saves a further set with the content it adds (grouped
  Multiport Switch indices, an automatic Rate Transition input rate and an
  unprotected transfer).
- [x] Frozen public API. Acceptance:
  - `doc/API.md` marks every function in `inst/`, `inst/simulink/` and
    `inst/examples/` as stable or experimental.
  - It documents the model struct, the `ob_run` result struct, the `sim`
    output struct (including the Dataset-like `yout`/`logsout` layout) and the
    `ob_scope_data` output, and a semver deprecation rule: removals only in a
    major release, after at least one minor release of identified warnings.
  - Package organization completed on 2026-11-24: `ob_is_combined_mode` and
    `ob_is_resettable_mode` are in `inst/private`, `ob_atomic_feedthrough` is
    marked experimental, and the duplicate `inst/ob_example.m` is removed.
  - Tests assert that `inst/`, `INDEX`, `inst/Contents.m` and `doc/API.md`
    list the same functions, and that the documented result fields exist.

  **M**

  Status: the inventory, the package organization, the data structures
  (model, `ob_run` result, `ob_scope_data`, `sim` output with the Dataset
  layout) and the deprecation rule ([RELEASING.md](RELEASING.md#version-numbers))
  are documented, and `test_ob_api_contract` checks the inventory and every
  documented field. Frozen for 1.0.0: every former candidate is
  `stable`; the experimental entries stay experimental.
- [x] Help text (usage, inputs, outputs and an example for every API.md
  candidate; `test_ob_help_text` in the release-contract stage). Acceptance: every stable function returns at least a usage
  line, inputs, outputs and one example from `help`, and a test enforces it.
  `ob_run` documents every option and result field. The 2026-11-24 package
  cleanup filled the missing help blocks and made `octave_blocks` help
  reachable; `test_ob_package_layout` now checks that all installed functions
  have help. Complete argument/result/example coverage for the stable API
  remains part of this milestone. **M**
- [x] No silent substitutions ([SIMULINK_API.md](SIMULINK_API.md) solvers,
  [CODEGEN.md](CODEGEN.md) fallback; asserted in `test_ob_simulink_api` and
  `test_ob_accelerate`). Acceptance: when the command API runs
  `ode113`, `ode23s`, `ode23t` or `ode23tb` with another solver, or
  `FixedStepAuto` with RK4, it raises the identified warning
  `ob_simulink:SolverSubstituted` naming the substitute (`ode1`, `ode2` and
  `ode3` stay rejected). The fallback under `accelerate` `'auto'` is recorded
  in the result. A nonfinite C-mapped signal in an accelerated run raises
  `octave_blocks:accelerate_runtime`, also under `'auto'` (this already
  holds); a nonfinite user Function result falls back under `'auto'` by
  design, and that fallback is recorded as above. Tests assert all three.
  **S**
- [x] Identified rejections (listed in
  [SIMULINK_API.md](SIMULINK_API.md#error-identifiers) and
  [CODEGEN.md](CODEGEN.md#error-identifiers) until `doc/API.md` exists;
  enforced by `test_ob_error_identifiers` in the audit stage). Acceptance:
  errors for unsupported library paths, unsupported parameters and
  backend-subset refusals carry identifiers listed in `doc/API.md`. A static test fails
  on unidentified errors in
  `inst/private/ob_require_runtime_support.m`, the `ob_codegen` subset checks,
  `inst/ob_accelerate.m` and the `add_block`/`set_param`/`sim` parameter
  handling in `inst/ob_simulink.m`. A full sweep of every error is not
  required. **M**
- [x] Validation errors name the block (`inst/private/ob_block_label.m`;
  asserted in `test_ob_run`). Acceptance: model-validation errors
  (`ob_validate_model`, unconnected inputs, dimension mismatches,
  algebraic-loop rejection) name the block and port, and a test asserts the
  name appears. **S–M**

### Documentation

- [x] Command API reference. [SIMULINK_API.md](SIMULINK_API.md) gives a
  library-path table with BlockType, parameters and defaults, the Dataset
  layout, and the differences from Simulink, including installed-use setup.
- [x] Licensing and provenance. The project is GPL-3.0-or-later, with the
  Octave `ode45` derivation documented and the original MIT grant kept
  ([LICENSING.md](LICENSING.md), [NOTICE](../NOTICE)). `Test-Package.ps1`
  asserts the SPDX header in generated adaptive C.
- [x] One user-facing limitations page ([LIMITATIONS.md](LIMITATIONS.md)).
  Acceptance: `doc/LIMITATIONS.md`
  states:
  - the platform matrix and the Octave-version policy for `ode45`
  - the C export and accelerator subsets (adaptive `ode45` for flat,
    conditional and event models, single-input MinMax and logical reductions, nonfinite C-mapped
    signals fail accelerated runs, while nonfinite user Function results fall
    back under `'auto'`)
  - each major unsupported Simulink feature with a workaround: bus objects,
    non-double types, logical and relational outputs as double 0/1, `ode1` to
    `ode3`, Fcn expressions and the MATLAB Function block,
    function-call/atomic/If/Switch Case subsystems, `.slx`/`.mdl`, unconnected
    inputs, non-finite signals, and options rejected on existing blocks
  - editor limits: no zoom or pan, builder functions script-only (library
    blocks through Library...), no re-editing of builder parameters
  - saving Dataset results: MAT files need the handles removed and
    `ob_simulink ('dataset', s)` to rebuild them

  Function-call triggers are listed as not implemented:
  `inst/private/ob_execution_mode.m` has no such mode, while
  [COMPATIBILITY_GAPS.md](COMPATIBILITY_GAPS.md) lists them only as a missing
  trace. **M**
- [x] Contradictions and stale text fixed, with a lint test. Fixed: the
  `ode45` C export statements in [USER_GUIDE.md](USER_GUIDE.md), the Rate
  Transition `Integrity`/`Deterministic` entries in
  [SIMULINK_API.md](SIMULINK_API.md), the README gate counts, the stale
  versions in RELEASING.md and PACKAGE_LAYOUT.md, the `inst/` statement in
  PACKAGE_LAYOUT.md, the reorganization note in CONTRIBUTING.md and the
  `0x92` byte in README.md. `tests/test_ob_docs.m` (audit stage) checks that
  tracked text files are valid UTF-8, that relative links resolve, and that
  [doc/README.md](README.md) links every doc
  ([VALIDATION.md](VALIDATION.md), 2026-11-23 entry).
- [x] Structured user guide ([USER_GUIDE.md](USER_GUIDE.md); dated audits and
  plans in `doc/archive/`, excluded from release archives). Acceptance:
  - [USER_GUIDE.md](USER_GUIDE.md) has sections for install (Windows, Linux),
    first model (editor), first model (script), results (including saving
    Dataset output), C export, the accelerator, upgrade and uninstall
    (`pkg install` over an older version, the model migration note,
    `pkg uninstall`, and where the accelerator cache lives and how to delete
    it), and troubleshooting (the first-run wizard, Qt, the compiler, Smart
    App Control, the cache).
  - A tutorial example in `inst/examples/` is run by a test.
  - Developer material moves to [tests/README.md](../tests/README.md).
  - Dated audits and plans move to `doc/archive/` and are excluded from the
    package with `.gitattributes` `export-ignore`.

  **M**

  Status: the guide has every listed section, `ob_tutorial` is run by
  `test_ob_user_guide` (engine stage), and the developer material is in
  tests/README.md. Nine dated audits, reviews and plans are in `doc/archive/`
  with `.gitattributes` `export-ignore`.

### Release mechanics

- [ ] Versioning and changelog (NEWS, RELEASING.md policies; every release
  tag has its archives and `SHA256SUMS.txt`). Acceptance:
  - [NEWS](../NEWS) is the single changelog, with CHANGELOG.md folded in and
    its labels corrected (the 0.2.1 entry becomes `0.2.1-preview.1`, which
    is tagged, not "development").
  - Every release is tagged and published with `SHA256SUMS.txt`.
  - The README install instructions name a released file.
  - [RELEASING.md](RELEASING.md) states the semver and stable-results
    policies.

  Status: NEWS is the single changelog with the corrected labels,
  RELEASING.md states both policies, and v0.2.0-preview.1, v0.2.1-preview.1
  and 0.3.0 (published 2026-11-30) each carry their archives and
  `SHA256SUMS.txt`; the 0.9.0 candidate's README linked its archives. The
  1.0.0 archives were built from its release commit with their
  `SHA256SUMS.txt` (`tests/validation/v1.0.0/`). The README install
  instructions link to the published 1.0.0 archives.
  Update the download links when the next archives are published.

  **S**

## 1.0 targets

These add user value on primitives that are already verified, with no engine
change. They are planned for 1.0 but do not block it: anything unfinished at
the 0.9.0 release candidate moves to After 1.0 and gets a line on the
limitations page.

- [x] Zero-Order Hold, Memory and Delay (N samples, with InitialCondition)
  ([SIMULINK_API.md](SIMULINK_API.md#library-blocks); `test_ob_discrete_blocks`
  checks closed-form difference equations in interpreted, accelerated and C
  runs, three cases each, as no Simulink traces of them are recorded yet).
  Acceptance:
  - `add_block` maps them onto a Rate Transition with an explicit period, an
    inherited-rate Unit Delay and a Unit Delay chain.
  - Zero-Order Hold with `SampleTime` -1 and Memory driven by a continuous
    signal raise identified errors, listed in
    [SIMULINK_API.md](SIMULINK_API.md); Memory is accepted only in discrete
    contexts. Other unsupported options also raise identified errors.
  - Each block is checked against at least 3 recorded Simulink cases (from the
    licensed MATLAB machine) or, if it is unavailable, a closed-form
    difference equation with the gap noted, in interpreted, accelerated and C
    runs.
  - Each block has a row in the SIMULINK_API.md library table.

  **M**
- [x] External input data. Acceptance: `sim` accepts `LoadExternalInput` and
  `ExternalInput` (an `[t u]` matrix or a struct with time), and From
  Workspace is accepted with `VariableName`, `SampleTime` 0, `Interpolate` on
  and `OutputAfterFinalValue` "Holding final value" or "Extrapolation"; other
  parameters raise identified errors. Both map onto root Inports fed by
  `ob_input_signal` ([INPUTS.md](INPUTS.md)), whose interpolation is
  documented in SIMULINK_API.md. API tests match an equivalent
  `ob_input_signal` model at zero tolerance. **M**
- [x] Editor library insertion. Acceptance: an "Add library block..." action
  lists the `add_block` library paths, prompts for parameters with their
  defaults, and inserts the block through the builder code that `ob_simulink`
  uses. An editor test covers Transfer Fcn, PID Controller and Sum `'+-'`
  against the same models built with `add_block`. **M**

## Intermediate releases

The release candidate is numbered 0.9.x so that plain version comparison
orders it before 1.0.0. Full gates run on the desktop test machine only.

1. **0.3.0: release what exists.** Fix the stale and contradictory docs and
   the README encoding. Document `ob_simulink_setup` and extend
   `Test-Package.ps1` to a 3-block `add_block`/`add_line`/`sim` model.
   Reconcile NEWS and
   CHANGELOG. Record one full gate manifest, then tag and publish `v0.3.0`.
   This also produces the 0.3.0 model fixtures.
2. **0.4.0: stability contracts.**
   - model `format_version`, migration and fixtures
   - `doc/API.md`, the index and result-field tests, and help text
   - solver-substitution warnings, identified rejections and block-naming
     validation errors
   - removing the 11.3.0 `ode45` gate
   - the gate-runner changes: compiler version and `OB_SKIP_ACCELERATOR`
     recorded in the manifest, refusal when that variable is set, and hashes
     of `tests/reference/*.json`
   - the Qt check and the launcher and runner requirements
3. **0.5.0: platforms, targets and docs.**
   - the portable smoke test with a Linux run, the tested-Octave-versions
     table and the `Depends` bound, the Linux accelerator check or its
     fallback, CI, and the macOS decision
   - the 1.0 targets: Zero-Order Hold, Memory, Delay, external input and
     editor library insertion
   - LIMITATIONS.md, the user guide restructure, the doc archive and
     `export-ignore`
   - the performance claims, remeasured or removed
4. **0.9.0: release candidate.** Code freeze, with only bug and doc fixes
   accepted. Unfinished 1.0 targets move to After 1.0. Run the full gate from
   a fresh clone on the desktop test machine, run `tests/smoke_release.m` on
   Windows and Linux against the candidate tarball, re-run the fixture loads,
   and save the 0.9.0 fixture set.
   **Exception (maintainer decision, 2026-12):** the freeze was lifted for
   1.0.0. Features added after the `v0.9.0` tag ship in 1.0.0 (listed at
   the top of this file), so the 0.9.0 smoke runs and fixture loads do not
   cover 1.0.0; only the 1.0.0 gate below does.
5. **1.0.0.** Released from the post-freeze line on branch `release/1.0.0`.
   The preparation commits set the version and date, write the NEWS heading
   with the features added after 0.9.0 and fix the release docs. The 1.0.0
   fixture set is then saved with that code on the desktop test machine and
   committed as R, which changes only `tests/fixtures/models/`. Run the full
   gate on R from a fresh clone, build the archives from R with
   `tools/Package-Release.ps1`, and run the package and smoke tests against
   that tarball on Windows and Linux. Commit the evidence as R+1 under
   `tests/validation/v1.0.0/`, as in the gate criterion, and tag R+1
   `v1.0.0`. Publish the archives built from R with `SHA256SUMS.txt`;
   `tests/validation` is `export-ignore`, so they have the same files as the
   tag's archive. Then merge the line into `main` without squashing or
   rebasing ([RELEASING.md](RELEASING.md)).
   Done: the gate of `c29f11e` passed on 2026-12-14 and the evidence
   commit is tagged `v1.0.0`.

## 1.1.0

The combined release includes the routing work from the earlier candidate, the 1.0.1 fixes and the editor and runtime updates described in [NEWS](../NEWS). Routing changes include the following.

- grouped Multiport Switch indices: `ob_multiport_switch`'s `indices`
  argument and `keys` output, and the command API's `DataPortOrder`
  `Specify indices` with `DataPortIndices` (default `{1,2,3}`, also given
  to Multiport Switches saved by 1.0.0), matched against Simulink R2026b
  ([SIMULINK_API.md](SIMULINK_API.md#differences-from-simulink));
- `OctaveInputSampleTime` `auto` for the command API's Rate Transition,
  inferred from direct clocks and through Gain, Sum and Product, with
  identified failures ([MULTIRATE.md](MULTIRATE.md#rate-transition));
- the opt-in model parameter `OctaveMultiportDiagnostics`, which makes
  `sim` apply Multiport Switch `DiagnosticForDefault` and raise or warn with
  `ob_simulink:MultiportDefault`; the default `off` keeps 1.0.0's silent
  routing;
- identifiers for every error of `ob_multiport_switch`,
  `ob_rate_transition` and the model compiler
  (`octave_blocks:UnprotectedTransfer`);
- four bug fixes that change results and are named in [NEWS](../NEWS):
  unprotected continuous Rate Transitions refresh their direct continuous
  consumers at major steps, `sim`'s automatic `MaxStep` is bounded for
  models with such consumers, and `FixedStep` `auto` counts the output rate
  of a deterministic slow-to-fast Rate Transition. The first is checked against recorded Simulink R2026b traces. The fourth fix gives accelerated Functions owned copies of non-scalar inputs.

## After 1.0

The "Next acceptance milestones" in [COMPATIBILITY_GAPS.md](COMPATIBILITY_GAPS.md)
and sections 2–5 of "Next work" in
[PROJECT_REVIEW_20261122.md](https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/PROJECT_REVIEW_20261122.md)
continue as post-1.0 tracks. All items below are additive in a 1.x release
unless noted.

- Further library mappings: Discrete Filter, Discrete Zero-Pole, Transfer Fcn
  First Order and Lead or Lag, Moving Average, Discrete Derivative, Bias,
  Unary Minus, Rounding, Compare To Constant/Zero, Sum and Product of
  Elements, and extra Math Function operators. Each needs its own traces.
- Simulink traces for the experimental Discrete FIR Filter mapping and the
  `ob_discrete_fir` and `ob_moving_average` builders before they become
  stable, plus exponential averaging, frame-size inference and variable tap
  counts.
- Sources: Random Number, Band-Limited White Noise, Repeating Sequence, Signal
  Generator, Derivative, Digital Clock and sample-based Sine Wave. Some depend
  on solver step semantics.
- Option gaps in existing blocks: Relational `isInf`/`isNaN`/`isFinite`,
  Multiport Switch
  execution-time diagnostics, enumerated indices and NaN controls, Integrator
  Second-Order options and its Limited variant, zero or per-element Transport
  Delay times, and signal-width inference. Most are rejected with
  identified errors. Multiport Switch `DiagnosticForDefault`
  Warning/Error is checked by `sim` after execution on recorded samples in
  root and virtual diagrams only when the model parameter
  `OctaveMultiportDiagnostics` is `on`. Signal widths are declared and
  `sim` reports a mismatch.
- **2.0:** turn `OctaveMultiportDiagnostics` on by default, so that `sim`
  enforces Multiport Switch `DiagnosticForDefault` (library default
  `Error`) as Simulink does. It stops models that route to the default
  port today, so it waits for a major release; 1.x keeps `off`.
- The R2026b profile now supports fixed-step `ode1`, `ode2`, `ode3` and
  `ode5` with [C export](CODEGEN.md#additional-fixed-step-solvers).
  The precompiled engine supports these methods for flat models.
  Automatic solver selection for models with event location remains open.
- Discrete `SampleTime` on Constant, Step and Sine, full sample-time
  propagation and algebraic-block rate propagation. This is a scheduling
  redesign; discrete source sample times are rejected today
  ([SIMULINK_API.md](SIMULINK_API.md#differences-from-simulink)).
- [Rate Transition](MULTIRATE.md) supports opt-in clock inference through
  Gain, Sum and Product. Extend propagation across subsystem ports and
  additional blocks. Investigate inherited output rates, discrete-to-continuous
  transfers and accepted adaptive steps within scheduled intervals.
  Unprotected transfers refresh only direct consumers in the same diagram,
  and only Clock, Integrator, Limited Integrator and From Workspace with
  `SampleTime` 0 count as continuous sources; resolving consumers across
  virtual subsystem ports or
  classifying Step, Sine Wave, Ramp, root Inport and Function sources as
  continuous would change results, so each needs recorded Simulink traces
  and a NEWS bug-fix entry. Any other change of default ships as an opt-in
  ([RELEASING.md](RELEASING.md#stable-results)).
- Limited Integrator limits and ExternalReset located at events instead of at
  samples, and Transport Delay and Limited Integrator inside conditional
  bodies or zero-crossing runs (rejected today by
  `ob_require_runtime_support`). Both need an event-priority specification
  first.
- General zero crossings for Abs, Relational and Function outputs, and
  multiple or tangential crossing policies. These would change the results of
  existing models, so they ship as opt-ins.
- Adaptive solver continuity and Refine output. The current
  restart-at-output behaviour is documented and deterministic.
- Accelerator and C coverage: user-Function callbacks, Transport Delay
  and Limited Integrator in models that need the typed exporter; `ode15s`
  C beyond the tested Windows SUNDIALS 7 toolchain; broader Function and
  multi-output signatures in C; build system integration. `'auto'` falls
  back for these today.
- Precompiled engine (`accelerate = 'engine'`, opt-in in 1.1.0, see
  [CODEGEN.md](CODEGEN.md#accelerated-simulation)): Stages 1 and 2 cover
  flat models using rk4, ode45 and opt-in ode1/2/3/5, including stateless blocks, builtin
  Functions, Integrators, Limited Integrators, discrete blocks, explicit
  and inherited sample times, Rate Transitions, root input tables,
  Transport Delays, user Functions and `translate_functions`. Later: the
  typed exporter (conditional subsystems, multiple-output Functions,
  `zero_crossings`, continuous controls); relaxing the constant-libm and
  translated-power rules where measurements allow; the first-call cost in
  a new Octave process (0.09-0.12 s on the desktop for the dde and
  translated mackey benchmarks, mostly parsing the .m files on the path,
  above twice Simulink's Normal-mode medians, which `test_ob_engine`
  asserts with `OB_ENGINE_TIMING_GATE=1`); a Linux and
  installed-package gate.
- Function calls beyond periodic generators, atomic subsystems with feedthrough scheduling and
  state-broken feedback across atomic boundaries, Reset ports combined with
  Enable or Trigger ports on one subsystem, vector enable/trigger controls,
  and iterator subsystems whose number of iterations has no fixed limit. All are new execution semantics. The R2026b command profile
  now supports
  [If, Switch Case and Merge](CONDITIONAL.md#if-and-switch-case-subsystems),
  [atomic subsystems](CONDITIONAL.md#atomic-subsystems),
  [For Each subsystems](CONDITIONAL.md#for-each-subsystems),
  [For and While Iterator subsystems](CONDITIONAL.md#for-and-while-iterator-subsystems),
  [signal conversion, shape and selection blocks](SIMULINK_API.md#signal-conversion-shape-and-selection),
  [state-broken feedback](CONDITIONAL.md#feedback-through-a-subsystem)
  through enabled, action and periodic atomic subsystems, and
  [function-call subsystems](CONDITIONAL.md#function-call-subsystems) driven
  by Function-Call Generators.
- Algebraic loops: broader loop blocks, atomic hierarchy analysis,
  sparse/analytic Jacobians and large-loop performance. The current smooth
  fixed-shape solver and its diagnostics are the 1.x contract.
- Fcn expressions (`u^2+3*u`) and an inline MATLAB Function block. These need
  an expression parser and a C translation story; the workaround is a `.m`
  Function block.
- Editor usability: palette, re-editing builder parameters, names and values
  on block faces, zoom and pan, choice widgets, per-scope windows, structural
  subsystem editing (create from selection, port reordering), and settings
  carried through `open_system`. The file format is covered by 1.0, so the UI
  can change freely.
- Error messages that name blocks by path everywhere, and a full sweep of
  error identifiers.
- Inf/NaN propagation. The current fail-fast behaviour is safe and
  documented.
- Simulink.SimulationOutput, Dataset and timeseries classes, To Workspace
  Timeseries, signal logging names, per-signal logging rates, and
  SaveState/LoadInitialState. The struct outputs are usable and can be
  layered on later.
- Linearization of discrete, delay and conditional states, operating-point
  specifications, linearization I/O points, and trim's "as close as possible"
  targets and DX0/IDX. Discrete states raise `ob_linearize:unsupported`
  today.
- Codegen symbol namespacing, tunable parameters, algebraic loops in C, and
  emitter hooks in place of the regex patching in `ob_accelerate.m`.
- A full Windows gate in CI, the editor stage under xvfb, other Octave
  versions, and clang/MSVC compiles, once the Linux smoke path exists.
- Texinfo help and `%!` BIST blocks in `inst/`. Plain help text meets the 1.0
  bar.
- Evidence gaps that need the licensed MATLAB machine or extra toolboxes:
  a scalar-width sampled Backlash trace with nonzero InitialOutput and a
  SampleTime offset (`backlash_y0_ts_offset` in
  `tests/reference/reference_ob_nonlinear_builders.m`);
  live traces for variable-step combined or nested continuous controls and
  resettable subsystems; multirate traces for offsets, first hits,
  disable/re-enable, reset and coincident events; MATLAB
  bode/margin/stepinfo comparisons (Control System Toolbox not installed).
- Research: the Octave control package and CBLAS.

## Out of scope

- Full Simulink parity. It is unreachable for this project, and 1.0 is a
  documented subset.
- Simulink `.slx`/`.mdl` load and save. These are proprietary, versioned
  formats, and the native `.mat` format is the 1.x contract.
- Bus objects and nonvirtual buses (the R2026b profile has virtual buses),
  non-double data types (boolean, integer, single, fixed-point) and
  complex signals. These change the real-double signal model that every block
  and the C emitter assume, so they are a 2.x line.
- Stateflow, Simscape, toolbox libraries, model reference and variant
  subsystems. These are separate products.
- Implicit DAEs and mass matrices in 1.x. Exported and accelerated `ode15s`
  models link a separately installed SUNDIALS IDA library (BSD-3-Clause,
  compatible with GPL-3.0-or-later, and not bundled; see
  [LICENSING.md](LICENSING.md)) only to solve explicit ODEs as residuals.
  `ode15s` on explicit ODEs is the 1.x ceiling, and general DAEs remain a
  research item.
- Multitasking, asynchronous scheduling and preemption. Deterministic
  single-tasking execution is a design property.
- Deployment targets, SIL/PIL/external modes, Rapid Accelerator, standalone
  executables and Simulink Coder parity. Strict C99 source and the MEX
  accelerator are the deliverables.
- Bit-for-bit equality across compilers, platforms and Octave versions.
  [CODEGEN.md](CODEGEN.md) disclaims it, and the contract is agreement within
  tolerance.
- Arbitrary translation of Octave `.m` code to C. It is open-ended; user
  Functions stay interpreted, or are called back from the accelerator.

## How to update this file

From 0.3.0 onward, tick a box only in the same change that adds the
supporting evidence (a dated [VALIDATION.md](VALIDATION.md) entry naming the
revision, or a committed manifest) and link it in the note. Moving an item between Release criteria,
1.0 targets, After 1.0 and Out of scope needs a one-line reason in the pull
request. Keep detailed per-area status in
[COMPATIBILITY_GAPS.md](COMPATIBILITY_GAPS.md), not here.

The tagged release commit may change only its `tests/validation/v<version>/`
folder, so that release's gate and fixture boxes and its VALIDATION.md entry
are updated in the first commit after the tag, linking the folder.
