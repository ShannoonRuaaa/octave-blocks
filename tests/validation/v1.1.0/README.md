# Octave Blocks 1.1.0 validation

Both clean clones and both archives used 9124c982dc0e06df94f56f53731e789d596a1a61.
The tag adds only this evidence. Local paths in the Windows reports are abbreviated.

- Windows, Octave 11.3.0, 34 stages passed including ACL checks and Qt.
  Both editor profiles passed. Two exported models matched across 16 channels.
- Ubuntu 26.04 under WSL2, Octave 11.3.0, 30 stages passed including POSIX checks.
- IDA required, acceleration enabled, zero unexpected skips on both platforms.
- Both package smoke tests passed, including compilation and registry restoration.
- The extracted ZIP opened the Qt editor and passed basic, conditional, multirate,
  control and continuous control example assertions. Both license files matched Git.

Reference accuracy runs separately in CI. See NEWS for known limitations.
