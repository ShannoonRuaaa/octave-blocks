# Contributing

Bug reports, platform reports, documentation fixes and focused code changes
are welcome. Most contributions need only GNU Octave and Git: you do not
need MATLAB, Simulink, Windows or PowerShell. The maintainer runs the
Windows-only and Simulink-dependent checks.

Contributions are accepted under the project license, GPL-3.0-or-later
([COPYING](COPYING); [LICENSING.md](doc/LICENSING.md) covers the retained
MIT notices and adapted Octave code). Do not copy code, documentation text,
model files or data from MATLAB, Simulink or other proprietary products:
describe Simulink behavior in your own words and link its public
documentation. Third-party code must be GPLv3-compatible, keep its notices
and be listed in `doc/LICENSING.md`.

## Report a problem

Use the [issue templates](.github/ISSUE_TEMPLATE) for bugs, feature requests
and platform reports. Include the Octave version, operating system, solver
settings, expected output and actual output, and attach a minimal model or
`.m` script when possible. For editor issues, describe the click target and
steps. Remove private data. Report security problems privately as described
in [SECURITY.md](.github/SECURITY.md).

## Set up

1. Install GNU Octave at the `Depends` version in [DESCRIPTION](DESCRIPTION)
   or later.
   - Windows: the GNU Octave installer, which includes Qt, GCC and SUNDIALS
     IDA.
   - Linux: your distribution's `octave` package with `gcc` and the Octave
     development files that provide `mkoctfile`. Some builds lack SUNDIALS
     IDA, which the `ode15s` solver needs; [tests/README.md](tests/README.md)
     explains how to build Octave with it.
   - macOS: Homebrew's `octave`. macOS is unverified, so a platform report
     is a useful contribution in itself.
2. Fork the repository on GitHub and clone your fork:

   ```sh
   git clone https://github.com/<your-account>/octave-blocks.git
   cd octave-blocks
   git remote add upstream https://github.com/ShannoonRuaaa/octave-blocks.git
   ```

3. Run the quick check from the repository root:

   ```sh
   octave-cli --quiet --no-window-system --eval "ob_setup ('tests'); ob_quick_check ()"
   ```

   In the Octave GUI, `cd` to the checkout and run
   `ob_setup ('tests'); ob_quick_check ()`.

[ob_quick_check](tests/ob_quick_check.m) prints whether it found a C
compiler and SUNDIALS IDA. It runs the headless suites that need neither
and no Qt window (CI runs the same set), then ends with a summary, raising
an error if a suite failed. If it fails on an unchanged `main`, open an
issue with the output.

Without a suitable local Octave, use the image that CI runs in:

```sh
docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD":/work -w /work \
  ghcr.io/gnu-octave/octave:11.3.0 \
  octave-cli --quiet --no-window-system --eval "ob_setup ('tests'); ob_quick_check ('all')"
```

## Choose the checks for your change

Always run the quick check. `ob_quick_check ('list')` prints the Octave
stages of [Run-Tests.ps1](tests/Run-Tests.ps1) and their suites. Name
stages to run them, for example `ob_quick_check ('engine', 'systems')`, or
use `'all'`. A suite that stops because SUNDIALS IDA or a C compiler is
missing is reported as incomplete. Incomplete is not passed, so say so in
the pull request.

