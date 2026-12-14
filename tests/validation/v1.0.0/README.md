# 1.0.0 release validation

**Superseded.** This record covers the earlier freeze commit `76e2c22`.
The 1.0.0 release line adds later commits, so this is not the gate of the
tagged release. The commit after the release gate replaces this folder
(see doc/RELEASING.md).

Release commit `76e2c22` (`76e2c223630d8f903c86607a91f764900dc81cfc`) was
tested from fresh clones on the desktop test machine. This folder is
committed in the next commit, which adds only this folder and is the one to
tag `v1.0.0`.

**Windows** (Windows 11, GNU Octave 11.3.0 with its MinGW gcc 15.2.0,
PowerShell 7.7.0): `tests/Run-Tests.ps1` ran all 23 stages in one
uninterrupted run from a signed-in desktop session, 2026-11-30 20:54 to
21:05 UTC. Every stage exited 0, `OB_SKIP_ACCELERATOR` was unset, the
source hashes were unchanged and the manifest is `Complete`.

- `windows-manifest.json`: the runner's manifest. Absolute project paths are
  replaced with `<project>`; per-stage logs are not retained.
- `windows-source-hashes.json`: SHA-256 of the 341 tested `.m`/`.ps1`
  sources, recorded Simulink references and package files.

**Linux** (WSL 2 Ubuntu 26.04.1, GNU Octave 11.3.0 built from the official
source with SUNDIALS, gcc 15.2.0): `tests/run-tests-linux.sh` ran the 21
non-editor stages, all exit 0, on 2026-11-30.

- `linux-summary.txt`: per-stage exit codes and durations.
- `linux-environment.txt`: revision, Octave, gcc and OS.

**Package**: `tools/Package-Release.ps1 -Version 1.0.0` built
`octave-blocks-1.0.0.tar.gz` from this commit (SHA-256
`f73a12e5df4ea34486971d3f1bebb7a66f11393a3382ebe8bc4c7f1d51ab3e55`).
`tests/smoke_release.m` installed it into an isolated package prefix and
passed, accelerator included, on Windows with Octave 11.3.0 and on Linux with
Octave 11.1.0 and 11.3.0.

The reference suites assert their documented differences; passing stages do
not establish full Simulink parity.
