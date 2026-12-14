# Security policy

Report a vulnerability privately with GitHub's
[private vulnerability reporting](https://github.com/ShannoonRuaaa/octave-blocks/security/advisories/new)
rather than in a public issue. Include the Octave Blocks version or commit,
the Octave version, the operating system and a minimal reproduction.

Octave Blocks runs code by design: Function blocks call Octave functions
named in the model, and the accelerator compiles generated C and loads it
into Octave. Open models and scripts only from sources you trust, as you
would an Octave script. Do report any way for a model file, the
accelerator cache or generated C to run code that a user would not
reasonably expect.

Fixes are made on `main` and released as described in
[RELEASING.md](../doc/RELEASING.md).