| If you change | Add these stages | Also run, or list as not run |
| --- | --- | --- |
| Documentation, `NEWS`, help text | none | nothing else |
| Installed functions, examples, `INDEX`, `inst/Contents.m` | `release-contract` | `package` |
| Saving and loading models | `release-contract` | nothing else |
| Runtime, solvers, scheduling (`ob_run`, `inst/private/ob_runtime_*`) | `engine`, `systems`, `performance`, `embedded` | `conditional` and `events` for subsystems or events |
| Conditional and resettable subsystems | `conditional`, `reference-conditional` | the `c-*` stages |
| Zero crossings, continuous controls | `events`, `reference-extended` | `c-event`, `c-edges`, `c-hierarchy`, `reference-edge` |
| Command API (`ob_simulink`, `inst/simulink/`) | `api`, `release-contract` | `reference-edge` |
| Library builders (for example `ob_backlash`) | `builders`, `api` | the `c-*` stages |
| C export (`ob_codegen`, `inst/private/ob_c_*`, `ob_emit_*`) | `audit` | every `c-*` stage and `accelerator` |
| Accelerator (`ob_accelerate`, `inst/private/ob_accelerate_*`) | `accelerator` | `reference-benchmarks` |
| Qt editor (`octave_blocks`) | none (the quick set includes `test_ob_editor_core`) | the Windows `editor` stage |

The `c-*` stages compile generated C with `-std=c99 -Wall -Wextra -Werror`
and compare it with Octave. They and the `package` stage are not Octave
stages. Run them in one of these ways:

- **Linux or WSL** with `octave-cli`, `mkoctfile`, `gcc` and `git`. The
  output folder is deleted and recreated. Without stage names after the job
  count, the script runs all 22 non-editor stages (21 in the 1.0.0 and
  1.1.0 records, before `reference-edge`); the slowest took about two
  minutes in the 1.0.0 Linux record.

  ```sh
  tests/run-tests-linux.sh "$PWD" "$PWD/tests/.artifacts/linux-gate" 4 c-codegen package
  ```

- **GitHub Actions in your fork.** Enable Actions in the fork, then run the
  **Linux gate** workflow on your branch from the Actions tab, optionally
  with stage names. It runs the same script in the CI container.
- **Windows with PowerShell 7.** Run
  `./tests/Run-Tests.ps1 -Stages c-codegen,package`.
  `./tests/Run-Tests.ps1` alone is the full gate (GNU Octave, Qt and a C99
  compiler), including the Qt editor stage; see
  [tests/README.md](tests/README.md).

The `package` stage packages the last commit, so commit your change first;
on Windows it refuses uncommitted or untracked files.

If you cannot run a check that applies, list it as not run in the pull
request; the maintainer runs it.

## Work without MATLAB

The suites compare against Simulink results recorded as JSON in
[tests/reference/](tests/reference), so running them never needs MATLAB.
The `reference_ob_*.m` producers there run only in licensed MATLAB with
Simulink. Never edit the JSON files, or the saved models under
`tests/fixtures/models/`, by hand.

For new or changed behavior:

1. Test against a closed-form or independent expectation.
   [test_ob_discrete_blocks.m](tests/test_ob_discrete_blocks.m) checks
   Zero-Order Hold, Memory and Delay this way in interpreted, accelerated
   and exported C runs.
2. Cite the public Simulink documentation for the behavior.
3. If a recorded trace is needed, describe the scenario in the pull request:
   blocks, parameters, solver, stop time and signals. You may add the case
   to the matching producer and mark it as not yet run. The maintainer
   records the trace and commits the JSON.
4. Until a trace exists, list the gap in
   [COMPATIBILITY_GAPS.md](doc/COMPATIBILITY_GAPS.md) and do not claim
   Simulink agreement. C and Octave agreeing shows that two implementations
   agree, not that they match Simulink.

## Rerun the live Simulink comparison

