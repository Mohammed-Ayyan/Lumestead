# Lumestead — Verification & Feature Status (`STATUS.md`)

Last updated: **2026-12-05** (Phase 4 branch `phase-4`)

Legend:
- **Not planned** — Out of scope (`ios/` kept dormant; no CI job or support claims).
- **Implemented / Unverified at runtime** — Tested hermetically (`flutter test`, emulator/widget mocks) without full live OS/device/network runtime proof yet.
- **Verified** — Tested directly on real runtime/emulator/browser with cited concrete evidence.

## 1. Feature × Platform Matrix

| Feature | Status (Win / Web / And / iOS) | Hermetic / Static Evidence | Real Runtime / Target Evidence |
| --- | --- | --- | --- |
| Design System & Token Compliance | **Verified** (Win, Web, And) / **Not planned** (iOS) | `token_compliance_test.dart`, `phase4_accessibility_scale_test.dart` (`200%` text scale + reduced motion), `flutter analyze --fatal-infos` | Real Windows screenshots (`900×600`, `1280×800`, `1440×900` dark/light), Android 35 portrait/landscape onboarding screencaps, Chrome & Edge WASM/JS screenshots |
| No-Mock-Data & Zero-Native-Backend Guarantee | **Verified** | `no_mock_data_test.dart`, `native_no_lumestead_backend_test.dart`, `secret_scan.py --history` | Zero demo media in `app-release.apk` `assets/` (`0.92 MiB`) or `build/web/`; native targets strictly talk to GitHub only |
| Windows Installer, Min Window & Brand Icons | **Verified** (Win) | `tools/generate_brand_mark.dart`, `packaging/windows/lumestead.iss`, `flutter_window.cpp` | `Lumestead-Setup-x64.exe` silent install -> DPI clamp `900×600` (`1125×750` px @125%) -> clean uninstall (`unins000.exe`) retaining `%APPDATA%` DB (`verify_windows_installer.ps1`) |
| OS Credential Storage & Backup Exclusion | **Verified** (Win, And) / **Verified Proxy** (Web) / **Not planned** (iOS) | `token_coordinator_test.dart`, `data_extraction_rules.xml` | Win two-process Credential Manager write/`cmdkey /list`/read/delete (`0` plaintext hits); Android 35 Keystore write/read/delete (`android_runtime_test.dart`); Web `HttpOnly; Secure; SameSite=Lax` cookie |
| Drift SQLite Metadata Index & Offline Cache | **Verified** (Win, And, Web) | `sqlite_fts_search_test.dart`, `connection_native.dart`, `connection_web.dart` | Win `%APPDATA%\Lumestead Contributors\Lumestead\lumestead_index.sqlite` (outside OneDrive) offline fallback; Android offline fallback; Chrome & Edge IndexedDB reload persistence |
| 20,000-Item Library Profile Benchmark | **Verified** (Win, Web Chrome) | `windows_bench_20k_test.dart`, `synthetic_library_perf_test.dart` | 3 Windows `--profile` runs (543–544 frames): `p50=12.02–12.10ms`, `p95=16.44–17.10ms`, `p99=18.37–19.96ms`, peak RSS `737.8–751.4 MiB` (<= 800 MiB budget after `autoDispose` fix) |
| Local H.264/MP4 Video Playback (`MediaKit`) | **Verified** (Win, And emulator) / **Unverified** (Web) / **Not planned** (iOS) | `video_engine_test.dart` (`lumestead_clip_01.mp4`) | Windows `windows_media_runtime_test.dart` (`status=playing`, `960×540`, `2669ms`); Android 35 `-gpu host` (RTX 4050 GLES 3.1, `media_kit` enforces S/W rendering on emulators) `android_media_runtime_test.dart` (`status=playing`, `960×540`, `2669ms`) |
| Android Hardened Release APK / AAB / Split | **Verified** (APK/AAB + Emulator) | `build.gradle.kts` R8/shrinkResources, `proguard-rules.pro` | Universal APK `102.7 MB`; `--split-per-abi`: `armeabi-v7a` `32.1 MB`, `arm64-v8a` `34.5 MB`, `x86_64` `39.0 MB`; AAB `79.1 MB`; `aapt2` audited |
| iOS Target | **Not planned** | Out of scope (`build-ios-unsigned` removed from CI; `ios/` kept dormant) | Not built or supported |
| Hosted Web WASM, JS Fallback, Public Demo & `web_auth` | **Verified** (Chrome, Edge, Automated Proxy Tests) | `services/web_auth/test/security.test.mjs` (`12/12` separately named tests covering cookies, PKCE state/replay, open redirect, CSRF, headers, rate limit, SSRF, `405`, `no-store`/`no-cache`, monthly 10 GB cap 80%/100%, persistence, rollover, daily IP/user caps, `413` max blob) + `web_demo_modes_and_budget_test.dart` | `verify_web_targets.mjs` headless Chrome & Edge CDP on WASM + JS fallback (`0` uncaught exceptions, IndexedDB reload persistence, CORS verification against `api.github.com` & `raw.githubusercontent.com`, live `405` & headers) |

## 2. Explicit Unverified Runtime Items (`unverified`)

1. **Video codecs beyond local H.264/MP4 (`unverified`):** HEVC (H.265), VP9, AV1 playback, Web HTML5 `<video>`, hardware-decoded Android playback on physical hardware (`HUMAN_TODO.md` #6), and interactive `ViewerScreen` streaming over live GitHub `/api/media/*` (`Range`) are unverified at runtime (Viewer fallback card verified in `codec_compatibility_test.dart`).
2. **HEIC native pixel decoding (`unverified`, `ADR-007`):** Container detection (`ftypheic`/`mif1`) and `"Download original"` fallback messaging are verified on Windows and Android 35 emulator; `ADR-007` proposes options `(a)`–`(c)` awaiting human approval.
3. **Interactive OS Photo Picker / Explorer File Picker (`unverified`):** Android Photo Picker (`file_selector_android`) and Windows Explorer native file dialog / drag-and-drop are **unverified** interactively (automated tests use `PickedMediaCandidate` and `DropTarget` callbacks; manual steps in `HUMAN_TODO.md` #5–6).
4. **Signed-in Library & Viewer Rotation (`unverified`):** Onboarding portrait/landscape rotation (`android_release_portrait.png`, `android_release_landscape.png`) and desktop resize (`900×600`, `1280×800`, `1440×900`) are verified; rotating an active signed-in Library grid or fullscreen Viewer on a physical mobile device is **unverified** at runtime (covered only in widget tests).
5. **Live GitHub Production & Management OAuth / Write Suite, `lumestead-test-large` 5k Benchmark & `lumestead-demo-photos` (`unverified`):** Blocked on human App registration, public CC0 demo repo creation, second-account testing, and Device Flow token (`HUMAN_TODO.md` #1–4, #8–10; live 5k harness ready in `integration_test/windows_live_bench_5k_test.dart`).
6. **iOS Platform:** **Not planned** (out of scope; `ios/` directory kept dormant).
