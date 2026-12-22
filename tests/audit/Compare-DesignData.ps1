#Requires -Version 7
param([string] $Octave = 'octave-cli', [string] $Matlab = 'matlab')
$ErrorActionPreference = 'Stop'
$folder = New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ('ob-design-' + [guid]::NewGuid()))
Write-Output "Reference logs in $folder"
Push-Location (Split-Path (Split-Path $PSScriptRoot))
try {
    $arguments = @('-batch', "addpath(fullfile(pwd,'tests')); test_simulink_stage5_matlab; test_simulink_stage6_matlab")
    if ($IsWindows) { $arguments = @('-wait') + $arguments }
    & $Matlab @arguments *> "$folder/matlab.log"
    if ($LASTEXITCODE) { throw "MATLAB failed. See $folder/matlab.log" }
    & $Octave -qf --eval "ob_setup('tests'); ob_simulink_setup(); test_simulink_stage5_octave; test_simulink_stage6_octave" *> "$folder/octave.log"
    if ($LASTEXITCODE) { throw "Octave failed. See $folder/octave.log" }
    $expected = @(Get-Content "$folder/matlab.log" | Where-Object { $_ -cmatch '^MATLAB_S[56] ' }) -creplace '^MATLAB_', ''
    $actual = @(Get-Content "$folder/octave.log" | Where-Object { $_ -cmatch '^OCTAVE_S[56] ' }) -creplace '^OCTAVE_', ''
    if ($expected.Count -ne 10 -or $actual.Count -ne 10) { throw 'Incomplete design data comparison' }
    for ($i = 0; $i -lt 10; $i++) {
        if ($expected[$i] -cne $actual[$i]) { throw "Expected $($expected[$i]), received $($actual[$i])" }
    }
    Write-Output 'All ten design data records matched at printed precision.'
} finally {
    Pop-Location
}
