# Lumestead — Phase 3 Overnight Engineering Log (`OVERNIGHT_LOG.md`)

Started: **2026-12-05T02:23:00+05:30** on branch `phase-3` (branched from `9be0701`).

## Protocol Commitments
- Commit after every milestone on `phase-3`; never push, rewrite history, or merge into `main`/`master`.
- Never automate GitHub login/consent or print secrets; record human-gated items in `HUMAN_TODO.md`.
- Run `flutter analyze --fatal-infos` + `flutter test` after every milestone.

### Milestone 1 — Git-Faithful GitHub Emulator (2026-12-05T02:27:45+05:30)
- **Done:** Built `test/support/git_faithful_github_emulator.dart` implementing canonical SHA-1 blob/tree/commit hashing, `/git/blobs` (with HTTP `Range`), `/git/trees` (recursive + truncated subtree traversal), `/git/commits`, `/git/refs` (strict fast-forward check), `/user`, `/user/installations`, `/contents`, `ETag`/`304`, and fault injection (`concurrentPushBeforeRefPatch`, `403 Retry-After`, `429`, `502`, `422`, archived repo, protected branch, SAML `403`, suspended installation).
- **Verified:** `test/data/git_faithful_emulator_test.dart` cross-checked blob, tree, and commit hashes bit-for-bit against `git` CLI (`git hash-object` / `git rev-parse HEAD^{tree}` / `git rev-parse HEAD`) + fault-mode assertions; `flutter analyze --fatal-infos` clean.
- **Blocked:** None.
- **Next:** Milestone 2 — Management Mode App (`--mode management`, separate Client ID / storage / auth controller, Settings → Enable/Disable editing, hosted web exclusion).

### Milestone 2 — Management Mode App & Hosted Web Isolation (2026-12-05T02:41:00+05:30)
- **Done:** Updated `tools/lib/setup_manifest.mjs`, `tools/setup_github_app.mjs`, `tools/get_user_token.mjs`, and `tools/test/setup_github_app.test.mjs` with `--mode management` (`Contents: write`, `Metadata: read`, no web callbacks, separate `LUMESTEAD_MANAGEMENT_*` keys). Added `AppConfig.managementClientId`/`managementAppSlug`, parameterized `SingleFlightTokenCoordinator` with `managementStorageKey`, added `ManagementAuthController` + `managementInstallationInspectionProvider`, updated `ConnectAppMode.management` + `OnboardingScreen` (`/enable-editing`) and Settings (`Enable editing` / `Disable editing` + Advanced overrides), preserving `readOnlyPreview: isHosted || !useManagement` and hosted web isolation. Added `test/security/hosted_web_isolation_test.dart` and expanded `services/web_auth/test/security.test.mjs`.
- **Verified:** `node --test tools/test/setup_github_app.test.mjs` (3/3), `node --test services/web_auth/test/security.test.mjs` (4/4), `python tools/secret_scan.py --history`, `flutter analyze --fatal-infos` (0 issues), `flutter test` (`59 passed, 5 skipped`).
- **Blocked:** Live GitHub Management App creation (`node tools/setup_github_app.mjs --mode management`) logged in `docs/development/HUMAN_TODO.md`.
- **Next:** Milestone 3 — Write engine via `StorageProvider`, lossless JPEG GPS strip, persisted upload queue, move/rename/delete/undo, bulk actions, and platform file transfer adapters.

