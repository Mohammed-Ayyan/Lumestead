# Lumestead Phase 4 — Morning Report (`MORNING_REPORT.md`)

Generated: **2026-12-05** on branch **`phase-4`** (branched from `phase-3` tip `faa53c5`; **never pushed**, **never merged** to `main`).

---

## 1. Executive Summary

Lumestead completed Phase 4 overnight verification & hardening across **Windows 10/11**, **Android (API 24–36, WHPX Android 35 emulator)**, **Hosted Web Preview (WASM + JS fallback across Chrome & Edge)**, and **iOS static configuration & CI linting**.

> **Icon Review Notice:** New brand icons were generated via `tools/generate_brand_mark.dart` and `flutter_launcher_icons` under `assets/branding/` (`lumestead_mark.svg`, `lumestead_icon.png`, `lumestead_foreground.png`) and deployed across Windows, Android, iOS, and Web. Please review them before shipping a public release.

---

## 2. Verified vs Implemented vs Blocked

### Verified on Real Runtime / Emulators / Browsers
- **Windows 10/11 x64 (`b1772cf`):**
  - Built release binary (`build\windows\x64\runner\Release\lumestead.exe`), portable ZIP (`dist\windows\Lumestead-windows-x64.zip`), and Inno Setup 6.7.3 installer (`dist\windows\Lumestead-Setup-x64.exe`).
  - Silent install + uninstall (`tools/verify_windows_installer.ps1`) verified: DPI `120` (`1.25×`), Win32 min-size clamp (`640×400` logical clamped to `900×600` logical / `1125×750` px), dark & light window resizes (`900×600`, `1280×800`, `1440×900`), and uninstall removal while preserving `%APPDATA%\Lumestead Contributors\Lumestead\lumestead_index.sqlite`.
  - Two-process Windows Credential Manager write -> `cmdkey /list` -> separate-process read & delete -> `0` leftover probe entries & `0` plaintext token hits in AppData/LocalAppData.
  - Drift SQLite verified outside OneDrive (`%APPDATA%\Lumestead Contributors\Lumestead\lumestead_index.sqlite`) with offline cache fallback (`windows_db_offline_test.dart`).
  - Windows `--profile` 20,000-item scroll benchmark (3 runs × 543–544 frames via `flutter drive --profile -d windows`): `p50=12.02–12.10 ms`, `p95=16.44–17.10 ms`, `p99=18.37–19.96 ms`, peak RSS `737.8–751.4 MiB` (`<= 800 MiB` budget in `ARCHITECTURE.md` after `FutureProvider.autoDispose.family` + 64 MiB `ImageCache` cap).
  - Real `MediaKitVideoEngine` MP4 playback (`lumestead_clip_01.mp4`, `960×540`, `2669 ms`, `status=playing`) + HEIC fallback verified at Windows runtime (`windows_media_runtime_test.dart`).
  - 6 real Windows runner screenshots captured (`docs/development/evidence/windows/win_{900x600,1280x800,1440x900}_{dark,light}.png`) and visually inspected.
- **Android API 24–36 (`8e4955c`, labeled WHPX Android 35 emulator):**
  - Hardened `AndroidManifest.xml` (`label="Lumestead"`, `allowBackup="false"`, `usesCleartextTraffic="false"`, `enableOnBackInvokedCallback="true"`, `INTERNET` only without `READ_MEDIA_*`), `data_extraction_rules.xml`, `backup_rules.xml`, R8 minification & resource shrinking (`build.gradle.kts`, `proguard-rules.pro`).
  - Built universal release APK (`102.7 MB`), split APKs (`armeabi-v7a` `32.1 MB`, `arm64-v8a` `34.5 MB`, `x86_64` `39.0 MB`), release AAB (`79.1 MB`), and debug APK; verified APK manifest via `aapt2` (0 demo assets).
  - Booted `lumestead_api35` WHPX emulator, installed `app-release.apk`, captured real `adb exec-out screencap -p` portrait & landscape onboarding screenshots (`docs/development/evidence/android/`), tested `KEYCODE_BACK` + force-stop, verified 0 `FATAL EXCEPTION` in `logcat`, passed `integration_test/android_runtime_test.dart` and `android_media_runtime_test.dart` (`MediaKit` S/W MP4 `960×540`, `2669 ms` + HEIC fallback), stopped emulator cleanly.
