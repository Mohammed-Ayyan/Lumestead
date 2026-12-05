# Creates/boots lumestead_api35 AVD (Android 35 x86_64), verifies release APK + debug integration test,
# captures real emulator screencaps (portrait & landscape), checks logcat for crashes, and stops AVD cleanly.
param(
  [string]$AvdName = "lumestead_api35",
  [string]$EvidenceDir = "docs\development\evidence\android"
)

$ErrorActionPreference = "Stop"
$Sdk = Join-Path $env:LOCALAPPDATA "Android\Sdk"
$Adb = Join-Path $Sdk "platform-tools\adb.exe"
$AndroidCli = Join-Path $Sdk "cmdline-tools\latest\bin\android.exe"
$Emu = Join-Path $Sdk "emulator\emulator.exe"
$Flutter = Join-Path $env:LOCALAPPDATA "flutter_sdk\flutter\bin\flutter.bat"

New-Item -ItemType Directory -Force -Path $EvidenceDir | Out-Null

# Check whether AVD already exists
$avdList = & $Emu -list-avds
if (-not ($avdList -contains $AvdName)) {
  Write-Output "Creating AVD $AvdName ..."
  $avdMgr = Join-Path $Sdk "cmdline-tools\latest\bin\avdmanager.bat"
  cmd /c "echo no| `"$avdMgr`" create avd --force -n $AvdName -k `"system-images;android-35;google_apis;x86_64`" --device pixel_6"
  if ($LASTEXITCODE -ne 0) {
    throw "Failed to create AVD $AvdName"
  }
}

Write-Output "Booting $AvdName ..."
$emuProc = Start-Process -FilePath $Emu -ArgumentList "-avd", $AvdName, "-no-window", "-no-audio", "-no-snapshot-save", "-gpu", "swiftshader_indirect" -PassThru

$serial = $null
try {
  $deadline = (Get-Date).AddSeconds(150)
  while ((Get-Date) -lt $deadline) {
    if ($emuProc.HasExited) { throw "Emulator exited prematurely with $($emuProc.ExitCode)" }
    $devices = & $Adb devices
    $match = $devices | Select-String "^(emulator-\d+)\s+device$" | Select-Object -First 1
    if ($match) {
      $serial = $match.Matches[0].Groups[1].Value
      $boot = (& $Adb -s $serial shell getprop sys.boot_completed 2>$null).Trim()
      if ($boot -eq "1") { break }
    }
    Start-Sleep -Seconds 3
  }
  if (-not $serial -or ((& $Adb -s $serial shell getprop sys.boot_completed).Trim() -ne "1")) {
    throw "Timed out waiting for Android emulator boot"
  }

  Write-Output "Emulator booted: $serial"
  & $Adb -s $serial shell input keyevent 82
  & $Adb -s $serial logcat -c

  Write-Output "Installing release APK ..."
  & $Adb -s $serial install -r "build\app\outputs\flutter-apk\app-release.apk"
  if ($LASTEXITCODE -ne 0) { throw "Release APK install failed" }

  Write-Output "Launching app.lumestead.client/.MainActivity (portrait) ..."
  & $Adb -s $serial shell settings put system accelerometer_rotation 0
  & $Adb -s $serial shell settings put system user_rotation 0
  & $Adb -s $serial shell am start -n "app.lumestead.client/.MainActivity"
  Start-Sleep -Seconds 4

  $portraitOut = Join-Path $EvidenceDir "android_release_portrait.png"
  cmd /c "`"$Adb`" -s $serial exec-out screencap -p > `"$portraitOut`""
  Write-Output "Captured $portraitOut ($((Get-Item $portraitOut).Length) bytes)"

  Write-Output "Rotating to landscape ..."
  & $Adb -s $serial shell settings put system user_rotation 1
  Start-Sleep -Seconds 3
  $landscapeOut = Join-Path $EvidenceDir "android_release_landscape.png"
  cmd /c "`"$Adb`" -s $serial exec-out screencap -p > `"$landscapeOut`""
  Write-Output "Captured $landscapeOut ($((Get-Item $landscapeOut).Length) bytes)"

  & $Adb -s $serial shell settings put system user_rotation 0
  Start-Sleep -Seconds 1

  # Force-stop & relaunch persistence smoke check
  & $Adb -s $serial shell am force-stop "app.lumestead.client"
  Start-Sleep -Seconds 1
  & $Adb -s $serial shell am start -n "app.lumestead.client/.MainActivity"
  Start-Sleep -Seconds 3
  & $Adb -s $serial shell input keyevent 4 # KEYCODE_BACK

  $crashes = & $Adb -s $serial logcat -d -b crash
  if ($crashes -match "FATAL EXCEPTION") {
    throw "Fatal crash detected in logcat: $crashes"
  }

  Write-Output "Running integration_test/android_runtime_test.dart on $serial ..."
  & $Flutter test integration_test/android_runtime_test.dart -d $serial
  if ($LASTEXITCODE -ne 0) { throw "android_runtime_test failed" }

  Write-Output "ANDROID EMULATOR VERIFICATION PASSED ON $serial."
}
finally {
  if ($serial) {
    & $Adb -s $serial emu kill 2>$null | Out-Null
  }
  Start-Sleep -Seconds 2
  if ($emuProc -and -not $emuProc.HasExited) {
    $emuProc | Stop-Process -Force -ErrorAction SilentlyContinue
  }
}
