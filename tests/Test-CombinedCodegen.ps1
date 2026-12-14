#Requires -Version 7
[CmdletBinding()]
param(
    [string] $OctaveHome,
    [string] $Compiler,
    [string] $OutputDirectory,
    [switch] $AdvancedOnly,
    [ValidateRange(1,4)] [int] $Workers = 2
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if (-not $OctaveHome) {
    $searchRoots = @(
        (Join-Path $env:LOCALAPPDATA 'Programs\GNU Octave'),
        (Join-Path $env:ProgramFiles 'GNU Octave')
    )
    $installations = @(foreach ($root in $searchRoots) {
        if (Test-Path -LiteralPath $root) {
            Get-ChildItem -LiteralPath $root -Directory |
                Where-Object { $_.Name -match '^Octave-\d+\.\d+\.\d+$' }
        }
    })
    $installations = @($installations | Sort-Object {
        [version] ($_.Name -replace '^Octave-', '')
    } -Descending)
    if ($installations.Count -eq 0) { throw 'Supply -OctaveHome with an Octave installation.' }
    $OctaveHome = $installations[0].FullName
}
$binRoot = Join-Path $OctaveHome 'mingw64\bin'
$octaveExecutable = Join-Path $binRoot 'octave-cli.exe'
if (-not (Test-Path -LiteralPath $octaveExecutable)) { throw "Octave not found: $octaveExecutable" }
if (-not $Compiler) { $Compiler = Join-Path $binRoot 'gcc.exe' }
if (-not (Test-Path -LiteralPath $Compiler)) { throw "C compiler not found: $Compiler" }
if (-not $OutputDirectory) {
    $OutputDirectory = Join-Path (Join-Path $PSScriptRoot '.artifacts') ('octave-blocks-event-edges-' + [guid]::NewGuid().ToString('N'))
}
[IO.Directory]::CreateDirectory($OutputDirectory) | Out-Null
$artifactRoot = (Resolve-Path -LiteralPath $OutputDirectory).Path
$octaveSource = (Split-Path -Parent $PSScriptRoot).Replace('\', '/').Replace("'", "''")
$octaveArtifacts = $artifactRoot.Replace('\', '/').Replace("'", "''")
$eventEdgesPreviousPath = $env:PATH
try {
    $env:PATH = $binRoot + [IO.Path]::PathSeparator + (Split-Path -Parent $Compiler) + [IO.Path]::PathSeparator + $env:PATH
    $advanced = if ($AdvancedOnly) { 'true' } else { 'false' }
    & $octaveExecutable --quiet --eval "addpath('$octaveSource'); ob_setup('tests'); test_ob_combined_codegen('$octaveArtifacts',false,$advanced);"
    if ($LASTEXITCODE -ne 0) { throw 'Combined control C preparation failed.' }
    $cases = @(Get-Content -LiteralPath (Join-Path $artifactRoot 'combined-manifest.json') -Raw | ConvertFrom-Json)
    # Each worker owns its binary and output. Reject collisions before starting.
    if (!$cases.Count -or @($cases.name | Sort-Object -Unique).Count -ne $cases.Count) {
        throw 'Combined control manifest must contain unique cases.'
    }
    $completed = @($cases | ForEach-Object -Parallel {
        Set-StrictMode -Version Latest
        $ErrorActionPreference = 'Stop'
        $case = $_
        $artifactRoot = $using:artifactRoot
        $Compiler = $using:Compiler
        $source = Join-Path $artifactRoot $case.source
        $binary = Join-Path $artifactRoot ($case.name + '.exe')
        $arguments = @('-std=c99', '-O2', '-Wall', '-Wextra', '-Werror')
        if ($case.standalone) { $arguments += '-DOB_STANDALONE' }
        $arguments += @($source, '-lm', '-o', $binary)
        & $Compiler @arguments | Out-Host
        if ($LASTEXITCODE -ne 0) { throw "Combined control compilation failed for $($case.name)" }
        $output = & $binary
        if ($LASTEXITCODE -ne 0) { throw "Generated combined control executable failed for $($case.name)" }
        if ($case.standalone) {
            $output | Set-Content -LiteralPath (Join-Path $artifactRoot ($case.name + '.csv')) -Encoding utf8NoBOM
        } else { $output | Out-Host }
        $case.name
    } -ThrottleLimit $Workers)
    # A terminating worker error can be nonterminating in the parent pipeline.
    if ($completed.Count -ne $cases.Count) {
        throw "Completed $($completed.Count) of $($cases.Count) combined control cases."
    }
    & $octaveExecutable --quiet --eval "addpath('$octaveSource'); ob_setup('tests'); test_ob_combined_codegen('$octaveArtifacts',true);"
    if ($LASTEXITCODE -ne 0) { throw 'Generated combined control C differs from Octave.' }
    Write-Output "Combined control code generation verification passed. Artifacts: $artifactRoot"
} finally { $env:PATH = $eventEdgesPreviousPath }
