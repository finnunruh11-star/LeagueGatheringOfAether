# Builds two zips in export/:
#   characters.zip       - just the characters folder (for devices that already have this game version)
#   CusOba-portable.zip  - the whole game plus Godot: unzip anywhere and double-click Play.bat
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$out = Join-Path $root 'export'
New-Item -ItemType Directory -Force $out | Out-Null

Compress-Archive -Path (Join-Path $root 'characters') -DestinationPath (Join-Path $out 'characters.zip') -Force
Write-Host "Created export\characters.zip"

$stage = Join-Path $env:TEMP 'CusOba-share\CusOba'
Remove-Item (Split-Path $stage -Parent) -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $stage | Out-Null
$include = 'assets', 'characters', 'docs', 'items', 'maps', 'scenes', 'scripts', 'summoners', 'icon.svg', 'icon.svg.import', 'project.godot', 'README.md', 'Play.bat'
foreach ($i in $include) {
    $p = Join-Path $root $i
    if (Test-Path $p) { Copy-Item $p $stage -Recurse }
}
# Play.bat uses this to skip Godot's preparation pass when nothing changed.
New-Item -ItemType Directory -Force (Join-Path $stage 'tools') | Out-Null
Copy-Item (Join-Path $root 'tools\import_stamp.ps1') (Join-Path $stage 'tools')
Copy-Item (Join-Path $root 'tools\sync_characters.ps1') (Join-Path $stage 'tools')

$dirs = @()
$cmd = Get-Command godot -ErrorAction SilentlyContinue
if ($cmd) { $dirs += Split-Path $cmd.Source -Parent }
$dirs += Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Directory -Filter 'GodotEngine.GodotEngine*' -ErrorAction SilentlyContinue | ForEach-Object FullName
$exe = $dirs | ForEach-Object { Get-ChildItem $_ -Filter 'Godot_v*_win64.exe' -ErrorAction SilentlyContinue } | Select-Object -First 1
if ($exe) {
    Copy-Item $exe.FullName $stage
    $console = Join-Path $exe.DirectoryName ($exe.BaseName + '_console.exe')
    if (Test-Path $console) { Copy-Item $console $stage }
    Write-Host "Bundled $($exe.Name)"
} else {
    Write-Warning "Godot exe not found - the portable zip will need Godot installed on the other device (winget install GodotEngine.GodotEngine)."
}

Compress-Archive -Path $stage -DestinationPath (Join-Path $out 'CusOba-portable.zip') -Force
Remove-Item (Split-Path $stage -Parent) -Recurse -Force
Write-Host "Created export\CusOba-portable.zip"
