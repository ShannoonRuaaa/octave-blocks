# Source releases

Release a reviewed commit that is on `main` or will be merged into it
without squashing or rebasing, so the tag stays in `main`'s history. A
release tag and notes must describe that commit's code, not a draft PR.
Keep unresolved dependency/license changes out of releases.

Below, R is the commit that is tested and packaged. The commit after it,
R+1, adds only the gate evidence and carries the tag.

1. Prepare R. Set `Version` and `Date` in `DESCRIPTION` and add the version
   heading to `NEWS`, the single changelog. Use a preview version such as
   `0.2.1-preview.1` for experimental subsets. A release that saves a model
   fixture set ([tests/fixtures/models](../tests/fixtures/models/README.md))
   commits these changes first, saves the set with that commit's code on the
   test machine and commits the set on top; the fixture commit is R. Only
   the evidence comes after R.
2. Run the gates on R from a fresh clone: `tests/Run-Tests.ps1` with every
   stage, in a signed-in Windows desktop session, and
   `tests/run-tests-linux.sh`. Both record the revision and environment and
   refuse to run with `OB_SKIP_ACCELERATOR` set. `Run-Tests.ps1` sets
   `OB_REQUIRE_IDA=1`, so the `ode15s` checks fail instead of skipping where
   SUNDIALS IDA is missing; set `OB_REQUIRE_IDA=1` for the Linux gate too
   (a Linux Octave without IDA fails the stages with `ode15s` cases
   anyway, seven of them in the last such run). Run both gates with
   `OB_REFERENCE_DIR` unset, so the suites read the recorded
   `tests/reference` files; the manifest (`ReferenceDirectory`) and
   `environment.txt` record it. Windows writes the gate under
   `%LOCALAPPDATA%\octave-blocks\verification` so scratch caches inherit
   private permissions. Use a private output directory for smoke tests too.
   Require the Windows `windows-cache` stage and both Linux engine modes.
   The Windows manifest classifies the engine's exact POSIX ownership
   message as platform-inapplicable. Linux records Windows-only checks
   in `environment.txt`. Unexpected skips fail the stage and appear in
   `UnexpectedSkips` or `unexpected-skips.txt`. Keep both reports.
   After any fix, commit it, save the fixture set again from that commit
   (when the release saves one) and commit it as the new R; then rerun
   every stage on the new R. Partial reruns do not count.
3. Build the archives from R with `tools/Package-Release.ps1`. It refuses a
   `-Version` that differs from `DESCRIPTION` at that revision, rejects
   uncommitted or untracked changes, packages tracked files from the exact
   revision with `git archive`, and writes `octave-blocks-<version>.zip`,
   `octave-blocks-<version>.tar.gz` and `SHA256SUMS.txt` to a new temporary
   folder, or to `-OutputDirectory`. It refuses to overwrite existing
   archives. These files are the release; do not rebuild them.
4. Extract the ZIP and verify startup, examples and the included license.
   Run `tests/smoke_release.m` against the `.tar.gz` on Windows and Linux.
5. Commit the gate manifests and smoke reports under
   `tests/validation/v<version>/` (replacing anything already in that
   folder, including its README) as R+1, which changes nothing else, and
   tag R+1 `v<version>` (for example `v0.2.1-preview.1`). The folder is
   `export-ignore`, so `git archive` of R and of the tag give the same
   files. Publish a GitHub release with the ZIP, `.tar.gz` and
   `SHA256SUMS.txt` built from R. Mark preview versions as prereleases.

```powershell
./tools/Package-Release.ps1 -Version '1.0.0' -Revision <R> -OutputDirectory <folder>
```

No Octave installation, compiler, cache or validation evidence ships:
`tests/validation` and `doc/archive` are `export-ignore`. Verify downloads
with `Get-FileHash -Algorithm SHA256`. GitHub also provides automatically
generated source archives alongside the uploaded ZIP.

## Testing on another machine before pushing

The fixtures, gates and smoke tests can run on another machine before
anything is pushed. Carry the branch that holds the commit to test there
as a Git bundle and clone it fresh. In the commands, `<branch>` is that
branch (the release line, whatever its name, for example `release/1.0.0`
for 1.0.0 or `release/1.1.0` for 1.1.0) and `<commit>` is the commit
to test:

```sh
git bundle create ob-<version>.bundle <branch>
git bundle verify ob-<version>.bundle
# Copy the bundle to the test machine, then run there:
git clone --branch <branch> ob-<version>.bundle ob-<version>-gate
git -C ob-<version>-gate checkout --detach <commit>
git -C ob-<version>-gate rev-parse HEAD
```

The printed revision must be the commit to test; if the branch tip is that
commit, the checkout changes nothing. To save fixtures, clone the commit
before R this way, run `make_fixtures` there and copy the new folder
back. For the gates and the archives, clone R, then copy the
manifests, smoke reports and archives back and commit R+1 on the original
machine. A new bundle replaces the old one after every new commit. Keep the
tag local until pushing is allowed; then push the branch and the tag,
upload the archives built from R unchanged and merge into `main` without
squashing or rebasing. CI runs on pushes to every branch and on pull requests into `main`, and
`main` requires its `linux-smoke` and `windows-launcher` checks.

## Version numbers

Versions follow [Semantic Versioning 2.0.0](https://semver.org/):
`MAJOR.MINOR.PATCH`, with a `-preview.N` suffix for experimental
prereleases (for example `0.2.1-preview.1`). `DESCRIPTION`, the `NEWS`
heading, the archive names and the `v<version>` tag carry the same version.

- **Before 1.0** (0.x), a minor release may change public functions, the
  model-file schema or result structures. Every such change is listed in
  `NEWS`, and older model files keep loading.
- **From 1.0**, a patch release only fixes bugs, a minor release adds
  features without breaking anything below, and only a major release may
  remove or incompatibly change:
  - the public functions in `inst/`, `inst/simulink/` and `inst/examples/`
    that are documented as stable, with their arguments and options;
  - the model-file schema: a model saved by any 1.x release loads in every
    later 1.x release, and files from 0.2.x, 0.3.0 and 0.9.0 load through a
    tested migration;
  - the documented result structures (`ob_run`, `sim` and `ob_scope_data`
    output).
- **Deprecation.** A stable interface is removed only in a major release,
  after at least one minor release in which using it raises an identified
  warning that names the replacement. The warning and the planned removal
  are listed in `NEWS`.
- Functions documented as experimental, and everything under
  `inst/private/`, may change in any release.

## Stable results

Within one major version, the default results of a supported model change
only for a documented bug fix, named in `NEWS` with the affected blocks or
solvers. New numerical behaviour (a different default step, tolerance or
algorithm) ships as an opt-in option until the next major release. Where
the interpreter, the accelerator and C export disagree beyond their stated
tolerances, that is a bug; a backend that cannot run a model refuses it with
an identified error instead of substituting another computation.

Each release's gate manifest under `tests/validation/` in the repository
records the commit and environment that these promises were checked on.
The folder is `export-ignore`, so release archives do not contain it.

## Refresh images

From a Qt-enabled Octave session in the repository root:

```octave
addpath(pwd()); addpath('tools'); capture_readme_images();
```

This refreshes the simulation plot and writes `editor-canvas.png`,
`rate-routing.png` and `control-routing.png` from the current editor axes,
with room for outer port labels. These are diagram-only renders; capture
the actual application window separately as `doc/images/editor.jpg` for
the full editor image.
The simulation plot uses
`ob_run` and checks oscillator error against cosine is below 1e-6.
Inspect images before committing; they illustrate the application and do
not establish correctness of the entire engine.
