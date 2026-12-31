#Requires -Version 7
[CmdletBinding()]
param([string] $OctaveHome, [ValidateRange(1,4)] [int] $Workers = 2, [string[]] $Stages)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $OctaveHome) {
    $roots = @((Join-Path $env:LOCALAPPDATA 'Programs/GNU Octave'), (Join-Path $env:ProgramFiles 'GNU Octave'))
    $installed = @(foreach ($directory in $roots) {
        if (Test-Path -LiteralPath $directory) {
            Get-ChildItem -LiteralPath $directory -Directory | Where-Object Name -Match '^Octave-\d+\.\d+\.\d+$'
        }
    }) | Sort-Object { [version]($_.Name -replace '^Octave-','') } -Descending
    if (-not $installed) { throw 'Supply -OctaveHome with your GNU Octave installation.' }
    $OctaveHome = $installed[0].FullName
}
$bin = Join-Path $OctaveHome 'mingw64/bin'
$cli = Join-Path $bin 'octave-cli.exe'
if (-not (Test-Path -LiteralPath $cli)) { throw "Octave not found: $cli" }
# A gate must exercise the accelerator; the variable is only for running
# individual suites on machines where MEX files cannot load.
if ($env:OB_SKIP_ACCELERATOR) {
    throw "OB_SKIP_ACCELERATOR is set ('$env:OB_SKIP_ACCELERATOR'). The stage runner checks the accelerator; unset it and run again."
}
# The Windows Octave installer ships SUNDIALS IDA, so the ode15s checks must
# run here: with OB_REQUIRE_IDA set, a missing IDA fails the stage instead of
# skipping it. Only the stage processes get the variable.
$requireIda = '1'
$engineFuzzCount = '300'
# OB_REFERENCE_DIR is an opt-in override of tests/reference (see
# tests/ob_test_reference.m); release gates run with it unset. The stage
# processes inherit it, so the manifest records it (null when unset).
$referenceDirectory = if ($env:OB_REFERENCE_DIR) { [string]$env:OB_REFERENCE_DIR } else { $null }
# OB_ACCURACY_LOG (opt-in, tests/ob_test_accuracy.m) makes the reference
# suites log each compared case; recorded as AccuracyLog (null when unset).
$accuracyLog = if ($env:OB_ACCURACY_LOG) { [string]$env:OB_ACCURACY_LOG } else { $null }
# Scratch and package tests build executable modules beneath the gate.
# A checkout (or the system temp directory) can have shared write grants.
$run = Join-Path $env:LOCALAPPDATA ('octave-blocks/verification/gate-' + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($run) | Out-Null
$definitions = @(
    @{Name='block-library'; Code='test_ob_125_features(); test_ob_patch_builders(); test_ob_raspi_run();'},
    @{Name='block-parity'; Code='test_ob_50_simulink_blocks();'},
    @{Name='solver-exports'; Code='ob_release_audit("exports");'},
    @{Name='hybrid-clocks'; Code='ob_release_audit("clocks");'},
    @{Name='adaptive-output'; Code='ob_release_audit("adaptive");'},
    @{Name='state-crossings'; Code='ob_release_audit("crossings");'},
    @{Name='design-data'; Code='ob_release_audit("design");'},
    @{Name='model-contracts'; Code='ob_release_audit("contracts");'},
    @{Name='engine'; Code='test_ob_run(); test_ob_scope_csv(); test_ob_editor_core(); test_ob_user_guide(); test_ob_solvers(); test_ob_subsystems(); test_ob_inputs(); test_ob_multirate(); test_ob_controls(); test_ob_runtime(); test_ob_runtime_metadata();'},
    @{Name='conditional'; Code='test_ob_conditional(); test_ob_enabled_continuous(); test_ob_enabled_multirate(); test_ob_combined_controls(); test_ob_nested_reset();'},
    @{Name='events'; Code='test_ob_zero_crossings(); test_ob_continuous_controls();'},
    @{Name='systems'; Code='test_ob_linear_systems(); test_ob_analysis(); test_ob_matlab_numeric(); test_ob_multioutput(); test_ob_algebraic(); test_ob_delay_integrator(); test_ob_delay_matlab();'},
    @{Name='performance'; Code='test_ob_performance_graph(); test_ob_performance_metadata(); test_ob_performance_events(); test_ob_runtime_fast_paths();'},
    @{Name='audit'; Code='test_ob_codegen_metadata(); test_ob_codegen_adjacency(); test_ob_builtin_controls(); test_ob_transfer_builtin(); test_ob_dmperm_order(); test_ob_advanced_simulink(); test_ob_c_event_inventory(); test_ob_docs(); test_ob_package_layout(); test_ob_error_identifiers(); test_ob_reference_tools(); test_ob_codegen_audit();'},
    @{Name='embedded'; Code='test_ob_execution_order_bist(); test_ob_edges_bist(); test_ob_zc_snapshot_bist(); test_ob_block_parameters_bist(); test_ob_transport_delay_bist(); test_ob_ode_settings_bist(); test_ob_dormand_prince_bist();'},
    @{Name='api'; Code='test_ob_simulink_api(); test_ob_simulink_api_reference(); test_ob_simulink_delay_integrator(); test_ob_discrete_blocks(); test_ob_external_inputs(); test_ob_library_insert();'},
    @{Name='release-contract'; Code='test_ob_model_format(); test_ob_audit_models(); test_ob_api_contract(); test_ob_model_fixtures(); test_ob_help_text();'},
    @{Name='builders'; Code='test_ob_nonlinear_builders(); test_ob_routing_builders();'},
    @{Name='reference-conditional'; Code='test_ob_simulink_conditional();'},
    @{Name='reference-extended'; Code='test_ob_simulink_extended();'},
    @{Name='reference-benchmarks'; Code='test_ob_simulink_benchmarks("",false,true);'},
    @{Name='reference-edge'; Code='test_ob_simulink_edge_cases();'},
    @{Name='accelerator'; Code='test_ob_audit_regressions(); test_ob_run_logged(); test_ob_csv_runner(); test_ob_accelerate(); test_ob_accelerate_translate(); test_ob_octave_accelerate(); test_ob_ode45_agreement(); test_ob_ode45_agreement("ode15s"); test_ob_engine(); test_ob_engine("mkoctfile");'},
    @{Name='c-codegen'; Script='Test-Codegen.ps1'},
    @{Name='c-combined'; Script='Test-CombinedCodegen.ps1'},
    @{Name='c-input'; Script='Test-CInputLookup.ps1'},
    @{Name='c-event'; Script='Test-EventCodegen.ps1'},
    @{Name='c-edges'; Script='Test-EventCodegenEdges.ps1'},
    @{Name='c-hierarchy'; Script='Test-EventCodegenHierarchy.ps1'},
    @{Name='package'; Script='Test-Package.ps1'},
    @{Name='launcher'; Script='Test-Launcher.ps1'},
    @{Name='editor'; Script='Test-Editor.ps1'}
)
# Linux extracts only the shared Octave definitions above.
if ($IsWindows) {
    $definitions += @{Name='windows-cache'; Code='test_ob_windows_cache();'}
    # The Windows Octave distribution bundles the optional control package.
    $definitions += @{Name='observer-design'; Code='test_ob_observer_design(); test_ob_tracked_gain(); test_ob_kalman_design(); test_ob_kalman_current();'}
}
if ($Stages) {
    $unknown = @($Stages | Where-Object { $_ -notin $definitions.Name })
    if ($unknown) { throw "Unknown stages: $unknown" }
    $definitions = @($definitions | Where-Object Name -In $Stages)
}
function Get-SourceHashes {
    $hashes = [ordered]@{}
    foreach ($directory in @('inst','tests','tools')) {
        Get-ChildItem -LiteralPath (Join-Path $root $directory) -File -Recurse |
            Where-Object { $_.FullName -notlike '*\.artifacts\*' -and $_.Extension -in @('.m','.ps1','.cc') } |
            Sort-Object FullName | ForEach-Object {
                $relative = [IO.Path]::GetRelativePath($root,$_.FullName).Replace('\','/')
                $hashes[$relative] = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
            }
    }
    # The recorded Simulink references the suites compare against.
    Get-ChildItem -LiteralPath (Join-Path $root 'tests/reference') -File -Filter '*.json' |
        Sort-Object FullName | ForEach-Object {
            $relative = [IO.Path]::GetRelativePath($root,$_.FullName).Replace('\','/')
            $hashes[$relative] = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
        }
    # The saved model fixtures that test_ob_model_fixtures reloads.
    Get-ChildItem -LiteralPath (Join-Path $root 'tests/fixtures/models') -File -Recurse -Filter '*.mat' |
        Sort-Object FullName | ForEach-Object {
            $relative = [IO.Path]::GetRelativePath($root,$_.FullName).Replace('\','/')
            $hashes[$relative] = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
        }
    # Package metadata and the load hooks pkg install runs.
    foreach ($file in @('ob_setup.m','DESCRIPTION','COPYING','LICENSE','NOTICE','INDEX','inst/PKG_ADD','inst/PKG_DEL')) {
        $hashes[$file] = (Get-FileHash -LiteralPath (Join-Path $root $file) -Algorithm SHA256).Hash
    }
    return $hashes
}
$before = Get-SourceHashes
$before | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $run 'source-hashes.json') -Encoding utf8
$revision = & git -c "safe.directory=$($root.Replace('\','/'))" -C $root rev-parse HEAD
if ($LASTEXITCODE -ne 0) { throw 'Could not identify the test revision.' }
# Recorded, not enforced: a release gate runs on a clean fresh clone (0).
$uncommitted = @(& git -c "safe.directory=$($root.Replace('\','/'))" -C $root status --porcelain).Count
if ($LASTEXITCODE -ne 0) { throw 'Could not read the working tree status.' }
$version = & $cli --version | Select-Object -First 1
$gcc = Join-Path $bin 'gcc.exe'
$compiler = if (Test-Path -LiteralPath $gcc) { (& $gcc --version | Select-Object -First 1) } else { 'not found' }
$manifest = [ordered]@{Revision=$revision; Octave=$version; Compiler=$compiler; PowerShell=$PSVersionTable.PSVersion.ToString(); OB_SKIP_ACCELERATOR=[string]$env:OB_SKIP_ACCELERATOR; ReferenceDirectory=$referenceDirectory; AccuracyLog=$accuracyLog; OB_REQUIRE_IDA=$requireIda; EngineFuzzCount=$engineFuzzCount; UncommittedPaths=$uncommitted; StartedUtc=[DateTime]::UtcNow.ToString('o'); Stages=@(); SourceUnchanged=$false; Complete=$false}
$manifest.PlatformInapplicable = @('POSIX cache ownership (Windows uses ACLs)')
$manifest.UnexpectedSkips = @()
$manifestFile = Join-Path $run 'manifest.json'
function Save-Manifest {
    # Write a temporary file and move it into place, retrying while a reader
    # (a script waiting on the run) holds the manifest open.
    $temporary = $manifestFile + '.tmp'
    $manifest | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $temporary -Encoding utf8
    for ($attempt = 1; ; $attempt++) {
        try { Move-Item -LiteralPath $temporary -Destination $manifestFile -Force; return }
        catch { if ($attempt -ge 40) { throw }; Start-Sleep -Milliseconds 250 }
    }
}
$queue = [Collections.Generic.Queue[object]]::new()
foreach ($definition in $definitions) { $queue.Enqueue($definition) }
$active = [Collections.Generic.List[object]]::new()
$shell = (Get-Process -Id $PID).Path
Write-Output "Verification artifacts: $run"
while ($queue.Count -or $active.Count) {
    while ($queue.Count -and $active.Count -lt $Workers) {
        $definition = $queue.Dequeue()
        if ($definition.Name -eq 'editor' -and $active.Count) { $queue.Enqueue($definition); break }
        $spec = Join-Path $run ($definition.Name + '.json')
        $definition | ConvertTo-Json | Set-Content -LiteralPath $spec -Encoding utf8
        $stdout = Join-Path $run ($definition.Name + '.log')
        $stderr = Join-Path $run ($definition.Name + '.stderr.log')
        $arguments = @('-NoProfile','-File',(Join-Path $PSScriptRoot 'Invoke-TestStage.ps1'),'-Specification',$spec,'-OctaveHome',$OctaveHome)
        $start = [Diagnostics.ProcessStartInfo]::new()
        $start.FileName = $shell; $start.UseShellExecute = $false; $start.CreateNoWindow = $true; $start.WindowStyle = 'Hidden'
        $start.WorkingDirectory = $root; $start.RedirectStandardOutput = $true; $start.RedirectStandardError = $true
        foreach ($argument in $arguments) { $start.ArgumentList.Add($argument) }
        $start.Environment['OB_REQUIRE_COMPILER'] = '1'
        $start.Environment['OB_ENGINE_FUZZ_COUNT'] = $engineFuzzCount
        $start.Environment['OB_REQUIRE_IDA'] = $requireIda
        $process = [Diagnostics.Process]::Start($start)
        $active.Add(@{Definition=$definition; Process=$process; OutTask=$process.StandardOutput.ReadToEndAsync(); ErrTask=$process.StandardError.ReadToEndAsync(); Started=[DateTime]::UtcNow; Out=$stdout; Err=$stderr})
        Write-Output "Started $($definition.Name)"
        if ($definition.Name -eq 'editor') { break }
    }
    foreach ($job in @($active.ToArray())) {
        if (-not $job.Process.HasExited) { continue }
        $job.Process.WaitForExit()
        $job.OutTask.GetAwaiter().GetResult() | Set-Content -LiteralPath $job.Out -Encoding utf8
        $job.ErrTask.GetAwaiter().GetResult() | Set-Content -LiteralPath $job.Err -Encoding utf8
        $entry = @{Name=$job.Definition.Name; ExitCode=$job.Process.ExitCode; Seconds=([DateTime]::UtcNow-$job.Started).TotalSeconds; Stdout=$job.Out; Stderr=$job.Err}
        $lines = Get-Content -LiteralPath $job.Out,$job.Err
        $expected = 'Engine private cache: skipped on Windows (no POSIX ownership)'
        foreach ($line in $lines) {
            if ($IsWindows -and $entry.Name -eq 'accelerator' -and $line -ceq $expected) { continue }
            if (($line -creplace '\b0 skipped$','') -match '\b(skipped|gcc not found)\b') {
                $manifest.UnexpectedSkips += @{Stage=$entry.Name; Message=$line}
                $entry.ExitCode = 1
            }
        }
        if ($entry.Name -eq 'windows-cache' -and $lines -cnotcontains 'Windows cache ACL: ok (private build, shared folder and planted file)') {
            $entry.ExitCode = 1
        }
        $manifest.Stages += $entry
        Write-Output "Finished $($entry.Name): exit $($entry.ExitCode)"
        $active.Remove($job) | Out-Null
        Save-Manifest
    }
    if ($active.Count) { Start-Sleep -Milliseconds 500 }
}
$after = Get-SourceHashes
$manifest.SourceUnchanged = (($before | ConvertTo-Json -Compress) -ceq ($after | ConvertTo-Json -Compress))
$manifest.FinishedUtc = [DateTime]::UtcNow.ToString('o')
$manifest.Complete = ($manifest.SourceUnchanged -and @($manifest.Stages | Where-Object ExitCode -NE 0).Count -eq 0)
Save-Manifest
if (-not $manifest.Complete) { throw "Verification failed or source changed; inspect $manifestFile" }
Write-Output "All $($manifest.Stages.Count) stages passed with unchanged source. Manifest: $manifestFile"
