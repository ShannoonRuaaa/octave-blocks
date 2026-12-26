# Tests

All test suites, case builders, verification scripts and embedded regression
checks live here. `reference/` holds the MATLAB producer and recorded data.
Generated C, executables, CSV output and editor logs default to ignored
`.artifacts/` subdirectories. Each Octave suite temporarily redirects its
scratch environment to `.artifacts/scratch/` and restores it afterward.
Existing fixture cleanup continues to remove temporary models and files.

Run the complete Windows gate from the project root:

```powershell
./tests/Run-Tests.ps1
```

`./Launch-Blocks.ps1 -SelfTest` delegates to this same runner.
The Windows and Linux runners share the Octave stage list. Use
`block-library` and `block-parity` for the GPIO mock, routing, filters,
controllers, builder regressions and the 50-block library. Use
`solver-exports`, `hybrid-clocks`, `adaptive-output`, `state-crossings`,
`design-data` and `model-contracts` for the additional release audits.
The Windows editor stage includes the hybrid, GPIO and library checks.

GitHub Actions runs the current release suites separately from the frozen
1.0.1 maintenance tests. The current-release jobs retain a log per stage.
The Linux smoke job runs the individual audits and the Qt workflow runs
the editor checks. Release branch pull requests also test the proposed
merge. The manual Linux gate runs all headless stages by default.

For a focused suite in Octave:

```octave
addpath('tests');
test_ob_run();
test_ob_editor_core();
```

Each suite temporarily adds the installed API in `inst/`, examples and private helpers it needs,
then restores the previous path. Normal application startup does not load tests.
Run a focused C gate with `./tests/Test-Codegen.ps1`, or the Qt gate with
`./tests/Test-Editor.ps1`. These resolve the production path from the script
location and do not require running from the repository root.

The `test_ob_*_bist.m` files contain the regression checks formerly embedded
in production files; their wrapper functions check that every case passed.
`test_ob_multi_function`, `test_ob_inner_clock_c_cases` and several codegen
case files are fixtures, not standalone test commands.
`test_ob_docs` (in the `audit` stage) checks that the README, CONTRIBUTING.md,
NEWS, DESCRIPTION, INDEX and Markdown docs are valid UTF-8, that their relative
Markdown links resolve, and that `doc/README.md` links every `doc/*.md` file.
`test_ob_package_layout` (also in `audit`) checks unique installed function
names, matching filenames and declarations, reachable help, and agreement
between `inst/`, its examples and opt-in wrappers, `INDEX` and `Contents.m`.

