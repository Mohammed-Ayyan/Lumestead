# Lumestead — Platform Matrix (`PLATFORM_MATRIX.md`)

Last verified: **2026-12-04** | Target SDK: **Flutter 3.50.1 / Dart 3.14.0**

## Phase 0 Spike Verification Status

| Spike | Status | Result / Notes |
| --- | --- | --- |
| **Tree scan + Git blob SHA-1 dedup (5,000 files)** | **Verified (spike)** | `dart run spikes/tree_scan_5k_spike.dart`: 5,000 entries hashed in `33 ms`, scanned/indexed in `5 ms`, 500-item duplicate lookup in `1 ms` (`500/500` matched). |
| **Device-flow login** | **researched, unverified** | GitHub App Device Flow endpoints (`8h` user token, `6mo` rotating refresh) documented in `ADR-002`; awaits human GitHub App Client ID (A8). |
| **Drift on web (SQLite WASM)** | **researched, unverified** | `drift_flutter ^0.3.0` + `sqlite3.wasm` + `drift_worker.js` documented; not yet executed in browser. |
| **Video playback (`media_kit`)** | **researched, unverified** | `media_kit ^1.2.6` / `ADR-005` researched on pub.dev; not yet compiled or exercised on targets. |
| **HEIC / HEIF decoding** | **researched, unverified** | `heic_to_png_jpg` / `heic_native` researched on pub.dev; not yet exercised on targets. |

## Target Capabilities & Fallbacks

| Capability | Windows 10/11 | Android (API 24+) | iOS (iOS 14+) | Hosted Web (Read-Only Preview) | Status |
| --- | --- | --- | --- | --- | --- |
| **App Mode** | Full Read/Write | Full Read/Write | Full Read/Write | **Read-Only Preview** | Phase 1 UI active |
| **Authentication** | GitHub App Device Flow / BYO Client ID | GitHub App Device Flow / BYO Client ID | GitHub App Device Flow / BYO Client ID | Server-side Auth Code + PKCE + HTTP-only cookie | `researched, unverified` (live) |
| **Token Storage** | Windows Credential Manager (`flutter_secure_storage` v11) | Android Keystore (`minSdk 24`) | iOS Keychain | Server-side encrypted session cookie | `researched, unverified` |
| **Local Index (SQLite)** | Drift native FFI | Drift native FFI | Drift native FFI | Drift Web WASM (`sqlite3.wasm` + `drift_worker.js`) | `researched, unverified` |
| **JPEG / PNG / WebP / GIF** | Native Flutter engine codecs | Native Flutter engine codecs | Native Flutter engine codecs | Browser Canvas / Skwasm / CanvasKit | **Verified** in Phase 1 demo |
| **HEIC / HEIF** | `heic_native` / `heic_to_png_jpg` adapter | `BitmapFactory` (API 28+) + fallback | Native `ImageIO` | `libheif-js` WASM / server proxy fallback | `researched, unverified` |
| **EXIF Extraction** | Pure Dart `exif` | Pure Dart `exif` | Pure Dart `exif` | Pure Dart `exif` / proxy metadata | `researched, unverified` |
| **Video Playback** | `media_kit` (`libmpv`) | `media_kit` (`libmpv`) | `media_kit` (`libmpv`) | Browser `<video>` + codec capability fallback | `researched, unverified` |
| **File Pick / Drag-Drop** | `file_picker` + `desktop_drop` | `file_picker` / photo picker | `file_picker` / PHPicker | Disabled (read-only preview) | `researched, unverified` |
| **Build Verification** | Blocked locally (VS C++ workload absent); CI configured | Android SDK 36.0.0 ready; APK unbuilt | Unsigned CI (`macos-latest`) only | `flutter build web --wasm` verified | Web WASM built |