The "Simulink accuracy" workflow reruns every producer in live MATLAB and
compares Octave Blocks against the fresh files
([REFERENCE_EVIDENCE.md](doc/REFERENCE_EVIDENCE.md#live-simulink-ci)). To
repeat its steps locally:

1. In MATLAB with Simulink, write fresh references into a new folder. The
   scratch folder receives `slprj/` and compiled code:

   ```matlab
   addpath ('tests/reference');
   run_reference_producers ('/abs/path/live', '/abs/path/scratch');
   run_reference_producers ('/abs/path/live', '/abs/path/scratch', 'reference_ob_dde reference_ob_analysis');
   ```

2. In Octave, compare them with the recorded files. This writes `drift.md`
   and `drift.json`, and `r.ok` is false on DRIFT or MISSING:

   ```octave
   ob_setup ('tests');
   r = ob_reference_drift ('tests/reference', '/abs/path/live', '/abs/path/drift', 'auto');
   ```

3. On Linux, run the reference stages against the recorded files, or
   against the fresh ones:

   ```bash
   bash tests/run-reference-accuracy.sh REPO OUT          # recorded references
   bash tests/run-reference-accuracy.sh REPO OUT REFDIR   # fresh references
   ```

   The script uses `OB_REFERENCE_DIR`, which a single suite also honours:
   set it to a folder of reference JSON before starting Octave.

4. Write the accuracy report from two such runs (here `OUT` against the
   recorded files and `OUT2` against the fresh ones) and the drift from
   step 2. Each run logs every compared case in `OUT/accuracy`
   (`OB_ACCURACY_LOG`). Any input may be left out (`''`), and the report
   then says "not available":

   ```octave
   ob_setup ('tests');
   ob_accuracy_report ('/abs/path/report', 'OUT/accuracy', 'OUT2/accuracy', ...
                       '/abs/path/drift/drift.json', ...
                       {'OUT/gate/summary.txt', 'OUT2/gate/summary.txt'});
   ```

   This writes `accuracy.md` and `accuracy.json`. To log a single suite,
   set `OB_ACCURACY_LOG` to a folder before starting Octave.

The policy does not change: reference JSON comes only from its producer run
in licensed MATLAB. Workflow artifacts and local reruns are evidence, not
committed references.

To add an edge case, add a row to the table in
`tests/reference/ob_edge_case_models.m`: an id, a group, a description,
the expected outcome (`N(tol)`, `D` or `E`), the construction steps and the
solver settings. Write it in syntax that MATLAB also accepts (no `#`
comments, no `!`, `++` or `+=` operators, no double-quoted strings) and check it with
`__parse_file__`. In Octave, `ob_edge_case_models ('run', id)` shows what
Octave Blocks does; the Simulink value comes only from rerunning
`reference_ob_simulink_edge_cases` in MATLAB (or the live workflow).
A new case then needs an expectation in `test_ob_simulink_edge_cases.m`
with its class against the recorded file: `N` with the tightest tolerance
the recorded gap supports, `E`, or `D` with the doc entry that describes the
difference and Simulink's recorded outcome pinned (`sy`, `sreject` or
`slinmod`). The suite fails on an unclassified (`pending`) case once the
file is recorded. Changing a case's model or its `hint` changes the
producer output, so the file must be re-recorded.

## Good first contributions

- **Documentation and examples.** Fix whatever confused you.
  `test_ob_docs` checks links and encoding, and `test_ob_user_guide` runs
  the user-guide tutorials.
- **Platform reports.** Run `ob_quick_check ('all')`, the Linux runner or
  the installed-package smoke check (see "Release preparation checks" in
  [tests/README.md](tests/README.md)), then file a platform report.
- **Identified errors.** Errors outside the command API, C export and the
  accelerator may still lack identifiers (see the full sweep listed under
  [After 1.0](doc/ROADMAP.md#after-10)). Add them following the identifiers
  already used in the same file, list them in `doc/SIMULINK_API.md` or
  `doc/CODEGEN.md`, and cover them in `test_ob_error_identifiers`.
- **Small library mappings** from the same list, such as Bias, Unary Minus,
  Rounding or Compare To Constant. Agree on the mapping in an issue first.
  Test it against closed-form results; the roadmap expects Simulink traces
  for each, and the maintainer records them.
- Issues labelled `good first issue` or `help wanted`.

## Develop a change

Open an issue, or comment on one, before a larger change: a new block or
public function, a change to scheduling, solvers, C export, the
accelerator or the editor, or a new dependency. The approach and the
evidence can then be agreed first. Check "Out of scope" in the
[roadmap](doc/ROADMAP.md) before proposing a large feature. Small fixes,
tests and documentation can go straight to a pull request.

1. Branch from the current `main`, using a `fix/`, `feature/` or `docs/`
   prefix:

   ```sh
   git fetch upstream
   git switch -c fix/short-topic upstream/main
   ```

2. Follow [CODE_STYLE.md](doc/CODE_STYLE.md) and put files where
   [PACKAGE_LAYOUT.md](doc/PACKAGE_LAYOUT.md) says; the source follows GNU
   Octave package conventions. Read [REVIEW_GUIDE.md](doc/REVIEW_GUIDE.md)
   before changing the engine or the exporter.
   [.editorconfig](.editorconfig) applies the whitespace rules in most
   editors.
3. Add or extend a test in the suite for your area. A bug fix needs a check
   that fails without the fix.
4. Update the documentation when behavior or limitations change. For
   user-visible changes, add an entry under the topmost heading of
   [NEWS](NEWS), the single changelog, formatted like the existing entries.
   A new installed function needs help text right after its declaration and
   entries in `INDEX` and `inst/Contents.m`.
5. Run the checks for your area. Record the actual commands, environment
   and results, plus skipped checks and known limits.

Use Octave built-ins and maintained libraries where suitable. Preserve
independent instances, failure rollback, signal shapes, clocks and event
order. Keep formatting changes separate from behavior fixes. Leave
`Version` and `Date` in `DESCRIPTION`, and `doc/VALIDATION.md`, to the
maintainer.

From 1.0 the project promises users the following
([RELEASING.md](doc/RELEASING.md#stable-results), [API.md](doc/API.md)):

- a stable API;
- saved models that keep loading;
- default results that change only for a bug fix named in `NEWS`;
- identified errors whose identifiers keep their meaning;
- an interpreter, accelerator and C export that agree, or refuse a model
  with an identified error.

A change that cannot keep these promises waits for the next major release.

### Commits

- Write each subject as an imperative sentence that states the resulting
  behavior. Start with a capital letter, use no type prefix such as `fix:`
  and no final period, as in `git log`, for example "Support single-input
  MinMax and logical reductions across Octave, C and MEX". Give the pull
  request title the same form.
- Make one logical change per commit, and explain why in the body when it
  helps.
- Text is stored with LF line endings ([.gitattributes](.gitattributes)).
  Generated C, executables and logs go to the ignored `tests/.artifacts/`.
  Do not commit them.

## Open the pull request

Push the branch to your fork and open a pull request against `main`.
Drafts are welcome for early feedback and may contain work outside the
released subset. Keep "Allow edits by maintainers" enabled, so small fixes
need no extra review round. The
[pull request template](.github/PULL_REQUEST_TEMPLATE.md) asks for the
commands you ran, what you could not run, and where the expected values
come from.

The release preparation workflow runs on every push to any branch and on
every pull request to `main`:

- notes on what the change needs beyond CI (`NEWS`, editor, C export,
  recorded references, fixtures) and a whitespace check of the changed
  lines;
- in the Octave 11.3.0 container on Linux, the installed-package smoke
  check, the source contracts, `ob_quick_check ()`, and the command API and
  builder suites;
- the launcher quoting checks on Windows.

A first-time contributor's run may wait for the maintainer's approval. CI
does not replace the full local platform gates.

`main` requires the `linux-smoke` and `windows-launcher` checks to pass
before a pull request can merge.

It also requires pull requests and resolved discussions, and disallows
force pushes and deletion. Reply in the review threads and push follow-up
commits to your branch; rebasing your own branch is fine. This is a
one-person project. The maintainer aims to respond within two weeks, and a
polite ping after that is welcome. Moving a roadmap item between sections
needs a one-line reason in the pull request
([how to update the roadmap](doc/ROADMAP.md#how-to-update-this-file)). How
the maintainer triages and reviews is described in
[MAINTAINING.md](doc/MAINTAINING.md).
