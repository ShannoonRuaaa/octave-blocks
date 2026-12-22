# Benchmarks and measurements

## Selective native RK4 compared with Peico

Use the Peico setup below and run `bench_recheck.m` in its scratch folder.
In the same Octave session run `benchmark_ob_native (5)` after adding
the Octave Blocks paths with `ob_setup ('tests')`. The matching Peico
cases are 1, 4 and 3. Case 4 includes the same negative Gain as Octave
Blocks. Case 3 adds 20 unlogged Gains of 1.01 in series from position.
Both engines evaluate all 24 blocks. One signal is recorded at all 2,001
points. Maximum absolute errors were below 1.52e-9 on both oscillators
and 3.10e-11 on first-order feedback.

Windows, Octave 11.3.0, GCC 15.2, Peico ff79b74. Median public API
milliseconds over five runs after warmup in one process.

| Model | Peico | Native, plan rebuilt | Native, plan reused |
| --- | ---: | ---: | ---: |
| Oscillator | 6.70 | 9.63 | 1.34 |
| First-order feedback | 7.88 | 10.08 | 1.10 |
| Oscillator plus 20 gains | 24.87 | 18.54 | 1.73 |

Peico prepares its model on every call. For the rebuilt column we evict
the one-entry plan cache with a different model before starting the timer.
All timings exclude compiling the modules. The initial Octave Blocks
build took 6.12 seconds in a separate session. Times vary with machine
load. These tests cover small scalar RK4 diagrams only.

On the expanded oscillator the double signal matrix occupies 16,008 bytes
for one channel versus 384,192 for all 24. This comparison excludes time
vectors, model storage and other process memory.

## RK4 comparison with Peico and Octalink

