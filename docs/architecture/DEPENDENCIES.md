# Lumestead — Verified Dependencies & API Sources (`DEPENDENCIES.md`)

Last verified: **2026-12-04**
Target Toolchain: **Flutter 3.50.1 (stable) / Dart 3.14.0**

> Rule A2.2: Every framework, package, and external API assumption is verified against official documentation (`docs.flutter.dev`, `pub.dev`, `docs.github.com`) and recorded here with source and verification date.

## 1. Core Toolchain & Design Primitives

| Component / Package | Version | Purpose | Platforms | Licence | Verified Source & Date |
| --- | --- | --- | --- | --- | --- |
| **Flutter SDK** | `3.50.1` (stable) | Shared cross-platform UI & engine | Win, And, iOS, Web | BSD-3-Clause | `releases_windows.json` / `docs.flutter.dev` (2026-12-04) |
| **Dart SDK** | `3.14.0` | Language & isolate runtime | Win, And, iOS, Web | BSD-3-Clause | `releases_windows.json` (2026-12-04) |
| `material_ui` | `^1.0.0` | Decoupled Material primitives & localization delegates (`GlobalMaterialLocalizations.delegates`) | All | BSD-3-Clause | `pub.dev/packages/material_ui` (2026-12-04) |
| `cupertino_ui` | `^1.0.0` | Decoupled Cupertino primitives (iOS scroll/dialogs) | All | BSD-3-Clause | `pub.dev/packages/cupertino_ui` (2026-12-04) |
| `lucide_icons_flutter` | `^4.0.5` | Open-licensed editorial stroke icon font (`lib/` free of `material.dart`) | Win, And, iOS, Web | MIT / ISC | `pub.dev/packages/lucide_icons_flutter` (2026-12-04) |

> **Rule A3 Note:** `package:flutter/material.dart` and `package:flutter/cupertino.dart` are deprecated in Flutter 3.50 and strictly forbidden across Lumestead.

## 2. Application Packages

