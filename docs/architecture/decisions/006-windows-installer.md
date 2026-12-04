# ADR-006: Windows Desktop Packaging & Unsigned Installer Strategy

- **Status:** Accepted (Phase 2.5)
- **Date:** 2026-12-05

## Context

Lumestead ships a native Windows 10/11 application (`flutter build windows --release`) containing an embedded public GitHub App `Client ID` (`env/flutter.official.json`) so normal users never configure keys, environment files, or terminal tools. We evaluated how to package the Windows release before code signing certificates are acquired in Phase 4/5:

1. **Unsigned MSIX (`msix` package):** Windows refuses to install an unsigned MSIX or an MSIX signed by a self-signed certificate unless the end user runs PowerShell/certmgr as Administrator to trust the `.cer` certificate in `LocalMachine\TrustedPeople` first. That violates Lumestead's zero-setup end-user requirement.
2. **Inno Setup (`.exe`) + Portable ZIP archive:** Inno Setup creates a standard per-user installer (`PrivilegesRequired=lowest`, no UAC elevation needed) alongside a clean `.zip` bundle. When unsigned, Windows Defender SmartScreen displays *"Windows protected your PC"* on first run, which any user can bypass via **More info → Run anyway** without certificates, PowerShell, or admin permissions.

## Decision

Adopt **Inno Setup (`packaging/windows/lumestead.iss`) + portable ZIP (`dist/windows/Lumestead-windows-x64.zip`)** built via `tools/build_release.ps1` (`--dart-define-from-file=env/flutter.official.json`) for Phase 2.5 unsigned distribution. Revisit **signed MSIX + EV/Trusted Signing** in Phase 4/5 once release signing infrastructure is funded and provisioned.

## Consequences

- Zero-setup installation on clean Windows 10/11 machines (per-user `%LocalAppData%\Lumestead`).
- Requires documenting the expected unsigned SmartScreen prompt in `docs/user/GETTING_STARTED.md` and `docs/dev/RELEASE.md` until Authenticode signing is enabled.
- Reproducible release script warns if built inside OneDrive sync directories and embeds only the public Client ID / App Slug (zero secrets).
