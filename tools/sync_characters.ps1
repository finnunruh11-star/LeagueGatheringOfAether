param([Parameter(Mandatory = $true)][string]$Root)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$Root = (Resolve-Path -LiteralPath $Root).Path
$revision = '2f7ed431a400f7798d533503c885a7ca1895bc60'
$packs = 'ava', 'darkrai', 'ember', 'g', 'gizmo', 'hackan', 'honk_lord', 'leg',
    'lilly', 'link', 'margulon', 'maul', 'mender', 'nad', 'null', 'prism_gauge',
    'shadowsniper', 'sniff', 'wynn', 'zeri'
# Sion is bundled with local timing changes; never replace it with the archived snapshot.
if (-not (Test-Path -LiteralPath (Join-Path $Root 'characters\sion\character.json'))) {
    throw 'Bundled Sion is missing. Restore characters\sion from this game version before launching.'
}
$cache = Join-Path $Root '.godot'
$stamp = Join-Path $cache 'character_packs.txt'
$missing = @($packs | Where-Object {
    -not (Test-Path -LiteralPath (Join-Path $Root "characters\$_\character.json"))
})
if ((Test-Path -LiteralPath $stamp) -and
    (Get-Content -LiteralPath $stamp -Raw).Trim() -eq $revision -and $missing.Count -eq 0) {
    exit 0
}

Write-Host 'Preparing shared character packs (first launch after an update needs internet)...'
New-Item -ItemType Directory -Force -Path $cache | Out-Null
$archive = Join-Path $cache "character-packs-$revision.zip"
$stage = Join-Path $cache "character-packs-$PID"
try {
    if (-not (Test-Path -LiteralPath $archive)) {
        $download = "$archive.download"
        try {
            Invoke-WebRequest -UseBasicParsing -Uri "https://codeload.github.com/finnunruh11-star/CusOba-Characters/zip/$revision" -OutFile $download
            Move-Item -LiteralPath $download -Destination $archive -Force
        } finally {
            if (Test-Path -LiteralPath $download) { Remove-Item -LiteralPath $download }
        }
    }
    # Older .NET Framework builds lack the overload used by some Expand-Archive versions.
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::ExtractToDirectory($archive, $stage)
    $source = Join-Path $stage "CusOba-Characters-$revision"
    foreach ($pack in $packs) {
        if (-not (Test-Path -LiteralPath (Join-Path $source "$pack\character.json"))) {
            throw "Shared character archive is missing $pack."
        }
    }
    if (Test-Path -LiteralPath $stamp) { Remove-Item -LiteralPath $stamp }
    foreach ($pack in $packs) {
        $target = Join-Path $Root "characters\$pack"
        if (Test-Path -LiteralPath $target) {
            $backup = Join-Path $cache ("character-backups\{0}-{1}-{2}" -f $pack, (Get-Date -Format 'yyyyMMddHHmmssfff'), $PID)
            New-Item -ItemType Directory -Force -Path (Split-Path $backup -Parent) | Out-Null
            Move-Item -LiteralPath $target -Destination $backup
        }
        New-Item -ItemType Directory -Force -Path $target | Out-Null
        foreach ($entry in Get-ChildItem -LiteralPath (Join-Path $source $pack) -Force) {
            # The Sion upload includes an obsolete nested G pack, not Sion assets.
            if ($entry.PSIsContainer -and (Test-Path -LiteralPath (Join-Path $entry.FullName 'character.json'))) { continue }
            Copy-Item -LiteralPath $entry.FullName -Destination $target -Recurse
        }
    }
    Set-Content -LiteralPath $stamp -Value $revision -Encoding ASCII
} finally {
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
}