### Milestone 3 — Write Engine, Lossless GPS Stripper, Upload Queue & Media Actions (2026-12-05T02:56:00+05:30)
- **Done:** Implemented `lib/core/utils/jpeg_gps_stripper.dart` (lossless JPEG APP1 TIFF/XMP GPS removal leaving entropy-coded `SOS..EOF` stream and camera tags untouched; wired into `PureDartMediaDecoder.stripExifLocation`). Hardened `MediaValidator` (`lib/core/security/media_validator.dart`) with Windows reserved names, trailing dot/space trimming, bidi/control char blocking, Latin NFC normalization, max length, and `resolveCollisionPath`. Extended `LumesteadUserError` (`archivedRepo`, `protectedBranch`, `conflict`, `fileTooLarge`, `quotaExceeded`, `managementPermissionRequired`), `StorageProvider`, `GitHubStorageProvider`, `LibraryController`, and `LumesteadLocalDatabase` (`schemaVersion => 2` with `upload_queue` metadata table) with `uploadBatch` (`<= 25` files, `<= 50 MiB`), atomic `.lumestead/` path-preserving `moveItems`/`renameItem`, and `deleteItems`/`undoDeleteCommit`. Added `lib/platform/file_transfer/file_transfer_adapter.dart` (`file_selector`, `share_plus`), `desktop_drop` Library drop target, `UploadQueueController` & `showUploadQueueSheet`, expanded `LumesteadSelectionBar`, and wired typed mass-delete guard, Undo toast, Download, Share, Rename, Move across Library and Viewer. Recorded new dependencies in `docs/architecture/DEPENDENCIES.md`.
- **Verified:** `test/core/jpeg_gps_stripper_test.dart` (5/5), `test/features/write_engine_integration_test.dart` (4/4), `test/widget/` (16/16 including 200% text scale & accessibility), `flutter analyze --fatal-infos` (0 issues), `python tools/secret_scan.py --history`. Goldens updated cleanly for the new header Upload button.
- **Blocked:** None.
- **Next:** Milestone 4 — `.lumestead/` metadata sync hardening (`manifest.json`, `minSupportedReader` read-only gate, smart albums serialized as filter queries, corrupt/missing resilience, two-client `A->B`/`B->A` convergence tests).

### Milestone 4 — `.lumestead/` Metadata Sync Hardening (2026-12-05T02:59:30+05:30)
- **Done:** Added JSON serialization (`toJson`/`fromJson`) for `SmartAlbumQuery` (`lib/domain/models/album.dart`), `ManifestSmartAlbumEntry` & `LumesteadManifestDocument` (`minSupportedReader`, `mediaRoots`, `thumbnailStorage`, `smartAlbums`), and `LumesteadMetadataMerger.mergeManifest` with strict commutative equal-timestamp tie-breaking across `mergeAlbum`, `mergeFavorites`, and `mergeManifest`. Updated `LibrarySnapshot` (`metadataRequiresNewerReader`, `minSupportedReader`, `metadataWarnings`) and `GitHubStorageProvider` + `LibraryScreen` to tolerate missing `.lumestead/`, ignore malformed/corrupt metadata files gracefully, load smart albums from `manifest.json`, and lock writes read-only with a warning banner when `minSupportedReader > currentSupportedVersion`. Expanded `test/data/metadata_merge_test.dart`.
- **Verified:** `flutter analyze --fatal-infos` (0 issues), `flutter test` (`72 passed, 5 skipped`).
- **Blocked:** None.
- **Next:** Milestone 5 — Real SQLite FTS search & lazy EXIF detail caching.

### Milestone 5 — Real SQLite FTS5 Search & Lazy Cached EXIF (2026-12-05T03:03:20+05:30)
- **Done:** Upgraded `LumesteadLocalDatabase` (`schemaVersion => 3`) with `media_search_docs` and FTS5 `media_fts` virtual table indexing title, filename, path, camera make/model, lens, codec, album names, year, capture date, and media type, plus fallback to `LIKE` if FTS5 is absent. Created `ParsedMediaQuery` (`lib/features/library/media_search_service.dart`) supporting free-text and structured tokens (`camera:`, `lens:`, `album:`, `type:`, `year:`, `fav:`, `after:`, `before:`). Wired `ftsSearchIdsProvider` + `LibraryController.enrichMetadataFromBytes` (lazy isolate EXIF & dimension extraction cached into Drift + `media_fts`), updated Viewer `_InspectorContent` with lazy extraction trigger, quick actions, and explicit EXIF-unavailable notice. Added `test/data/sqlite_fts_search_test.dart`.
- **Verified:** `flutter analyze --fatal-infos` (0 issues), `flutter test` (`74 passed, 5 skipped`).
- **Blocked:** None.
- **Next:** Milestone 6 — Real Video Playback via `media_kit` behind `VideoPlayerEngine` (`ADR-005`).

