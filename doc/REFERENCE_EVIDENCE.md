# Reference evidence

These records describe the evidence used during development. They do not prove
full MATLAB or Simulink compatibility. Behavioral references and the implemented
subset are described in [SIMULINK_REFERENCE.md](SIMULINK_REFERENCE.md).

## REA installation inspection

Two bounded, read-only Reverse Engineer Anything scans inspected the installed
support directory at `<MATLAB_ROOT>/toolbox/simulink`. The later scan used REA
6.8.0. The raw local bundles are excluded from this repository because they
contain machine-specific filesystem metadata; this is their sanitized summary.

| Field | Recorded value |
| --- | --- |
| Operation | `inspect_desktop_application` |
| Provider | `rea-artifact-graph`, version 1 |
| Authority / confidence | Shipped artifact / observed |
| Entry limit | 1,200 in the first scan; 1,500 in the conditional scan |
| Probe-byte limit | 8,388,608 |
| Entries examined | 237 in each scan |
| Files probed / payload bytes read | 0 / 0 |
| Runtime candidates / components | 0 / 0 |
| Coverage status | `complete-within-scan` |

The retained metadata digest in both scans was
`da561178dd037cdb2b1541d2f09be0dd19f48db6df82995021e2525aa5fe042c`.
It identifies retained paths and observed metadata, not the complete contents
of every file. These scans did not establish a loaded engine, runtime execution,
simulation algorithms, or source/build correspondence. No proprietary file
payload was read by these scans. The implementation is original Octave code.

## Recorded MATLAB numeric comparisons

[matlab-numeric-reference.json](../tests/reference/matlab-numeric-reference.json) records results
from MATLAB R2026b Update 1: 26 single-output builtin mappings, 15 two-output
cases, signed-zero checks, and rounding ties. The generator is
[reference_ob_matlab_numeric.m](../tests/reference/reference_ob_matlab_numeric.m). Routine Octave
tests compare against this retained reference; they do not rerun MATLAB.

<a id="live-simulink-references-2026-11-21"></a>

## Live Simulink references

[matlab-environment.json](../tests/reference/matlab-environment.json) is written by
[reference_ob_environment.m](../tests/reference/reference_ob_environment.m). It records MATLAB
R2026b Update 1 with Simulink 26.2 installed, a successful license checkout,
`load_system` available, and a small unsaved model that simulates to within
8.1e-11 of its analytic result. An earlier hand-made record reported no
Simulink. It relied on a license test alone, and the conditional harnesses
could not run anyway: R2026b rejects their From Workspace configuration until
`OutputAfterFinalValue` is set to `'Holding final value'`.

Each JSON file below is written by its producer in MATLAB, with Simulink
except for `reference_ob_dde.m` (MATLAB `dde23` only, no model), and compared
by an Octave test that does not run MATLAB. To regenerate a file, run its
producer with `reference/` as MATLAB's current folder, so the output replaces
the file the tests read; a bare or default file name is written to the current
folder. Every Simulink producer builds
unsaved temporary models and closes them without saving. On the evening of
2026-11-21 (local time; 2026-11-22 UTC) the 13 producers other than
`reference_ob_simulink_benchmarks.m` (the other eleven below, plus
`reference_ob_environment.m` and `reference_ob_matlab_numeric.m`) were rerun
in one MATLAB R2026b Update 1 session (26.2.0.3433840). Every
regenerated file was identical to the checked-in one except wall-clock timing
fields. `simulink-benchmark-reference.json` is kept from its own producer run,
because its timings need a quiet machine.

