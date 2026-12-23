# Octave Blocks 1.1.0 candidate verification

The combined source revision is `ba48be8ff92c5915829581e49e79f8ff77fc88b3`.
Use the [checksums](SHA256SUMS.txt) in this directory for this build.
The parent directory records the earlier routing candidate.

- All 24 Windows stages passed with unchanged source, including the Qt
  editor and both compiler paths. See [manifest](windows-manifest.json).
- All 22 [Linux stages](linux-summary.txt) passed on Octave 11.3.0.
  The hosted job left OB_REQUIRE_IDA unset. The ode15s agreement suite
  exercised 16 models with zero scaled error on both compiled paths.
- Each compiler path on each platform matched all 899 accepted engine cases
  bit for bit. Timings are diagnostic.
- The same tarball passed installation, generated C, acceleration and
  removal on [Windows](smoke-windows.json) and [Linux](smoke-linux.json).
  The extracted ZIP passed startup and the oscillator example.
- The additional routing suite passed 236 checks, including 38 C exports.
  The maintenance clock regression also passed.

[Linux gate](https://github.com/ShannoonRuaaa/octave-blocks/actions/runs/51308081636) ·
[Simulink accuracy](https://github.com/ShannoonRuaaa/octave-blocks/actions/runs/51308088714) ·
[Qt editor](https://github.com/ShannoonRuaaa/octave-blocks/actions/runs/51308077913) ·
[Release checks](https://github.com/ShannoonRuaaa/octave-blocks/actions/runs/51308078067)

Local paths in the reports have been shortened to filenames.
