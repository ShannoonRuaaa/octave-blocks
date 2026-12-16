# Octalink local comparison

Use Windows PowerShell in this directory. Python 3.13.17, NumPy 2.5.5, GNU Octave 11.3.0. The repository checkout and virtual environment are local dependencies only. To reproduce in a fresh folder with bench.py, use

~~~powershell
git clone https://github.com/Foadsf/octalink.git source
git -C source checkout --detach 17bf15a5c6a9594e8d81b10a3ea4d855c1082eaa
py -3.13 -m venv .venv
.venv/Scripts/python.exe -m pip install numpy==2.5.5 PyQt6 matplotlib
$env:OCTALINK_OCTAVE="$env:LOCALAPPDATA/Programs/GNU Octave/Octave-11.3.0/mingw64/bin/octave-cli.exe"
.venv/Scripts/python.exe -u bench.py | Tee-Object results.txt
~~~

Python and Octave API timings include validation and simulation with a single Scope. Octave API launches its own process and exchanges CSV files on every invocation. The kernel measurement directly calls the same exported ol_run function, preserving its own progress messages, bypassing plotting, startup, generation and disk export. API rows show median seconds, final x, maximum error and all seconds including the first warmup. Kernel rows omit the warmup in their list. The generated files and unmodified upstream checkout remain separate from Octave Blocks.
