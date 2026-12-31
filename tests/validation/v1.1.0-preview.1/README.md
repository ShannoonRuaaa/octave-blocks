# Octave Blocks 1.1.0-preview.1 validation

The tested and packaged revision is `055a03631dfd0792b940002a6f72744496fbe8a1`.
The following evidence-only commit preserves the original archive checksums.
Git excludes this directory from source archives.

Both fresh clones used Octave 11.3.0 with SUNDIALS IDA required,
acceleration enabled and the recorded reference files. The Windows
manifest and smoke report use placeholders for local installation paths.

- Windows passed 32 of 32 stages with unchanged source. The Qt editor
  covered 126 library entries and 784 clickable parts. All 76 saved
  models reproduced their outputs. The C checks covered 239 standalone
  models and 514 combined cases.
- Ubuntu 26.04 under WSL2 passed 30 of 30 stages with four workers in
  the pinned Octave image. The system Octave 11.1.0 lacked IDA and
  failed the initial attempt. The Linux evidence here covers the full
  replacement run. The independent [Linux CI run](https://github.com/ShannoonRuaaa/octave-blocks/actions/runs/52158404461)
  passed on the same revision.
- Both compilers on each platform produced 931 bit-identical accepted
  cases. The Windows accelerator log explicitly reports two skips for
  the POSIX cache ownership test, one per compiler. The same test passed
  twice on Linux, rejecting both the shared directory and the planted
  file. No other tests reported skips.
- The [Simulink comparison](https://github.com/ShannoonRuaaa/octave-blocks/actions/runs/52157676004)
  recorded 1,363 matches, 103 documented differences and 40 matching
  errors in 1,506 cases with zero results over tolerance. Two separate
  ode45 workspace probes differ by about 0.0001 at a requested output
  grid containing 0.41 s. See [adaptive output times](../../../doc/MULTIRATE.md#adaptive-output-times).

The original tarball passed isolated installation, simulation, model
round trips, command API, generated C, acceleration, unloading,
uninstallation and registry restoration on both platforms. The extracted
ZIP opened the Qt editor and ran the basic, conditional, multirate,
control and continuous control examples. LICENSE and LICENSES/MIT.txt
matched the checkout. Both archive hashes matched SHA256SUMS.txt.