| Package | Version | Purpose | Platforms | Licence | Verified Source & Date |
| --- | --- | --- | --- | --- | --- |
| `flutter_riverpod` | `^3.4.2` | State management & DI (`ADR-001`) | Win, And, iOS, Web | MIT | `pub.dev/packages/flutter_riverpod` (2026-12-04) |
| `go_router` | `^18.1.5` | Declarative routing, `StatefulShellRoute`, auth guards | Win, And, iOS, Web | BSD-3-Clause | `pub.dev/packages/go_router` (2026-12-04) |
| `drift` | `2.35.4` | Type-safe SQLite metadata & ETag/offline cache | Win, And, iOS, Web | MIT | `pub.dev/packages/drift` (2026-12-04) |
| `drift_flutter` | `0.3.1` | Cross-platform Drift initializer (`driftDatabase` + WASM) | Win, And, iOS, Web | MIT | `pub.dev/packages/drift_flutter` (2026-12-04) |
| `sqlite3` | `3.9.2` | Native & Web WASM SQLite bindings (`web/sqlite3.wasm`) | Win, And, iOS, Web | MIT | `pub.dev/packages/sqlite3` (2026-12-04) |
| `flutter_secure_storage` | `11.2.0` | OS secure token storage (Win CredMgr, Keystore `minSdk 24`, Keychain) | Win, And, iOS, Web | BSD-3-Clause | `pub.dev/packages/flutter_secure_storage` (2026-12-04) |
| `dio` | `5.11.1` | HTTP client with cancellation, ETag, rate-limit interceptors | Win, And, iOS, Web | MIT | `pub.dev/packages/dio` (2026-12-04) |
| `crypto` | `^3.0.8` | Git blob SHA-1 (`blob <len>\0...`) & SHA-256 hashing | All (Pure Dart) | BSD-3-Clause | `pub.dev/packages/crypto` (2026-12-04) |
| `exif` | `3.3.0` | Pure-Dart EXIF extraction (JPEG, TIFF, HEIC, PNG, WebP) | All (Pure Dart) | BSD-3-Clause | `pub.dev/packages/exif` (2026-12-04) |
| `image` | `4.13.1` | Isolate-offloaded decode, resize, WebP/JPEG derivative encoding | All (Pure Dart) | MIT | `pub.dev/packages/image` (2026-12-04) |
| `url_launcher` | `6.3.3` | External browser launch (`github.com/login/device`, app installations, hosted login) | Win, And, iOS, Web | BSD-3-Clause | `pub.dev/packages/url_launcher` (2026-12-04) |
| `path` | `1.9.1` | Cross-platform path joins for local thumbnail cache | All (Pure Dart) | BSD-3-Clause | `pub.dev/packages/path` (2026-12-04) |
| `path_provider` | `2.1.6` | OS cache & app support paths (behind platform adapter) | Win, And, iOS | BSD-3-Clause | `pub.dev/packages/path_provider` (2026-12-04) |
| `intl` | `^0.20.2` | Date/timeline formatting and number localization | All (Pure Dart) | BSD-3-Clause | `pub.dev/packages/intl` (2026-12-04) |
| `file_selector` | `^1.1.0` | Native/web file picker & save-as location dialogs | Win, And, iOS, Web | BSD-3-Clause | `pub.dev/packages/file_selector` (2026-12-05) |
| `share_plus` | `^13.3.1` | OS native share sheet for photos & videos | Win, And, iOS, Web | BSD-3-Clause | `pub.dev/packages/share_plus` (2026-12-05) |
| `desktop_drop` | `^0.8.4` | Drag-and-drop file ingestion target across desktop & mobile | Win, And, iOS, Web | MIT | `pub.dev/packages/desktop_drop` (2026-12-05) |
| `media_kit` | `^1.2.6` | Cross-platform video/audio player core (`ADR-005`) | Win, And, iOS, Web | MIT | `pub.dev/packages/media_kit` (2026-12-05) |
| `media_kit_video` | `^2.0.1` | Hardware-accelerated `Video` & `VideoController` rendering | Win, And, iOS, Web | MIT | `pub.dev/packages/media_kit_video` (2026-12-05) |
| `media_kit_libs_video` | `^1.0.7` | Native libmpv/FFmpeg video runtime binaries | Win, And, iOS, Web | MIT | `pub.dev/packages/media_kit_libs_video` (2026-12-05) |
| `flutter_launcher_icons` | `^0.14.4` | Dev tool generating icons/manifests from `assets/branding/lumestead_icon.png` | Dev CLI | MIT | `pub.dev/packages/flutter_launcher_icons` (2026-12-05) |

## 3. GitHub API Limits & Policies Verified (`docs.github.com`, 2026-12-04)

- **GitHub App Manifest & Device Flow:** Manifest flow (`POST /settings/apps/new` + `/app-manifests/{code}/conversions`) supports `default_permissions` & `request_oauth_on_install`, while `Enable Device Flow` must be toggled manually in App settings (`https://github.com/settings/apps/<slug>`). Device Flow refresh (`grant_type=refresh_token`) omits `client_secret` (public client).
- **User-to-server token expiry:** Access token (`ghu_`) expires after **8 hours** (`28,800 s`); refresh token (`ghr_`) expires after **6 months** (`15,897,600 s`) unused and rotates on every refresh.
- **Single file limits:** Hard block at **100 MiB** for regular Git pushes; Git push warning at **50 MiB**; Contents API JSON returns Base64 `content` only for files **`<= 1 MiB`** (use `Accept: application/vnd.github.v3.raw` or Git Blobs API `/git/blobs/{sha}` for `1–100 MiB`).
- **Repository size guidance:** Recommend keeping `.git` ideally **`< 1 GB`**, strongly **`< 5 GB`** (hard push limit `2 GB/push`, on-disk guidance `< 10 GB`).
- **Git Trees API truncation:** `recursive=1` truncates above **100,000 entries** or **7 MB** payload (`"truncated": true`). Lumestead falls back to iterative non-recursive subtree fetches when `truncated == true`.
- **Rate limits:** Authenticated REST limit **5,000 req/hr**; secondary rate limits apply to bursty content creation. Conditional requests (`If-None-Match` ETag) do not consume rate-limit quota on `304 Not Modified`.
- **Terms & Acceptable Use:** GitHub prohibits using repositories as general-purpose CDNs or abusive bandwidth-heavy media hosting. Lumestead surfaces these limits and storage guidance transparently in onboarding and settings.
