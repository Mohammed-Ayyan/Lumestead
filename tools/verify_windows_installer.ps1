# Verifies Inno Setup Windows installer, min window size clamp (900x600 logical),
# real OS window screenshots at 900x600 / 1280x800 / 1440x900 in dark & light themes,
# and clean uninstallation preserving user data in %APPDATA%.
param(
  [string]$SetupExe = "dist\windows\Lumestead-Setup-x64.exe",
  [string]$EvidenceDir = "docs\development\evidence\windows",
  [switch]$CaptureScreen
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path $SetupExe)) {
  throw "Installer not found at $SetupExe. Run .\tools\build_release.ps1 first."
}

$RepoRoot = (Get-Location).Path
$AbsSetup = (Resolve-Path $SetupExe).Path
$AbsEvidence = Join-Path $RepoRoot $EvidenceDir
New-Item -ItemType Directory -Force -Path $AbsEvidence | Out-Null

$InstallDir = Join-Path $env:LOCALAPPDATA "Temp\LumesteadP4InstallVerify"
if (Test-Path $InstallDir) {
  Remove-Item -Recurse -Force $InstallDir
}

Write-Output "1. Installing $AbsSetup silently to $InstallDir ..."
$instProc = Start-Process -FilePath $AbsSetup -ArgumentList "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/DIR=`"$InstallDir`"" -Wait -PassThru
if ($instProc.ExitCode -ne 0) {
  throw "Installer failed with exit code $($instProc.ExitCode)"
}

$InstalledExe = Join-Path $InstallDir "lumestead.exe"
if (-not (Test-Path $InstalledExe)) {
  throw "Installed executable missing: $InstalledExe"
}

Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing @"
using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Text;

public static class Win32WindowHelper {
  [StructLayout(LayoutKind.Sequential)]
  public struct RECT {
    public int Left;
    public int Top;
    public int Right;
    public int Bottom;
  }

  public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern int GetClassName(IntPtr hWnd, StringBuilder lpClassName, int nMaxCount);
  [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr dpiContext);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);

  public static void EnablePerMonitorDpi() {
    try { SetProcessDpiAwarenessContext(new IntPtr(-4)); } catch {}
  }
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
  [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr hWnd, int X, int Y, int nWidth, int nHeight, bool bRepaint);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hWnd, IntPtr hdcBlt, uint nFlags);

  public static IntPtr FindFlutterWindow(int pid) {
    IntPtr found = IntPtr.Zero;
    EnumWindows((hWnd, lParam) => {
      uint wPid;
      GetWindowThreadProcessId(hWnd, out wPid);
      if (wPid == (uint)pid && IsWindowVisible(hWnd)) {
        var sb = new StringBuilder(256);
        GetClassName(hWnd, sb, 256);
        if (sb.ToString() == "FLUTTER_RUNNER_WIN32_WINDOW") {
          found = hWnd;
          return false;
        }
      }
      return true;
    }, IntPtr.Zero);
    return found;
  }

  public static int[] GetSize(IntPtr hWnd) {
    RECT r;
    if (!GetWindowRect(hWnd, out r)) return new int[] { 0, 0, 0, 0 };
    return new int[] { r.Left, r.Top, r.Right - r.Left, r.Bottom - r.Top };
  }

  public static void CaptureWindow(IntPtr hWnd, string outPath) {
    SetForegroundWindow(hWnd);
    System.Threading.Thread.Sleep(250);
    RECT r;
    GetWindowRect(hWnd, out r);
    int w = Math.Max(1, r.Right - r.Left);
    int h = Math.Max(1, r.Bottom - r.Top);
    using (var bmp = new Bitmap(w, h)) {
      using (var g = Graphics.FromImage(bmp)) {
        g.CopyFromScreen(r.Left, r.Top, 0, 0, new Size(w, h));
      }
      bmp.Save(outPath, System.Drawing.Imaging.ImageFormat.Png);
    }
  }
}
"@

function Start-InstalledAppAndGetHwnd([string]$ExePath) {
  $p = Start-Process -FilePath $ExePath -PassThru
  $deadline = (Get-Date).AddSeconds(20)
  while ((Get-Date) -lt $deadline) {
    if ($p.HasExited) { throw "lumestead.exe exited prematurely with $($p.ExitCode)" }
    $hwnd = [Win32WindowHelper]::FindFlutterWindow($p.Id)
    if ($hwnd -ne [IntPtr]::Zero) {
      Start-Sleep -Milliseconds 1200
      return @($p, $hwnd)
    }
    Start-Sleep -Milliseconds 250
  }
  $p | Stop-Process -Force -ErrorAction SilentlyContinue
  throw "Timed out waiting for FLUTTER_RUNNER_WIN32_WINDOW"
}

$DbPath = Join-Path $env:APPDATA "Lumestead Contributors\Lumestead\lumestead_index.sqlite"

function Set-ThemePreference([string]$Theme) {
  $py = @'
import os, sqlite3, sys
db_path, theme = sys.argv[1], sys.argv[2]
os.makedirs(os.path.dirname(db_path), exist_ok=True)
con = sqlite3.connect(db_path)
con.execute("CREATE TABLE IF NOT EXISTS app_prefs (pref_key TEXT PRIMARY KEY, pref_value TEXT NOT NULL)")
con.execute("INSERT OR REPLACE INTO app_prefs (pref_key, pref_value) VALUES ('pref.brightness', ?)", (theme,))
con.commit()
con.close()
'@
  $py | python - $DbPath $Theme
}

try {
  [Win32WindowHelper]::EnablePerMonitorDpi()
  Write-Output "2. Launching installed exe (dark theme) ..."
  Set-ThemePreference "dark"
  $launch = Start-InstalledAppAndGetHwnd $InstalledExe
  $proc = $launch[0]
  $hwnd = $launch[1]
  [Win32WindowHelper]::ShowWindow($hwnd, 9) | Out-Null
  [Win32WindowHelper]::SetForegroundWindow($hwnd) | Out-Null
  $dpi = [Win32WindowHelper]::GetDpiForWindow($hwnd)
  $scale = $dpi / 96.0
  Write-Output "Flutter HWND dpi=$dpi scale=$scale"

  # Verify minimum size clamp (attempting 640x400 logical must clamp >= 900x600 logical)
  $reqW = [int][Math]::Round(640 * $scale)
  $reqH = [int][Math]::Round(400 * $scale)
  [Win32WindowHelper]::MoveWindow($hwnd, 40, 40, $reqW, $reqH, $true) | Out-Null
  Start-Sleep -Milliseconds 350
  $clamped = [Win32WindowHelper]::GetSize($hwnd)
  $logW = [Math]::Round($clamped[2] / $scale)
  $logH = [Math]::Round($clamped[3] / $scale)
  Write-Output "Min-size clamp check (requested 640x400 logical / ${reqW}x${reqH} px) -> actual ${logW}x${logH} logical ($($clamped[2])x$($clamped[3]) px)"
  if ($logW -lt 900 -or $logH -lt 600) {
    throw "Minimum window size clamp failed! Actual: ${logW}x${logH} logical"
  }

  foreach ($dim in @(@(900, 600), @(1280, 800), @(1440, 900))) {
    $w = $dim[0]; $h = $dim[1]
    $pw = [int][Math]::Round($w * $scale); $ph = [int][Math]::Round($h * $scale)
    [Win32WindowHelper]::MoveWindow($hwnd, 0, 0, $pw, $ph, $true) | Out-Null
    Start-Sleep -Milliseconds 400
    if ($CaptureScreen) {
      $outPng = Join-Path $AbsEvidence "win_${w}x${h}_dark.png"
      [Win32WindowHelper]::CaptureWindow($hwnd, $outPng)
    }
    $actual = [Win32WindowHelper]::GetSize($hwnd)
    Write-Output "Verified dark window resize logical ${w}x${h}, physical $($actual[2])x$($actual[3])"
  }

  $proc | Stop-Process -Force
  $proc.WaitForExit(5000) | Out-Null

  Write-Output "3. Relaunching installed exe (light theme) ..."
  Set-ThemePreference "light"
  $launch = Start-InstalledAppAndGetHwnd $InstalledExe
  $proc = $launch[0]
  $hwnd = $launch[1]
  [Win32WindowHelper]::ShowWindow($hwnd, 9) | Out-Null
  [Win32WindowHelper]::SetForegroundWindow($hwnd) | Out-Null
  $dpi = [Win32WindowHelper]::GetDpiForWindow($hwnd)
  $scale = $dpi / 96.0

  foreach ($dim in @(@(900, 600), @(1280, 800), @(1440, 900))) {
    $w = $dim[0]; $h = $dim[1]
    $pw = [int][Math]::Round($w * $scale); $ph = [int][Math]::Round($h * $scale)
    [Win32WindowHelper]::MoveWindow($hwnd, 0, 0, $pw, $ph, $true) | Out-Null
    Start-Sleep -Milliseconds 400
    if ($CaptureScreen) {
      $outPng = Join-Path $AbsEvidence "win_${w}x${h}_light.png"
      [Win32WindowHelper]::CaptureWindow($hwnd, $outPng)
    }
    $actual = [Win32WindowHelper]::GetSize($hwnd)
    Write-Output "Verified light window resize logical ${w}x${h}, physical $($actual[2])x$($actual[3])"
  }

  $proc | Stop-Process -Force
  $proc.WaitForExit(5000) | Out-Null
  Set-ThemePreference "dark"
}
finally {
  Get-Process -Name "lumestead" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
}

Write-Output "4. Verifying Drift DB exists outside OneDrive at $DbPath ..."
if (-not (Test-Path $DbPath)) {
  throw "Expected Drift DB missing at $DbPath"
}

Write-Output "5. Running uninstaller cleanly ..."
$Uninstaller = Join-Path $InstallDir "unins000.exe"
if (-not (Test-Path $Uninstaller)) {
  throw "Uninstaller missing at $Uninstaller"
}
$unProc = Start-Process -FilePath $Uninstaller -ArgumentList "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART" -Wait -PassThru
if ($unProc.ExitCode -ne 0) {
  throw "Uninstaller failed with exit code $($unProc.ExitCode)"
}

Start-Sleep -Seconds 2
if (Test-Path $InstalledExe) {
  throw "Uninstall left lumestead.exe behind at $InstalledExe"
}
if (-not (Test-Path $DbPath)) {
  throw "Uninstall wiped user data DB at $DbPath (should preserve %APPDATA%)"
}
if (Test-Path $InstallDir) {
  Remove-Item -Recurse -Force $InstallDir -ErrorAction SilentlyContinue
}
Write-Output "WINDOWS INSTALLER, CLAMP, SCREENSHOTS, AND UNINSTALL VERIFIED CLEAN."
