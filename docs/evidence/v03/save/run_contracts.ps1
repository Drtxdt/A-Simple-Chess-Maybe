param([string]$Godot = 'D:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe')
$ErrorActionPreference = 'Stop'
$repoPath = (Resolve-Path (Join-Path $PSScriptRoot '../../../..')).Path
$env:APPDATA = Join-Path $repoPath 'tests/runtime/save_evidence/appdata'
$env:LOCALAPPDATA = Join-Path $repoPath 'tests/runtime/save_evidence/local'
$sourcePaths = @(
    'project.godot', 'scripts/main.gd', 'scripts/core/save_store.gd',
    'scripts/flow/save_coordinator.gd', 'scripts/flow/narrative_controller.gd',
    'scripts/flow/coach_controller.gd', 'scripts/flow/lesson_controller.gd',
    'scripts/flow/reveal_controller.gd', 'scripts/view/board_view.gd',
    'scripts/view/opponent_actor.gd', 'scripts/core/encounter_memory.gd',
    'scripts/core/coach_history.gd', 'scripts/core/coach_solver.gd',
    'scripts/core/opponent_policy.gd', 'scripts/core/rules.gd',
    'scripts/core/board_state.gd', 'scripts/core/lesson_model.gd',
    'assets/data/coach_graph.json', 'scenes/main.tscn',
    'tests/v03_save_queue_test.gd', 'tests/v03_save_transaction_test.gd',
    'tests/v03_save_lifecycle_test.gd', 'tests/v03_narrative_flow.gd',
    'tests/v03_narrative_test.gd'
)
function Read-SourceHashes {
    $items = foreach ($relativePath in $sourcePaths) {
        $absolutePath = Join-Path $repoPath $relativePath
        if (Test-Path -LiteralPath $absolutePath -PathType Leaf) {
            [ordered]@{path=$relativePath;sha256=(Get-FileHash -LiteralPath $absolutePath -Algorithm SHA256).Hash.ToLowerInvariant()}
        }
    }
    return @($items)
}
$suites = @(
    @{name='queue';script='tests/v03_save_queue_test.gd';extra=@();report='v03_save_queue.json'},
    @{name='transaction';script='tests/v03_save_transaction_test.gd';extra=@();report='v03_save_transaction.json'},
    @{name='lifecycle';script='tests/v03_save_lifecycle_test.gd';extra=@();report='v03_save_lifecycle.json'},
    @{name='lifecycle_before';script='tests/v03_save_lifecycle_test.gd';extra=@('--before-only');report='v03_save_lifecycle_before.json'},
    @{name='interruption';script='tests/v03_narrative_flow.gd';extra=@('--interruption-only');report='v03_narrative_interruption.json'}
)
$runs = @()
foreach ($suite in $suites) {
    $before = Read-SourceHashes
    $started = [DateTime]::UtcNow
    $arguments = @('--headless','--path',$repoPath,'--script',$suite.script,'--','--qa') + $suite.extra
    $logPath = Join-Path $PSScriptRoot ($suite.name + '.log')
    & $Godot @arguments *> $logPath
    $exitCode = $LASTEXITCODE
    $after = Read-SourceHashes
    $unchanged = (ConvertTo-Json -InputObject $before -Depth 5 -Compress) -ceq (ConvertTo-Json -InputObject $after -Depth 5 -Compress)
    $sourceReport = Join-Path $repoPath ('tests/output/' + $suite.report)
    if (Test-Path -LiteralPath $sourceReport) { Copy-Item -LiteralPath $sourceReport -Destination (Join-Path $PSScriptRoot $suite.report) }
    $runs += [ordered]@{name=$suite.name;command=@($Godot)+$arguments;started_utc=$started.ToString('o');elapsed_seconds=([DateTime]::UtcNow-$started).TotalSeconds;exit=$exitCode;source_unchanged=$unchanged;source_before=$before;source_after=$after;log=($suite.name+'.log');report=$suite.report}
    Write-Output ($suite.name + ': exit=' + $exitCode + ', source_unchanged=' + $unchanged)
}
$oldSource = Join-Path $repoPath 'tests/runtime/save_lifecycle_before/main_before_barrier.gd'
Copy-Item -LiteralPath $oldSource -Destination (Join-Path $PSScriptRoot 'main_before_barrier.gd.txt')
$manifest = [ordered]@{engine=$Godot;head=(& git -C $repoPath rev-parse HEAD);before_source_sha256=(Get-FileHash -LiteralPath $oldSource -Algorithm SHA256).Hash.ToLowerInvariant();runs=$runs}
$manifest | ConvertTo-Json -Depth 9 | Set-Content -LiteralPath (Join-Path $PSScriptRoot 'verification_source.json') -Encoding utf8
if (@($runs | Where-Object { $_.exit -ne 0 -or -not $_.source_unchanged }).Count -gt 0) { exit 1 }
