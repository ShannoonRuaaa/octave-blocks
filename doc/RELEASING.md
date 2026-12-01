# Source releases

Release a reviewed commit on `main`. A release tag and notes must describe
that commit's code, not a draft PR. Keep unresolved dependency/license
changes out of releases.

1. Run relevant numerical, C and Qt gates; record revision and environment.
2. Set `Version` and `Date` in `DESCRIPTION` and add the version heading to
   `NEWS`, the single changelog. Use a preview version such as
   `0.2.1-preview.1` for experimental subsets.
3. Build with `tools/Package-Release.ps1`, passing the `DESCRIPTION` version
   (the script does not read `DESCRIPTION`). It rejects uncommitted or
   untracked changes, packages tracked files from an exact Git revision with
   `git archive`, and writes `octave-blocks-<version>.zip`,
   `octave-blocks-<version>.tar.gz` and `SHA256SUMS.txt` to a new temporary
   folder, or to `-OutputDirectory`. It refuses to overwrite existing archives.
4. Extract the ZIP and verify startup, examples and the included license.
5. Tag the packaged commit `v<version>` (for example `v0.2.1-preview.1`) and
   publish a GitHub release with the source ZIP, installable `.tar.gz` and
   `SHA256SUMS.txt`. Mark preview versions as prereleases.

```powershell
./tools/Package-Release.ps1 -Version '0.3.0' -Revision HEAD
```

No Octave installation, compiler, cache or ignored validation artifact ships.
Verify downloads with `Get-FileHash -Algorithm SHA256`. GitHub also provides
automatically generated source archives alongside the uploaded ZIP.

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
    later 1.x release, and files from 0.2.x and 0.3.0 load through a tested
    migration;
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

Each release's gate manifest under `tests/validation/` records the commit
and environment that these promises were checked on.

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
