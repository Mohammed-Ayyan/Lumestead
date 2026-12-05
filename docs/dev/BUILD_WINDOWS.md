# Building & Packaging Lumestead for Windows (`BUILD_WINDOWS.md`)

## Prerequisites
- **Flutter SDK:** `3.50.1` (`Dart 3.14.0`, stable channel)
- **Visual Studio 2022 / Build Tools:** *"Desktop development with C++"* workload + Windows 10/11 SDK
- **Windows Developer Mode:** Enabled (`Settings -> Privacy & security -> For developers`)
- **Inno Setup 6:** User-scope install via `winget install --id JRSoftware.InnoSetup --scope user` (`%LOCALAPPDATA%\Programs\Inno Setup 6\ISCC.exe`)

> **OneDrive Tip:** Developing inside a OneDrive-synced folder can cause file-lock errors during CMake `LIBMPV_EXTRACT` or MSBuild linking. For cleanest builds, clone outside OneDrive (e.g. `C:\src\lumestead`). If `build\windows\x64\libmpv\mpv` fails to rename to `include` during a clean release configure, rename `build\windows\x64\libmpv\mpv` to `include` once and re-run `.\tools\build_release.ps1`.

## Build Release & Installer
```powershell
.\tools\build_release.ps1
```
Outputs:
- `build\windows\x64\runner\Release\lumestead.exe`
- `dist\windows\Lumestead-windows-x64.zip`
- `dist\windows\Lumestead-Setup-x64.exe` (when `ISCC.exe` is present)

Pass `-DefineFile env\flutter.local.json` to target a self-hosted GitHub App configuration.

## Runtime Paths & Verification
- **Credentials:** Windows Credential Manager (`cmdkey`) via `FlutterSecureStorageAdapter` (never stored in files or SQLite).
- **Local Metadata Index:** `%APPDATA%\Lumestead Contributors\Lumestead\lumestead_index.sqlite` (explicitly placed outside OneDrive `Documents`).
- **Minimum Window Size:** `900×600` logical DIPs scaled by monitor DPI (`WM_GETMINMAXINFO` and `WM_WINDOWPOSCHANGING` in `windows/runner/flutter_window.cpp` & `win32_window.cpp`).
- **Automated Verification:** Run `.\tools\verify_windows_installer.ps1` and `flutter test integration_test/windows_db_offline_test.dart -d windows`.

## Code Signing (Human Step — `Rule A8`)
Release builds are currently unsigned (`SmartScreen` prompts *More info -> Run anyway*). Supply an Authenticode code-signing certificate (EV/OV or Azure Trusted Signing) in CI to sign `lumestead.exe` and `Lumestead-Setup-x64.exe`.