Run `ob_setup ('tests'); report = benchmark_ob_rk4 (5);` from the root.
This needs a MEX compiler for the C mode. The report includes all timed
samples and maximum absolute error. For the other engines, copy the
scripts in `peers/` to separate scratch folders outside the repository.
Follow the Octalink instructions there. For Peico, clone
[Peico](https://github.com/carlosperezco/peico) into `source` next to
`run_peico.ps1` and `bench_peico.m`, check out the revision in the script,
then run `./run_peico.ps1` in PowerShell. Neither peer is a dependency.

The models solve x'' = -x starting at (1, 0) and x' = 1 - x starting at
zero. Compare all 2,001 samples of x against cos(t) and 1 - exp(-t)
respectively, using classical RK4 on 0 to 20 with step 0.01. Every mode
had maximum absolute error below 1.52e-9 and 3.10e-11 respectively.

Median milliseconds of five calls after one warmup on the same Windows
host using Octave 11.3.0 and GCC 15.2, December 15, 2026.

| Implementation | Oscillator | First order |
| --- | ---: | ---: |
| [Peico ff79b74](https://github.com/carlosperezco/peico/tree/ff79b74bb5184833b120de09730231f5e0a31663), C++ | 11.47 | 11.22 |
| Octave Blocks 20c6717, cached C | 19.96 | 19.20 |
| Octave Blocks 20c6717, generated Octave | 199.17 | 180.79 |
| [Octalink 17bf15a](https://github.com/Foadsf/octalink/tree/17bf15a5c6a9594e8d81b10a3ea4d855c1082eaa), Python | 386.65 | 367.65 |
| Octalink, generated Octave kernel alone | 1478.05 | 1117.81 |
| Octalink, Octave API including process startup and CSV | 2538.27 | 2661.06 |
| Octave Blocks 20c6717, default interpreter | 3876.59 | 4338.42 |

These are small workloads under varying host load. The public APIs return
different amounts of data. Octave Blocks logs all block outputs and the
timer includes extracting the scalar column with `cell2mat`. The peers
log a single sink. Octave Blocks uses a separate negative gain for the
first-order feedback while both peers use a signed sum. The standalone
Octalink kernel row excludes the Python host, CSV and startup. Times
exclude initial compilation and plotting. They do not predict cold starts,
stiff models or editor responsiveness.

Profiling the compiled path exposed repeated file access for cache keys.
An alternating A/B/B/A check compared a255a98 with 20c6717 on the
oscillator. Each process discarded one warmup and measured ten calls.
Compiled run medians including numeric column extraction were 35.0, 16.4,
16.9 and 33.4 ms. Separately calling `ob_scope_data (result, 4)` took
298.1, 9.0, 8.6 and 277.3 ms. The first change uses in-memory binary
serialization. The second packs real double scalars in one operation.

The [shared engine benchmark set](#shared-engine-benchmark-set-2026-11-21) at the end
of this file is the current one. The sections before it record earlier
measurements.

## Optimization measurements (2026-11-13)

`optimization-20261113.json` contains the recorded timing samples, analytical
checksums, CPU times, integration steps and event counts used in
[OPTIMIZATION_AUDIT.md](../../doc/archive/OPTIMIZATION_AUDIT.md). Version 1 is baseline `8aeec48`;
version 2 is the optimized source. The baseline's benchmarked runtime, graph,
input and editor files also match the published `2ae43f3` release. Use that public
commit as the reproduction baseline; `8aeec48` identifies the original local
measurement checkout. The optimized production files on `development/optimized-release`
are identical to the measured development version.

Three rounds alternate A/B/B/A and B/A/A/B, giving six samples for each version
and workload. The comparison scripts clear functions and assert the loaded
source path between versions. Runtime cases warm up before every timed run.
UI cases warm up both versions initially, create fresh hidden figures, and
exclude initial figure creation/drawing from each twelve-click measurement.

Use a fresh Octave process and two source directories. For example, in Octave:

```octave
baseline_source = '/path/to/baseline';
optimized_source = '/path/to/optimized';
output_directory = fullfile (optimized_source, 'validation-out');
run (fullfile (optimized_source, 'benchmarks', 'compare_runtime.m'));
```

Run `compare_ui.m` the same way under Octave's Qt GUI runtime. The figures are
hidden and cleaned up. For a focused runtime check, set `comparison_cases` to
a subset such as `{'sampled','input100000'}` before running the script.

For simpler measurements in separate processes, use
`benchmark_ob_optimizations(source, output_json, repetitions)` from the optimized
source directory. Separate-process wall times showed substantial drift on the
test machine, so the final report uses the interleaved measurements instead.
Avoid concurrent tests or benchmarks. Small differences and these few models
do not establish universal speed guarantees.

## PR #2 audit measurements

`pr2-audit-20261116-ui.json` retains all 36 same-process motion samples, their
order, source SHA256 hashes and summary. Version labels identify the exact
`39fc357` editor and the final working-tree editor. The candidate source hash
identifies the measured file independently of its later Git commit.

Use `benchmark_ob_editor_drag([10 40 100],12,1)` under Qt for these workloads.
For comparisons, load only the baseline `octave_blocks.m` from an isolated
directory, keep the shared benchmark/helper path available, close its figures,
clear functions and assert `which('octave_blocks')` whenever switching sources.
Use the recorded three ABBA/BAAB rounds, including each helper's warmup, rather
than comparing two long-running processes. Repeat with the updated source.
Capture every returned sample, including stalls. Small diagrams had overhead
in the recorded run; these measurements are not a universal gain claim.

`pr2-audit-20261116-codegen.json` records an isolated adjacency overlay comparison
and the printed sample precision. It shows an indexing improvement but no
material total generation gain. The overlay isolates indexing from the event,
input and UI changes; it does not benchmark the whole PR as one transformation.
See [PR2_AUDIT.md](../../doc/archive/PR2_AUDIT.md) for findings and measured scope.

## Shared engine benchmark set (2026-11-21)

[ob_benchmark_models.m](ob_benchmark_models.m) defines nine cases used by the
interpreter benchmark, the accelerator benchmark and the recorded Simulink
timings: `oscillator_rk4`, `oscillator_ode45`, `dde_rk4`, `dde_ode45`,
`mackey_rk4`, `mackey_ode45` (its production term is the `.m` Function
[ob_bench_mackey_term.m](ob_bench_mackey_term.m)), `control_zc_ode45`,
`conditional_rk4` and `linear10_rk4`. Run from the repository root after
`addpath (pwd ()); ob_setup ('tests');`, which puts this folder, `inst/` and
`examples/` on the path.

### Interpreter

`benchmark_ob_engine (SOURCE)` times the nine cases for one source tree.
`benchmark_ob_engine ({TREE1, TREE2, ...}, 'rounds', N, 'output', FILE)`
interleaves any number of source trees in one Octave process: with two trees
each round runs them A B B A (B A A B in even rounds), with three or more in
the order 1 2 ... n n ... 2 1, clearing functions and rebuilding the
path before every run. Use several rounds: on a shared machine single-round
ratios moved by up to about 0.15 (`conditional_rk4` read 1.10 in one round and
1.01 over three).

Each run is fingerprinted. The fingerprint walks every numeric and logical
value of `flat_values`, including conditional snapshots, together with a
structure signature, the output times, the integration steps and the event
times. Fields named in `'ignore_fields'` (default `runtime_info` and
`options`, which are configuration) are left out. The report gives median wall
times, ratios, the geometric-mean speedup and whether the versions were
bit-identical.

The 2026-11 speed-up measurements are archived in
[RUNTIME_PERFORMANCE.md](../../doc/archive/RUNTIME_PERFORMANCE.md).

### Accelerator

`benchmark_ob_accelerator (repeats, FILE)` compiles each case into a fresh
temporary cache, reports export and compile time separately, interleaves
interpreted and accelerated runs (A B B A) and takes the median of `repeats`
warm accelerated calls. When `simulink-benchmark-reference.json` exists it
adds Simulink's recorded `sim()` times and the largest difference from
Simulink's outputs. Eight of the nine cases are accelerated
(`control_zc_ode45`, ode45 with zero crossings, stays interpreted). For
figures with at least five samples, run it in several separate Octave
processes (each records its raw samples) and combine the reports with
`summarize_accelerator (RUNS, ENVIRONMENT, OUTPUT)`; the 2026-11-30
measurement in [accelerator-20261130/](accelerator-20261130/) and
[CODEGEN.md](../../doc/CODEGEN.md#accelerated-simulation) was made that way.
