# Lumestead — Platform & Compatibility Matrix (`PLATFORM_MATRIX.md`)

Last verified: **2026-12-05** | Target SDK: **Flutter 3.50.1 / Dart 3.14.0** (`phase-4` branch)

## 1. Platform Verification Summary

| Platform | Verification Status | Local / Key Storage | Window / Adaptive UX | Build & Runtime Evidence |
| --- | --- | --- | --- | --- |
| **Windows 10/11 (x64)** | **Verified** | Windows Credential Manager (`cmdkey` two-process test) + Drift SQLite in `%APPDATA%\Lumestead Contributors\Lumestead\lumestead_index.sqlite` (outside OneDrive) | Enforced min window `900×600` DPI-scaled (`WM_GETMINMAXINFO` + `WM_WINDOWPOSCHANGING`), keyboard shortcuts, context menus, `DropTarget` | `lumestead.exe` Release + `Lumestead-Setup-x64.exe` Inno Setup 6.7.3 verified; 3 × `--profile` 20k runs (543–544 frames): `p95=16.44–17.10ms`, peak RSS `737.8–751.4 MiB`; real `MediaKit` MP4 (`960×540`, `2669ms`); 6 Win32 screenshots |
| **Android (API 24+)** | **Verified (Emulator)** | Android Keystore / `EncryptedSharedPreferences` + Drift SQLite (`/data/user/0/app.lumestead.client/files/lumestead_index.sqlite`), `allowBackup="false"`, excluded from backup XML | Edge-to-edge API 35, Photo Picker/SAF without `READ_MEDIA_*`, onboarding rotation verified (signed-in gallery rotation **unverified**), predictive back | Universal APK (`102.7 MB`), split APKs (`32.1`/`34.5`/`39.0 MB`), AAB (`79.1 MB`); Android 35 WHPX emulator verified Keystore, Drift offline, & `MediaKit` S/W MP4 (`960×540`, `2669ms`) |
| **Hosted Web (Preview)** | **Verified (Read-Only)** | Server-side encrypted `HttpOnly; Secure; SameSite=Lax` cookie (`services/web_auth`); Drift Web WASM `sqlite3.wasm` + `drift_worker.js` via IndexedDB | Read-only isolation enforced (`LUMESTEAD_HOSTED_PREVIEW=true`, 0 write routes), strict CSP/HSTS/Referrer-Policy headers | `flutter build web --wasm` AND JS fallback verified in headless Chrome & Edge via CDP (`0` JS exceptions, IndexedDB reload persistence, `POST /api/github/*` `405`), screenshots in `docs/development/evidence/web/` |
| **iOS (15.0+)** | **Configured, not built** | iOS Keychain (`KeychainAccessibility.first_unlock_this_device`) + Drift SQLite | Safe areas, adaptive tablet/mobile layout, `NSPhotoLibraryUsageDescription` | Hardened `Info.plist`, `PrivacyInfo.xcprivacy`, `Podfile` (`iOS 15.0`), `LaunchScreen.storyboard`; `ci.yml` (`build-ios-unsigned` on `macos-latest`) linted clean with `actionlint 1.7.12`. Awaits macOS/CI push (`HUMAN_TODO.md` #7) |

## 2. Media Format & Codec Compatibility Matrix

| Format / Codec | Windows 10/11 | Android (API 24+) | iOS (15.0+) | Web Preview | Fallback Behaviour |
| --- | --- | --- | --- | --- | --- |
| **JPEG** | **Verified** (`image` + engine + lossless EXIF GPS strip) | **Verified** (`image` + engine) | Implemented (native engine) | **Verified** (CanvasKit / Skwasm) | Always displays inline + lossless EXIF strip on native upload |
| **PNG** | **Verified** (`PureDartMediaDecoder` + engine) | Implemented | Implemented | Verified | Inline preview + thumbnail generation |
| **WebP** | **Verified** (`PureDartMediaDecoder` container probe + engine) | Implemented | Implemented | Verified | Inline preview |
| **GIF** | **Verified** (`PureDartMediaDecoder` + engine) | Implemented | Implemented | Verified | Inline preview |
| **HEIC / HEIF** | **Verified graceful degradation** (`PureDartMediaDecoder` detects `ftypheic`/`mif1`, reports OS-codec message) | OS codec on API 28+ + fallback notice | Native `ImageIO` (configured) | Unsupported inline -> actionable fallback message + Download original | Never freezes or crashes; shows explicit fallback notice (`codec_compatibility_test.dart`) |
| **H.264 / MP4** | `media_kit` (`libmpv`) | `media_kit` (`libmpv`) | `media_kit` (`libmpv`) | HTML5 `<video>` (hardware/browser dependent) | Unsupported/headless state shows codec card + **Download original** |
| **HEVC (H.265)** | `media_kit` (`libmpv`, device codecs) | `media_kit` (MediaCodec hardware) | `media_kit` / AVFoundation | Browser dependent (often unsupported) | Shows actionable unsupported codec card + **Download original** |
| **VP9** | `media_kit` (`libmpv`) | `media_kit` (API 24+ MediaCodec) | `media_kit` (software/libmpv) | Chrome / Edge native | Shows actionable unsupported codec card + **Download original** |
| **AV1** | `media_kit` (`libmpv` / `dav1d`) | Android 10+ hardware / `dav1d` | Software `libmpv` / iOS 17+ hardware | Modern Chrome / Edge native | Shows actionable unsupported codec card + **Download original** |

## 3. Adaptive Layout & Accessibility Verification

- Tested real Flutter viewports at `390×844` (mobile), `768×1024` (tablet), `900×600` (minimum Windows), `1280×800`, and `1440×900` (desktop dark & light), plus Android 35 emulator portrait & landscape.
- Verified `200%` text scaling (`TextScaler.linear(2.0)` clamped smoothly) with `disableAnimations: true` across `390×844`, `768×1024`, and `1280×800` (`phase4_accessibility_scale_test.dart`: `androidTapTargetGuideline` & `labeledTapTargetGuideline` passing, zero overflow).
- Confirmed zero `Platform.isX` calls inside `lib/`.
