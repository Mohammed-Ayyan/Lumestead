# PIXORA — Platform Matrix (`PLATFORM_MATRIX.md`)

Last verified: **2026-12-04** | Target SDK: **Flutter 3.50.1 / Dart 3.14.0**

| Capability | Windows 10/11 | Android (API 24+) | iOS (iOS 14+) | Hosted Web (Read-Only Preview) |
| --- | --- | --- | --- | --- |
| **App Mode** | Full Read/Write | Full Read/Write | Full Read/Write | **Read-Only Preview** (no write endpoints) |
| **Authentication** | GitHub App Device Flow (or BYO Client ID / optional broker) | GitHub App Device Flow (or BYO Client ID / optional broker) | GitHub App Device Flow (or BYO Client ID / optional broker) | Server-side Auth Code + PKCE + HTTP-only `Secure` cookie (`services/web_auth`) |
| **Token Storage** | Windows Credential Manager (`flutter_secure_storage` v11) | Android Keystore (`flutter_secure_storage` v11, `minSdk 24`) | iOS Keychain (`flutter_secure_storage` v11) | Server-side encrypted session cookie (tokens never enter browser JS) |
| **Local Index (SQLite)** | Drift native FFI (`sqlite3_flutter_libs`) | Drift native FFI (`sqlite3_flutter_libs`) | Drift native FFI (`sqlite3_flutter_libs`) | Drift Web WASM (`sqlite3.wasm` + `drift_worker.js`, OPFS/IndexedDB) |
| **Thumbnail Cache** | Local app cache dir (LRU bounded) + opt-in `.pixora/thumbs/` | Local app cache dir (LRU bounded) + opt-in `.pixora/thumbs/` | Local app cache dir (LRU bounded) + opt-in `.pixora/thumbs/` | Short-lived server in-memory resize + browser HTTP cache (no disk persistence) |
| **JPEG / PNG / WebP / GIF** | Native Flutter engine codecs | Native Flutter engine codecs | Native Flutter engine codecs | Browser Canvas / Skwasm / CanvasKit codecs |
| **HEIC / HEIF** | `heic_native` (`libheif`) / `heic_to_png_jpg` adapter; explicit unsupported fallback if missing | Platform `BitmapFactory` (API 28+) via `heic_native` + fallback | Native `ImageIO` / `CoreGraphics` via `heic_native` (built-in iOS support) | `libheif-js` WASM worker fallback (Safari supports natively; Chrome/Firefox via WASM) |
| **EXIF Extraction** | Pure Dart `exif` (`readExifFromBytes`) in background isolate | Pure Dart `exif` in background isolate | Pure Dart `exif` in background isolate | Pure Dart `exif` on sampled header bytes / proxy-provided metadata |
| **Video Playback** | `media_kit` (`libmpv` — H.264, HEVC, VP9, AV1, MP4, MOV, MKV, WebM) | `media_kit` (`libmpv` — H.264, HEVC, VP9, MP4, MOV, WebM) | `media_kit` (`libmpv` — H.264, HEVC, MP4, MOV) | Browser `<video>` (`media_kit` web / HTML5 — H.264 MP4, VP9 WebM; HEVC/MKV browser-dependent with plain fallback message) |
| **Video Poster & Duration** | `fc_native_video_thumbnail` / `media_kit` off-screen grab | `fc_native_video_thumbnail` (`MediaMetadataRetriever`) | `fc_native_video_thumbnail` (`AVAssetImageGenerator`) | Server-side / browser `<video>` seek-frame grab (subject to CORS/proxy Range support) |
| **File Pick / Drag-Drop** | `file_picker` + `desktop_drop` (multi-file & folder drop) | `file_picker` / system photo picker (multi-select) | `file_picker` / PHPicker (multi-select) | Disabled (read-only preview) |
| **Share / Export** | Save to disk (`file_picker` save dialog) + OS share | Save to gallery / OS share sheet | Save to Photos / OS share sheet | Download original (if permitted, via proxy) |
| **Build & CI Verification** | Local Windows build + GitHub Actions `windows-latest` | Local Android APK/AAB + GitHub Actions `ubuntu-latest` | Unsigned build via GitHub Actions `macos-latest` (`flutter build ios --no-codesign`); device signing requires human Apple Dev account | `flutter build web --wasm` + GitHub Actions |

## Known Platform Constraints & Fallbacks

1. **HEIC on Web & Older Android (< API 28):** Safari supports HEIC natively; Chromium/Firefox do not. PIXORA routes HEIC decoding through `MediaDecoderAdapter` and falls back to server-resized WebP preview on Hosted Web or clear "HEIC preview unavailable without conversion" messaging when decoding fails.
2. **Video Codecs on Web:** Browsers generally cannot decode MKV, ProRes, or non-standard audio/video container combinations without transcoding. PIXORA detects unsupported codecs via `VideoCapabilityProbe` and displays a clear explanation + "Download original" option instead of a broken player.
3. **iOS Signing:** As a Windows-hosted workspace, iOS compilation is verified via `macos-latest` unsigned CI builds (`flutter build ios --no-codesign`). Physical iPhone testing and App Store signing remain explicitly marked `Unverified (requires macOS + Apple Developer account)` in `STATUS.md`.
4. **Web WASM Headers:** Drift SQLite on Web uses OPFS when `Cross-Origin-Opener-Policy: same-origin` and `Cross-Origin-Embedder-Policy: require-corp` headers are present, and falls back gracefully to IndexedDB (`driftDatabase` `onResult` logging).
