#Requires -Version 7
[CmdletBinding()]
param([string] $Octave = 'octave-cli', [string] $Matlab = 'matlab')
$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot)
$output = New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ('ob-audit-' + [guid]::NewGuid()))
Write-Output "Audit files in $output"
$folder = $output.FullName.Replace('\','/').Replace("'","''")
$setup = "addpath(fullfile(pwd,'tests'),fullfile(pwd,'tests','audit','solver'),fullfile(pwd,'tests','audit','scaling'));"
$checks = "audit_solver('$folder/solver.mat'); audit_scaling('$folder/scaling.mat');"
Push-Location $root
try {
    $argsMat = @('-batch', "$setup test_simulink_stages1_2_matlab; test_simulink_stage3_matlab; test_simulink_stage4_matlab; $checks")
    if ($IsWindows) { $argsMat = @('-wait') + $argsMat }
    & $Matlab @argsMat *> "$output/matlab.log"
    if ($LASTEXITCODE) { throw "MATLAB failed. See $output/matlab.log" }
    & $Octave -qf --eval "ob_setup('simulink'); $setup test_simulink_stages1_2_octave; test_simulink_stage3_octave; test_simulink_stage4_octave; $checks" *> "$output/octave.log"
    if ($LASTEXITCODE) { throw "Octave failed. See $output/octave.log" }
    $ref = @(Get-Content "$output/matlab.log" | Where-Object { $_ -cmatch '^MATLAB_' }) -creplace '^MATLAB_', ''
    $actual = @(Get-Content "$output/octave.log" | Where-Object { $_ -cmatch '^OCTAVE_' }) -creplace '^OCTAVE_', ''
    if ($ref.Count -ne 19 -or $actual.Count -ne 19) { throw 'Incomplete API comparison' }
    for ($i = 0; $i -lt 19; $i++) {
        if ($ref[$i] -cne $actual[$i]) { throw "API difference between $($ref[$i]) and $($actual[$i])" }
    }
    Write-Output 'All 19 API records, solver traces and scaling checks passed.'
} finally {
    Pop-Location
}
