#Requires -Version 7
[CmdletBinding()]
param([string] $OctaveHome, [switch] $Benchmark)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if (-not $OctaveHome) {
    $roots = @((Join-Path $env:LOCALAPPDATA 'Programs\GNU Octave'), (Join-Path $env:ProgramFiles 'GNU Octave'))
    $installations = @(foreach ($root in $roots) {
        if (Test-Path -LiteralPath $root) {
            Get-ChildItem -LiteralPath $root -Directory |
                Where-Object { $_.Name -match '^Octave-\d+\.\d+\.\d+$' }
        }
    })
    $installations = @($installations | Sort-Object { [version] ($_.Name -replace '^Octave-', '') } -Descending)
    if ($installations.Count -eq 0) { throw 'Supply -OctaveHome with an Octave installation.' }
    $OctaveHome = $installations[0].FullName
}
$executable = Join-Path $OctaveHome 'mingw64\bin\octave-gui.exe'
if (-not (Test-Path -LiteralPath $executable)) { throw "Octave GUI runtime not found: $executable" }
if ([Diagnostics.Process]::GetCurrentProcess().SessionId -eq 0) {
    throw ('The Qt editor stage needs a signed-in desktop session, but it was started in session 0 ' +
        '(for example over SSH or as a service), where the Octave GUI waits forever. ' +
        'Run it from a terminal on the desktop or an interactive (/IT) scheduled task.')
}
# A fresh Octave installation opens its first-run "Welcome to GNU Octave" wizard
# before running --eval and waits for clicks; finishing it writes octave-gui.ini.
$firstRunRemedy = "Start the Octave GUI once (the GNU Octave (GUI) Start menu entry, or & '$executable' --gui), " +
    'finish the wizard so it saves its settings file, then rerun this stage.'
$guiSettings = Join-Path $env:APPDATA 'octave\octave-gui.ini'
if (-not (Test-Path -LiteralPath $guiSettings)) {
    throw ("Octave has no GUI settings file ($guiSettings), so it would open its first-run " +
        '"Welcome to GNU Octave" wizard and wait instead of running the editor tests. ' + $firstRunRemedy)
}
$artifactDirectory = Join-Path (Join-Path $PSScriptRoot '.artifacts') ('octave-blocks-editor-' + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($artifactDirectory) | Out-Null
$logFile = Join-Path $artifactDirectory 'editor.log'
$octaveLog = $logFile.Replace('\', '/').Replace("'", "''")
$repositoryRoot = Split-Path -Parent $PSScriptRoot
$source = $repositoryRoot.Replace('\', '/').Replace("'", "''")
$exportDirectory = Join-Path $artifactDirectory 'event-exports'
$octaveExports = $exportDirectory.Replace('\', '/').Replace("'", "''")
$extra = ''
if ($Benchmark) { $extra = 'benchmark_ob_editor_ui([10 40],6);' }
$expression = @"
addpath('$source'); ob_setup('tests'); diary('$octaveLog');
try
  test_ob_editor_graphics();
  addpath(fullfile('$source','tests','audit'));
  test_ob_hybrid_editor(); test_ob_raspi_editor(); test_ob_raspi_panel();
  test_ob_editor_advanced(); test_ob_editor_event_export('$octaveExports');
  test_ob_editor_library_matrix(); $extra
  diary off; exit(0);
catch err
  disp(err.message);
  for frame=err.stack', disp([frame.name ':' num2str(frame.line)]); endfor
  diary off; exit(1);
end_try_catch
"@
$start = [Diagnostics.ProcessStartInfo]::new()
$start.FileName = $executable
$start.UseShellExecute = $false
$start.CreateNoWindow = $true
$start.WindowStyle = 'Hidden'
$start.WorkingDirectory = $repositoryRoot
foreach ($argument in @('--gui', '--quiet', '--eval', $expression)) { $start.ArgumentList.Add($argument) }
$child = [Diagnostics.Process]::Start($start)
# Fallback for a settings file that exists but still leads to the (English) wizard.
while (-not $child.WaitForExit(1000)) {
    $child.Refresh()
    if ($child.MainWindowTitle -like 'Welcome to GNU Octave*') {
        Stop-Process -Id $child.Id -Force -ErrorAction SilentlyContinue
        throw ('Octave opened its first-run "Welcome to GNU Octave" wizard instead of running the editor tests. ' +
            $firstRunRemedy)
    }
}
$child.WaitForExit()
if (Test-Path -LiteralPath $logFile) { Get-Content -LiteralPath $logFile }
if ($child.ExitCode -ne 0) { throw "Qt editor verification failed (exit $($child.ExitCode)). Log: $logFile" }
$compiler = Join-Path $OctaveHome 'mingw64\bin\gcc.exe'
$cli = Join-Path $OctaveHome 'mingw64\bin\octave-cli.exe'
if (-not (Test-Path -LiteralPath $compiler)) { throw "C compiler not found: $compiler" }
$editorPreviousPath = $env:PATH
try {
    $env:PATH = (Split-Path -Parent $compiler) + [IO.Path]::PathSeparator + $env:PATH
    $exports = @(Get-Content -LiteralPath (Join-Path $exportDirectory 'editor-event-manifest.json') -Raw | ConvertFrom-Json)
    foreach ($export in $exports) {
        $modelSource = Join-Path $exportDirectory $export.source
        $binary = Join-Path $exportDirectory ($export.name + '.exe')
        & $compiler -std=c99 -O2 -Wall -Wextra -Werror -DOB_STANDALONE $modelSource -lm -o $binary
        if ($LASTEXITCODE -ne 0) { throw "Qt-exported C compilation failed: $($export.name)" }
        $output = & $binary
        if ($LASTEXITCODE -ne 0) { throw "Qt-exported C execution failed: $($export.name)" }
        $output | Set-Content -LiteralPath (Join-Path $exportDirectory ($export.name + '.csv')) -Encoding utf8NoBOM
    }
    & $cli --quiet --eval "addpath('$source'); ob_setup('tests'); test_ob_editor_event_export('$octaveExports',true);"
    if ($LASTEXITCODE -ne 0) { throw 'Qt-exported C differs from Octave.' }
} finally { $env:PATH = $editorPreviousPath }
Write-Output "Qt editor verification passed. Artifacts: $artifactDirectory"