- **Hosted Web Preview (`3244726`, Chrome + Microsoft Edge CDP):**
  - Built BOTH `flutter build web --wasm` and JS fallback (`flutter build web`); bundle hygiene scan `0` secrets / `0` `/enable-editing`.
  - Hardened `services/web_auth/src/server.mjs` (`CSP` with `frame-ancestors 'none'`, `Strict-Transport-Security`, `X-Content-Type-Options: nosniff`, `Referrer-Policy: no-referrer`, `Permissions-Policy`, `Cache-Control: private, no-store`); `security.test.mjs` `4/4` passed.
  - Verified headless Chrome & Edge via Node 22 CDP (`tools/verify_web_targets.mjs`) on both WASM & JS fallback: `0` uncaught runtime exceptions, `IndexedDB` persisted across page reload, live proxy headers + `POST` HTTP `405` enforced, screenshots in `docs/development/evidence/web/`.
  - Added deployment stack (`deploy/web/Dockerfile`, `deploy/web/nginx.conf`, `deploy/docker-compose.yml`, `docs/dev/DEPLOY_WEB.md`).
- **Cross-Platform Quality & Format Matrix:**
  - `test/platform/codec_compatibility_test.dart`: JPEG, PNG, WebP, GIF, HEIC fallback, corrupt input safety, unsupported video codec `Download original` card.
  - `test/widget/phase4_accessibility_scale_test.dart`: `200%` text scaling + reduced motion across mobile/tablet/desktop (`androidTapTargetGuideline` & `labeledTapTargetGuideline`).
  - Zero `Platform.isX` calls in `lib/`.

### Configured, Not Built (macOS Required)
- **iOS (`39e38cb`):** `Info.plist`, `PrivacyInfo.xcprivacy`, `Podfile` (`iOS 15.0`), `LaunchScreen.storyboard`, `project.pbxproj`, and `.github/workflows/ci.yml` (`build-ios-unsigned` on `macos-latest`) validated cleanly with Python `plistlib` & `actionlint 1.7.12`. Compilation awaits pushing `phase-4` / running on macOS.

### Blocked on Human Actions (`docs/development/HUMAN_TODO.md`)
1. **Live GitHub OAuth & Write Suite (`HUMAN_TODO.md` #1–4):** Register `--mode management` App (`Contents: write`), acquire fresh Device Flow tokens, run `.\tools\bootstrap.ps1 live-test`, verify token refresh without secret & reboot persistence.
2. **Windows Clean VM, Manual Explorer DnD / File-Picker & Authenticode Signing (`#5`).**
3. **Android Release `.jks` Keystore & Physical-Device Smoke Test (`#6`).**
4. **iOS macOS Signed IPA & Simulator/Hardware Smoke Test (`#7`).**
5. **Hosted Web Production TLS Hosting Secrets & Live Domain Verification (`#8`).**
6. **Legal/Governance (`Rule A8`):** Open-source licence selection (`Apache-2.0` app / `AGPL-3.0` web proxy) and trademark clearance.

---

## 3. Decisions & Installs Logged Overnight

- **Host Installs (all user-scope / SDK, no UAC):**
  - Inno Setup `6.7.3` -> `%LOCALAPPDATA%\Programs\Inno Setup 6\ISCC.exe`
  - Android SDK `system-images/android-35/google_apis/x86_64` + Gradle NDK `28.2.13676358` -> `%LOCALAPPDATA%\Android\Sdk`
  - `actionlint-py` `1.7.12` -> Python user Scripts directory
- **Engineering Decisions:**
  - Enforced Windows min-size `900×600` in **both** `WM_GETMINMAXINFO` and `WM_WINDOWPOSCHANGING` inside `FlutterWindow::MessageHandler` (`windows/runner/flutter_window.cpp`) before `HandleTopLevelWindowProc`.
  - Documented Windows screenshot capture method: overnight locked console desktop denies `CopyFromScreen` (`The handle is invalid`) and ANGLE DirectComposition swapchains bypass GDI `PrintWindow`; real Win32 screenshots were captured inside the live `lumestead.exe` HWND resized via Win32 `MoveWindow` FFI (`integration_test/windows_screenshots_test.dart`).
  - Excluded Android `sharedpref`, `database`, and `lumestead_thumbs/` from cloud backup/device transfer (`data_extraction_rules.xml`, `backup_rules.xml`) and pinned `usesCleartextTraffic="false"` (`INTERNET` permission only).

---

## 4. Inspect Built Artifacts & Screenshots

- **Screenshots:**
  - Windows (`900×600`, `1280×800`, `1440×900` dark & light): `docs/development/evidence/windows/`
  - Android 35 emulator (portrait & landscape): `docs/development/evidence/android/`
  - Web Chrome & Edge (WASM & JS fallback): `docs/development/evidence/web/`
- **Run built apps:**
  - Windows installer / exe: `dist\windows\Lumestead-Setup-x64.exe` or `build\windows\x64\runner\Release\lumestead.exe`
  - Android APK / AAB: `build\app\outputs\flutter-apk\app-release.apk`, `build\app\outputs\bundle\release\app-release.aab`
  - Full verification suite: `.\tools\bootstrap.ps1 check`
