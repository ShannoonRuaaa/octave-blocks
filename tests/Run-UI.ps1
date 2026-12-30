#Requires -Version 7
[CmdletBinding()]
param([string] $OctaveHome, [switch] $Benchmark, [switch] $LibraryOnly)
$ErrorActionPreference = 'Stop'
if (!$OctaveHome) {
    $OctaveHome = Get-ChildItem "$env:LOCALAPPDATA/Programs/GNU Octave","$env:ProgramFiles/GNU Octave" -Directory -ErrorAction SilentlyContinue |
        Where-Object Name -Match '^Octave-\d+\.\d+\.\d+$' |
        Sort-Object { [version]($_.Name -replace '^Octave-','') } -Descending |
        Select-Object -First 1 -ExpandProperty FullName
}
if (!$OctaveHome) { throw 'Pass -OctaveHome with the Octave installation directory.' }
if (!$LibraryOnly) {
    & "$PSScriptRoot/Test-Editor.ps1" -OctaveHome $OctaveHome -Benchmark:$Benchmark
}
$root = Split-Path $PSScriptRoot
$artifact = Join-Path $PSScriptRoot ('.artifacts/ui-' + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($artifact) | Out-Null
$log = Join-Path $artifact 'library.log'
$diary = $log.Replace('\','/').Replace("'","''")
$expression = @"
diary('$diary');
try
  ob_setup('tests'); test_ob_editor_library_matrix();
  diary off; exit(0);
catch err
  disp(err.message);
  for f=err.stack', disp([f.name ':' num2str(f.line)]); endfor
  diary off; exit(1);
end_try_catch
"@
$start = [Diagnostics.ProcessStartInfo]::new()
$start.FileName = Join-Path $OctaveHome 'mingw64/bin/octave-gui.exe'
$start.WorkingDirectory = $root
$start.UseShellExecute = $false
$start.CreateNoWindow = $true
$start.WindowStyle = 'Hidden'
foreach ($arg in @('--gui','--quiet','--eval',$expression)) { $start.ArgumentList.Add($arg) }
$child = [Diagnostics.Process]::Start($start)
if (!$child.WaitForExit(1800000)) {
    $child.Kill($true)
    throw "Qt library checks exceeded 30 minutes. See $log"
}
if (Test-Path $log) { Get-Content $log -Tail 12 }
if ($child.ExitCode -or !(Test-Path $log) -or
    !(Select-String -Path $log -Pattern '^PASS native:' -Quiet) -or
    !(Select-String -Path $log -Pattern '^PASS R2026b:' -Quiet)) {
    throw "Library verification incomplete. See $log"
}
Write-Output "Qt library checks passed. See $log"
