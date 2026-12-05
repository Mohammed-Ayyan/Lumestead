# Lumestead — Verification & Feature Status (`STATUS.md`)

Last updated: **2026-12-05** (Phase 4 branch `phase-4`)

Legend:
- **Not started** — Not yet implemented.
- **Configured, not built** — Platform project hardened and validated statically / in CI workflow; requires target OS toolchain (`macOS` / Xcode) to compile.
- **Implemented** — Built and verified hermetically (`flutter test`, `GitFaithfulGitHubEmulator`, `git` CLI cross-checks), awaiting live GitHub human OAuth consent (`LUMESTEAD_LIVE=1`) or physical device smoke test.
- **Verified** — Tested directly on real target/runtime (Windows 11 x64, Android 35 WHPX emulator, Chrome & Edge headless CDP, live local `web_auth` HTTP server) with cited evidence.

## 1. Feature × Platform Matrix

| Feature | Status (Win / Web / And / iOS) | Hermetic / Static Evidence | Real Runtime / Target Evidence |
| --- | --- | --- | --- |
| Design System & Token Compliance | **Verified** (Win, Web, And) / **Configured** (iOS) | `token_compliance_test.dart`, `phase4_accessibility_scale_test.dart` (`200%` text scale + reduced motion), `flutter analyze --fatal-infos` | Real Windows screenshots (`900×600`, `1280×800`, `1440×900` dark/light), Android 35 portrait/landscape screencaps, Chrome & Edge WASM/JS screenshots |
| No-Mock-Data Production Guarantee | **Verified** | `no_mock_data_test.dart`, `secret_scan.py --history` | Zero mock providers/tokens in `lib/` or compiled `build/web/` WASM/JS bundles |
| Windows Installer, Min Window & Brand Icons | **Verified** (Win) | `tools/generate_brand_mark.dart`, `packaging/windows/lumestead.iss`, `flutter_window.cpp` | `Lumestead-Setup-x64.exe` silent install -> DPI clamp `900×600` (`1125×750` px @125%) -> clean uninstall (`unins000.exe`) retaining `%APPDATA%` DB (`verify_windows_installer.ps1`) |
| OS Credential Storage & Backup Exclusion | **Verified** (Win, And) / **Verified Proxy** (Web) / **Configured** (iOS) | `token_coordinator_test.dart`, `android/app/src/main/res/xml/data_extraction_rules.xml`, `ios/Runner/Info.plist` | Win two-process Credential Manager write/`cmdkey /list`/read/delete + 0 plaintext hits; Android 35 Keystore write/read/delete (`android_runtime_test.dart`); Web `HttpOnly; Secure; SameSite=Lax` cookie |
| Drift SQLite Metadata Index & Offline Cache | **Verified** (Win, And, Web) | `sqlite_fts_search_test.dart`, `lib/data/local/connection_native.dart` & `connection_web.dart` | Win `%APPDATA%\Lumestead Contributors\Lumestead\lumestead_index.sqlite` (outside OneDrive) offline fallback pass; Android offline fallback pass; Chrome & Edge IndexedDB reload persistence |
| Desktop Keyboard Shortcuts & Drag-and-Drop | **Verified** (Widget) / **Pending Manual Explorer DnD** (`HUMAN_TODO.md` #5) | `phase4_keyboard_dnd_test.dart` (Tab, `/`, `Esc`, Viewer arrows/`I`/`F`/`Esc`, secondary context menu, `DropTarget`) | Native OS Explorer DnD & file-picker dialog listed in `HUMAN_TODO.md` #5 |
| 20,000-Item Library Profile Performance | **Verified** (Win, Web Chrome) | `synthetic_library_perf_test.dart` | Windows `--profile` `flutter drive`: `frames=41 p50=9.43ms p95=14.29ms p99=68.39ms rss_mb=515.2`; Phase 1 Chrome profile benchmark `p95 <= 16.6ms` |
| Android Hardened Release APK / AAB | **Verified (Emulator)** | `build.gradle.kts` R8/shrinkResources, `proguard-rules.pro`, `AndroidManifest.xml` | `app-release.apk` (102.7 MB) & `app-release.aab` (79.1 MB); `aapt2` verified `INTERNET` only + `allowBackup=false`; Android 35 emulator zero fatal crash logs |
| iOS Static Configuration & Privacy Manifest | **Configured, not built** | `Info.plist`, `PrivacyInfo.xcprivacy`, `Podfile` (`iOS 15.0`), `project.pbxproj`, `actionlint` clean | Awaits push to `macos-latest` CI `build-ios-unsigned` / Mac Xcode (`HUMAN_TODO.md` #7) |
| Hosted Web WASM, JS Fallback & Proxy Hardening | **Verified** (Chrome, Edge, Local Proxy) | `services/web_auth/test/security.test.mjs` (`4/4`), `hosted_web_isolation_test.dart`, `deploy/web/*` | `verify_web_targets.mjs` WASM + JS fallback in Chrome & Edge (`0` exceptions, `POST` `405`, CSP/HSTS/Referrer-Policy headers verified) |
| Media Format & Codec Compatibility | **Verified** (Probe + Fallback UI) | `codec_compatibility_test.dart`, `video_engine_test.dart` | Verified JPEG/PNG/WebP/GIF/HEIC/corrupt probe & `Download original` fallback card for unsupported video codecs |
| Live GitHub OAuth & Write Suite (`LUMESTEAD_LIVE=1`) | **Implemented (Blocked on Human)** | `git_faithful_emulator_test.dart`, `write_engine_integration_test.dart`, `test/live/github_live_write_test.dart` | Awaits human App registration + Device Flow tokens (`HUMAN_TODO.md` #1–4) |

## 2. Host Verification Snapshot (`phase-4`)

- **Windows (`b1772cf` -> `phase-4`):** Release `.exe` + Inno Setup `.exe` built & verified; two-process CredMgr + AppData DB outside OneDrive + `--profile` 20k `p95=14.29ms` + 6 Win32 screenshots inspected.
- **Android (`8e4955c`):** Hardened release APK (`102.7 MB`) + AAB (`79.1 MB`) built; Android 35 WHPX emulator booted, portrait/landscape screencaps inspected, Keystore & SQLite offline passed.
- **iOS & CI (`39e38cb`):** `Info.plist` & `PrivacyInfo.xcprivacy` plist-validated, `Podfile` added, `.github/workflows/ci.yml` validated cleanly with `actionlint 1.7.12`.
- **Web (`3244726`):** `flutter build web --wasm` & JS fallback built and verified cleanly on Chrome & Edge via CDP + live `services/web_auth` security headers (`4/4` Node tests + `verify_web_targets.mjs`).
