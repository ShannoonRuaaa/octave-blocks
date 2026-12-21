# Security policy

Use [private vulnerability reporting](https://github.com/ShannoonRuaaa/octave-blocks/security/advisories/new)
when available. If GitHub disables that form, request a private contact
from the maintainer in a public issue without disclosing any vulnerability
details. Share the affected versions and reproduction only in private.

Octave Blocks runs code by design: Function blocks call Octave functions
named in the model, and the accelerator compiles generated C and loads it
into Octave. Open models and scripts only from sources you trust, as you
would an Octave script. Do report any way for a model file, the
accelerator cache or generated C to run code that a user would not
reasonably expect.

Fixes are made on `main` and released as described in
[RELEASING.md](../doc/RELEASING.md).
