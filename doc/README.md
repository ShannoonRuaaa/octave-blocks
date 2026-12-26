# Documentation

## Using Octave Blocks

- [User guide](USER_GUIDE.md): editor, diagrams, inputs and examples.
- [Raspberry Pi GPIO](RASPBERRY_PI.md): build, simulate and bind digital I/O.
- [Runtime](RUNTIME.md): simulation and resumable state.
- [Inputs](INPUTS.md), [controls](CONTROLS.md), [linear systems](LINEAR_SYSTEMS.md).
- [Subsystems](CONDITIONAL.md), [continuous controls](CONTINUOUS_CONTROLS.md),
  [combined enable and trigger controls](COMBINED_CONTROLS.md),
  [multirate scheduling](MULTIRATE.md), [multiple outputs](MULTIOUTPUT.md).
- [Events](ZERO_CROSSINGS.md), [algebraic systems](ALGEBRAIC.md),
  [C export](CODEGEN.md).
- [Advanced builders](ADVANCED_EXTENSIONS.md): PID, linear systems, the
  Simulink library builders, the experimental
  [sampled FIR filters](ADVANCED_EXTENSIONS.md#sampled-fir-filters-development) and the
  [linearization and analysis functions](ADVANCED_EXTENSIONS.md#linearization-and-analysis).
- [Compatibility API roadmap](SIMULINK_API_ROADMAP.md)
- [Simulink-style command API](SIMULINK_API.md), including
  [Dataset output](SIMULINK_API.md#dataset-output).
- [Simulink cross-reference](SIMULINK_REFERENCE.md): Simulink concepts and
  their Octave Blocks status.

## Release plans

The [1.0.1 release notes](../NEWS) cover the maintenance line. This branch
includes the 1.1.0 [command API](API.md) and [selective logging](RUNTIME.md),
CSV export and [compiled engine](CODEGEN.md). The 1.3.0 plan is TBD.

### Reproducing 1.0.1 results

Set `OB_SOLVER_COMPATIBILITY=1.0.1` before launching Octave and leave
the command profile at `native`. This restores continuous-only step
counts, the RK4 left limit at Step transitions, mixed-rate automatic
fixed steps, the historical `ode23` substitution with `ode45`, and
the earlier built-in Zero Order Hold and From Workspace
defaults. Leave the variable unset for ordinary 1.1.0 runs. Restart
Octave when changing the setting so existing systems keep one convention.

CI runs the maintenance regression suites from commit `6a000bb` against
the current implementation in a separate folder. This keeps the original
fixtures and assertions together even where both releases use the same
test filename. The development suite runs independently with its defaults.

## Developing and reviewing

Run `pwsh -File tests/Run-UI.ps1` from a signed-in Windows desktop with
Octave installed. Use `-LibraryOnly` to run just the toolbar and library
sweep or `-Benchmark` to include editor timing. The complete run exercises
real Qt callbacks, drag and wire routing, subsystem navigation, settings,
file round trips, undo and redo, execution and compiled C exports.
The library sweep checks both profiles, including selection through every
drawn block part. Dialog answers are scripted. These checks do not cover
physical mouse events, display scaling or visual clipping. The Qt editor
workflow runs the same suites on a Linux virtual display.

- [Licensing and solver provenance](LICENSING.md): GPL distribution and retained MIT notices.
- [Package layout](PACKAGE_LAYOUT.md): where code belongs and why.
- [Code style](CODE_STYLE.md): Octave formatting, generated C, UI and help conventions.
- [Public API and stability policy](API.md),
  [model file format](MODEL_FORMAT.md), [user-facing limitations](LIMITATIONS.md).
- [Release proposal review and another-machine verification][v1-proposal].
- [Review guide](REVIEW_GUIDE.md), [validation](VALIDATION.md),
  [release packaging](RELEASING.md).
- [Maintaining](MAINTAINING.md): triage, labels, review order and merging
  for contributor pull requests.
- [Roadmap](ROADMAP.md): release criteria, releases and scope.
- [Compatibility gaps](COMPATIBILITY_GAPS.md) and [advanced plan][advanced-plan].
- [C event runtime architecture](EVENT_CODEGEN_DEVELOPMENT.md): the typed
  event runtime behind `ob_codegen` and its regression guide.
- [Runtime performance][runtime-performance], [UI performance](UI_PERFORMANCE.md),
  [benchmark reproduction](../tests/benchmarks/README.md).
- Historical reviews: [optimization audit][optimization-audit],
  [PR2 audit][pr2-audit], [built-ins][builtin-review],
  [reference evidence](REFERENCE_EVIDENCE.md),
  [style review][style-review] (2026-11-10),
  [reorganization review][project-review] (2026-11-22),
  [first release record][release-plan].

Dated audits, reviews and plans are in `doc/archive/` in the repository and
are left out of release archives, so the links above point to the `v1.0.0`
tag on GitHub.

[v1-proposal]: https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/V1_PROPOSAL_REVIEW.md
[advanced-plan]: https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/ADVANCED_PLAN.md
[runtime-performance]: https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/RUNTIME_PERFORMANCE.md
[optimization-audit]: https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/OPTIMIZATION_AUDIT.md
[pr2-audit]: https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/PR2_AUDIT.md
[builtin-review]: https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/BUILTIN_REVIEW.md
[style-review]: https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/STYLE_REVIEW.md
[project-review]: https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/PROJECT_REVIEW_20261122.md
[release-plan]: https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/RELEASE_PLAN.md
