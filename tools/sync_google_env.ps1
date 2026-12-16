# Syncs LUMESTEAD_GOOGLE_* client IDs from .env or .env.local into gitignored env/flutter.local.json
# without printing any credential values to stdout.
param(
  [string]$OutFile = "env/flutter.local.json"
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

$keys = @(
  "LUMESTEAD_GOOGLE_WINDOWS_CLIENT_ID",
  "LUMESTEAD_GOOGLE_WINDOWS_CLIENT_SECRET",
  "LUMESTEAD_GOOGLE_ANDROID_CLIENT_ID",
  "LUMESTEAD_GOOGLE_ANDROID_REDIRECT_SCHEME"
)

$found = @{}
foreach ($envPath in @(".env", ".env.local")) {
  if (-not (Test-Path $envPath)) { continue }
  foreach ($line in Get-Content $envPath) {
    $t = $line.Trim()
    if (-not $t -or $t.StartsWith("#") -or -not $t.Contains("=")) { continue }
    $parts = $t.Split("=", 2)
    $k = $parts[0].Trim()
    $v = $parts[1].Trim().Trim('"').Trim("'")
    if (($keys -contains $k) -and $v) {
      $found[$k] = $v
    }
  }
}

if (-not $found.ContainsKey("LUMESTEAD_GOOGLE_WINDOWS_CLIENT_ID") -and -not $found.ContainsKey("LUMESTEAD_GOOGLE_ANDROID_CLIENT_ID")) {
  Write-Error "No LUMESTEAD_GOOGLE_WINDOWS_CLIENT_ID or LUMESTEAD_GOOGLE_ANDROID_CLIENT_ID values found in .env or .env.local."
  exit 1
}

$obj = [ordered]@{}
if (Test-Path $OutFile) {
  $existing = Get-Content $OutFile -Raw | ConvertFrom-Json
  foreach ($prop in $existing.PSObject.Properties) {
    $obj[$prop.Name] = $prop.Value
  }
}

foreach ($entry in $found.GetEnumerator()) {
  $obj[$entry.Key] = $entry.Value
}

$json = $obj | ConvertTo-Json -Depth 4
Set-Content -Path $OutFile -Value $json -Encoding UTF8
Write-Output "Synced $($found.Count) Google OAuth key(s) into $OutFile (values redacted)."
