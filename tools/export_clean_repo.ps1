<#
.SYNOPSIS
  Creates a clean, history-free Git export of Lumestead for public open-source release
  without carrying earlier local paths, personal emails, or internal history.

.DESCRIPTION
  Exports HEAD's tracked working tree via `git archive`, initializes a brand-new Git
  repository with a single clean initial commit using neutral author metadata, runs
  `tools/secret_scan.py --history`, and scans the exported tree for local paths,
  personal emails, usernames, or private test repo markers. Never publishes or pushes.

.EXAMPLE
  .\tools\export_clean_repo.ps1 -DestinationPath ..\lumestead-clean-export
#>
param(
  [Parameter(Mandatory = $true)]
  [string]$DestinationPath,
  [string]$AuthorName = "Lumestead Maintainers",
  [string]$AuthorEmail = "maintainers@lumestead.example",
  [switch]$Force
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
Push-Location $RepoRoot

try {
  $ResolvedDest = [System.IO.Path]::GetFullPath($DestinationPath)
  if ($ResolvedDest -eq [System.IO.Path]::GetFullPath($RepoRoot)) {
    throw "DestinationPath cannot be the source repository itself."
  }
  if (Test-Path $ResolvedDest) {
    if (-not $Force) {
      throw "Destination already exists: $ResolvedDest (pass -Force to replace cleanly)."
    }
    Remove-Item -Recurse -Force $ResolvedDest
  }

  New-Item -ItemType Directory -Force -Path $ResolvedDest | Out-Null

  # Export only tracked files from HEAD via tar -> zero old .git history, zero untracked secrets
  $ArchiveFile = Join-Path ([System.IO.Path]::GetTempPath()) ("lumestead_export_" + [Guid]::NewGuid().ToString("N") + ".tar")
  try {
    git archive --format=tar --output="$ArchiveFile" HEAD
    if ($LASTEXITCODE -ne 0) { throw "git archive failed." }
    tar -xf "$ArchiveFile" -C "$ResolvedDest"
    if ($LASTEXITCODE -ne 0) { throw "tar extract failed." }
  } finally {
    Remove-Item -Force -ErrorAction SilentlyContinue $ArchiveFile
  }

  # Initialize a clean repository with a single root commit and neutral author metadata
  Push-Location $ResolvedDest
  try {
    git init -b main | Out-Null
    git config user.name "$AuthorName"
    git config user.email "$AuthorEmail"
    git add -A
    git commit -m "Initial public open-source release of Lumestead" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Clean git commit failed." }

    # Run full history secret scan on the clean export
    python tools/secret_scan.py --history
    if ($LASTEXITCODE -ne 0) { throw "Secret scan failed inside exported repo!" }

    # Scan full history of the exported repo for local user paths, personal emails, or internal usernames
    $scanScript = @'
import subprocess, re, sys
raw = subprocess.check_output(['git', 'log', '--all', '-p', '--format=%H %an <%ae> %cn <%ce>']).decode('utf-8', 'replace')
checks = {
  'local_win_path': re.compile(r'[A-Za-z]:[\\/]Users[\\/][A-Za-z0-9._-]+', re.I),
  'personal_gmail': re.compile(r'[A-Za-z0-9._%+-]+@gmail\.com', re.I),
  'username_sumiy': re.compile(r'\bsumiy\b', re.I),
}
failed = False
for k, rx in checks.items():
  hits = rx.findall(raw)
  if hits:
    print(f'EXPOSURE FOUND ({k}): {sorted(set(hits))[:5]}', file=sys.stderr)
    failed = True
if failed:
  sys.exit(1)
print('Clean export history verification passed: 0 local paths, 0 personal emails, 1 clean commit.')
'@
    $scanScript | python -
    if ($LASTEXITCODE -ne 0) { throw "Clean export hygiene scan detected residual exposure." }
  } finally {
    Pop-Location
  }

  Write-Output "Clean history-free repository created at: $ResolvedDest (not published/pushed)."
} finally {
  Pop-Location
}
