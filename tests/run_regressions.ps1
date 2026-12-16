param(
    [string]$Godot = 'godot_console',
    [string[]]$Fixture = @(
        'engine_reliability', 'match_economy', 'match_loading', 'display_settings',
        'rift_objectives', 'twisted_treeline', 'rune_feedback', 'loadout_features',
        'prismatic_shop', 'clorinde_rework', 'custom_character_support',
        'bot_configuration', 'item_presentation', 'shadowsniper_rework'
    ),
    [switch]$Native,
    [switch]$Network,
    [string]$LogDirectory = (Join-Path $PSScriptRoot '..\.godot\regression-logs')
)

$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$LogDirectory = [IO.Path]::GetFullPath($LogDirectory)
New-Item -ItemType Directory -Path $LogDirectory -Force | Out-Null
if ($Network) {
    $udp = [Net.Sockets.UdpClient]::new([Net.IPEndPoint]::new([Net.IPAddress]::Loopback, 0))
    $port = $udp.Client.LocalEndPoint.Port
    $udp.Dispose()
    $executable = (Get-Command $Godot -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    $children = [Collections.Generic.List[object]]::new()
    function Start-SuggestionPeer([string]$Role) {
        $output = Join-Path $LogDirectory "suggestions_$Role.stdout.log"
        $errorLog = Join-Path $LogDirectory "suggestions_$Role.stderr.log"
        $headless = if ($Native) { '' } else { '--headless ' }
        $arguments = "$headless--path `"$root`" res://tests/character_suggestions.tscn --max-fps 120 --quit-after 3600 -- --auto=test --port=$port --role=$Role"
        $child = Start-Process -FilePath $executable -ArgumentList $arguments -WorkingDirectory $root `
            -RedirectStandardOutput $output -RedirectStandardError $errorLog -PassThru
        $children.Add(@{ role = $Role; process = $child; output = $output; errors = $errorLog })
        return $child
    }
    function Wait-SuggestionStage($Child, [string]$Output, [string]$Pattern, [int]$Seconds) {
        $deadline = [DateTime]::UtcNow.AddSeconds($Seconds)
        while ([DateTime]::UtcNow -lt $deadline) {
            if (Select-String -LiteralPath $Output -Pattern $Pattern -Quiet) { return }
            $Child.Refresh()
            if ($Child.HasExited) { throw "Suggestion peer exited before '$Pattern'; log: $Output" }
            Start-Sleep -Milliseconds 100
        }
        throw "Timed out waiting for '$Pattern'; log: $Output"
    }
    try {
        $hostPeer = Start-SuggestionPeer 'host'
        Wait-SuggestionStage $hostPeer $children[0].output '\[suggestions\] hosting' 15
        $null = Start-SuggestionPeer 'guest'
        Wait-SuggestionStage $hostPeer $children[0].output '\[suggestions\] approved' 20
        $null = Start-SuggestionPeer 'late'
        $deadline = [DateTime]::UtcNow.AddSeconds(20)
        do {
            foreach ($entry in $children) { $entry.process.Refresh() }
            $running = @($children | Where-Object { -not $_.process.HasExited })
            if ($running.Count -eq 0) { break }
            if ([DateTime]::UtcNow -ge $deadline) { throw "Suggestion peers did not exit; logs: $LogDirectory" }
            Start-Sleep -Milliseconds 100
        } while ($true)
        foreach ($entry in $children) {
            $entry.process.WaitForExit()
            $errors = @(Select-String -LiteralPath $entry.output, $entry.errors -Pattern '^\s*(SCRIPT ERROR:|ERROR:)')
            $passed = Select-String -LiteralPath $entry.output -Pattern ([regex]::Escape("[suggestions] $($entry.role) PASS"))
            if ($entry.process.ExitCode -ne 0 -or $errors.Count -gt 0 -or -not $passed) {
                $errors | Select-Object -First 10 | ForEach-Object { Write-Host $_.Line }
                throw "Suggestion $($entry.role) failed; logs: $($entry.output), $($entry.errors)"
            }
            Write-Host "suggestions $($entry.role) PASS"
        }
    } finally {
        foreach ($entry in $children) {
            $entry.process.Refresh()
            if (-not $entry.process.HasExited) { Stop-Process -Id $entry.process.Id -ErrorAction Stop }
            $entry.process.Dispose()
        }
    }
    Write-Host "Three-process content/lobby regression passed. Logs: $LogDirectory"
    return
}
if ($Fixture.Count -eq 0) { throw 'No regression fixtures requested.' }
foreach ($name in $Fixture) {
    if ($name -notmatch '^[a-z_]+$' -or -not (Test-Path -LiteralPath (Join-Path $PSScriptRoot "$name.tscn"))) {
        throw "Unknown regression fixture: $name"
    }
    $suffix = if ($Native) { '_native' } else { '' }
    $log = Join-Path $LogDirectory "$name$suffix.log"
    $frameBudget = if ($name -eq 'shadowsniper_rework') { '18000' } else { '3600' }
    $arguments = @('--path', $root, "res://tests/$name.tscn", '--max-fps', '120', '--quit-after', $frameBudget)
    if (-not $Native) {
        $arguments = @('--headless') + $arguments
    }
    & $Godot @arguments *> $log
    $code = $LASTEXITCODE
    $errors = @(Select-String -LiteralPath $log -Pattern '^\s*(SCRIPT ERROR:|ERROR:)')
    $marker = if ($name -eq 'display_settings') { 'display_settings: PASS' } else { "[$name] PASS" }
    $passed = Select-String -LiteralPath $log -Pattern ([regex]::Escape($marker))
    if ($code -ne 0 -or $errors.Count -gt 0 -or -not $passed) {
        $errors | Select-Object -First 10 | ForEach-Object { Write-Host $_.Line }
        throw "$name failed (exit=$code, errors=$($errors.Count), PASS=$([bool]$passed)); log: $log"
    }
    Write-Host "$name PASS"
}
Write-Host "All $($Fixture.Count) requested fixtures passed. Logs: $LogDirectory"