### Milestone 6 — Real Video Playback via `media_kit` (`ADR-005`) (2026-12-05T03:08:40+05:30)
- **Done:** Added `media_kit`, `media_kit_video`, and `media_kit_libs_video` (`docs/architecture/DEPENDENCIES.md` updated). Implemented `MediaKitVideoEngine` (`lib/platform/video_engine/media_kit_video_engine.dart`) behind `VideoPlayerEngine` + `videoPlayerEngineFactoryProvider`, initialized `MediaKit.ensureInitialized()` in `lib/main.dart`, and added `StorageProvider.resolveVideoPlaybackSource` with HTTP `Range` probing on GitHub `/git/blobs/{sha}` + `Media.memory` fallback. Replaced fake timer video scrubbing in `ViewerScreen` with real seek, play/pause, speed cycling (`0.5×`–`2×`), mute/unmute, fullscreen toggle, and an unsupported-codec card with a Download original action. Added `test/support/fake_video_player_engine.dart` and `test/platform/video_engine_test.dart`.
- **Verified:** `flutter analyze --fatal-infos` (0 issues), `flutter test` (`75 passed, 5 skipped`).
- **Blocked:** None.
- **Next:** Milestones 7 & 8 — Remove any remaining mock/placeholder paths, update `docs/user/*`, verify Phase 3 UI across mobile/tablet/desktop viewports + accessibility + token compliance.

### Milestones 7 & 8 — Mock Hygiene, User Docs, Accessibility & Viewport Verification (2026-12-05T03:11:30+05:30)
- **Done:** Audited `lib/` for mock/placeholder/TODO remnants (`no_mock_data_test` + pattern scan clean). Updated `docs/user/GETTING_STARTED.md`, `docs/user/FAQ.md`, and `docs/user/TROUBLESHOOTING.md` with plain-English instructions for Management Mode, lossless JPEG GPS stripping, upload commit limits, search syntax, mass-delete safeguards, and forward-commit Undo. Added `test/widget/phase3_management_ui_test.dart` verifying Settings Management Mode at `390x844`, `768x1024`, and `1280x800` (tap targets + labelled targets + zero overflow), `Disable editing` preserving read-only browsing, Upload Sheet layout, typed `DELETE` mass-delete safeguard, and Undo toast restore.
- **Verified:** `flutter analyze --fatal-infos` (0 issues), `test/widget/phase3_management_ui_test.dart` (5/5).
- **Blocked:** None.
- **Next:** Milestone 9 — Opt-in live write test suite (`test/live/github_live_write_test.dart`), `docs/development/STATUS.md` & `HUMAN_TODO.md` update, Chrome smoke check, and final `phase-3` verification & commit.

