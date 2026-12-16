# From comparison/peico, after cloning https://github.com/carlosperezco/peico into source
# and checking out ff79b74bb5184833b120de09730231f5e0a31663.
param([string] $Bin = "$env:LOCALAPPDATA/Programs/GNU Octave/Octave-11.3.0/mingw64/bin")
$ErrorActionPreference = "Stop"
$oldPath = $env:PATH
Push-Location $PSScriptRoot
try {
    $env:PATH = "$Bin;$oldPath"
    Set-Location source/src
    $files = (Get-ChildItem engine/*.cc).FullName
    & "$Bin/mkoctfile.exe" -o __peico_sim__.oct __peico_sim__.cc @files
    if ($LASTEXITCODE) { throw "Peico compilation failed" }
    Set-Location $PSScriptRoot
    & "$Bin/octave-cli.exe" -qf bench_peico.m
    if ($LASTEXITCODE) { throw "Peico validation failed" }
} finally {
    Pop-Location
    $env:PATH = $oldPath
}
