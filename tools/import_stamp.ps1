# Prints a fingerprint of everything Godot's import pass reads: scripts, scenes, imported assets, the project
# settings and the Godot build itself. Play.bat runs the import pass only when this differs from the one it
# saved after the last pass. Folders with a .gdignore are left out, like Godot leaves them out, so adding
# characters, maps or items does not count.
param(
    [Parameter(Mandatory = $true)][string]$Root,
    [string]$Godot = ""
)
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path $Root).Path.TrimEnd('\')
$skipDirs = '.git', '.godot', 'export'
# Files that never change what the import pass produces (or that the pass writes itself).
$skipExt = '.md', '.txt', '.bat', '.ps1', '.py', '.zip', '.log', '.json', '.uid', '.patch', '.bundle', '.psd', '.blend1'
$sb = New-Object System.Text.StringBuilder

function Add-Folder([string]$dir) {
    if (Test-Path -LiteralPath (Join-Path $dir '.gdignore')) { return }
    foreach ($f in [IO.Directory]::GetFiles($dir) | Sort-Object) {
        if ($skipExt -contains [IO.Path]::GetExtension($f).ToLowerInvariant()) { continue }
        $i = New-Object IO.FileInfo $f
        [void]$sb.Append($f.Substring($Root.Length)).Append('|').Append($i.Length).Append('|').Append($i.LastWriteTimeUtc.Ticks).Append("`n")
    }
    foreach ($d in [IO.Directory]::GetDirectories($dir) | Sort-Object) {
        if ($skipDirs -contains [IO.Path]::GetFileName($d)) { continue }
        Add-Folder $d
    }
}

Add-Folder $Root
if ($Godot -ne "" -and (Test-Path -LiteralPath $Godot)) {
    $g = Get-Item -LiteralPath $Godot
    [void]$sb.Append('godot|').Append($g.Name).Append('|').Append($g.Length).Append('|').Append($g.LastWriteTimeUtc.Ticks).Append("`n")
} else {
    [void]$sb.Append('godot|').Append($Godot).Append("`n")
}
$sha = [Security.Cryptography.SHA256]::Create()
$hash = $sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($sb.ToString()))
-join ($hash | ForEach-Object { $_.ToString('x2') })
