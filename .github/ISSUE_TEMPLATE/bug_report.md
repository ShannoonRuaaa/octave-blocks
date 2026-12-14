---
name: Bug report
about: Report an editor, simulation, C export or accelerator problem
title: ''
labels: 'bug'
assignees: ''
---

<!--
For results that differ from Simulink, from a closed-form solution or
between the interpreter, accelerator and exported C, say which pair
disagrees and where the expected values come from. Remove private data
before posting.
-->

### Expected and actual behavior

### Steps to reproduce

Include a minimal model or short Octave script, with the solver settings
(solver, tolerances, maximum step) and output times. For editor problems,
describe the click target and actions.

### Error output or image

Paste the complete message and its identifier, for example from
`try ... catch err, disp (err.identifier), end`.

### Environment

- Octave Blocks release, tag or commit:
- Installed with `pkg install`, or a source checkout with `ob_setup`:
- Octave version and how it was installed (installer, distribution package, Homebrew, source, container):
- Operating system:
- C compiler, for C export or accelerator problems:
- SUNDIALS IDA, for ode15s problems (`__octave_config_info__ ("build_features").SUNDIALS_IDA`):

### Checks

- [ ] I checked doc/LIMITATIONS.md and doc/COMPATIBILITY_GAPS.md
- [ ] The reproduction runs on its own in a fresh Octave session
