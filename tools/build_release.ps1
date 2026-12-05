param(
  [string]$DefineFile = "env/flutter.official.json"
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

$FlutterBin = Join-Path $env:LOCALAPPDATA "flutter_sdk\flutter\bin"
if (Test-Path $FlutterBin) {
  $env:PATH = "$FlutterBin;$env:PATH"
}

if ($Root -match "OneDrive") {
  Write-Warning "Workspace is inside OneDrive ($Root). OneDrive sync can occasionally lock intermediate Windows C++ build artifacts; if MSBuild reports file-in-use errors, clone to a non-OneDrive folder such as C:\src\lumestead."
}

if (-not (Test-Path $DefineFile)) {
  throw "Dart-define file not found: $DefineFile"
}

$cfg = Get-Content $DefineFile -Raw | ConvertFrom-Json
if (-not $cfg.LUMESTEAD_GITHUB_CLIENT_ID -or -not $cfg.LUMESTEAD_GITHUB_APP_SLUG) {
  throw "LUMESTEAD_GITHUB_CLIENT_ID and LUMESTEAD_GITHUB_APP_SLUG are both required in $DefineFile so sign-in and installation URLs target the exact same GitHub App."
}

$EnvLocal = Join-Path $Root ".env.local"
if (Test-Path $EnvLocal) {
  $envMap = @{}
  foreach ($line in Get-Content $EnvLocal) {
    $t = $line.Trim()
    if ($t -and -not $t.StartsWith("#") -and $t.Contains("=")) {
      $parts = $t.Split("=", 2)
      $envMap[$parts[0].Trim()] = $parts[1].Trim()
    }
  }
  if ($envMap["LUMESTEAD_GITHUB_CLIENT_ID"] -and ($envMap["LUMESTEAD_GITHUB_CLIENT_ID"] -ne $cfg.LUMESTEAD_GITHUB_CLIENT_ID -or $envMap["LUMESTEAD_GITHUB_APP_SLUG"] -ne $cfg.LUMESTEAD_GITHUB_APP_SLUG)) {
    Write-Warning ".env.local dev GitHub App ($($envMap['LUMESTEAD_GITHUB_APP_SLUG']) / $($envMap['LUMESTEAD_GITHUB_CLIENT_ID'])) differs from $DefineFile ($($cfg.LUMESTEAD_GITHUB_APP_SLUG) / $($cfg.LUMESTEAD_GITHUB_CLIENT_ID)). Official release build will use $DefineFile."
  }
}

Write-Host "Building Lumestead Windows release using $DefineFile (ReadOnly=$($cfg.LUMESTEAD_GITHUB_APP_SLUG)/$($cfg.LUMESTEAD_GITHUB_CLIENT_ID), Management=$($cfg.LUMESTEAD_MANAGEMENT_APP_SLUG)/$($cfg.LUMESTEAD_MANAGEMENT_CLIENT_ID))..."
flutter build windows --release --dart-define-from-file="$DefineFile"
if ($LASTEXITCODE -ne 0) {
  exit $LASTEXITCODE
}

$ReleaseDir = Join-Path $Root "build\windows\x64\runner\Release"
if (-not (Test-Path $ReleaseDir)) {
  throw "Expected release folder missing: $ReleaseDir"
}

$DistDir = Join-Path $Root "dist\windows"
New-Item -ItemType Directory -Force -Path $DistDir | Out-Null

$ZipPath = Join-Path $DistDir "Lumestead-windows-x64.zip"
if (Test-Path $ZipPath) {
  Remove-Item -Force $ZipPath
}
Compress-Archive -Path "$ReleaseDir\*" -DestinationPath $ZipPath
Write-Host "[OK] Created portable archive: $ZipPath"

$Iscc = (Get-Command iscc -ErrorAction SilentlyContinue).Source
if (-not $Iscc) {
  foreach ($candidate in @(
    (Join-Path $env:LOCALAPPDATA "Programs\Inno Setup 6\ISCC.exe"),
    "C:\Program Files (x86)\Inno Setup 6\ISCC.exe",
    "C:\Program Files\Inno Setup 6\ISCC.exe"
  )) {
    if (Test-Path $candidate) {
      $Iscc = $candidate
      break
    }
  }
}

if ($Iscc) {
  & $Iscc (Join-Path $Root "packaging\windows\lumestead.iss")
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  Write-Host "[OK] Compiled Inno Setup installer into dist\windows\"
} else {
  Write-Host "[INFO] Inno Setup 6 (ISCC.exe) is not installed; skipped .exe installer compilation (portable ZIP ready)."
}
