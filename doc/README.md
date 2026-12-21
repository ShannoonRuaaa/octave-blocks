# Documentation

## Using Octave Blocks

- [User guide](USER_GUIDE.md): editor, diagrams, inputs and examples.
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
- [Simulink-style command API](SIMULINK_API.md), including
  [Dataset output](SIMULINK_API.md#dataset-output).
- [Simulink cross-reference](SIMULINK_REFERENCE.md): Simulink concepts and
  their Octave Blocks status.

## Planned features

The links below point to development versions. See [NEWS](../NEWS) for changes in the 1.0.1 maintenance update.

| Version | Features and documentation |
| --- | --- |
| 1.1.0 | The [command API](https://github.com/ShannoonRuaaa/octave-blocks/blob/development/1.1.0/doc/API.md#additions-in-110) adds grouped Multiport Switch indices, optional diagnostics and automatic Rate Transition input rates. |
| 1.2.0 | [Log selected signals](https://github.com/ShannoonRuaaa/octave-blocks/blob/1.2.0/doc/RUNTIME.md) with `ob_run_logged` and [export CSV](https://github.com/ShannoonRuaaa/octave-blocks/blob/1.2.0/doc/API.md) with `ob_scope_csv`. Run supported models with generated Octave code or a [reusable compiled engine](https://github.com/ShannoonRuaaa/octave-blocks/blob/1.2.0/doc/CODEGEN.md#accelerated-simulation). Simple Function blocks can optionally translate to C. |
| 1.3.0 | TBD |

## Developing and reviewing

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
- [Road to 1.0](ROADMAP.md): release criteria, intermediate releases and scope.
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
