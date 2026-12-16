# Runs the Yareli FX capture harness (tests/yareli_fx_capture.tscn) off-screen and logs to <out>\<tag>.log.
#   .\capture.ps1 -Out C:\...\captures -Tag after [-Mode yareli|compare|perf|motion] [-Char hackan] [-Only aa_foot,ride] [-Secs 20]
param(
    [Parameter(Mandatory = $true)][string]$Out,
    [string]$Tag = "now",
    [string]$Mode = "yareli",
    [string]$Char = "",
    [string]$Only = "",
    [int]$Step = 3,
    [double]$Secs = 20,
    [string]$Mix = "spam",
    [switch]$Headless,
    [switch]$NoFx,
    [string]$Mute = ""
)
$godot = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.1-stable_win64_console.exe"
$repo = Resolve-Path (Join-Path $PSScriptRoot "..\..")
New-Item -ItemType Directory -Force $Out | Out-Null
$a = @("--path", "$repo")
if ($Headless) { $a += "--headless" } else { $a += @("--windowed", "--resolution", "1280x720", "--position", "3000,120") }
if ($Mode -ne "perf") { $a += @("--fixed-fps", "60") }
$a += @("res://tests/yareli_fx_capture.tscn", "--", "--out=$Out", "--tag=$Tag", "--mode=$Mode", "--step=$Step", "--secs=$Secs", "--mix=$Mix")
if ($Char -ne "") { $a += "--char=$Char" }
if ($Only -ne "") { $a += "--only=$Only" }
if ($NoFx) { $a += "--nofx" }
if ($Mute -ne "") { $a += "--mute=$Mute" }
$log = Join-Path $Out "$Tag.log"
$p = Start-Process -FilePath $godot -ArgumentList $a -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru -NoNewWindow
if (-not $p.WaitForExit(900000)) { Stop-Process -Id $p.Id -ErrorAction SilentlyContinue; "TIMEOUT (see $log.err)" }
Get-Content $log | Select-String -Pattern "\[yfx\]|ERROR|error" | ForEach-Object { $_.Line }
Get-Content "$log.err" -ErrorAction SilentlyContinue | Select-String -Pattern "ERROR|error" | Select-Object -First 20 | ForEach-Object { $_.Line }