`test_ob_engine` (in the `accelerator` stage, run twice: with recorded
direct builds and with `"mkoctfile"`) checks `accelerate = 'engine'`
against `accelerate = true` on the case corpus of `ob_engine_cases`
(core cases, the Stage-2 clock, discrete, Limited Integrator, root
input and Transport Delay cases (including `OB_INPUT_ERROR`,
`OB_DELAY_SEGMENTS` and history size-limit parity cases), user Functions
(scalar, matrix and two-input, in Transport Delay and Limited Integrator
reset models, and the parity of a failing, growing, complex, nonfinite or
single Function; the functions are written to a temporary folder on the
path), translated Functions (`translate_functions = true`: every VM op and
C call, dense grids through the power, rounding and tie cases, NaN
fallbacks to Octave, in delay and reset models), benchmark models (the dde
and mackey models also translated), examples, every saved fixture, the
constant-libm, translated-power and fold probes (C library calls on time
in models with a Step or an input table included) and seeded random
models): every accepted case must be
bit-identical, every refused case must give the recorded reason, and both
modes must fail alike where they fail. Hand-built refusals must give
their exact message, and so must user Function failures; a remembered
program must be rebuilt after a Function's output shape changes, a
shadowed builtin must change the key, the calls to a logging Function
must be the same in both modes (inputs bit for bit; Integrator, Transport
Delay and Limited Integrator reset feedback, rk4 and ode45), and a Function may
keep its inputs. Doctored translations must be refused (R11) with their
exact text; a fold row the C library does not match must stop the engine
before it runs (status 11) and read as R13; translated Functions that fall
back to Octave must be called as often in both modes (profiler counts). The thread probe (the engine's `'probe'` entry) requires
the C library on Octave's thread and on a worker thread created as the
gateway's to give the same bits for 17 functions on more than 1e5 inputs,
with the same rounding mode and MXCSR control bits, and the odd and even
symmetries of those functions to hold. It also checks the engine cache and compiler record
(including a second Octave process, which must reuse the engine and the
record and whose path must stay unchanged; its engine lookup times are
reported, and asserted (under 0.05 s once its functions are parsed) only
with `OB_ENGINE_TIMING_GATE=1`; so are the first engine calls of the dde
and translated mackey benchmarks both after those lookups and in separate fresh Octave processes
(engine cached; process start, `ob_setup` and the model excluded), against
twice Simulink's Normal-mode medians (checked last, so that every other
check still runs), and the warm engine calls of the eight
dde and mackey benchmarks, against 1.25 times `accelerate = true`'s),
Transport Delay capacity reruns against `accelerate = true` (`retries` 0,
the default, a warm call with the enlarged program, an `ode45`
accepted-point overflow, and the export size limit reached while
enlarging), the program validator, op coverage, and the digests of the emitter
sections the engine ports (`check_drift`: when one changes, re-port it and
record the new digest). A fixture added under `fixtures/models/` needs a
verdict in `ob_engine_cases`. `OB_ENGINE_FUZZ_COUNT` (default 25) sets the
number of random models of each stream (Stage-1 blocks, and Stage-2 blocks
with random rates, bounds, resets, root input tables and Transport
Delays; with a Step or an input table, time reaches the C library calls
through a user Function, which is dynamic on every path; a third stream
adds a Step at an output time beside C library calls on time, which must
be refused, R9, and up to ten of them are also run with the rule off and
reported) and `OB_ENGINE_VALIDATOR_COUNT`
(default 2000) the number of random program mutations.

Both gate runners set `OB_REQUIRE_COMPILER=1` so missing compilers fail the
analysis, routing, nonlinear builder and Simulink benchmark comparisons.

Set the environment variable `OB_SKIP_ACCELERATOR` to any non-empty value to
skip the accelerated comparisons in `test_ob_routing_builders`,
`test_ob_discrete_blocks`, `test_ob_external_inputs`, `test_ob_octave_accelerate`, `smoke_release` and
`test_ob_ode45_agreement` (for machines
where compiled MEX files cannot load, such as under Windows Smart App
Control). The suite prints each skipped case and counts fewer checks; a full
gate run must leave the variable unset.

Set `OB_REFERENCE_DIR` to a folder of reference JSON to make every suite that
resolves its reference through `ob_test_reference` read that folder instead
of `reference/`. The value is made absolute, and a file missing from the
folder fails in the suite that reads it. `run-tests-linux.sh` writes the
value to `environment.txt` and `Run-Tests.ps1` records it as
`ReferenceDirectory` in its manifest. Release gates leave it unset. The
"Simulink accuracy" workflow
([REFERENCE_EVIDENCE.md](../doc/REFERENCE_EVIDENCE.md#live-simulink-ci))
uses these files:

- `reference/run_reference_producers.m` (MATLAB only) reruns every producer
  into a folder and writes `run-manifest.json`.
- `reference/ob_edge_case_models.m` builds the edge-case models with the
  same calls in MATLAB and Octave; `ob_edge_case_models ('run', id)`
  runs one. `reference/reference_ob_simulink_edge_cases.m` records them
  in Simulink. `test_ob_simulink_edge_cases.m` (stage `reference-edge`)
  checks every case against its expectation and, when
  `simulink-edge-cases-reference.json` is readable, against Simulink:
  strictly, since the file is recorded (N agreement within a tolerance set
  from the measured gap, E error parity with Simulink's identifier and
  cause pinned, or a D documented difference with Simulink's outcome
  pinned; no case may stay pending), including the fresh reference overlay
  unless explicitly run with `test_ob_simulink_edge_cases (file, false)`.
- `ob_reference_drift.m` compares those files with `reference/` and writes
  `drift.md` and `drift.json`.
- `run-reference-accuracy.sh REPO OUTDIR [REFDIR]` runs the stages that read
  reference JSON, through `run-tests-linux.sh`, against the recorded files
  or against an overlay of fresh ones (`OUTDIR/overlay.txt`). It sets
  `OB_ACCURACY_LOG` to `OUTDIR/accuracy`, created fresh, and fails when a
  stage leaves no result line in `OUTDIR/gate/summary.txt`.
- `ob_test_accuracy.m` is the per-case accuracy log. Set `OB_ACCURACY_LOG`
  to a folder, and every reference suite (`test_ob_simulink_conditional`,
  `test_ob_continuous_controls`, `test_ob_simulink_extended`,
  `test_ob_simulink_delay_integrator`, `test_ob_simulink_api_reference`,
  `test_ob_nonlinear_builders`, `test_ob_routing_builders`,
  `test_ob_analysis`, `test_ob_simulink_benchmarks`, `test_ob_delay_matlab`,
  `test_ob_matlab_numeric` and `test_ob_simulink_edge_cases`) appends one line per compared case to
  `<folder>/<suite>-<pid>.tsv`. The columns, separated by tabs, are suite,
  id, kind, err, tol and note. The kind is `match` (an asserted agreement,
  with the measured error and the asserted tolerance), `documented`,
  `error-parity`, `pending` or `info`. Unset, the function returns at once.
  It never changes an assertion and never throws: a failed write only
  warns `ob_test_accuracy:cannotWrite`. `run-tests-linux.sh` writes the
  value to `environment.txt`, and `Run-Tests.ps1` records it as
  `AccuracyLog` in its manifest. Release gates leave it unset.
- `ob_accuracy_report.m` combines the logs of a run against the recorded
  files and a run against fresh ones with `drift.json` and both
  `summary.txt` files. It writes `accuracy.md` and `accuracy.json`. Any
  input may be missing.

`test_ob_reference_tools` (in `audit`) checks the override, the drift
classifications, the accuracy log and the report without MATLAB.

## Contributor quick check

`ob_quick_check` runs headless suites in one Octave process on any
platform, without PowerShell. After `ob_setup ('tests')`,
`ob_quick_check ()` runs the suites that need no C compiler, no SUNDIALS
IDA and no Qt window; CI runs the same set. `ob_quick_check ('engine', 'api')`
runs Octave stages read from `Run-Tests.ps1`, `ob_quick_check ('all')` runs
every Octave stage, and `ob_quick_check ('list')` prints the stages and
their suites. A suite that stops with `ob_run:ode15sUnavailable`, or with
`octave_blocks:accelerate_unavailable` when no compiler was found, is
reported as incomplete, not passed. After its summary the function raises
an error if a suite failed. It does not run the C99 export, package,
launcher or editor stages, writes no manifest and does not replace either
gate runner. Keep suites that need `ode15s`, compile C, use the accelerator
or open a figure out of its `quick_suites` list; `test_ob_model_fixtures`
stays in it because it prints a `SKIPPED` line for its `ode15s` fixture
where SUNDIALS IDA is missing.

## Release preparation checks

`test_ob_model_format` and `test_ob_api_contract` run in the
`release-contract` stage. They check versioned and legacy model loading,
failed-save preservation, invalid/future version rejection, the documented
API inventory and result fields, and the Qt preflight in a headless session.
`tests/Test-Launcher.ps1` checks launcher syntax and Windows argument quoting
without opening the editor; run it with PowerShell 7 and Windows PowerShell
5.1 on Windows.

Run the installed-package smoke check in a fresh Octave process, with GCC
and mkoctfile on PATH, without `ob_setup` or an existing loaded package:

```octave
addpath ('tests');
report = smoke_release ('/absolute/path/octave-blocks-1.1.0.tar.gz');
```

It isolates the package prefix and both package registries, compares RK4
and ode45 simulation, checks schema persistence and command-API Dataset
output, compiles standalone C99 and compares every exported numeric column,
checks MEX cache reuse/model edits, and verifies unload/uninstall. A JSON
report and generated files remain in a new `tests/.artifacts/` directory
(or a new explicit directory passed as the second argument).
`OB_SKIP_ACCELERATOR` skips MEX checks without claiming fallback was tested.
A successful smoke check with skips is not a full backend pass. The complete
release gates and another-machine run remain required before a release claim;
see [the review plan](https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/V1_PROPOSAL_REVIEW.md).

On Linux, `tests/run-tests-linux.sh REPO OUTDIR [JOBS] [STAGE...]` runs the
same Octave stages in a fresh, empty OUTDIR, ports the strict C99 stages and the package check to
bash, and skips the Qt editor and launcher stages. The Linux package stage
installs an archive of HEAD and compiles and runs its exported C model.
Use a clean checkout to test the same sources in all stages. The Windows
runner additionally checks source hashes and creates release archives. It needs `octave-cli`, `mkoctfile`, `gcc`
and `git`; `ode15s` needs an Octave built with SUNDIALS IDA. Ubuntu 26.04's
`octave` package lacks it. To build Octave from source with SUNDIALS there,
install `libsundials-dev`, `libsuitesparse-dev` and `mpi-default-dev`
(Ubuntu's SUNDIALS headers include `<mpi.h>`), then run configure with
`CPPFLAGS=-I/usr/lib/x86_64-linux-gnu/openmpi/include`. Its summary must list
the SUNDIALS IDA, NVECTOR and SUNLINSOL KLU libraries. Put that Octave's
`bin` first on `PATH` when running the script. The Linux gate workflow
(`.github/workflows/linux-gate.yml`) runs this script in the Octave
container used by CI. Start it from the Actions tab, also in a fork, with
optional stage names; its summary records whether that Octave has
SUNDIALS IDA.

The stage runner accepts `-Workers 1` through `-Workers 4` (default 2) and
optional `-Stages engine,api` for focused retries. Each run keeps a fresh
manifest, per-stage stdout/stderr, source hashes and exit codes under
`.artifacts/gate-*/`. Only a complete default run covers the full stage set;
focused retries have their own manifests. Concurrent checks do not produce
performance claims. The editor stage runs after other checks have finished.

The editor stage (`Test-Editor.ps1`) opens the Octave Qt GUI, so it needs a
signed-in desktop session. It fails at once with an explanation when started
in session 0 (over SSH or as a service), where the GUI would wait forever.
After a fresh Octave installation, open the Octave GUI once (the
GNU Octave (GUI) Start menu entry, or `octave-gui.exe --gui`) and finish its
"Welcome to GNU Octave" wizard, which saves `%APPDATA%\octave\octave-gui.ini`.
Until that file exists the stage stops before launching Octave with that
instruction; if the English wizard still opens during the stage, the runner
closes Octave and fails the same way instead of waiting for a click.

## Developer reading

Moved from the user guide:

- `Launch-Blocks.ps1 -SelfTest` runs the numerical suites, then
  `tests/Test-Codegen.ps1`, which compiles the C exports with a C99 compiler
  (Octave's bundled GCC by default) and compares every signal channel against
  Octave references, and then the Qt retained-graphics checks in
  `tests/Test-Editor.ps1`.
- The full gate also runs the event-export checks (`Test-EventCodegen.ps1`,
  `Test-EventCodegenEdges.ps1`, `Test-EventCodegenHierarchy.ps1`), the
  `test_ob_performance_*` compatibility suites, the graph/edge/snapshot BIST
  checks, the codegen metadata and source/proxy-order regressions, and
  `Test-CInputLookup.ps1`, which compiles the generated sampling and boundary
  helpers and compares them against independent scan oracles.
- Architecture and review: [REVIEW_GUIDE.md](../doc/REVIEW_GUIDE.md),
  [EVENT_CODEGEN_DEVELOPMENT.md](../doc/EVENT_CODEGEN_DEVELOPMENT.md) and
  [SIMULINK_REFERENCE.md](../doc/SIMULINK_REFERENCE.md) (the feature
  cross-reference).
- Audits and plans: [OPTIMIZATION_AUDIT.md](https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/OPTIMIZATION_AUDIT.md),
  [PR2_AUDIT.md](https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/PR2_AUDIT.md),
  [BUILTIN_REVIEW.md](https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/BUILTIN_REVIEW.md),
  [ADVANCED_PLAN.md](https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/ADVANCED_PLAN.md) and
  [benchmarks/README.md](benchmarks/README.md) for reproducing the
  before/after comparisons.
- `test_ob_user_guide` (engine stage) runs the user guide's tutorials.
