# Octave Blocks 1.0.1 validation

Commit `6a98d790f8f32d7fad4f807f697990701300d670` was tested and packaged on 2026-12-21. The next commit adds only this evidence, excluded from release archives.

Both fresh clones used GNU Octave 11.3.0 and GCC 15.2.0 with IDA required and acceleration enabled. The stage logs contained no skipped checks.

- Windows passed all 23 stages, including the Qt editor and launcher. The source hashes stayed unchanged. The manifest and smoke report use placeholders for local Windows paths.
- Ubuntu 26.04 in WSL2 passed all 21 Linux stages.
- Both platforms passed 83 accelerator cases and 514 combined generated C cases. The 242 standalone model comparisons had a worst scaled error of 3.33e-16.
- The reference suites used recorded data. They retain 29 documented delay and integrator differences, three Rate Transition differences and five benchmark differences from Simulink.

The package smoke tests used the same tarball and verified installation, simulation, model format, command API, generated C, acceleration, unloading, uninstall and registry restoration. The extracted ZIP passed startup and five example checks, including continuous control with its supplied solver options. The license files matched the source.
