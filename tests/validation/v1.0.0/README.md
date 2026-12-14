# 1.0.0 release validation

Release commit `c29f11e` (`c29f11ee70202af5058304e1aa1e9fc9eb6c7fab`) was
tested from fresh clones on the desktop test machine on 2026-12-14. It adds
only the 1.0.0 model fixture set, saved from the code of its parent
`43e2b33`. This folder is committed in the next commit, which adds only this
folder and is the one tagged `v1.0.0`.

**Windows** (Windows 11, GNU Octave 11.3.0 with its MinGW gcc 15.2.0 and
SUNDIALS IDA, PowerShell 7.7.1): `tests/Run-Tests.ps1` ran all 23 stages in
one uninterrupted run from a signed-in desktop session, 15:42 to 15:58 UTC.
Every stage exited 0, `OB_SKIP_ACCELERATOR` was unset, `OB_REQUIRE_IDA` was
`1`, no paths were uncommitted, the source hashes were unchanged and the
manifest is `Complete`.

- `windows-manifest.json`: the runner's manifest. Absolute project paths are
  replaced with `<project>`; per-stage logs are not retained.
- `windows-source-hashes.json`: SHA-256 of the 445 tested `.m`/`.ps1`
  sources, recorded Simulink references, model fixtures and package files.

**Linux** (WSL 2 Ubuntu 26.04.1, GNU Octave 11.3.0 built from the official
source with SUNDIALS 7.1.1, gcc 15.2.0): `tests/run-tests-linux.sh` ran the
21 non-editor stages with `OB_REQUIRE_IDA=1`, 15:59 to 16:04 UTC, all exit 0.
No suite printed a `SKIPPED` line: the `ode15s` agreement of compiled C
ran on Linux (15 models), where earlier test code skipped it whenever a
bare `gcc` could not compile the SUNDIALS headers.

- `linux-summary.txt`: per-stage exit codes and durations.
- `linux-environment.txt`: revision, Octave, gcc, OS and settings.

**Package**: `tools/Package-Release.ps1 -Version 1.0.0` built the archives
from the release commit; `SHA256SUMS.txt` is the file it wrote.
`tests/smoke_release.m` installed `octave-blocks-1.0.0.tar.gz` into an
isolated package prefix and passed, accelerator included, on Windows with
Octave 11.3.0 and on Linux with Octave 11.1.0 and 11.3.0
(`smoke-*.json`; the Windows compiler path is shortened to
`<octave-home>`). The extracted ZIP contained the license files, excluded
`doc/archive` and `tests/validation`, and started and ran the examples.

**Earlier gate runs.** The first Windows gate, on an earlier release
commit, failed three stages that also failed on the pre-release Backlash
commit `78138ce`. `test_ob_performance_graph` caught a change to linear
left limits for single-precision queries in `ob_input_value`, which was
restored. `test_ob_zero_crossings` and `test_ob_editor_event_export` still
expected `ode45` zero-crossing export to be refused. The first Linux gate
failed `audit` on a scratch-folder race between parallel stages, and failed
`accelerator` because Ubuntu's MPI-enabled SUNDIALS needs `mpicc` flags for
standalone builds. Those fixes are in `268fe86` and `43e2b33`, and the
fixtures were saved again from `43e2b33`. The 1.0.0 record from the earlier
freeze commit `76e2c22` is replaced by this one.

The reference suites assert their documented differences; passing stages do
not establish full Simulink parity.
