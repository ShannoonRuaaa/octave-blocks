<!--
Title: an imperative sentence, like the commit log, for example
"Reject non-finite DelayLength values with an identified error".
CONTRIBUTING.md explains the quick check, which stages to run and how to
work without MATLAB. Draft pull requests are welcome. Delete lines that do
not apply.
-->

## Change

Describe the problem and the resulting behavior. Link the issue if
relevant (for example `Fixes #12`).

## Verification

List the actual commands and results, your OS, Octave version and
compiler, skipped checks and known differences.

- [ ] `ob_quick_check ()` passed. Summary line:
- [ ] Stages for the changed area (CONTRIBUTING.md), with results:
- [ ] C export, package or accelerator stages, if relevant (`tests/run-tests-linux.sh`, `tests/Run-Tests.ps1` or a Linux gate workflow run in your fork):
- [ ] Not run, for the maintainer (for example the Qt editor stage, or incomplete suites and why):

## Evidence

Where do the expected values of new or changed numerical behavior come from?

- [ ] A closed-form or independent computation in a test
- [ ] An existing recorded Simulink reference in `tests/reference/`
- [ ] Needs a new Simulink trace (scenario described above; the maintainer records it)
- [ ] Not applicable

## Scope

Describe compatibility limits, dependency or license changes, and
documentation updates.

- [ ] `NEWS` entry for user-visible changes
- [ ] Documentation and limitations updated; any new `doc/*.md` is linked from `doc/README.md`
- [ ] New installed functions have help text and entries in `INDEX` and `inst/Contents.m`
- [ ] New errors and warnings have identifiers; existing identifiers keep their meaning
- [ ] Stable signatures, saved-model loading and default results are unchanged, except for a bug fix named in `NEWS` (doc/RELEASING.md)
- [ ] Nothing under `tests/fixtures/models/` or `tests/reference/*.json` was edited by hand
- [ ] Formatting changes are separate from behavior changes
- [ ] No copied MathWorks material; third-party code is GPLv3-compatible and listed in `doc/LICENSING.md`
