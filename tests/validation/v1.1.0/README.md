# 1.1.0 release validation

Release commit `669c0da` (`669c0da66a0a00fc467ee4f2bfabe0086f6c7ed2`) was
tested from fresh clones on the desktop test machine on 2026-12-14. It adds
only the 1.1.0 model fixture set, saved from the code of its parent
`079aca7`. This folder is committed in the next commit, which adds only this
folder and is the one tagged `v1.1.0`.

**Windows** (Windows 11, GNU Octave 11.3.0 with its MinGW gcc 15.2.0 and
SUNDIALS IDA, PowerShell 7.7.1): `tests/Run-Tests.ps1` ran all 23 stages in
one uninterrupted run from a signed-in desktop session, 21:20 to 21:37 UTC.
Every stage exited 0, `OB_SKIP_ACCELERATOR` was unset, `OB_REQUIRE_IDA` was
`1`, no paths were uncommitted, the source hashes were unchanged and the
manifest is `Complete`.

- `windows-manifest.json`: the runner's manifest. Absolute project paths are
  replaced with `<project>`; per-stage logs are not retained.
- `windows-source-hashes.json`: SHA-256 of the 485 tested `.m`/`.ps1`
  sources, recorded Simulink references, model fixtures and package files.

**Linux** (WSL 2 Ubuntu 26.04.1, GNU Octave 11.3.0 built from the official
source with SUNDIALS 7.1.1, gcc 15.2.0): `tests/run-tests-linux.sh` ran the
21 non-editor stages with `OB_REQUIRE_IDA=1`, 21:38 to 21:43 UTC, all
exit 0. No suite printed a `SKIPPED` line, so the `ode15s` checks ran on
both platforms.

- `linux-summary.txt`: per-stage exit codes and durations.
- `linux-environment.txt`: revision, Octave, gcc, OS and settings.

**Package**: `tools/Package-Release.ps1 -Version 1.1.0` built the archives
from the release commit; `SHA256SUMS.txt` is the file it wrote.
`tests/smoke_release.m` installed `octave-blocks-1.1.0.tar.gz` into an
isolated package prefix and passed, accelerator included, on Windows with
Octave 11.3.0 and on Linux with Octave 11.1.0 and 11.3.0 (`smoke-*.json`;
the Windows compiler path is shortened to `<octave-home>`). The extracted
ZIP contained the license files, excluded `doc/archive` and
`tests/validation`, and started and ran the examples.

**Earlier gate runs.** The first gates ran on an earlier release commit,
`ddd34f5`. The Windows gate passed all 23 stages; the Linux gate failed
`accelerator`, which also failed about half the time in fail-fast runs.
`ob_accelerate` forgot an arbitrary remembered export once it held 64, often
the build it had just made, so the shadowed-`tanh` reuse check exported
again; it now forgets the least recently used one. Investigating a proposed
optimization also showed that the accelerator lent a Function block
non-scalar input buffers that it freed after the call. Those fixes are in
`e1db5a7` and `079aca7`, and the fixtures were saved again from `079aca7`.

The reference suites assert their documented differences; passing stages do
not establish full Simulink parity.
