# Builds export\LeagueAether-changes.zip: everything this copy adds on top of GitHub (characters,
# engine systems, tools), as a git bundle, a patch and plain files, plus notes for people and AI.
#   powershell -File tools\export_changes.ps1 [-Base origin/main]
param([string]$Base = 'origin/main')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root

git fetch -q origin 2>$null
$baseSha = (git merge-base HEAD $Base).Trim()
if (-not $baseSha) { throw "No common commit with $Base" }
if (git status --porcelain --untracked-files=no) { Write-Warning 'Uncommitted changes are NOT included (only commits are).' }

$out = Join-Path $root 'export'
$stage = Join-Path $env:TEMP 'LeagueAether-changes'
Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $stage, $out | Out-Null

$branch = (git branch --show-current).Trim()
if (-not $branch) { throw 'Check out a branch first (the bundle carries it as refs/heads/<branch>).' }
git bundle create (Join-Path $stage 'changes.bundle') $branch "^$baseSha" 2>$null
if ($LASTEXITCODE -ne 0) { throw 'git bundle failed' }
$patch = Join-Path $stage 'changes.patch'
git diff --binary $baseSha HEAD "--output=$patch"
if ($LASTEXITCODE -ne 0) { throw 'git diff failed' }

# Plain copies of every added/changed file, taken from HEAD (not the working tree).
$changed = git diff --name-only --diff-filter=ACMR $baseSha HEAD
$files = Join-Path $stage 'files'
foreach ($f in $changed) {
    $dst = Join-Path $files $f
    New-Item -ItemType Directory -Force (Split-Path $dst -Parent) | Out-Null
    $p = Start-Process git -ArgumentList 'show', "HEAD:$f" -NoNewWindow -Wait -PassThru -RedirectStandardOutput $dst
    if ($p.ExitCode -ne 0) { throw "git show failed for $f" }
}
$deleted = @(git diff --name-only --diff-filter=D $baseSha HEAD)
Set-Content (Join-Path $stage 'DELETED.txt') ($(if ($deleted.Count) { $deleted } else { '(none)' }))

$baseLine = git log -1 --format='%H  %ad  %s' --date=short $baseSha
Set-Content (Join-Path $stage 'BASE.txt') "Made on top of GitHub commit:`n$baseLine"
git log --format='%h  %ad  %s' --date=short "$baseSha..HEAD" | Set-Content (Join-Path $stage 'COMMITS.txt')

Copy-Item (Join-Path $PSScriptRoot 'export_changes\HOW_TO_ADD.md'), (Join-Path $PSScriptRoot 'export_changes\AI_NOTES.md') $stage
$specs = Join-Path $root 'x CHARS'
if (Test-Path $specs) {
    New-Item -ItemType Directory -Force (Join-Path $stage 'specs') | Out-Null
    Get-ChildItem $specs -Filter '*.txt' | Where-Object Name -ne 'spec.txt' | Copy-Item -Destination (Join-Path $stage 'specs')
}

$zip = Join-Path $out 'LeagueAether-changes.zip'
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip -Force
Remove-Item $stage -Recurse -Force
Write-Host ("Created export\LeagueAether-changes.zip ({0:N1} MB, {1} files, base {2})" -f ((Get-Item $zip).Length / 1MB), $changed.Count, $baseSha.Substring(0, 7))
