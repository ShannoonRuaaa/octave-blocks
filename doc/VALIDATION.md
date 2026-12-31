# Validation report

## 1.1.0 release gate

The 1.1.0 gate runs on the release commit from fresh clones, as
[RELEASING.md](RELEASING.md) describes, and is recorded in
`tests/validation/v1.1.0/` of the commit tagged `v1.1.0`, with its stage
counts and per-stage results. The dated entries below are development
checks made before that gate.

## Live Simulink accuracy check

The "Simulink accuracy" workflow
([simulink-accuracy.yml](../.github/workflows/simulink-accuracy.yml);
details in [REFERENCE_EVIDENCE.md](REFERENCE_EVIDENCE.md#live-simulink-ci))
installs MATLAB R2026b Update 1 with Simulink on a GitHub-hosted Linux
runner and reruns every reference producer. It then checks three things:

- `reference-drift`: whether the fresh files still match the recorded ones
  (exact on the same OS and release; otherwise within the drift tolerances
  in REFERENCE_EVIDENCE.md).
- `octave-fresh`: whether Octave Blocks passes every reference stage against
  the fresh files, through the opt-in `OB_REFERENCE_DIR` override.
- `octave-recorded`: whether it passes the same stages against the recorded
  files, which needs no MATLAB.

The `accuracy-report` job then puts the per-case results of both Octave
runs, the drift and the stage results into one report (see
[Reading the accuracy report](#reading-the-accuracy-report)).

Package behaviour does not change. A difference the check finds is recorded
as a documented difference; it is not fixed silently. The suites apply this
tolerance policy, and new cases follow it:

| Case type | Tolerance |
| --- | --- |
| Algebraic, discrete or routing | Exact, with NaN-equality and signbit |
| ode4 with identical stepping | 1e-12 absolute |
| Step or reset inside an RK4 step | Documented difference, asserted where the traces differ |
| ode45/ode15s at RelTol 1e-8..1e-10 | <= 2e-7, or max(10*RelTol*abs(y), 10*AbsTol) |
| Located crossing times | 1e-9 |
| Stiff ode15s (NDF vs IDA BDF) | 1e-6 relative |
| Chaotic cases | Only before divergence (the suites' pending tables) |
| Default-settings cases | 1e-3 relative |
| Timings | Never gated |

The MATLAB Function cases of `simulink-multioutput-reference.json` compile
C. Whether the license that `matlab-actions/run-command` gives a public
repository allows that has not been observed yet. The producer job lists
those cases with their `ok` flag and error. If they fail there, the drift
reports their flipped `ok` flags as DRIFT; that is a limit of the CI
license, not a change in Simulink, until a run shows otherwise. No drift
tolerance or allowance covers it without such a run.

**Not a required check yet.** It depends on MathWorks' hosted installer and
licensing service and a download of several gigabytes, so an outage outside
the project would block merges. The tolerances between the Windows-recorded
files and the Linux runner are unproven until several runs have passed. Its
`paths` filters would leave a required check waiting as "expected" on pull
requests that skip it. Fork pull requests need maintainer approval before
they run. Revisit after 4 consecutive green weekly runs plus green pull
request runs. Then make only `octave-fresh` required, after removing the
`paths` filters or adding a job that reports success when the check is
skipped.

### Reading the accuracy report

`accuracy.md` is written to the summary of the `accuracy-report` job, and
together with `accuracy.json` it is uploaded as the artifact
`simulink-accuracy-report`. It is made by
[ob_accuracy_report.m](../tests/ob_accuracy_report.m) from the per-case logs
that the reference suites write when `OB_ACCURACY_LOG` is set
([ob_test_accuracy.m](../tests/ob_test_accuracy.m)). The report never fails
the workflow; the stages and `reference-drift` do.

- **One row per suite.** The row shows the reference files the suite reads
  and the number of logged cases of each kind. It also shows the largest
  error over the asserted cases and the largest error/tolerance ratio with
  its case id, and the stage result of each run. A cell shows one value
  when both runs agree, otherwise recorded / fresh. The error is the
  measure the suite asserts. Most suites assert the largest absolute
  difference. `test_ob_nonlinear_builders` and `test_ob_matlab_numeric`
  assert a difference scaled by max(1, |value|).
  `test_ob_simulink_delay_integrator` logs a case as `match` with the
  tolerance its own assertion uses (2e-7, 5e-8, 1e-9 or 1e-12) and every
  other case as `documented`. The stage result is the stage's, labelled
  with its name; a stage runs several suites.
- **Kinds.**
  - `match`: an asserted agreement. A ratio above 1 is a failing case,
    which is also listed under "Over tolerance".
  - `documented`: a documented difference, asserted on both sides; the
    report lists its measured gap (the largest difference, or `-` when the
    two sides do not run the same thing) and the documentation it cites.
    `documented` is not a failure. It turns into one only when the
    suite's own assertion of the difference fails, for example when the
    two products start to agree and the entry must be removed.
  - `error-parity`: both products reject the case.
  - `pending`: an allow-listed difference that is not asserted.
  - `info`: a number that is reported and not asserted.
- **Accuracy moved.** This flags a case whose error/tolerance ratio
  against the fresh references is more than 10 times its ratio against
  the recorded ones, and at least 1 % of its tolerance, and a documented
  difference whose gap grows or shrinks more than 10 times or becomes 0.
  It also flags a case logged in only one of the runs, a case whose kind
  changed, and a stage that passes against the recorded files but fails
  against the fresh ones. A suite that logged fewer than half of its
  recorded cases in the fresh run is flagged once, "aborted?", instead of
  once per missing case: it probably stopped at a failed assertion, which
  its stage log shows. Cases that the recorded run logged as pending
  without a measurement (their reference was not recorded) and the fresh
  run compared are counted as "first compared" in the suite row. A moved case can still pass, but it shows that Simulink's
  answer has changed: a new release or another platform, or a producer
  that is not reproducible. Read it with the drift table, which names
  the changed reference values.
- **Not available.** An input that is missing, for example when MATLAB
  could not be installed and the fresh run and the drift did not happen,
  is reported as not available, and the rest of the report is still
  written.

Local checks of the plumbing on 2026-12-16 (Octave 11.3.0):

- `test_ob_reference_tools`, `test_ob_docs` and `test_ob_error_identifiers`
  pass on Windows.
- With `OB_REFERENCE_DIR` pointing at a copy of `tests/reference`,
  `test_ob_delay_matlab`, `test_ob_matlab_numeric` and
  `test_ob_simulink_api_reference` (199 checks) pass. After one dde23
  value in the copy is changed by 1, `test_ob_delay_matlab` fails. With
  the variable unset it passes again. On a second Windows machine, every
  consuming suite passed with the variable pointing at a copy:
  `test_ob_delay_matlab`, `test_ob_matlab_numeric`, `test_ob_analysis`,
  `test_ob_simulink_api_reference`, `test_ob_simulink_delay_integrator`,
  `test_ob_nonlinear_builders`, `test_ob_routing_builders`,
  `test_ob_simulink_conditional`, `test_ob_simulink_extended` and
  `test_ob_simulink_benchmarks`.
- In WSL (Ubuntu 26.04, Octave 11.3.0 with SUNDIALS),
  `run-reference-accuracy.sh` passed all 10 stages against the recorded
  references and again against a full overlay copy. `environment.txt`
  showed `OB_REFERENCE_DIR`. The slowest stage, `c-combined`, took about
  3.5 minutes, and each run took about 3.5 minutes on 16 cores. With a
  REFDIR holding only a copy of `matlab-dde-reference.json` with one value
  changed by 1, `overlay.txt` listed 1 fresh file and 16 recorded
  fallbacks. Only `systems` failed, at the `test_ob_delay_matlab`
  assertion, and the script exited 1.
- `ob_reference_drift` on the full recorded set took about 3 s. It found
  an identical copy identical in exact mode. On a perturbed copy marked as
  Linux it chose tolerant mode and reported:
  - a timing change as identical;
  - a 1e-9 relative change in a variable-step case as within tolerance;
  - a changed fixed-step value and a flipped `ok` flag as DRIFT;
  - a deleted file as MISSING.
- The live MATLAB run on the maintainer's desktop stopped at the MathWorks
  sign-in window before running any producer, so the first live comparison
  is the workflow's first pull request run.

Local checks of the accuracy log and report on 2026-12-16 (Octave 11.3.0):

- With `OB_ACCURACY_LOG` unset, `test_ob_matlab_numeric`,
  `test_ob_delay_matlab` and `test_ob_nonlinear_builders` printed the same
  output before and after the logging calls were added, and wrote no files.
  `test_ob_reference_tools` checks the log format and the report on
  synthetic logs.
- In WSL (Ubuntu 26.04), `run-reference-accuracy.sh` passed all 10 stages
  against the recorded references and against an overlay copy, about
  3.3 minutes each. Each run logged 1155 cases. `ob_accuracy_report` on the
  two runs and on an exact `drift.json` of the copy (16 identical files)
  gave identical recorded and fresh columns and nothing moved:

  | Suite | Cases | Match | Documented | Error parity | Largest err/tol |
  | --- | --- | --- | --- | --- | --- |
  | `test_ob_simulink_conditional` | 304 | 304 | 0 | 0 | 1.3e-4 |
  | `test_ob_continuous_controls` | 48 | 48 | 0 | 0 | 1.3e-4 |
  | `test_ob_simulink_extended` | 88 | 88 | 0 | 0 | 0.12 |
  | `test_ob_simulink_delay_integrator` | 51 | 22 | 29 | 0 | 0.40 |
  | `test_ob_simulink_api_reference` | 439 | 402 | 9 | 28 | 0.86 |
  | `test_ob_nonlinear_builders` | 55 | 55 | 0 | 0 | 0.0082 |
  | `test_ob_routing_builders` | 90 | 80 | 5 | 5 | 0.0036 |
  | `test_ob_analysis` | 27 | 25 | 2 | 0 | 0.11 |
  | `test_ob_simulink_benchmarks` | 9 | 4 | 5 | 0 | 0.015 |
  | `test_ob_delay_matlab` | 3 | 3 | 0 | 0 | 0.42 |
  | `test_ob_matlab_numeric` | 41 | 41 | 0 | 0 | 0.0022 |

  The documented counts are the suites' own: the 29 documented
  differences of the delay and integrator suite and the 5 diagnosed
  benchmark entries. The largest ratio, 0.86, is the PID trace of the
  command API suite, which is compared at 2e-3 over the whole trace. No
  case showed an accuracy problem that the suites do not already document.
- No paired Windows logs were retained for a cross-platform error comparison.

Edge-case suite. `test_ob_simulink_edge_cases` (stage `reference-edge`)
holds one expectation per case of `ob_edge_case_models` and always checks
Octave Blocks against it: analytic values (exact, with NaN, Inf and the
sign of zero, unless a tolerance is given), pinned Octave Blocks values
where no closed form exists (complex outputs, saturated integers, the
default-settings grid), output classes, warnings and their identifiers,
and the rejections with their messages. These rows are logged under
`test_ob_simulink_edge_cases:analytic`. It then compares each case with
`simulink-edge-cases-reference.json` by its class: `N` (agree within a
tolerance), `E` (both reject), `D` (a documented difference: the doc
entry, a file under `doc/` and a phrase in it, must exist, and Simulink's
recorded outcome must equal its pin, a value within a tolerance, a
rejection or linmod matrices; the measured gap is logged as
`documented`), `default` (default solver settings, compared on
Simulink's time grid at 1e-3 relative) or, for the Simulink-only cases,
`exact` and `vdp45`. The file is recorded in `tests/reference`, so the
comparison is strict: a disagreement, a changed pin or an unclassified
(`pending`) case fails. The fresh overlay is also strict. An explicit false second argument permits exploratory comparisons. The library defaults of five blocks must agree on
the BlockType and every dialog value both products report. A table entry
without an expectation, or a reference whose case list differs from the
table, fails the suite.

On 2026-12-16, in WSL (Octave 11.3.0), the suite passed without a Simulink
file in 30 s (175 cases: 135 ran, 36 rejected as expected, 4 Simulink
only). Against a synthetic reference written by Octave Blocks itself (not
Simulink: it exercises the comparison code only) it passed provisional and
strict; with three values of that file changed (a Switch output, the sign
of a zero and a rejection turned into a run) strict mode failed on exactly
those cases and provisional mode listed them. Injected faults in the
Switch criterion and in the Saturation and Dead Zone limits (1e-9) failed
the suite, both in the scalar path and in the vector path
(`ob_control_output`) alone; linear instead of cubic Hermite history
interpolation in the Transport Delay failed `td_quadratic_offgrid`.

Edge cases against Simulink, 2026-12-16. The workflow's first live run
(GitHub run 49829098467, MATLAB R2026b Update 1 on `GLNXA64`) recorded
`simulink-edge-cases-reference.json`
([REFERENCE_EVIDENCE.md](REFERENCE_EVIDENCE.md#edge-case-producer)). Its
provisional comparison found 98 agreements, 4 error parities, 61 pending
cases and 12 disagreements. The revised suite checks 171 Octave outcomes and 4 Simulink-only references. Four of the 171 compare different rounding blocks. It checks the original
Simulink Fcn syntax rejection separately from the four numeric rounding
results. Matrix input uses explicit dimensions in Simulink. The command
API supports a single initial sample, zero output until an inherited
offset clock first fires, the ode4 endpoint value of a Step, and positive
zero for Sqrt of negative zero and atan2 at the origin.

The Commonly Used Blocks Delay defaults to one step. The Discrete library
Delay retains its two-step default. Math Function rejects the unsupported
square operator to avoid invoking the signal package square wave.
See [LIMITATIONS.md](LIMITATIONS.md#other-gaps-and-workarounds) and
[SIMULINK_API.md](SIMULINK_API.md#differences-from-simulink) for cases that
still differ. Several model validation and runtime errors still lack
identifiers. The edge suite checks their messages.

## Precompiled engine, Stage 2 — 2026-12-16

Increment E completes Stage 2. Machines: the Windows laptop and desktop,
and Linux (WSL on the desktop); GNU Octave 11.3.0, GCC 15.2.0, on
`perf/sl-16` (development, not a gate). With `translate_functions = true`
the engine now computes translated user Functions. The builder parses the
exact C expression that `ob_codegen` compiles into postfix code for a
stack machine (program `vm`, opcode 18), with `ob_codegen`'s translation
helpers copied verbatim; a NaN or Inf value calls Octave as the per-model
block does. Interim R11 for every translated Function is gone: R11 now
means "outside the expression grammar". The translated-power rule (R12)
refuses a power whose exponent may be -1, 0, 1 or 2, or whose base may be
1, at compile time, because GCC expands those. In the `translated_power_pm1`
probe, `pow (x, -1)` differed from the engine in 6 of 14007 values. Exact
constant powers become fold rows (`folds`). The engine checks them
against its C library before it runs; a mismatch gives status 11, which is
reported as R13.

Desktop results (`OB_ENGINE_FUZZ_COUNT=300`, `OB_ENGINE_TIMING_GATE=1`):

- `test_ob_engine` and `test_ob_engine ("mkoctfile")` passed: 1005 cases
  (600 random). 872 were bit-identical to `accelerate = true`, 110 were
  refused with their recorded reason, and 32 failed alike in both modes.
- The bit-identical cases include all eight Stage 2 benchmarks: dde and
  mackey, rk4 and ode45, with and without `translate_functions`.
- The mackey term `0.2 * z ./ (1 + z.^10)` has the fold row `[1 0.5 10
  0.0009765625]`.
- Opcodes 1 to 18, VM ops 1 to 13 and VM C calls 1 to 18 were covered.
- Doctored translations were refused (R11) with their exact text. These
  include an unknown function, a literal that does not round-trip and a
  257-deep chain.
- A mutated fold row stopped the engine before it ran (status 11, the row
  and the library's value) and read as R13.
- Translated Functions that fall back to Octave were called as often in
  both modes (profiler counts).
- The validator rejected 36 targeted translated-Function corruptions with
  their own messages, and accepted code that uses all 256 stack slots.
- The drift gate now also covers the translated `ob_eval` block and the
  translation helpers (51 sections).

The laptop ran with the default 25 random models (455 cases) and gave
the same verdicts.

Timings, desktop, `test_ob_engine` direct run:

- First engine call of each target in `check_cache`'s second Octave
  process, after that process's oscillator calls: dde_rk4 0.0318 s,
  dde_ode45 0.0219 s, mackey_rk4_translate 0.0432 s and
  mackey_ode45_translate 0.0303 s.
- These are within twice Simulink R2026b Update 3's Normal-mode `sim()`
  medians (0.0456854, 0.0432958, 0.052268 and 0.0432081 s;
  `simulink-bench.json`). The gate limits are 0.0914, 0.0866, 0.1045 and
  0.0864 s. The mkoctfile run gave 0.0307, 0.0222, 0.0429 and 0.0296 s.
- In a fresh process (nothing parsed) the first calls took 0.10-0.13 s;
  this is not gated.
- Warm calls (median of 5) against `accelerate = true`'s warm call:

| Case | Engine warm (s) | `accelerate = true` warm (s) | Ratio |
| --- | --- | --- | --- |
| dde_rk4 | 0.0098 | 0.0093 | 1.05 |
| dde_rk4_translate | 0.0094 | 0.0086 | 1.09 |
| dde_ode45 | 0.0091 | 0.0093 | 0.98 |
| dde_ode45_translate | 0.0095 | 0.0087 | 1.10 |
| mackey_rk4 | 0.0799 | 0.0782 | 1.02 |
| mackey_rk4_translate | 0.0152 | 0.0139 | 1.09 |
| mackey_ode45 | 0.0601 | 0.0580 | 1.04 |
| mackey_ode45_translate | 0.0103 | 0.0096 | 1.07 |

All eight are within the 1.25 limit, and the mkoctfile run gave ratios of
0.98-1.06.

Other suites on the desktop: `test_ob_accelerate`,
`test_ob_accelerate_translate`, `test_ob_error_identifiers`,
`test_ob_docs`, `test_ob_help_text` and `test_ob_user_guide` passed.

The Linux accelerator stage (WSL, `OB_ENGINE_FUZZ_COUNT=300`, commit
`b4414ef`, which differs from the final commit only in this record) passed
in 1243 s. Both modes gave the same counts as on Windows. The first calls
in the second session took 0.012-0.027 s. Warm ratios against
`accelerate = true` were 1.11-2.05 there; they are not gated on Linux.
The engine adds about 1.5-2 ms per call, while `accelerate = true` takes
about 2 ms on the dde models. This was not investigated.

## Precompiled engine, Stage 2 increment D — 2026-12-16

Windows laptop and desktop and Linux (WSL on the desktop), GNU Octave
11.3.0, GCC 15.2.0, on `perf/sl-16` (development, not a gate). The
engine now runs user Functions (Function blocks without a C mapping;
program `ext`, `ext_args` and `names`, opcode 17): Octave evaluates them
through a port of the gateway's host (`ob_accel_serve`), on Octave's
thread under the trap flag, with the output shapes of the interpreted
initialization; programs without user Functions keep the worker thread.
A Function that `translate_functions` would compile to C is refused
(R11) for now, and R3 is retired. `ob_accelerate`'s front end moved
verbatim into private files (`ob_accelerate_plan`,
`ob_accelerate_translations`, `ob_accelerate_statics`,
`ob_accelerate_shapes`) shared by both modes, and `ob_engine_build`
builds the engine's program. `test_ob_engine` and
`test_ob_engine ("mkoctfile")` passed: 411 cases, 287 bit-identical to
`accelerate = true` (the Mackey-Glass benchmarks, `ob_function_example`
and 10 new user Function cases: scalar, matrix, two-input and 30x30
Functions, in Transport Delay and Limited Integrator reset models, under
rk4 and ode45), 103 refused with their recorded reason (the Mackey-Glass
models with `translate_functions` now R11) and 30 failing alike in both
modes, among them a failing Function (`OB_EXTERNAL_ERROR`) under both
solvers, a Function that grows, turns complex or nonfinite later, and one
that starts as single, each also with its exact message; opcodes 1 to 17
were covered. A remembered program was rebuilt after an edit changed a
Function's output shape, a user `tanh` shadowing the builtin changed the
key, the calls of a logging Function were the same in both modes (inputs
bit for bit, under rk4 and two ode45 settings), and a Function kept its
matrix inputs intact. The thread probe gave identical bits for 17 C
library functions on 110017 inputs on Octave's thread and on a worker
thread, the same rounding mode (0) and MXCSR control bits (0x1F80), and
exact odd and even symmetries, on all three machines. The validator
rejected 38 targeted user Function corruptions and helper misuses with
their own messages. The same counts held on the laptop, the desktop and
Linux. On the desktop `test_ob_accelerate`,
`test_ob_accelerate_translate`, `test_ob_error_identifiers`,
`test_ob_docs` and `test_ob_help_text` passed, and the Linux accelerator
stage passed (461 s).

## Precompiled engine, Stage 2 increment C — 2026-12-16

Windows laptop and desktop and Linux (WSL on the desktop), GNU Octave
11.3.0, GCC 15.2.0, on `perf/sl-16` (development, not a gate). The
engine now runs Transport Delays (program `delays`, `delay_time` and
`delay_shortest`, opcode 16) through a port of `ob_c_delay_lines`, with
the per-model histories, capacities and size limit, and `ob_accelerate`
reruns an engine run that overflows a history with doubled capacities
(`retries` honoured, only the program rebuilt). `test_ob_engine` and
`test_ob_engine ("mkoctfile")` passed: 396 cases (27 new Transport Delay
cases, the dde and Mackey-Glass benchmarks also with
`translate_functions`, 4 Transport Delay seed probes, 50 seeded random
models in two streams, the second now with random Transport Delays), 272
bit-identical to `accelerate = true` with equal `delay_capacity` and
`capacity_retries` (`dde_rk4` and `dde_ode45` now accepted; delayed-jump
feedback enlarged once, an `ode45` model with more accepted points than
its first capacity five times), 108 refused with their recorded reason
and 16 failing alike in both modes (new: `OB_DELAY_SEGMENTS`, a delayed
blowup under both solvers, and histories over the size limit at the
first build); opcodes 1 to 16 were covered. The capacity checks failed
alike in both modes with `retries` 0 (delayed jumps, and `ode45`
accepted points) and when the export size limit was reached while
enlarging, and a warm call reused the enlarged program without a rerun.
With the constant-libm rule off, `sin`, `cos` and `exp` of a Transport
Delay's initial output alone were identical to `accelerate = true` (the
output stays refused as path-constant). The validator rejected 39
targeted delay-table and delay-record corruptions with their own
messages, and programs with every history capacity cut to 2, 3 or 5 ran
(or reported `OB_DELAY_OVERFLOW`) without harm. The same counts held on
the laptop, the desktop and Linux. On the desktop `test_ob_accelerate`,
`test_ob_accelerate_translate`, `test_ob_error_identifiers`,
`test_ob_docs` and `test_ob_help_text` passed, and the Linux accelerator
stage passed (418 s).

## Precompiled engine, Stage 2 increment B — 2026-12-16

Windows laptop and desktop and Linux (WSL on the desktop), GNU Octave
11.3.0, GCC 15.2.0, on `perf/sl-16` (development, not a gate). The
engine now reads root input tables (External Input blocks: `zoh`,
`linear`, `zero_after`, `repeat_step`, matrix and multi-port tables)
through a verbatim port of the static-table branch of `ob_c_input_lines`,
with input-knot splits of continuous intervals. `test_ob_engine` and
`test_ob_engine ("mkoctfile")` passed on all three: 361 cases (23 new
Stage-2 input cases, 13 input seed probes, 50 seeded random models in
two streams, the second now with random input tables), 243 bit-identical
to `accelerate = true`, 106 refused with their recorded reason and 12
failing alike in both modes (new: an `OB_INPUT_ERROR` repeat tick beyond
2^53); opcodes 1 to 15 were covered. `ob_input_example` and the
`external_input`, `from_workspace_sampled` and `input_signal` fixtures are
now accepted. With the constant-libm rule off, `sin`, `cos` and `exp` of
a one-knot, a three-knot and a `zero_after` input alone were identical to
`accelerate = true` (the inputs stay refused as path-constant; spec E1
measured the CRT value there too). The validator rejected 32 targeted
input-table corruptions with their own messages. On the desktop
`test_ob_accelerate`, `test_ob_accelerate_translate`,
`test_ob_error_identifiers`, `test_ob_docs` and `test_ob_help_text`
passed, and the Linux accelerator stage passed (404 s).

## Precompiled engine, Stage 2 increment A — 2026-12-16

Windows laptop, GNU Octave 11.3.0, GCC 15.2.0 (x86_64-w64-mingw32), on
`perf/sl-16` (development, not a gate). Program format 2 adds clocks,
inherited discrete states, holds and resets; the engine now runs Unit
Delay, Discrete Integrator, Rate Transition (explicit, inherited and
major-step holds) and Limited Integrator (every reset mode) models.
`test_ob_engine` and `test_ob_engine ("mkoctfile")` passed: 325 cases
(including 43 Stage-2 cases and 50 seeded random models in two streams),
209 bit-identical to `accelerate = true` (with matching
`external_functions`, `translated_functions`, `delay_capacity` and
`capacity_retries`), 105 refused with their recorded reason and 11
failing alike in both modes; every opcode (1 to 14) and function id was
covered. The multirate, `command_api_backlash`, `command_api_discrete`
and `moving_average` fixtures are now accepted. With the constant-libm
rule off, `sin`, `cos` and `exp` of an inherited Unit Delay or Discrete
Integrator alone differed from `accelerate = true` in 2 of 30 values
(evidence that state-like outputs need the rule); the other seed probes
were identical, and every `seed + t` variant is accepted and identical.
The validator rejected every one of 79 targeted Stage-2 corruptions with
its own message. Laptop timings are not conclusions.

## Precompiled engine, Stage 1 — 2026-12-15

Windows laptop, GNU Octave 11.3.0, GCC 15.2.0 (x86_64-w64-mingw32), on
`perf/sl-15` (development, not a gate). `test_ob_engine` and
`test_ob_engine ("mkoctfile")` passed: 211 cases (benchmark models, core
cases, examples, every saved fixture, the constant-libm probes and 25
seeded random models), of which
115 ran bit-identical to `accelerate = true` (`isequaln` and the same bit
patterns in every result field but `solver_options.accelerate`, plus a
warm repeat), 88 were refused with their recorded reason and 8 failed
alike in both modes, with the same identifier and message (algebraic
loops, Function arity, tolerance class, nonfinite signals and blow-ups
under rk4 and ode45). The required models were among the
identical ones: `oscillator_rk4`, `oscillator_ode45`, `linear10_rk4`,
`ob_example`, `ob_oscillator` with Step blocks, Saturation, Dead Zone and
Switch models, Step times that split integration intervals, builtin
Functions (`sin`, `abs`, `min`, ... every unary and binary id) and
virtual subsystems. Every opcode and function id was covered. The 15
constant-libm probe patterns, run with the rule off, were also identical
on this toolchain (informational; the rule stays). The validator rejected
every targeted corruption, and each of 2000 random mutations was either
rejected or (283) still a valid program that ran; the
engine cache was reused by a second Octave process without a new compiler
probe. Laptop timings are not conclusions. Not yet run: Linux, the
installed-package archive and macOS.

Second run, same day and machine, after the engine was bound with
`autoload` instead of `addpath` (which rescanned the whole path, about
0.15 s of a new session's first engine call) and the suite gained exact
refusal messages, the `save_system` round trip and more validator
corruptions (BINARY input modes and function ids, UNARY id 0, a
destination on its own source, REDUCE kinds, SWITCH control -1, on five
corpus programs): both runs passed again with the same counts (115
identical, 88 refused, 8 alike; 15 probes identical). In a second Octave
process the engine lookup took 0.079-0.088 s on the first call (parsing
included; 0.27-0.35 s with `addpath`) and 0.019-0.026 s once parsed, and
the path was left unchanged. `test_ob_error_identifiers`,
`test_ob_help_text`, `test_ob_docs` and `test_ob_package_layout` passed.

Third run, same day and machine, after review. A three-block model
`x' = sin (x)`, `x(0) = 0.45096773443085603`, was accepted but differed
from `accelerate = true` in the last bit at `t = 0` under rk4 and ode45:
in small models GCC inlines the evaluation into `ob_model_init_inputs`,
where the state is the literal initial condition, and folds `sin`. The
constant-libm rule now treats Integrator outputs as constant on some path,
so a C library call on a state alone is refused (`sin (x + t)` is still
accepted); the corpus models that called one on a state alone
(`functions_*`, `arrays_rk4`, the random models' feedback) now route
through time, `sin_state` is refused, and new probes feed sin, cos, atan,
tanh and exp directly from an Integrator at initial conditions where the
folded and the run-time value differ under MinGW-w64 gcc 15.2 (found by a
literal-versus-volatile C probe). With the rule off those six probes
differ from `accelerate = true` in 2 of 15 values; with it on they are
refused, and their `x + t` variants are identical, which the probe step
now asserts for every accepted probe. On Windows, `test_ob_windows_cache`
builds a private engine and checks rejection of a shared directory and
a writable planted binary. Windows PowerShell checks local drive paths,
owner SIDs and allow rules before loading compiled code. Reparse points,
unreadable ACLs and untrusted write grants are refused, even when a deny
rule might offset a grant. Outside Windows the engine is used
only in a cache private to the user (checked in WSL 2 Ubuntu, Octave
11.1.0 without mkoctfile: a shared 777 cache, a private folder under one,
a symbolic link to it and a planted engine file writable by others are
refused with `octave_blocks:accelerate_unavailable`; a private folder
under a sticky folder is accepted). The engine key now includes the
resolved compiler file, and a `CC` with arguments is identified (and its
engine reused) instead of being keyed to the session. `test_ob_engine`
and `test_ob_engine ("mkoctfile")` passed: 219 cases, 116 identical, 95
refused, 8 alike, 0 random models refused; `test_ob_error_identifiers`
passed. Still not run: the Linux suite with a compiler (now in the Linux
CI job), the installed-package archive and macOS.

## Rate Transition transfers — 2026-12-14

Windows, GNU Octave 11.3. These runs were made on the 1.1.0 development
line in two steps: first with the six Rate Transition cases that
`tests/reference/simulink-inner-clocks-reference.json` held at
`2250090` (the same content as in 1.0.0), then after the producer recorded ten more traces (`06d97ad`).

- `test_ob_simulink_extended` first matched all 78 recorded Simulink
  R2026b cases within the existing tolerances, including the enabled
  slow-to-fast transfer and the protected and unprotected direct
  Integrator inputs. The two unprotected traces, documented differences
  in 1.0.0, now agree: the maximum absolute error was 6.66e-16 under ode4
  and 2.66e-15 under ode45. The ten new traces cover Gain, Sum with a
  constant, Sum with a Clock, Product with a Clock and Gain followed by Sum
  with a Clock between an unprotected transfer and an Integrator, each
  under ode4 and ode45. The Octave replay compared all 41 output times of
  the three signals in every case, with a largest absolute error of
  6.67e-15 or less. The earlier recordings were unchanged apart from
  timings. The suite now holds 88 recorded cases (50 continuous, 11
  multiple-output, 20 inner-clock and 7 Outport-timing cases) and no
  documented differences. [Multirate behavior](MULTIRATE.md#rate-transition)
  lists the values at one second.
- `test_ob_routing_builders` passed 204 checks, including 29 compiled
  cases compared in standalone C and in the accelerator, on `2250090`.
  Two Integrators shared one input buffer while an inherited Unit Delay
  kept its output clock. `06d97ad` added one interpreter check and one
  compiled case (mixed continuous arithmetic).
- The command API suite passed 86 cases on `2250090` and 90 cases on
  `06d97ad`; `test_ob_simulink_api_reference` passed its 199 recorded
  reference checks both times.

The 1.1.0 release preparation then added cases that have not run yet and
are first run by the 1.1.0 gate. Counted from the source, the command API
suite has 96 cases (the 1.0.0 Multiport Switch assertions with default
settings, `OctaveMultiportDiagnostics`, the automatic `MaxStep` bound and
its persistence, the explicit-rate `FixedStep` `auto` case, saving a model
whose automatic rate cannot be inferred yet, and a Multiport Switch saved
without `DataPortIndices`). `test_ob_routing_builders` gains Limited
Integrator consumers, arithmetic with an unresolved clock, unprotected
transfers inside and next to enabled bodies and `ode15s` runs, with five
more compiled cases (35 in all). `test_ob_error_identifiers` also scans
`ob_multiport_switch`, `ob_rate_transition` and the model compiler. See
[MULTIRATE.md](MULTIRATE.md#unprotected-continuous-transfers) for the
limits of direct consumer support and the adaptive step settings.

## Tested Octave versions

The interpreter runs `ode45` through `ob_dormand_prince` (Octave 11.3's
algorithm) on every Octave version, the same algorithm exported and
accelerated C use. `test_ob_ode45_agreement` (accelerator stage) compares
interpreted, strict-C99 exported and accelerated `ode45` on seven flat
models at the documented 1e-9 scaled tolerance. The same stage calls
`test_ob_ode45_agreement ('ode15s')` for stiff decay, delays, clocks,
conditional states, multiple outputs and registered events. It compares
standalone CSV output, accelerated traces, step counts and event records.
A host callback test checks recovery after a nonfinite input. These tests
require IDA and its development headers. The stiff suite skips when Octave
lacks IDA or the POSIX compiler cannot find the headers, and prints a
`SKIPPED:` line; with `OB_REQUIRE_IDA=1` (set by `tests/Run-Tests.ps1`) it
fails instead.

`DESCRIPTION` `Depends`
names the oldest version listed here.

| Octave | Platform and build | ode45 agreement | Stages |
| --- | --- | --- | --- |
| 11.3.0 | Windows 11, GNU Octave installer (MinGW gcc 15.2.0, SUNDIALS) | passes | all 21 (entries below) |
| 11.3.0 | WSL 2 Ubuntu 26.04.1, source build with SUNDIALS IDA, gcc 15.2.0 | passes, worst 8.3e-13 (C and accelerated) | all 20 non-editor (2026-11-24 entry) |
| 11.1.0 | WSL 2 Ubuntu 26.04.1, Ubuntu's `octave` package (no SUNDIALS IDA), gcc 15.2.0 | passes, worst 8.3e-13 (C and accelerated) | 13 of 20; the other 7 stop only at `ode15s` cases |

These rows record runs up to 2026-11-30 (`76e2c22` and earlier, when the
Windows gate had 21 to 23 stages and the Linux runner 20 to 21). They
predate the feature commits that the 1.0.0 line adds to `main`, including
the stiff `ode15s` C and accelerator agreement suite, so none of these runs
covers them. The 1.0.0 gate on the release commit `c29f11e` (2026-12-14)
is recorded in `tests/validation/v1.0.0/` of the tagged commit: all 23
Windows stages with GNU Octave 11.3.0, and the 21 non-editor Linux stages
with a source build of 11.3.0 and SUNDIALS 7.1.1, passed with
`OB_REQUIRE_IDA=1`, the `ode15s` agreement of compiled C included, and the
package smoke test passed with 11.3.0 on Windows and with 11.1.0 and
11.3.0 on Linux. The 1.1.0 gate is recorded in `tests/validation/v1.1.0/`
of its tagged commit in the same way.

`ode15s` needs an Octave built with SUNDIALS IDA (`DESCRIPTION`
`SystemRequirements`); without it `ob_run` raises
`ob_run:ode15sUnavailable`. The editor is verified on Windows only.

## Multiport Switch with grouped indices — 2026-12-14

The routing reference producer sweeps a control from −4 to 6 in steps of
0.125. With `{[-3 2],0,[-1 4]}`, all 81 values for each of the two default
port modes matched Simulink R2026b exactly. The 88 earlier reference cases
and library defaults remained unchanged. For data values 10, 20 and 30
and an extra default of 99, the integral over ten seconds is 516.
Both RK4 and ode45 reached this value with zero crossings enabled.

## Per-channel Backlash — 2026-12-13

The nonlinear builder producer records three additional Simulink R2026b
traces with widths `[0 0.5 1]`. The cases cover a vector sine wave, a
scalar sine wave with three initial outputs and a 0.25 second sample period
with a 0.1 second offset. The offset trace starts at zero until the first
hit, when the internal play state starts from 0.3. Across 403 sample
times the largest scaled error was 3.55e-15. Regeneration preserved the
52 earlier traces and the recorded library defaults.

## Single-input reductions — 2026-12-13

The nonlinear builder reference producer records eight time-varying
single-input cases for MinMax and the six logical reductions. The 101 samples
per case agreed with Simulink 26.2 to a maximum scaled error of 3.5e-15.
The 44 earlier cases and library defaults were unchanged on regeneration.

The single-input reduction checks in `test_ob_nonlinear_builders`
use a separate Simulink R2026b comparison. For `[-2; 0; 3]`, MinMax gave
−2 and 3. AND, OR, XOR, NOR, NAND and NXOR gave 0, 1, 0, 0, 1 and 1.
NOT gave `[0; 1; 0]`. For `[3 0 -4; 7 2 1]`, MinMax gave −4 and 7 and
NOT gave `[0 1 0; 0 0 0]`. Matrix reductions for the other logical
operators are tested against explicit Octave Blocks expectations only.

## Independent PR review on this computer — 2026-11-30

Reviewed PR #24 (`integration/v1-candidate`), including the histories of
#14 and #16–#23. The local checkout started at `1d8846e`.

Windows with GNU Octave 11.3.0, MinGW GCC 15.2.0 and PowerShell 7.6.9:

- `tests/Run-Tests.ps1 -Workers 2 -Stages
  engine,api,release-contract,audit,accelerator,package,launcher,editor`
  passed all eight selected stages with unchanged source and
  `Complete=true`. Local evidence:
  `tests/.artifacts/gate-d3a97f1b3161401192372a0cdbdea941/manifest.json`.
- The API suite passed 199 recorded-reference checks and 27
  interpreted/accelerated/standalone-C comparisons for Zero-Order Hold,
  Memory and Delay. All 22 historical model fixtures from four releases
  passed, as did the help, API and package-layout checks.
- The accelerator suite passed 75 cases. Seven `ode45` models agreed
  between interpreter, exported C and accelerator, with worst scaled
  error `3.33e-16` for C and accelerator.
- Qt editor interaction and routing checks passed. Two models exported
  through the editor compiled as strict C99 and matched all 16 numeric
  channels exactly. Package installation and launcher checks passed.

Review found two bugs, corrected in `fe5a40e`:

- An explicit `sim` output-time vector outside the model's default
  `[0, 10]` interval left workspace input tables extended only to the
  model settings. For a `[0 0; 1 1]` input at `[-1 0 20]`, this produced
  `[0 0 10]` instead of `[-1 0 20]`. The requested interval now controls
  input extrapolation. Regressions cover ExternalInput (interpreted and
  accelerated), From Workspace and its held-final-value option.
- `DelayLength=Inf` passed the positive-integer check and reached delay
  chain construction. Non-finite lengths now raise
  `ob_simulink:InvalidParameter`; tests cover `Inf`, `-Inf` and `NaN`.

After these fixes, `tests/Run-Tests.ps1 -Stages api` passed on `fe5a40e`
with unchanged source and `Complete=true`, including all 11 workspace-input
runs and the 27 interpreted/accelerated/C discrete-block comparisons.
Local evidence:
`tests/.artifacts/gate-215c9a002d944725b7030ace1f1a332c/manifest.json`.
The PR's Linux smoke/API/builder and Windows launcher CI also passed on
that commit. `test_ob_docs` passed with this review record added.

This review uses focused merge verification. The full 23-stage release
gate, other Octave versions and other platforms were not rerun here.
The earlier full-gate reports below apply to their named commits; rerun
the release gate on the final source before publishing a release. The
new workspace-input expectations use closed-form extrapolation rather
than new Simulink reference captures.

## Readability review — 2026-11-30

PR #26, code commit `ad2be5f`, on this computer with GNU Octave 11.3.0,
MinGW GCC 15.2.0 and PowerShell 7.6.9:

- `tests/Run-Tests.ps1 -Workers 2 -Stages engine,events,audit,editor`
  passed all four stages with unchanged source and `Complete=true`.
  Local manifest:
  `tests/.artifacts/gate-a69048deb9e640c092c3d2937be0f1fb/manifest.json`.
- `tests/Test-EventCodegen.ps1 -CasePattern
  '^(event_switch_rising|event_nested_discrete_only|event_host_inputs)$'`
  compiled three event models and four API/helper harnesses as strict C99.
  All 20 model signal channels and the time columns matched exactly;
  input-provider, rollback, settling and event-math harnesses passed.
- Two non-event conditional models (`ob_conditional_example` and
  `ob_enabled_multirate_example`) compiled with
  `-std=c99 -O2 -Wall -Wextra -Werror -DOB_STANDALONE`. All ten signal
  channels and both time columns matched the interpreter exactly.
- GitHub's Linux smoke/API/builder and Windows launcher checks passed on
  `ad2be5f` (run 46564897328).

This is focused verification of the readability and UI-copy changes;
the full release gate was not rerun.

## Release-candidate integration — 2026-11-30

Branch `integration/v1-candidate`: `main` (`ab0c886`) with the open pull
requests merged in this order: #14 (guarded model files and release
verification, `9828033`), #16 (editor wire routing), #17 (release policy),
#18 (no silent substitutions), #19 (validation errors name the block), #20
(structured user guide), #21 (identified rejections) and #22 (Octave version
policy), then one reconciliation commit (`1c4b989`): `ob_tutorial` added to
PR #14's function catalogs, and PR #14's assertion that `ob_dormand_prince`
stays limited to Octave 11.3.0 replaced by PR #22's policy (with
`LIMITATIONS.md` updated to match). All on the desktop test machine.

PR #14 alone (`9828033`), the "another machine" verification its notes
asked for:

- Windows, Octave 11.3.0: `tests/Run-Tests.ps1`, all 22 stages (the 21
  earlier ones and `release-contract`) exit 0 in one uninterrupted run from
  the signed-in session, manifest `Complete=true`.
- Linux, WSL 2 Ubuntu 26.04.1, Octave 11.3.0 with SUNDIALS:
  `tests/run-tests-linux.sh`, all 21 non-editor stages pass;
  `tests/smoke_release.m` on a `git archive` tarball passes completely,
  including the accelerator `'on'` step and the cache miss after a model
  edit. On Ubuntu's Octave 11.1.0 the smoke test is refused by that
  branch's `Depends: octave (>= 11.3.0)`.
- GitHub Actions: the release preparation workflow (Linux smoke in the
  pinned `ghcr.io/gnu-octave/octave:11.3.0` image, launcher quoting under
  PowerShell 7 and Windows PowerShell 5.1) passed on the branch
  (runs 45498189082 and 45498249865).

The integrated candidate (`1c4b989`):

- Windows, Octave 11.3.0: all 22 stages exit 0 in one uninterrupted run,
  manifest `Complete=true`.
- Linux, Octave 11.3.0: all 21 non-editor stages pass.
- Linux, Octave 11.1.0 (no SUNDIALS IDA): 13 stages pass (audit, builders,
  embedded, package, release-contract, reference-benchmarks,
  reference-conditional and the six strict C99 stages); seven stop at their
  first `ode15s` case, and `api` stopped at an `ode15s` case added by #18,
  which now runs only where SUNDIALS IDA is available (`540f1df`).
- `tests/smoke_release.m` passes completely, accelerator step included, on
  Windows (Octave 11.3.0 with its MinGW gcc, Octave's own `tar` on the
  path) and on Linux with Octave 11.1.0 and 11.3.0.
- Launcher (`bb89d96`): from the signed-in session, `Launch-Blocks.ps1` started with
  Windows PowerShell 5.1.26100 and with PowerShell 7.7.0 each opened the
  "Octave Blocks" editor window and exited 0. `tests/*.ps1` and
  `tools/*.ps1` start with `#Requires -Version 7`, except
  `Test-Launcher.ps1`, which CI runs under both PowerShells.
- Model fixtures (#23, `04c88c4`): all 16 models saved by `v0.2.0-preview.1`,
  `v0.2.1-preview.1` and `v0.3.0` reload and reproduce their recorded
  outputs exactly.

This is pre-release evidence for a candidate, not the release gate: the
1.0 gate runs on the commit where `DESCRIPTION` says 1.0.0.

## Octave version policy — 2026-11-30

Branch `feature/octave-version-policy` (`861a330`, then `7f48394`, which
changes only the Dormand–Prince BIST and docs), on the desktop test machine.

- The exact `strcmp (OCTAVE_VERSION, '11.3.0')` gate is gone: the
  interpreter uses `ob_dormand_prince` on every version. Its bit-identity
  BIST against the installed `ode45` still runs on 11.3.0, the version it
  reproduces; its monitor-stop check runs everywhere.
- **Windows**, Octave 11.3.0: `Run-Tests.ps1 -Stages
  accelerator,systems,engine` (`861a330`) and `-Stages embedded`
  (`7f48394`) pass with unchanged source; the agreement test runs in the
  accelerator stage.
- **Linux**, WSL 2 Ubuntu 26.04.1: `test_ob_ode45_agreement` passes on
  Ubuntu's Octave 11.1.0 and on the source-built 11.3.0 with identical
  worst errors. `tests/run-tests-linux.sh` on 11.1.0 passes 13 stages
  (audit, embedded, api, builders, reference-conditional,
  reference-benchmarks, package and all six strict C99 stages). Engine,
  conditional, events, systems, performance, reference-extended and
  accelerator each stop at their first `ode15s` case with
  `ob_run:ode15sUnavailable`, as on 2026-11-24; those suites stop at the
  first failure, so their later checks are not run on 11.1.0.

## Linux on Octave 11.3.0 with SUNDIALS — 2026-11-24

Revision `f544809` (`main`), WSL 2 Ubuntu 26.04.1 on the desktop test
machine. GNU Octave 11.3.0 was built from the official GNU source tarball
(signature verified against the GNU keyring) into `/opt/octave-11.3.0`,
without the Qt GUI or docs, with SUNDIALS 7.1.1 IDA, NVECSERIAL and
SUNLINSOL_KLU enabled, OpenBLAS, and gcc 15.2.0.
`tests/run-tests-linux.sh` passed **all 20 non-editor stages**, including
every `ode15s` case; the package installed without `-nodeps`. Together with
the 21 Windows stages at `ff9376f` (entry below; the later commits change
only docs and the Linux runner), every stage passes on both platforms.

Ubuntu's SUNDIALS headers include `<mpi.h>`, so Octave's configure silently
disables `ode15s` unless MPI headers are installed (`mpi-default-dev`) and
on the include path. That is likely also why Ubuntu's own Octave package
has no `ode15s`; see `tests/README.md`.

## Linux portability fixes — 2026-11-24

Revision `ff9376f` (branch `fix/linux-gate`).

**Windows**: the desktop test machine (Windows 11, GNU Octave 11.3.0 with
its MinGW gcc 15.2.0, PowerShell 7.7.0) passed all 21 stages of
`tests/Run-Tests.ps1` in one uninterrupted run from a signed-in desktop
session, with unchanged source hashes.

**Linux**: WSL 2 Ubuntu 26.04.1 on the same machine, Ubuntu's GNU Octave
11.1.0 and gcc 15.2.0, run with `tests/run-tests-linux.sh` (the 20
non-editor stages; the package installs with `-nodeps` because `DESCRIPTION`
requires Octave 11.3.0). 13 stages pass: audit, embedded, api, builders,
reference-conditional, reference-benchmarks, package and all six strict C99
stages. The other 7 (engine, conditional, events, systems, performance,
reference-extended, accelerator) stop only at `ode15s` cases: Ubuntu's
Octave is built without SUNDIALS IDA, and `ob_run` now reports that with
`ob_run:ode15sUnavailable`. Every other check in those suites passed when
`ode15s` was substituted in diagnosis runs.

Defects the Linux run found and this revision fixes:

- accelerated MEX files exported their model symbols, so on ELF systems a
  later accelerator in the same session read the first one's tables
  (`ob_accelerate` now hides them outside Windows)
- generated C failed the `-Werror` gate with glibc and gcc 15 (a
  `-Warray-bounds` false positive through glibc's inline `bsearch`)
- two tests picked a Windows `gcc.exe` from the PATH that WSL appends
- one Bode phase check used a tolerance below the solve's conditioning
- parallel stages could race creating the shared test scratch folder

## 0.3.0 documentation fixes — 2026-11-23

Revision `d1ced2d` (branch `release/0.3.0-docs`), Windows 11 desktop test
machine, GNU Octave 11.3.0, PowerShell 7.7.0. `tests/Run-Tests.ps1 -Stages
audit,package` passed with unchanged source:

- audit, including the new `test_ob_docs`: 376 tracked text files are valid
  UTF-8, 465 relative links in 38 Markdown files resolve, and
  `doc/README.md` links all 34 other docs
- package: install, simulation, C export, the accelerator, a 3-block
  command-API model built with `add_block`/`add_line` and run with `sim`
  after `ob_simulink_setup`, GPL emission and unload

Only these two stages were run; the change touches documentation, the
package check and the new docs test.

## 0.3.0 command API review follow-ups — 2026-11-22

Same tree and tools as the entry below. A review of the integration found
three important issues and four minor ones, all in the command API, and all
are fixed:

- a sample-based Pulse Generator is now held at its `[SampleTime 0]` rate
- Mux and Demux signals whose shape differs from the declared width are reported
- Dataset handles resolve through the public `ob_simulink`
- enumerated values are stored with Simulink's spelling
- sample-based `PulseWidth` errors are given in samples
- the MinMax/Logical `Inputs` 1 wording in the docs is corrected

`reference_ob_simulink_api.m` was run again in MATLAB R2026b / Simulink 26.2
(no other MATLAB running, caches redirected). It adds the scenario
`followup`, and every earlier entry is identical. `test_ob_simulink_api`
(72 cases, with new checks) and `test_ob_simulink_api_reference` (199
checks, up from 193) pass. The sample-based pulse also ran in accelerator
mode with output identical to normal mode, and its C export compiled
standalone with strict C99 flags.

## 0.3.0 builders, analysis and Dataset output — 2026-11-22

Uncommitted working tree on top of `f93be06`, GNU Octave 11.3.0 on Windows
with its bundled GCC; PowerShell 7 was not available, so the stages below
were run directly in `octave-cli` and bash (no full `Run-Tests.ps1` run).

- New suites: `test_ob_nonlinear_builders` (44 Simulink cases, 19 strict C99
  builds and 19 accelerated runs), `test_ob_routing_builders` (119 checks,
  71 recorded cases, 13 C/accelerated cases) and `test_ob_analysis` (9
  groups; Simulink linmod/trim, step and sine traces; four C exports) passed.
  They are registered in `Run-Tests.ps1` (`builders` stage; `systems` for
  `test_ob_analysis`).
- API: `test_ob_simulink_api` 72 cases; `test_ob_simulink_api_reference`
  193 checks against `simulink-api-reference.json`, re-recorded by
  `reference_ob_simulink_api.m` in MATLAB R2026b Update 1 / Simulink 26.2
  (every previously recorded entry was identical; added: nineteen library
  paths, eleven `built-in/<BlockType>` paths, the `newnonlinear`,
  `newrouting` and `dataset` scenarios).
- C gate (bash replication of `Test-Codegen.ps1`): 240 cases compiled with
  `-std=c99 -O2 -Wall -Wextra -Werror`, 227 compared models including 18 new
  builder cases, worst scaled error 3.33e-16.
- Installed package: a tarball of the working tree without `tests/`,
  `tools/` and `.git` installed, loaded and described (`pkg describe
  -verbose`) under a temporary prefix; `which`/`help` found every new public
  function in the installed tree and no private helper or test; a builder
  model, `ob_bode` and a `Dataset` API run worked; unload removed them.
- Unchanged suites rerun because they use the command API:
  `test_ob_simulink_delay_integrator` (22 agree, 29 documented),
  `test_ob_simulink_conditional` (304 matched), `test_ob_simulink_extended`
  (75 agree, 3 known), `test_ob_continuous_controls` and `test_ob_accelerate`.

## Advanced package integration — 2026-11-22

All twenty required stages are covered by successful runs on the integrated
Octave package. Portable [evidence](https://github.com/ShannoonRuaaa/octave-blocks/blob/main/tests/validation/pr4/README.md) includes
machine-readable results, final source hashes, both runs' manifests and logs.

The initial full run on `84c458e` passed seventeen stages. Three failed at
MEX compilation because Windows' linker split a spaced scratch path. The
only code changes in `7cc42c7` fix the compiler's relative scratch paths,
restore its directory/environment and add a spaced-path regression. API,
accelerator, package and shared benchmark stages were rerun and passed.
Source hashes stayed unchanged within each run and all other code hashes
match between revisions. This was two-run coverage, not one uninterrupted
all-pass gate; original failures are retained in the evidence.

- Accelerator: 74 cases, worst scaled error 1.97e-16, including callbacks,
  unsupported-mode fallback, cache reuse, spaced paths, capacity retries
  and failures. The final cleanup emits harmless missing-path warnings for
  temporary loaded-cache directories removed during the test.
- Installed package: isolated install/load, API wrappers, simulation,
  acceleration, GPL notices in adaptive C, strict C99 compilation/execution
  and unloading passed. No user package registry was changed.
- C gates: codegen 222 compiled cases/209 compared models, worst scaled
  error 3.33e-16; combined 175; event 94/89; edges 7/6; hierarchy 17/13.
  Event/combined comparisons had worst scaled error 0. Input lookup and
  numeric formatting oracles passed as well.
- Qt editor, advanced block dialogs and exact event exports passed.
- API: 69 cases and 158 recorded reference checks. Conditional references:
  304 matches, worst absolute error 1.25011e-13. Extended references:
  75 agree and 3 known differences. Delay/Integrator: 22 agree and 29 known
  differences. Shared benchmarks: 4 agree, 5 known differences, with compiled
  runs working for the eight supported models.
- Engine, systems, performance regression, metadata audit and embedded
  regression stages passed. Historical timing claims were not remeasured.

The combined distribution is GPL-3.0-or-later with original MIT notices
retained. See [solver provenance and generated-code terms](LICENSING.md).

Sections are dated and kept as recorded, newest first. Limits stated in older
sections may since have been lifted; current scope and gaps are in
[COMPATIBILITY_GAPS.md](COMPATIBILITY_GAPS.md).

## Final gate — 2026-11-22

This gate ran on the final code of the interpreter speed work, the
accelerator, flat `ode45` and Transport Delay/Limited Integrator C export,
the conditional Outport and initial-trigger work, and the extended Simulink
references. Environment: GNU Octave 11.3.0 on Windows with its bundled GCC.
PowerShell 7 was not available, so the `Launch-Blocks.ps1 -SelfTest` steps
were replicated in bash: Octave suites in `octave-cli`, and for each C gate
Octave preparation, gcc compile, run, then Octave verification. MATLAB was
not run by the tests.

References: on the evening of 2026-11-21 (local time) the 13 MATLAB
producers other than `reference_ob_simulink_benchmarks.m` were rerun in one MATLAB R2026b Update 1
session; every regenerated JSON was identical to the checked-in file except
wall-clock timing fields. `simulink-benchmark-reference.json` is kept from its
own producer run, because its timings need a quiet machine. See
[REFERENCE_EVIDENCE.md](REFERENCE_EVIDENCE.md#live-simulink-references).

Simulink comparisons:

| Suite | Result |
| --- | --- |
| `test_ob_simulink_conditional` | 304 cases matched (worst 1.25e-13), 0 documented differences |
| `test_ob_simulink_extended` | 78 cases: 75 agree, 3 documented differences (deterministic Rate Transition transfer; Rate Transition with data integrity off under ode4 and ode45) |
| `test_ob_simulink_delay_integrator` | 22 agree, 29 documented differences |
| `test_ob_simulink_api_reference` | 158 checks |
| `test_ob_simulink_benchmarks` | 4 agree, 5 documented differences (delay interpolation, chaos, ode4 Step), interpreted and accelerated |
| `test_ob_delay_matlab` | Passed against MATLAB `dde23` |

Other Octave suites, each of which printed its pass message (see the note on
job exit codes below):

- Engine and editor core: `test_ob_run`, `test_ob_editor_core`,
  `test_ob_solvers`, `test_ob_subsystems`, `test_ob_inputs`,
  `test_ob_multirate`, `test_ob_controls`, `test_ob_runtime`,
  `test_ob_runtime_metadata`.
- Conditional, algebraic and event suites: `test_ob_conditional`, `test_ob_enabled_continuous`,
  `test_ob_enabled_multirate`, `test_ob_linear_systems`,
  `test_ob_matlab_numeric`, `test_ob_multioutput`, `test_ob_combined_controls`,
  `test_ob_nested_reset` (38 cases), `test_ob_algebraic`,
  `test_ob_zero_crossings`, `test_ob_continuous_controls` (rk4, ode45, ode15s).
  `test_ob_zero_crossings` now also covers continuous controls that reach zero
  exactly at a stop: one record at the stop, merged arrival/departure, touch
  records, and time-ordered records when a departure at the stop and a later
  crossing are found by one search.
- Performance: `test_ob_performance_graph`, `test_ob_performance_metadata`,
  `test_ob_performance_events` and `test_ob_runtime_fast_paths` (golden
  fingerprints from the engine before the speed work; packed solver stages
  against the general cell path; the prepared plan against the general paths;
  the evaluation program against a plan without it, with identical errors).
- Code generation audit: `test_ob_codegen_metadata`,
  `test_ob_codegen_adjacency`, `test_ob_builtin_controls`,
  `test_ob_transfer_builtin`,
  `test_ob_advanced_simulink`, `test_ob_c_event_inventory`.
- Blocks and API: `test_ob_delay_integrator` (65 cases), `test_ob_simulink_api`
  (69 cases).
- Accelerator: `test_ob_accelerate`, 72 cases. 54 models are compared field by
  field with interpreted runs (eight benchmark cases, 14 further flat rk4, 9
  ode45, 17 typed rk4, 5 with user Functions and a delay feedback model that
  needs a capacity retry); worst scaled error 2.0e-16, 0 for all rk4 models.

BIST files, all passed: `ob_execution_order.m`, `ob_edges.m`,
`ob_block_parameters.m`, and with the private folder on the path
`private/ob_zc_snapshot.m`, `private/ob_transport_delay.m`,
`private/ob_ode_settings.m` and `private/ob_dormand_prince.m` (bit-identical
to Octave 11.3 `ode45`, including a monitor stop).

C gates, all compiled with `-std=c99 -O2 -Wall -Wextra -Werror`:

| Gate | Compiled cases | Compared models | Worst scaled error |
| --- | ---: | ---: | --- |
| codegen | 222 | 209 | 3.3e-16 (10 ode45 models at tolerance 1e-9; the 199 others 0) |
| combined | 175 | 175 | 0 |
| combined advanced | 26 | 26 | 0 |
| event | 94 | 89 (769 channels) | 0 |
| event edges | 7 | 6 (30 channels) | 0 |
| event hierarchy | 17 | 13 (96 channels) | 0 |

The codegen gate includes 34 Transport Delay/Limited Integrator models (30 rk4,
4 ode45), Transport Delay overflow and in-place rollback harnesses, and ode45
step-failure and rollback tests. The Qt editor suites (`Test-Editor.ps1`,
including `test_ob_editor_advanced`) and the C input-lookup gate were run
separately and passed.

Job exit codes: the gate's `summary.txt` records exit status 1 for three of
its 18 jobs. The engine/editor-core job and the code-generation-audit job
printed a pass for every suite in their command lists and then stopped on a
call to a function that is not in those lists and needs arguments (the
fixture `test_ob_multi_function` and the generator `test_ob_c_event_math`).
The codegen C job exited after 9 seconds; its log, rewritten at 00:30 after
the summary (00:26), records the full pass given in the table above, and the
audit job's log was likewise rewritten after the summary. `test_ob_dmperm_order`,
in the audit job's list, prints nothing, so the log does not confirm it
directly (the suites listed before and after it printed their passes).

Performance: the timing figures this run reported were made on a shared
machine and are superseded by the 2026-11-30 remeasurement in
[CODEGEN.md](CODEGEN.md#accelerated-simulation) (five separate runs,
medians, environment and raw samples in
[tests/benchmarks/accelerator-20261130/](../tests/benchmarks/accelerator-20261130/)).
The interpreter speed-up history is kept in
[archive/RUNTIME_PERFORMANCE.md](https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/RUNTIME_PERFORMANCE.md).

## Live Simulink parity — 2026-11-21

Simulink 26.2 (MATLAB R2026b Update 1) is installed and licensed. These
Octave tests compare against references recorded in MATLAB by the checked-in
`reference_ob_*.m` producers. All of those producers were rerun in a single
MATLAB session to create the checked-in JSON. The tests themselves do not run
MATLAB; see [REFERENCE_EVIDENCE.md](REFERENCE_EVIDENCE.md#live-simulink-references).

- `test_ob_simulink_conditional()`: the recorded conditional, combined, nested-reset and probe traces, sample by sample. 186 cases match (worst 5.7e-14), plus 6 documented compatibility-mode differences.
- `test_ob_simulink_delay_integrator()`: 51 Transport Delay and Integrator models. 22 agree; 29 show an asserted, documented difference.
- `test_ob_simulink_api_reference()`: the command API against recorded Simulink behaviour, in 154 checks.
- `test_ob_delay_matlab()`: delay differential equations against MATLAB `dde23`.

The C export checks include 40 Simulink-probe C cases, compared with the
Simulink traces, and an API-built Switch/Gain model (`ob_simulink_codegen_case`).
Full gate for this change: 35 Octave suites, 5 BIST files and the 3 Qt editor
suites passed. Six C gates ran 388 strict C99 compilation/execution cases
(`-std=c99 -O2 -Wall -Wextra -Werror`), with worst scaled error 0 for every
compared model:

| Gate | Compiled cases | Compared models |
| --- | --- | --- |
| codegen | 168 | 158 |
| combined | 123 | 123 |
| combined advanced | 26 | 26 |
| event | 49 | 44 (398 channels) |
| event edges | 7 | 6 (30 channels) |
| event hierarchy | 15 | 12 (84 channels) |

The C input lookup gate passed 115,368 checks. PowerShell 7 was not
available, so the `Test-*.ps1` steps were replicated in bash: Octave
preparation, gcc compile, run, then Octave verification. The Qt editor's own
export-compile step was not run in this pass.

## Combined enable and trigger controls — 2026-11-17

The registered checks passed using separate numerical/C and desktop-enabled
Qt runs against unchanged hashes of 158 source and test files:

- 27 Octave suites and 25 BIST checks.
- 269 strict C99 compilation/execution cases: 247 numerical models, seventeen
  API harnesses and five helper executables. Worst scaled numerical error: 0.
- The new combined-control subset comprises 27 C models and 172 numerical
  channels, covering trigger directions, held/reset policies, separate
  continuous guards, matrix data and a nested clocked ancestor.
- The runtime subset passed with RK4, ode45 and ode15s, including continuous
  analytical traces, sparse/dense requests, lazy reset, rollback and checkpoint
  continuation.
- Desktop-enabled `Test-Editor.ps1` passed, including both exact Qt-exported C
  models. A separate combined-block Qt probe passed selection on every block
  part, three input ports and model save/load round-trip.

The restricted `Launch-Blocks.ps1 -SelfTest` run passed all numerical/C stages
but its final Qt child remained idle before test startup. That verified test
child was stopped; the supervisor correctly recorded failure. The complete
editor stage was run separately with desktop access and passed with exit 0.
This is **not an uninterrupted single-process full-gate pass**.
Afterward, only trailing empty lines were removed from the new C test runner
and fixture file; their 27-case C gate was rerun successfully. Production
source files remained unchanged.

Evidence is retained under `../archive/test-runs/octave-blocks-validation/combined-controls-20261117/`:
`full-gate.log`, `full-gate-result.json` (restricted Qt failure),
`editor-full.log`, `combined-editor.log`, `full-gate-source-hashes.json` and
`validation-result.json` (combined stage results). MATLAB environment evidence
and the independent reference harness limits are described in
[COMBINED_CONTROLS.md](COMBINED_CONTROLS.md). No live Simulink parity is claimed.

## Expanded built-in/library review — 2026-11-16

The final `Launch-Blocks.ps1 -SelfTest` completed uninterrupted with exit 0:
26 Octave suites, 25 BIST checks and 242 strict C99 cases. All 220 numerical
models matched Octave with worst scaled error 0; seventeen API harnesses and
five helper executables passed. New coverage includes 1,320 exact historical
graph comparisons, matrix-control and transfer-state checks, 4,123 bitwise
C-number round trips, and the existing 222,775 lookup oracles now exercising
standard `bsearch`. Broyden acceleration retains the original checked-Jacobian
fallback, successful-status requirement, fresh residual and conditioning checks.

The final source hashes were unchanged throughout verification. Logs and result
metadata are in `../archive/test-runs/octave-blocks-validation/builtin-audit-20261116/`; the final log
ends with `FULL_GATE_COMPLETED_SUCCESSFULLY`. An earlier run was intentionally
superseded before adopting the validated standard-library lookup adapter.
Final Qt artifacts: `<TEMP>/octave-blocks-editor-eee29f3da33f4bac98b7d562b7c98bc8`.
Expected throwing-listener errors and ill-posed algebraic test warnings occur
inside intentional failure tests; the registered recovery assertions passed.
See [BUILTIN_REVIEW.md](https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/BUILTIN_REVIEW.md) for accurate recommendations, installed
library availability, conditional backend proposals and measured scope.

## PR #2 audit verification — 2026-11-16

The final `Launch-Blocks.ps1 -SelfTest` completed uninterrupted with exit 0.
All 23 Octave suites and 25 graph/edge/snapshot BIST checks passed. The
registered C gates compiled/executed 241 strict C99 cases:

| Gate | Numeric models | API/helper executables | Result |
| --- | ---: | ---: | --- |
| Existing supported exports | 157 | 10 APIs | Every channel matched; worst scaled error 0 |
| Main event export | 44 | 3 APIs, 2 math helpers | 398 channels matched; worst scaled error 0 |
| Independent event edges | 6 | 1 API | 30 channels matched; worst scaled error 0 |
| Nested hierarchy | 11 | 3 APIs | 76 channels matched; worst scaled error 0 |
| Exact Qt exports | 2 | 0 | 16 channels matched; worst scaled error 0 |
| Generated input lookup helpers | 0 | 2 helpers | 222,775 independent oracle checks passed |

That is 220 numerical models, seventeen API harnesses and four helper
executables. Compilation uses `-std=c99 -O2 -Wall -Wextra -Werror`; focused
input/math checks additionally passed `-pedantic`. New tests cover provider
argument combinations, unused-probe avoidance, activity masks, common metadata,
source/proxy ordering and nested discrete-only event export. Expanded Qt checks
cover native motion, external state writes, conservative fallback, reentrant
listeners, stale targets, dirty/Undo behavior and exact exported C. The labelled
intentional throwing-listener error is expected; recovery assertions passed.

Local evidence is in `../archive/test-runs/octave-blocks-validation/pr2-audit-20261116/`: `full-gate.log`
ends with `FULL_GATE_COMPLETED_SUCCESSFULLY`; `full-gate-result.json` records
exit 0 and unchanged sources; `source-hashes.json` records SHA256 fingerprints.
Each C stage prints its artifact directory. Final Qt artifacts:
`<TEMP>/octave-blocks-editor-75bdfe052e824215af2a7ec6dbffef44`.
This fresh run supersedes the earlier staged verification for the updated code.
See [PR2_AUDIT.md](https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/PR2_AUDIT.md) for disputed findings, measurements and limits.

## Event-enabled C milestone — 2026-11-14

The complete registered check set passed on `development/event-c-integration` through
the public exporter. No production changes followed these checks.

| Check | Result |
| --- | --- |
| Octave numerical/editor-core suites | All 21 passed, including zero crossings, continuous controls and three optimization suites |
| Graph/edge/snapshot BIST | 9/9, 4/4 and 12/12 |
| Existing supported C exports | 167 strict C99 cases: 157 numeric models and ten API harnesses; worst scaled error 0 |
| Main event C gate | 45 cases: 43 numeric models, 392 channels, two API harnesses; worst scaled error 0 |
| Independent event edge gate | Seven cases: six numeric models, 30 channels, guard-overflow API; worst scaled error 0 |
| Nested hierarchy/event metadata gate | Fourteen cases: eleven numeric models, 76 channels, three API harnesses; worst scaled error 0 |
| Qt editor and exact generated sources | Retained graphics and actual Export C callbacks passed; two exact C exports, sixteen channels, worst scaled error 0 |

In total, 235 C cases compiled/executed with `-std=c99 -O2 -Wall -Wextra
-Werror`: 219 numerical models and sixteen API harnesses. New coverage includes
multi-level active/dormant ancestors, sampled/continuous mixes, state/output
policies, inherited Euler intervals, private source jumps, coincident clocks,
simultaneous guards, plateau memory, guard-subtraction overflow, chatter,
rollback/retry and independent instances. Qt tests use scoped dialog responses
to invoke the actual callback, including export from an inner view, cancellation,
option propagation and protected-file failures. This is callback-level Qt
verification, not a new native mouse/dialog inspection.

`Launch-Blocks.ps1 -SelfTest` ran through all numerical/C stages and Qt callbacks;
its execution handle became unavailable before a unified exit status or the
final Qt-exported C comparison was retained. The complete final `Test-Editor.ps1`
stage and explicit BIST were then rerun successfully with exit 0. The completed
checks establish the registered set; no uninterrupted full-command exit is
claimed for that first run. Local logs:

- `../archive/test-runs/octave-blocks-validation/event-c-20261114-full-gate.log`: main completed stages.
- `../archive/test-runs/octave-blocks-validation/event-c-20261114-final-stage-checks-v2.log`: final BIST
  and Qt/C stage, including both exact GUI exports. The first focused BIST
  invocation omitted the private-helper path; the successful rerun uses the
  same setup as the registered launcher.
- Earlier independent probes: `event-c-20261114-integration.log`,
  `event-c-20261114-edges.log`, `event-c-20261114-hierarchy.log` and
  `event-c-20261114-editor.log` in the same ignored directory.

Final Qt/C artifacts are under
`<TEMP>/octave-blocks-editor-44e692c07119424d9adabf7a79d218f7`.
Each C gate prints its own artifact directory in the main log. The public
support contract is [CODEGEN.md](CODEGEN.md); remaining advanced work and
reference limits are in [COMPATIBILITY_GAPS.md](COMPATIBILITY_GAPS.md).

## Optimization verification — 2026-11-13

The complete updated `Launch-Blocks.ps1 -SelfTest` passed: 21 Octave suites,
9 graph BIST, 4 edge-expansion BIST, 12 snapshot BIST, all 167 strict C99 cases,
and expanded Qt editor checks. Every channel of 157 compiled numeric models
matched Octave with worst scaled error 0; all ten C model API harnesses passed.

New tests cover old/unknown/partial metadata, exact historical graph/port order,
mixed numeric input queries and left limits, finite/shape failures and rollback,
and editor cache/dirty/graphics/wire behavior. The registered gate includes the
three `test_ob_performance_*` suites. The public event-export guard remains.

The local full-gate/BIST logs are in
`../archive/test-runs/octave-blocks-validation/performance-audit-20261113/`. C artifacts:
`<TEMP>/octave-blocks-codegen-a7307632e8f0436e9225ce7e064e689e`; Qt log:
`<TEMP>/octave-blocks-editor-fc58d1bebb2f48548702f9e0439b0918/editor.log`.
See [OPTIMIZATION_AUDIT.md](https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/OPTIMIZATION_AUDIT.md) for measured results and
[benchmarks/README.md](../tests/benchmarks/README.md) for reproducible timing comparisons.

The isolated publication branch `development/optimized-release`, based on `2ae43f3`
without the experimental C event-runtime changes, passed a fresh complete
`Launch-Blocks.ps1 -SelfTest` run with exit 0. This independently repeated all
21 suites, 25 BIST checks, 167 C cases and the expanded Qt editor checks; the
157 numerical models again had worst scaled error 0. Its local log is
`../archive/test-runs/octave-blocks-validation/optimization-publication-full-gate.log`; C artifacts:
`<TEMP>/octave-blocks-codegen-3ea941b1f7994c4fb328e6a595594de5`; Qt log:
`<TEMP>/octave-blocks-editor-6be2221a4eaa419cba4fa7f12428e4e6/editor.log`.

## Release verification — 2026-11-11

The documented, implemented feature set passed the complete application gate on
Windows with GNU Octave 11.3.0, GCC 15.2.0, and PowerShell 7.6.9. The supplemental
checks and live editor checks below also passed. This validates the exercised
cases; it does not establish full Simulink compatibility or every possible model.
The subsections below belong to this historical entry. The current gate is
`tests/Run-Tests.ps1`, described in [RELEASING.md](RELEASING.md).

### Results

| Check | Result |
| --- | --- |
| Full application gate: `Launch-Blocks.ps1 -SelfTest` | Exit 0; all 18 Octave suites, compiled-C checks and Qt editor checks passed |
| Supported C exports | 167 strict C99 compilation/execution cases: 157 numeric models and 10 API harnesses |
| C numerical comparison | Every exported numeric channel compared with Octave; worst observed scaled error 0, acceptance tolerance less than 1e-11 |
| C API behavior | Independent instances, external inputs, failures, retries, nested state, pending updates, clock timing and rollback passed |
| Supplemental C event inventory | `test_ob_c_event_inventory()` passed |
| Event-export analytical references | All 43 Octave fixture checks passed; two future C API specifications retained |
| Isolated event-math helper | Fresh populated and empty C harnesses compiled with warnings as errors and passed |
| PowerShell syntax | All four project PowerShell scripts parsed without errors |
| Live editor | Label/port selection, drag and wire updates, Undo, settings inspection and Run observed successfully |

C compilation used `-std=c99 -O2 -Wall -Wextra -Werror`. The event-math
harnesses test an unintegrated helper, separately from the 167 supported-export
cases. They do not prove event-enabled model export.

### Feature coverage

Each suite below passed in this run.

| Functionality exercised | Suite |
| --- | --- |
| Sources, finite values, matrix arithmetic, state and shortened final interval | `test_ob_run` |
| Connections, validation, editing, persistence and legacy model files | `test_ob_editor_core` |
| RK4, ode45, ode15s, stiff decay, discontinuities and matrix states | `test_ob_solvers` |
| Nested virtual subsystems and numbered ports | `test_ob_subsystems` |
| Root inputs, ZOH/linear interpolation and endpoint holds | `test_ob_inputs` |
| Independent rates, offsets, simultaneous updates and rate transitions | `test_ob_multirate` |
| Saturation, Dead Zone, Switch and matrix/equality cases | `test_ob_controls` |
| Resumable execution, independent copies, checkpoints, output reads and rollback | `test_ob_runtime` |
| Immutable metadata cache and legacy fallback equivalence | `test_ob_runtime_metadata` |
| Sampled enable/trigger modes, lazy initialization and state/output policies | `test_ob_conditional` |
| Joint parent/child continuous states, coupling and pause/reset | `test_ob_enabled_continuous` |
| Globally phased inner clocks, nested inactivity and skipped hits | `test_ob_enabled_multirate` |
| State-space and proper SISO transfer-function builders | `test_ob_linear_systems` |
| Recorded MATLAB builtin numeric comparisons | `test_ob_matlab_numeric` |
| Multiple Function returns, routing, hierarchy and shapes | `test_ob_multioutput` |
| Supported smooth algebraic components, convergence and rejection paths | `test_ob_algebraic` |
| Primitive guard localization, event history, solver cases and rollback | `test_ob_zero_crossings` |
| Continuous enable/trigger timing, plateaus and clock isolation | `test_ob_continuous_controls` |

`Test-Codegen.ps1` generated, compiled, executed and compared the supported C
models. `Test-Editor.ps1` exercised actual Qt callbacks, retained graphics,
selection ownership, drag/undo behavior and Run, including the continuous-control
example. The fixtures named `test_ob_multi_function.m` and
`test_ob_inner_clock_c_cases.m` are consumed by other suites; they are not
additional independent test suites.

In a fresh visible editor, clicking the Gain label highlighted its box; clicking
Time's output port selected Time. Dragging Gain moved its incident wires, and
Undo restored the diagram and cleared the unsaved marker. The settings dialog
displayed solver, tolerance, maximum-step and zero-crossing fields. Running the
default Time → Gain(2) → Scope model displayed the expected ramp from 0 at time 0
to 20 at time 10.

### Reproduce

Run the complete gate from the repository folder with PowerShell 7:

```powershell
./Launch-Blocks.ps1 -SelfTest
```

The launcher discovers standard Windows Octave installations. Supply
`-OctaveHome 'C:\path\to\Octave-11.3.0'` when needed. C checks require a C99
compiler; the scripts default to Octave's bundled GCC. The GUI checks require Qt
and run separately from the numerical CLI tests.

For supplemental checks, put the installed Octave/GCC bin directory on PATH and
run these commands from the repository folder:

```powershell
octave-cli --quiet --eval "addpath(pwd()); ob_setup('tests'); test_ob_c_event_inventory(); test_ob_event_codegen_cases(); test_ob_c_event_math('validation-out');"
gcc -std=c99 -O2 -Wall -Wextra -Werror validation-out/event_math.c -o validation-out/event_math.exe
./validation-out/event_math.exe
gcc -std=c99 -O2 -Wall -Wextra -Werror validation-out/event_math_empty.c -o validation-out/event_math_empty.exe
./validation-out/event_math_empty.exe
```

The helper writes standalone checks for the generated event-math operations.
`validation-out/` is ignored by Git. All commands must succeed; emitting source
alone is not a passing compiler or runtime test.

### Evidence retained locally

The scripts retained these artifact directories under the test machine's
temporary directory. They are not included in the repository:

- `<TEMP>/octave-blocks-codegen-c3937bfda51c438782dcc5aca5faf3b9`: generated C, expected/actual CSV traces, executables and manifest.
- `<TEMP>/octave-blocks-editor-df4bdf7403cf45a89115e1c67a7a58de`: Qt editor log.
- `<TEMP>/octave-blocks-supplemental-46bf057316f940e4944604eaabc82f5f`: fresh event-math C/executables and supplemental Octave log.

### Known limits at that time (superseded)

This list records 2026-11-11 and is out of date; event-enabled, adaptive
and `ode15s` C export have since been added. Current limits are in
[LIMITATIONS.md](LIMITATIONS.md).

- Event-enabled and continuous-control C model export remain unsupported and
  explicitly rejected before replacing an existing output file.
  `Test-EventCodegen.ps1` is an experimental future integration runner; its
  model exports and two event API harnesses have not passed compilation or
  execution. The 43 analytical fixtures run in Octave.
- Generated models use the supported static, real-double RK4 subset. Adaptive
  solver emission, arbitrary Octave-function translation, algebraic-loop C
  emission and deployment targets remain unfinished.
- The algebraic solver supports the smooth fixed-shape numeric components
  documented in [ALGEBRAIC.md](ALGEBRAIC.md), not general implicit DAEs.
  Automatic sample-time propagation, broader subsystem variants, additional
  signal types/toolboxes and Simulink model-file import/export remain gaps.
- Recorded MATLAB R2026b Update 1 results cover 26 single-output mappings,
  15 two-output cases, signed zero and rounding ties. This run checked the
  retained reference; it did not run a fresh MATLAB or Simulink comparison.
  The installed environment lacks a runnable Simulink engine.
- Event search needs an appropriate maximum step for oscillatory or multiple
  crossings. Custom functions must be deterministic; their external side
  effects cannot be rolled back.
- A Run is synchronous. Historical performance measurements in the performance
  documents are local measurements, not fresh benchmarks or universal guarantees.

See [CODEGEN.md](CODEGEN.md), [CONTINUOUS_CONTROLS.md](CONTINUOUS_CONTROLS.md),
[REFERENCE_EVIDENCE.md](REFERENCE_EVIDENCE.md) and
[ADVANCED_PLAN.md](https://github.com/ShannoonRuaaa/octave-blocks/blob/v1.0.0/doc/archive/ADVANCED_PLAN.md) for precise contracts and remaining work.
