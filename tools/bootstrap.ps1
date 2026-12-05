param(
  [ValidateSet("setup", "seed", "get-user-token", "doctor", "check", "web-auth", "live-test", "build-release")]
  [string]$Command = "doctor"
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

$FlutterBin = Join-Path $env:LOCALAPPDATA "flutter_sdk\flutter\bin"
if (Test-Path $FlutterBin) {
  $env:PATH = "$FlutterBin;$env:PATH"
}

switch ($Command) {
  "setup" {
    node tools/setup_github_app.mjs
  }
  "seed" {
    node tools/seed_repos.mjs
  }
  "get-user-token" {
    node tools/get_user_token.mjs
  }
  "doctor" {
    node tools/doctor.mjs
  }
  "check" {
    python tools/secret_scan.py --history
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    dart format --output=none --set-exit-if-changed lib test spikes
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    flutter analyze --fatal-infos
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    flutter test
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    node --test tools/test/setup_github_app.test.mjs
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    node --test services/web_auth/test/security.test.mjs
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  }
  "web-auth" {
    if (Test-Path "env/web_auth.local.env") {
      Get-Content "env/web_auth.local.env" | ForEach-Object {
        if ($_ -match '^([A-Za-z0-9_]+)=(.*)$') {
          [Environment]::SetEnvironmentVariable($Matches[1], $Matches[2], "Process")
        }
      }
    }
    node services/web_auth/src/server.mjs
  }
  "live-test" {
    if (Test-Path ".env.local") {
      Get-Content ".env.local" | ForEach-Object {
        if ($_ -match '^([A-Za-z0-9_]+)=(.*)$') {
          [Environment]::SetEnvironmentVariable($Matches[1], $Matches[2], "Process")
        }
      }
    }
    $env:LUMESTEAD_LIVE = "1"
    flutter test test/live/
  }
  "build-release" {
    & (Join-Path $PSScriptRoot "build_release.ps1")
  }
}