| Producer | Reference | Octave check |
| --- | --- | --- |
| [reference_ob_conditional.m](../tests/reference/reference_ob_conditional.m) | [simulink-conditional-reference.json](../tests/reference/simulink-conditional-reference.json) | `test_ob_simulink_conditional` |
| [reference_ob_combined.m](../tests/reference/reference_ob_combined.m) | [simulink-combined-reference.json](../tests/reference/simulink-combined-reference.json) | `test_ob_simulink_conditional` |
| [reference_ob_nested_reset.m](../tests/reference/reference_ob_nested_reset.m) | [simulink-nested-reset-reference.json](../tests/reference/simulink-nested-reset-reference.json) | `test_ob_simulink_conditional` |
| [reference_ob_conditional_probes.m](../tests/reference/reference_ob_conditional_probes.m) | [simulink-conditional-probes-reference.json](../tests/reference/simulink-conditional-probes-reference.json) (182 records, plus the Trigger block's InitialTriggerSignalState values) | `test_ob_simulink_conditional` |
| [reference_ob_conditional_outputs.m](../tests/reference/reference_ob_conditional_outputs.m) | [simulink-conditional-outputs-reference.json](../tests/reference/simulink-conditional-outputs-reference.json) (7 traces, 27 parameter probes) | `test_ob_simulink_extended`, `test_ob_simulink_api_reference` |
| [reference_ob_simulink_continuous.m](../tests/reference/reference_ob_simulink_continuous.m) | [simulink-continuous-reference.json](../tests/reference/simulink-continuous-reference.json) (50 cases, ode45/ode15s) | `test_ob_simulink_extended` |
| [reference_ob_simulink_multioutput.m](../tests/reference/reference_ob_simulink_multioutput.m) | [simulink-multioutput-reference.json](../tests/reference/simulink-multioutput-reference.json) (11 cases) | `test_ob_simulink_extended` |
| [reference_ob_simulink_inner_clocks.m](../tests/reference/reference_ob_simulink_inner_clocks.m) | [simulink-inner-clocks-reference.json](../tests/reference/simulink-inner-clocks-reference.json) (20 cases) | `test_ob_simulink_extended` |
| [reference_ob_simulink_delay_integrator.m](../tests/reference/reference_ob_simulink_delay_integrator.m) | [simulink-delay-integrator-reference.json](../tests/reference/simulink-delay-integrator-reference.json) (51 traces, plus dde23) | `test_ob_simulink_delay_integrator` |
| [reference_ob_simulink_api.m](../tests/reference/reference_ob_simulink_api.m) | [simulink-api-reference.json](../tests/reference/simulink-api-reference.json) | `test_ob_simulink_api_reference` |
| [reference_ob_dde.m](../tests/reference/reference_ob_dde.m) | [matlab-dde-reference.json](../tests/reference/matlab-dde-reference.json) (MATLAB `dde23`) | `test_ob_delay_matlab` |
| [reference_ob_simulink_benchmarks.m](../tests/reference/reference_ob_simulink_benchmarks.m) | [simulink-benchmark-reference.json](../tests/reference/simulink-benchmark-reference.json) (the nine shared benchmark cases: outputs and timings) | `test_ob_simulink_benchmarks` |
| [reference_ob_simulink_edge_cases.m](../tests/reference/reference_ob_simulink_edge_cases.m) | [simulink-edge-cases-reference.json](../tests/reference/simulink-edge-cases-reference.json) (175 edge cases and five library blocks; recorded on Linux by the live CI, see [below](#edge-case-producer)) | `test_ob_simulink_edge_cases` |

The inner-clock producer was rerun on 2026-12-14 with ten more cases
covering arithmetic downstream of unprotected transfers. The original
ten recordings were unchanged apart from timings. For the current
results, see [Validation](VALIDATION.md).

The following results describe the 2026-11-22 gate.

- **Conditional files:** `test_ob_simulink_conditional` matches all 304 cases
  with no documented differences: discrete traces exactly, ode45 within
  1.25e-13. That includes the trigger-only `compatibility` records, now run
  as `initial_control = 'compatibility'`, edge flags kept across ancestor
  resets, and 24 continuous triggers located by ode45.
- **Extended references:** `test_ob_simulink_extended` compares 78 cases; 75
  agree and 3 are documented differences. The 50 continuous cases (continuous
  Enable and trigger controls, and Switch, Saturation and Dead Zone crossings
  feeding Integrators, under ode45 and ode15s) agree within 1.3e-7 (the
  primitive crossings within 2e-8), and the crossing times Simulink locates
  match `result.events`. The 7 Outport-timing traces agree exactly, and
  the 11 multiple-output cases within the 1e-12 tolerance (8 exactly; the
  largest error, 1.8e-15, is in `virtual_three_ode4`), including per-port
  OutputWhenDisabled, scalar InitialOutput expansion and the Outport buffer
  shared by faster readers. Of the 10 inner-clock cases, 7 agree; the 3
  differences are Rate Transition transfer modes ([MULTIRATE.md](MULTIRATE.md)):
  deterministic slow-to-fast transfer, and data integrity off under ode4 and
  ode45.
- **Delay and integrator:** 22 cases agree, and 29 documented differences are
  asserted on both sides ([ADVANCED_EXTENSIONS.md](ADVANCED_EXTENSIONS.md#comparison-with-simulink)).
- **Command API:** 199 checks, covering library paths, BlockType/MaskType,
  Ports, parameter names and defaults (including the `built-in/<BlockType>`
  defaults), Outport and Enable parameter probes, error, solver-name and
  sim-output probes, and scenario outputs; since 0.3.0 also the new library
  blocks' defaults and ode4 traces, the `Dataset` layout, access
  functions and messages, and (scenario `followup`) the sample-based pulse
  rate seen by an inherited Unit Delay, sample-based `PulseWidth` limits, a
  Mux fed a row vector and the stored spelling of enumerated values.
- **0.3.0 builders and analysis:** `reference_ob_nonlinear_builders.m` (44
  cases), `reference_ob_routing_builders.m` (71 cases and 15 library
  blocks) and `reference_ob_analysis.m` (linmod/trim results, step and sine
  traces; Control System Toolbox and Simulink Control Design were not
  installed, so MATLAB bode/margin/stepinfo/linearize/findop are absent).
- **Benchmarks:** `test_ob_simulink_benchmarks` finds 4 of the 9 cases in
  agreement and 5 documented differences, in interpreted and in accelerated
  runs: Simulink's linear Transport Delay history interpolation (two
  delay-equation cases), the same difference amplified by chaos in
  Mackey-Glass after t = 17 (two cases), and Simulink ode4's on-grid Step
  rule in `linear10_rk4`. In the delay-equation and Step cases Octave Blocks
  is closer to the exact solution. Simulink's warm `sim()` takes 0.10–0.14 s on these cases (Fast
  Restart 0.026–0.046 s). The interpreter is roughly 25–165 times slower than
  warm `sim()` (32–165 in the final gate, 25–142 in
  [RUNTIME_PERFORMANCE.md](https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/RUNTIME_PERFORMANCE.md) run D); warm accelerated calls take 0.14–0.30 times its time, except
  Mackey-Glass, whose `.m` Function is called back into Octave (about 2.2
  times).

Only the recorded scenarios are covered; see
[COMPATIBILITY_GAPS.md](COMPATIBILITY_GAPS.md) for the remaining evidence gaps.

## Live Simulink CI

The workflow
[simulink-accuracy.yml](../.github/workflows/simulink-accuracy.yml)
("Simulink accuracy") reruns the producers above in live MATLAB and Simulink
and checks Octave Blocks against both the fresh and the recorded files. It
runs on pull requests to `main` and pushes to `main` that touch `inst/`,
`tests/`, `tools/`, `ob_setup.m` or the workflow itself, weekly (Monday
04:23 UTC), and by hand (Actions tab, inputs `release`, default `R2026bU1`,
and `producers`, default all). It is not a required check; see
[VALIDATION.md](VALIDATION.md#live-simulink-accuracy-check).

| Job | What it does |
| --- | --- |
| `simulink-producers` | Installs MATLAB R2026b Update 1 with Simulink only (`matlab-actions/setup-matlab`, `ubuntu-24.04`) and runs [run_reference_producers.m](../tests/reference/run_reference_producers.m) through `matlab-actions/run-command`, which licenses MATLAB for a public repository. Every producer writes its file into `live/`, from a scratch working folder that holds `slprj/` and compiled code. `live/run-manifest.json` records the MATLAB and Simulink versions, the computer, the selected C compiler, whether a Simulink license is checked out, the commit, the selected files and, per producer, the file, success, wall time and error message. It is rewritten after every producer, with `complete` true only at the end. The job fails when a producer throws, and its summary names the producers that threw and lists the MATLAB Function cases of the multi-output file (they compile C, which the CI license may not allow). When the manifest is absent (MATLAB could not be installed or licensed) the summary says so with an error annotation and `reference-drift` and `octave-fresh` are skipped. The folder is uploaded as the artifact `simulink-live-references`. |
| `reference-drift` | Compares `live/` with `tests/reference/` using [ob_reference_drift.m](../tests/ob_reference_drift.m) and writes `drift.md` to the job summary (artifact `reference-drift`). It also runs after a producer threw; that producer's file is then `FAILED`. |
| `octave-recorded` | Runs [run-reference-accuracy.sh](../tests/run-reference-accuracy.sh) against the recorded references. It needs no MATLAB, so it runs even when MathWorks' service is down. |
| `octave-fresh` | Runs the same stages against the fresh references: an overlay of `live/*.json` on a copy of `tests/reference/*.json`, selected through `OB_REFERENCE_DIR`; `overlay.txt` names the files that are fresh and the ones that fell back to the recorded copy (a producer that threw leaves its file recorded). |
| `accuracy-report` | Runs after the other jobs, even when they failed or were skipped. It combines the per-case accuracy logs of `octave-recorded` and `octave-fresh`, `drift.json` and both stage summaries into `accuracy.md` (written to the job summary) and `accuracy.json`, using [ob_accuracy_report.m](../tests/ob_accuracy_report.m). The artifact is `simulink-accuracy-report`. The job does not fail on what it reports. |

The Octave jobs run the stages that read reference JSON: `systems`, `api`,
`builders`, `reference-conditional`, `reference-extended`,
`reference-benchmarks`, `reference-edge`, `events`, `c-combined`,
`c-codegen` and `c-event`. A stage that leaves no result line (the runner
stopped) fails the run.
They use [run-tests-linux.sh](../tests/run-tests-linux.sh) in the Octave
container of the release preparation checks, with `OB_REQUIRE_IDA=1`.
`environment.txt` records `OB_REFERENCE_DIR`. A suite that passes against the
recorded file and fails against the fresh one means Simulink's answer
changed (new release, other platform) or a producer is not reproducible.
The drift table separates the two only partly: a file that drifted changed;
a file within tolerance lists every changed value and the largest, which is
how a change smaller than the drift tolerance and larger than the suite's
tolerance shows. The suite's own log (the accuracy report) names the case.

Drift statuses, per recorded file:

| Status | Meaning | Fails the job |
| --- | --- | --- |
| identical | Every compared value is equal (NaN equal to NaN). | no |
| within-tolerance | Numeric values differ, all within the tolerance below. The changed paths (up to 25) and the largest change are listed. | no |
| DRIFT | A key set, array size, class, logical value, `ok` flag or string differs, or a number differs by more than its tolerance. The first 25 differing paths are listed with both values, for example `cases.delay_s1_ode4.y(12)`. | yes |
| MISSING | Selected (or recorded without a manifest) and absent, for example when the run stopped before its producer. | yes |
| FAILED | Its producer threw (`ok` false in `run-manifest.json`); listed also for a file not recorded yet. | yes |
| UNREADABLE | The recorded or the fresh file is not valid JSON; the other files are still compared. | yes |
| not-run | Absent, and `run-manifest.json` shows its producer was not selected. | no |
| extra | Only in the fresh folder. | no |
| environment-only | `matlab-environment.json`: its values are reported for both sides. | no |

Mode `auto` compares exactly when both folders were recorded by the same
MATLAB version on the same computer type, and with tolerances otherwise.
The recorded files come from Windows (`PCWIN64`), so the Linux CI run is
tolerant. Volatile fields are never compared, but their presence is: keys
named `seconds` or ending in `seconds` (including the benchmark file's
`fast_restart_*seconds`; `fast_restart_max_difference` is compared), and `computer`, `cores`, `c_compiler`, `matlab_version` and
`simulink_version` (string or struct). Differences in the analysis file's
`toolboxes` and the benchmark file's `runs` are reported without failing.
Strings are compared after replacing temporary model names derived from
`tempname` (`tp` followed by hexadecimal digits); the recorded files hold
none.

| Numeric leaves (tolerant mode) | rtol | atol |
| --- | --- | --- |
| Default | 1e-12 | 1e-12 |
| Subtree of a case whose `solver`/`Solver`/`simulink_solver`/`solver_used` (or `extra.solver_used`, the solver a run with default settings reports) is variable-step (not `ode1`...`ode8`, `ode14x`, `ode1be`, `FixedStepDiscrete`, `FixedStepAuto`, `VariableStepDiscrete` or `fixed`) | 1e-6 | 1e-6 |
| `matlab-dde-reference.json` (`dde23` at RelTol 1e-6) | 1e-6 | 1e-6 |
| `simulink-analysis-reference.json`, paths `trim.*` (an optimizer result) | 1e-6 | 1e-6 |
| `simulink-analysis-reference.json`, paths `linmod.*_v5` (perturbation linearization) | 1e-9 | 1e-9 |
| `matlab-numeric-reference.json` | 4*eps | 0 |

A value passes when |fresh - recorded| <= atol + rtol*|recorded|; where two
rows apply, the larger tolerance does. The variable-step tolerance is looser
than many suite tolerances (`test_ob_simulink_delay_integrator` asserts
2e-7 and 5e-8 on its ode45 cases), so a smaller change can still fail a
suite: the suite's stage and the within-tolerance list show it. Timings are never gated. The tables are declared at the top of `ob_reference_drift.m`
and are widened only with a comment naming the evidence.

Both Octave jobs set `OB_ACCURACY_LOG`, so each reference suite logs every
compared case through [ob_test_accuracy.m](../tests/ob_test_accuracy.m):
the measured error and the asserted tolerance for an agreement, the measured
gap for a documented difference, and error parity, pending and unasserted
numbers by kind. The logs are uploaded in the `accuracy/` folder of the
`octave-recorded` and `octave-fresh` artifacts. The report shows, per suite,
the number of cases of each kind, the largest error and the largest
error/tolerance ratio with its case, and the stage results of both runs. It
then lists the drift table and every documented disagreement. A case is
flagged "accuracy moved" when its error/tolerance ratio against the fresh
files is more than 10 times its ratio against the recorded ones (and at
least 1 % of its tolerance), when a documented difference grows or shrinks
more than 10 times or disappears, when it is logged in only one of the two
runs, or when its kind changes. A case that was pending without a
measurement in the recorded run (no recorded reference) and is compared in
the fresh one is counted as first compared, not moved. A suite that logs
under half of its recorded cases in the fresh run is flagged once as
"aborted?" (it probably stopped at a failed assertion) instead of once per
case. A stage that passes against the recorded files and fails against the
fresh ones is also flagged. Stage results are labelled with the stage, which
can run several suites. How to read the
report: [VALIDATION.md](VALIDATION.md#reading-the-accuracy-report).

The artifacts are evidence. They are never committed automatically; a
reference file changes only through its producer run in licensed MATLAB, as
[CONTRIBUTING.md](../CONTRIBUTING.md#work-without-matlab) describes. To
rerun the same steps locally, see
[CONTRIBUTING.md](../CONTRIBUTING.md#rerun-the-live-simulink-comparison).

On 2026-12-16 the driver was started on the maintainer's desktop (MATLAB
R2026b Update 1, Windows). MATLAB stopped before running any code, at the
MathWorks sign-in window, so no producer times were measured that day. The
drift tool was checked there and in `test_ob_reference_tools` on perturbed
copies of the recorded files. The first live run is therefore the workflow's
first pull request run.

### Edge-case producer

[reference_ob_simulink_edge_cases.m](../tests/reference/reference_ob_simulink_edge_cases.m)
is the eighteenth producer of the driver. It writes
`simulink-edge-cases-reference.json` from the models of
[ob_edge_case_models.m](../tests/reference/ob_edge_case_models.m), a
builder written in syntax that both MATLAB and Octave accept. The same
`add_block`/`add_line`/`set_param` code builds each model in Simulink and,
through the Simulink-style API, in Octave Blocks, so no model is transcribed
by hand. Each model has a fixed name (`obedge_<id>`), so error messages are
stable. The producer records, per case, whether Simulink ran or rejected it
(message, identifier and causes), its warnings, `t`, the outputs (one column
per element, with the positions of NaN and Inf and the sign of zeros, which
JSON loses), the output classes, and for `linmod` the A/B/C/D matrices. It
also records the dialog parameter values of five library blocks: Discrete
and Commonly Used Delay, Memory, From Workspace and Discrete FIR Filter.

| Group | Cases | Covers |
| --- | --- | --- |
| A | 60 | Saturation limits (equal, at the sample, non-finite, inverted, vector), Dead Zone edges, the Switch criteria grid (u2 in {-1, -0, 0, eps, 1}, Threshold 0 or 1, three criteria), vector inputs to Saturation, Dead Zone and Switch (the element-wise path), NaN and Inf produced by 0/0, 1/0 and log(0) feeding Saturation, Dead Zone and Switch, zero crossings at a sample instant (scalar and vector) |
| B | 13 | Step at the start, at the stop and outside the run; stop times off the step grid; step larger than the run; StartTime = StopTime; `sim(model, 2)`; FixedStep `auto` for discrete models; StartTime 1e6; output times beyond the stop time |
| C | 7 | Transport Delay of 0, -1, longer than the run, equal to h and 3h, between samples (a quadratic input), matrix InitialOutput |
| D | 12 | Matrix initial conditions (Integrator under ode4 and ode45, Unit Delay), Integrator limits equal or infinite, sample-time offsets (Unit Delay, Discrete-Time Integrator), Delay length 3 and 0, Memory |
| E | 18 | Stiff State-Space under ode15s and ode45, Van der Pol (mu = 100) under ode15s and ode45, every substituted solver and FixedStepAuto on 1/(s+1), RelTol 1e-15 and 1e-2, MaxStep 1e-6, default solver settings |
| F | 15 | Root external input under ode4 and ode45, a single sample, extrapolation, repeated timestamps, a [2 2] structure, data without time, a timeseries; From Workspace interpolation, hold, zero, sampled with offset, cyclic, into an Integrator |
| G | 4 | Unit Delays at 0.2 and 0.3 (separate and summed), offsets, a root Zero-Order Hold with offset |
| H | 8 | Multiport Switch with a NaN control, a control just below an integer and -0; MinMax with NaN and with signed zeros |
| I | 18 | sqrt, log, exp, reciprocal, asin, division and atan2 outside or at the edge of their domains; rounding ties with Fcn `round(u)` and the Rounding Function block |
| J | 4 | int8 and uint8 overflow, a boolean Constant, single precision |
| K | 5 | Algebraic loops: scalar, singular, through an inactive and an active Saturation, a 2x2 Gain |
| L | 8 | Resettable Subsystem reset at the start time, Function-Call Subsystem, Enable and Trigger on a 1e-9 zero plateau, a vector enable |
| M | 3 | `linmod` through a Transport Delay, a Unit Delay and a Switch at its threshold |

Each case carries a hint of the outcome expected before recording: `N(tol)`
agreement, `D` documented difference or `E` both reject. Four cases run in
Simulink only: three are slow in Octave Blocks (`stiff_ss_ode45` took 59 s;
`vdp_ode45` and `tol_maxstep_tiny` need many more steps) and Octave cannot
express the fourth (`ext_timeseries`). The first 164 of the other 171 ran
in Octave Blocks 1.2.0 under Octave 11.3.0 on Windows in 243 s, 27 s of
it in `stiff_ss_ode15s` and `vdp_ode15s`. A case run with default solver
settings records the solver Simulink chose (`solver`), so the drift check
applies the variable-step tolerance to it.

**Status: recorded.** The committed
[simulink-edge-cases-reference.json](../tests/reference/simulink-edge-cases-reference.json)
is the `simulink-live-references` artifact of the workflow's first live run,
copied unchanged: GitHub Actions run 49829098467 on 2026-12-16, commit
9760bd82732404475add2d44bf04f4f005398609 (GitHub's merge of this branch's commit
01f431e into `main`),
MATLAB 26.2.0.3433840 (R2026b) Update 1 with Simulink 26.2 on `GLNXA64`
(`ubuntu-24.04`, C compiler gcc), from `run_reference_producers.m` with all
18 producers selected (`run-manifest.json`: `complete` true, every producer
ok). In the same run the 16 other recorded Simulink and MATLAB files were
reproduced identically (drift `identical`; `matlab-environment.json` is
environment-only), so the Linux runner's Simulink output is used as
reference evidence like the Windows recordings. Desktop MATLAB could not
record it: on 2026-12-16 it stopped at the MathWorks sign-in window again,
before running any code. Because this file was recorded on `GLNXA64` by the
same MATLAB release as the CI, the drift check compares it exactly with each
fresh Linux run (mode `auto`).

The suite
[test_ob_simulink_edge_cases.m](../tests/test_ob_simulink_edge_cases.m)
(stage `reference-edge`) holds one expectation per case. It always checks
Octave Blocks against analytic or pinned values and compares each case with
the Simulink file strictly: a disagreement fails the suite
([VALIDATION.md](VALIDATION.md#live-simulink-accuracy-check)).

## Verification artifacts

Historical artifact names in the roadmap and performance report use
`<TEMP>/...` to denote the originating machine's temporary directory. They
are provenance references, not files shipped with this repository. Test scripts
print fresh artifact directories when run; see [VALIDATION.md](VALIDATION.md).
