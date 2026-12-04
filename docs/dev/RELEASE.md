# Windows Packaging & Release Builds (`docs/dev/RELEASE.md`)

Lumestead uses **Inno Setup (`packaging/windows/lumestead.iss`) + portable ZIP** for unsigned Phase 2.5 releases (`ADR-006`), embedding the public official GitHub App configuration from `env/flutter.official.json`.

## Building Windows Release Artifacts

1. Verify Windows toolchain readiness:
   ```powershell
   .\tools\bootstrap.ps1 doctor
   ```
   Confirm **Developer Mode** is ON and Visual Studio **"Desktop development with C++"** is installed. For fastest incremental builds, keep the checkout outside OneDrive (`C:\src\lumestead`).
2. Run the release build script:
   ```powershell
   .\tools\build_release.ps1
   ```
   Outputs:
   - `dist/windows/Lumestead-windows-x64.zip` (portable bundle)
   - `dist/windows/Lumestead-Setup-x64.exe` (when Inno Setup 6 `ISCC.exe` is installed)
3. Pass `-DefineFile env/flutter.local.json` to target a custom developer/self-hosted app instead of `env/flutter.official.json`.

## Unsigned Installer & SmartScreen Note

Phase 2.5 Windows binaries are unsigned. When running on a clean Windows 10/11 PC, Windows Defender SmartScreen shows **"Windows protected your PC"** — click **More info → Run anyway**. Authenticode/Trusted Signing and signed MSIX packaging are scheduled for Phase 4/5 (`Rule A8`).