### Milestone 9 — Opt-In Live Write Suite, Status Matrix & Final Exit Checks (2026-12-05T03:16:00+05:30)
- **Done:** Created `test/live/github_live_write_test.dart` (`LUMESTEAD_LIVE=1` opt-in, refuses any repo not starting `lumestead-test-`, creates & cleans up throwaway `test/run-<id>` branch without touching `main`, exercises upload + lossless GPS verification + rename + favourite + album sync + delete + forward-commit undo). Updated `tools/bootstrap.ps1` (`check` runs setup Node tests too; `live-test` runs `test/live/`) and `docs/development/STATUS.md` with separate Hermetic Evidence vs Live Evidence columns.
- **Verified:** `.\tools\bootstrap.ps1 check`: `secret_scan.py --history` clean (206 files, 15 commits), `dart format` clean (92 files), `flutter analyze --fatal-infos` (0 issues), `flutter test` (`80 passed, 6 skipped`), `setup_github_app.test.mjs` (3/3), `security.test.mjs` (4/4). Built `build/web` WASM hosted preview (`LUMESTEAD_HOSTED_PREVIEW=true`), and smoke-tested `flutter run -d chrome` (`CHROME_SMOKE_READY=True`, stopped cleanly).
- **Blocked:** Live GitHub runs (`HUMAN_TODO.md` #1–5) await human browser OAuth/App consent.
- **Next:** Human executes `HUMAN_TODO.md` #1–3 (`node tools/setup_github_app.mjs --mode management`, `get-user-token`, `.\tools\bootstrap.ps1 live-test`), reviews `phase-3` PR/diff, and decides merge timing.

---

## Phase 4 — Platform Verification and Hardening (`phase-4` branch)

### Milestone P4-1 — Windows Release Hardening, Installer, Icons & Runtime Verification (2026-12-05T05:34:00+05:30)
- **Installed software:** User-scope Inno Setup `6.7.3` via `winget install --id JRSoftware.InnoSetup --scope user --silent --accept-package-agreements --accept-source-agreements --disable-interactivity` -> `C:\Users\sumiy\AppData\Local\Programs\Inno Setup 6\ISCC.exe` (no UAC prompt).
- **Done:**
  - Relocated Drift native SQLite path (`lib/data/local/connection_native.dart`) using `getApplicationSupportDirectory` (`%APPDATA%\Lumestead Contributors\Lumestead\lumestead_index.sqlite`) strictly outside OneDrive `Documents`.
  - Enforced DPI-aware minimum Win32 window size `900x600` (`WM_GETMINMAXINFO` + `WM_WINDOWPOSCHANGING` in `windows/runner/flutter_window.cpp` & `win32_window.cpp`), set Win32 title `Lumestead` (`windows/runner/main.cpp`) and `Runner.rc` product metadata (`Lumestead Contributors` / `Lumestead`).
  - Added `tools/generate_brand_mark.dart`, `flutter_launcher_icons.yaml` (`flutter_launcher_icons ^0.14.4`), and generated `assets/branding/*` plus launcher icons (`windows`, `android`, `ios`, `web`). Updated `packaging/windows/lumestead.iss` & `tools/build_release.ps1` (`ISCC.exe` user path).
  - Added real Windows integration checks (`integration_test/windows_cred_write_test.dart`, `windows_cred_read_clean_test.dart`, `windows_db_offline_test.dart`, `windows_bench_20k_test.dart`, `windows_screenshots_test.dart`), `tools/verify_windows_installer.ps1`, and `test/widget/phase4_keyboard_dnd_test.dart`.
- **Verified:**
  - `.\tools\build_release.ps1`: built `lumestead.exe`, `dist\windows\Lumestead-windows-x64.zip`, and `dist\windows\Lumestead-Setup-x64.exe` (exit 0; OneDrive `mpv` extract lock workaround documented for `BUILD_WINDOWS.md`).
  - `.\tools\verify_windows_installer.ps1`: silent install (`%LOCALAPPDATA%\Temp\LumesteadP4InstallVerify`), verified DPI `120` (`1.25x`), verified Win32 min clamp (`640x400` logical -> clamped `900x600` logical / `1125x750` px), verified dark & light window resizes (`900x600`, `1280x800`, `1440x900`), verified `lumestead_index.sqlite` in `%APPDATA%` outside OneDrive, silent uninstall (`unins000.exe`) removed exe & retained DB.
  - Real Windows screenshots captured (`windows_screenshots_test.dart` running real Win32 `lumestead.exe` HWND resized via Win32 `MoveWindow` FFI + `RenderRepaintBoundary.toImage` — documented why overnight locked session `CopyFromScreen` / GDI `PrintWindow` against ANGLE DirectComposition surface is unavailable while screen is locked) and visually inspected in `docs/development/evidence/windows/` (`900x600`, `1280x800`, `1440x900` dark & light).
  - Two-process Windows Credential Manager write -> `cmdkey /list` -> separate-process read & delete -> `0` remaining probe entries & `0` plaintext secret hits in `AppData`/`LocalAppData`.
  - Real Drift SQLite outside OneDrive & offline fallback (`windows_db_offline_test.dart` passed; path `C:\Users\sumiy\AppData\Roaming\Lumestead Contributors\Lumestead\lumestead_index.sqlite`).
  - Real Windows `--profile` 20k benchmark (`flutter drive --profile -d windows`): `frames=41 p50=9.43ms p95=14.29ms p99=68.39ms max=68.39ms rss_mb=515.2 max_rss_mb=515.2`.
  - Desktop keyboard/DnD (`phase4_keyboard_dnd_test.dart` 2/2 passed).
- **Blocked:** Interactive clean-VM test, Explorer drag-and-drop & OS file-picker dialog, and Authenticode signing logged in `HUMAN_TODO.md` #5.
- **Next:** Milestone P4-2 — Android emulator/runtime verification & release hardening.

### Milestone P4-2 — Android Release Hardening, APK/AAB Build & Emulator Runtime Verification (2026-12-05T06:18:00+05:30)
- **Installed software:** Android SDK `system-images/android-35/google_apis/x86_64` via `android.exe sdk install`, plus Android NDK `28.2.13676358` installed via Gradle into `%LOCALAPPDATA%\Android\Sdk`.
- **Done:**
  - Hardened `android/app/src/main/AndroidManifest.xml` (`label="Lumestead"`, `allowBackup="false"`, `usesCleartextTraffic="false"`, `enableOnBackInvokedCallback="true"`, `INTERNET` only without `READ_MEDIA_*` storage permissions, `https` VIEW `<queries>` for Device Flow browser handoff).
  - Added `android/app/src/main/res/xml/data_extraction_rules.xml` & `backup_rules.xml` excluding `sharedpref` (`FlutterSecureStorage`), `database`, and `lumestead_thumbs/` from cloud backup and device transfer.
  - Updated `android/app/build.gradle.kts` (`minSdk = maxOf(flutter.minSdkVersion, 24)`, `isDebuggable = false`, `isMinifyEnabled = true`, `isShrinkResources = true`, optional `android/key.properties` release signing) + `android/app/proguard-rules.pro` + `android/key.properties.example` + dark/light splash surfaces (`colors.xml`, `styles.xml`, `launch_background.xml`).
  - Added `integration_test/android_runtime_test.dart` & `tools/verify_android_emulator.ps1`.
- **Verified:**
  - `flutter build apk --release --dart-define-from-file=env/flutter.official.json` (`102.7 MB`, R8 minified & shrunk) + `flutter build appbundle --release` (`79.1 MB`) + `flutter build apk --debug`.
  - `aapt2 dump badging` & `dump xmltree` on `app-release.apk`: verified `app.lumestead.client`, `minSdkVersion: 24`, `targetSdkVersion: 36`, `INTERNET` only, `allowBackup=false`, `usesCleartextTraffic=false`, `enableOnBackInvokedCallback=true`.
  - Android 35 x86_64 emulator (`lumestead_api35`, WHPX accelerated, labeled emulator): installed & launched `app-release.apk`, captured real `adb exec-out screencap -p` portrait & landscape screenshots (`docs/development/evidence/android/`), tested force-stop & `KEYCODE_BACK`, zero crash logs in `logcat`, passed `integration_test/android_runtime_test.dart` (`keyStore=PASS`, Drift SQLite `/data/user/0/app.lumestead.client/files/lumestead_index.sqlite`, offline cache fallback PASS), and stopped emulator cleanly.
- **Blocked / Human:** Release `.jks` keystore (`HUMAN_TODO.md` #6) & physical Android device smoke test.
- **Next:** Milestone P4-3 — iOS static hardening & CI `actionlint` validation.

### Milestone P4-3 — iOS Static Audit, Privacy Manifest, Podfile & CI Validation (2026-12-05T06:20:00+05:30)
- **Installed software:** `actionlint-py` (`1.7.12`, user-scope via `python -m pip install --user actionlint-py`).
- **Done:**
  - Hardened `ios/Runner/Info.plist` (`CFBundleName: Lumestead`, `NSPhotoLibraryUsageDescription`, `NSPhotoLibraryAddUsageDescription`, `ITSAppUsesNonExemptEncryption: false`, strict `NSAppTransportSecurity` with `NSAllowsArbitraryLoads: false`, `LSApplicationQueriesSchemes: [https]`).
  - Added Apple Privacy Manifest `ios/Runner/PrivacyInfo.xcprivacy` (`NSPrivacyTracking: false`, required-reason API declarations for `UserDefaults`, `FileTimestamp`, `DiskSpace`, and `SystemBootTime`) and registered it in `ios/Runner.xcodeproj/project.pbxproj`.
  - Added `ios/Podfile` targeting `platform :ios, '15.0'` (`use_frameworks!`, enforcing `IPHONEOS_DEPLOYMENT_TARGET = '15.0'` across CocoaPods) matching `project.pbxproj`.
  - Updated `ios/Runner/Base.lproj/LaunchScreen.storyboard` background to `#17191B` (`sRGB 0.090, 0.098, 0.106`).
  - Updated `.github/workflows/ci.yml` (`build-web` exercises both `--wasm` and `--no-wasm`; native builds supply `--dart-define-from-file=env/flutter.official.json`; `build-ios-unsigned` builds cleanly on `macos-latest` with `--no-codesign`).
- **Verified:**
  - Python `plistlib` parse verified `ios/Runner/Info.plist` and `ios/Runner/PrivacyInfo.xcprivacy` valid Apple XML property lists.
  - `actionlint.exe .github/workflows/ci.yml`: exit `0` (0 workflow errors).
- **Blocked / Human:** iOS compilation requires macOS/Xcode (`Configured, not built` until CI `build-ios-unsigned` runs on push; Apple Developer signing in `HUMAN_TODO.md` #7).
- **Next:** Milestone P4-4 — Web WASM + JS fallback runtime verification, `web_auth` security headers & live proxy tests, and deployment containers.

### Milestone P4-4 — Web WASM & JS Fallback Verification, `web_auth` Security Headers & Deployment Containers (2026-12-05T09:25:00+05:30)
- **Done:**
  - Updated `web/index.html` (`title: Lumestead`, viewport meta, description) & `web/manifest.json` (`name: Lumestead`).
  - Hardened `services/web_auth/src/server.mjs` (`Referrer-Policy: no-referrer`, `Strict-Transport-Security`, `Permissions-Policy`, `Cache-Control: private, no-store` on `/api/media/*`, cross-platform `pathToFileURL` CLI entry) and expanded `services/web_auth/test/security.test.mjs` to assert all response security headers.
  - Added `deploy/web/Dockerfile`, `deploy/web/nginx.conf` (CSP, HSTS, COOP/COEP, `application/wasm`, `/auth`/`/api`/`/healthz` reverse proxy), `deploy/docker-compose.yml`, and `docs/dev/DEPLOY_WEB.md`.
  - Created `tools/verify_web_targets.mjs` (pure Node 22 + live `createPreviewServer` + headless Chrome & Microsoft Edge CDP verification).
- **Verified:**
  - `node --test services/web_auth/test/security.test.mjs`: `4/4` passed.
  - Built BOTH `flutter build web --wasm --dart-define=LUMESTEAD_HOSTED_PREVIEW=true --dart-define-from-file=env/flutter.official.json` AND `flutter build web` (JS fallback); bundle hygiene scans confirmed `0` secret patterns and `0` `/enable-editing` write routes.
  - `node tools/verify_web_targets.mjs wasm` & `node tools/verify_web_targets.mjs js`: verified Chrome (`chrome.exe`) AND Microsoft Edge (`msedge.exe`) mounted `flutter-view` cleanly with `0` uncaught JS exceptions, `IndexedDB` persisted across reload, `web_auth` security headers + `POST` HTTP `405` enforced live, and captured real browser CDP screenshots (`docs/development/evidence/web/web_{wasm,js}_{chrome,edge}.png`).
  - Verified `actionlint` clean on updated `.github/workflows/ci.yml`.
- **Blocked / Human:** Live deployment account & `GITHUB_CLIENT_SECRET` (`HUMAN_TODO.md` #8).
- **Next:** Milestone P4-5 — Cross-platform media compatibility matrix, accessibility/quality audit, documentation suite (`PLATFORM_MATRIX.md`, `STATUS.md`, `BUILD_*.md`, `GETTING_STARTED.md`), `MORNING_REPORT.md`, and final checks.

### Milestone P4-5 — Compatibility Matrix, Accessibility Scale Audit, Documentation Suite & Morning Report (2026-12-05T09:30:00+05:30)
- **Done:**
  - Added `test/platform/codec_compatibility_test.dart` (JPEG/PNG/WebP/GIF/HEIC/corrupt probe & unsupported video codec fallback card) and `test/widget/phase4_accessibility_scale_test.dart` (`200%` text scaling + reduced motion across compact/medium/desktop with tap-target guidelines).
  - Updated `docs/architecture/PLATFORM_MATRIX.md`, `docs/development/STATUS.md`, `docs/user/GETTING_STARTED.md` (Windows uninstall cache preservation), and authored `docs/dev/BUILD_WINDOWS.md`, `BUILD_ANDROID.md`, `BUILD_IOS.md`, `BUILD_WEB.md`, and `docs/development/MORNING_REPORT.md`.
- **Verified:**
  - Confirmed `0` `Platform.isX` calls in `lib/`.
  - Ran `dart format` cleanly and `.\tools\bootstrap.ps1 check` (secret scan clean across history, formatting clean, `flutter analyze --fatal-infos` 0 issues, full `flutter test`, Node setup & web_auth security tests).
- **Next:** Human owner reviews `docs/development/MORNING_REPORT.md`, `docs/development/HUMAN_TODO.md`, generated brand icons in `assets/branding/`, and decides merge / release steps.
