---
name: Platform or test report
about: Share quick check, Linux gate or smoke check results from your system
title: 'Platform report: <OS>, Octave <version>'
labels: ''
assignees: ''
---

### Environment

- Operating system, version and CPU architecture:
- Octave version and how it was installed (installer, distribution package, Homebrew, source, container):
- C compiler (`mkoctfile -p CC`, then its `--version`):
- SUNDIALS IDA available (`ob_quick_check` prints it):
- Commit tested (`git rev-parse HEAD`):

### What you ran

- [ ] `ob_quick_check ('all')`
- [ ] `tests/run-tests-linux.sh` (attach `summary.txt` and `environment.txt`)
- [ ] `smoke_release` on an archive (attach `smoke-report.json`)
- [ ] Other:

The commands are in CONTRIBUTING.md and tests/README.md.

### Results

Paste the summary lines and the first error of each failed or incomplete
suite or stage. Attach full logs for failures.

### Anything else

For example installation steps that differed from CONTRIBUTING.md.
