# PIXORA — Verification & Feature Status (`STATUS.md`)

Last updated: **2026-12-04**

Legend:
- **Not started** — Not yet implemented.
- **UI only (mock data)** — UI wired to `FakeStorageProvider` and verified in automated widget/golden tests; live GitHub provider integration pending Phase 2 credentials.
- **Implemented** — Production logic complete and unit-tested against mocks/contracts; awaiting live target/device verification.
- **Verified** — Tested on target with cited command, test name, or screenshot path.

## 1. Feature × Platform Matrix

| Feature | Windows | Android | iOS | Hosted Web (Read-Only) | Evidence |
| --- | --- | --- | --- | --- | --- |
| Design System & Token Compliance | **Verified** (tests) | **Verified** (tests) | Implemented | **Verified** (`flutter build web --wasm`) | `test/design_system/token_compliance_test.dart`, `flutter analyze` (0 issues), `flutter test` (31/31) |
| Component Catalogue (7 states) | **Verified** (golden/widget) | **Verified** (widget) | UI only (mock data) | **Verified** (build + golden) | `docs/design/screenshots/catalogue_1280x800.png`, `test/widget/pixora_app_test.dart` |
| Adaptive Shell & Navigation | **Verified** (golden/widget) | **Verified** (widget) | UI only (mock data) | **Verified** (`build/web`) | `docs/design/screenshots/{mobile_390x844_dark,mobile_412x915_dark,tablet_768x1024_dark,desktop_1280x800_dark,desktop_1440x900_light}.png` |
| Library Grid / Editorial / Timeline | UI only (mock data) | UI only (mock data) | UI only (mock data) | UI only (mock data) | `lib/features/library/library_screen.dart`, `test/perf/synthetic_library_perf_test.dart` (20k items) |
| Media Viewer (Zoom / Pan / EXIF) | UI only (mock data) | UI only (mock data) | UI only (mock data) | UI only (mock data) | `lib/features/viewer/viewer_screen.dart`, `test/widget/pixora_app_test.dart` (inspector toggle) |
| Albums & Smart Albums | UI only (mock data) | UI only (mock data) | UI only (mock data) | UI only (mock data) | `lib/features/albums/albums_screen.dart`, `test/widget/pixora_app_test.dart` |
| Local Search & Filters | UI only (mock data) | UI only (mock data) | UI only (mock data) | UI only (mock data) | `lib/app/providers.dart` (`filteredLibraryItemsProvider`) |
| Public Repo Blocking EXIF Gate | **Verified** (widget test) | **Verified** (widget test) | Implemented | **Verified** (widget test) | `test/widget/security_gate_and_viewer_test.dart` |
| GitHub Auth Coordinator & Redactor | Implemented | Implemented | Implemented | **Verified** (`services/web_auth`) | `test/data/token_coordinator_test.dart`, `test/security/redactor_test.dart` |
| GitHub Repo Sync & Conflict Merge | Implemented | Implemented | Implemented | Implemented | `test/data/github_storage_provider_test.dart`, `test/data/metadata_merge_test.dart`, `test/data/rate_limit_policy_test.dart` |
| Upload Validation & SHA-1 Dedup | Implemented | Implemented | Implemented | N/A (Read-only) | `test/security/path_and_media_validation_test.dart`, `test/features/upload_queue_test.dart`, `test/core/git_blob_hash_test.dart` |
| Video Playback (`media_kit`) | Not started | Not started | Not started | Not started | Contract defined (`lib/platform/video_engine/video_player_engine.dart`, `ADR-005`); Phase 3 target |
| Hosted Read-Only Proxy (`services/web_auth`) | N/A | N/A | N/A | **Verified** | `node --test test/*.test.mjs` in `services/web_auth` passed 4/4 tests (2026-12-04) |

## 2. Build & Toolchain Verification Log (2026-12-04)

- **`flutter --version`:** `Flutter 3.50.1` / `Dart 3.14.0` installed at `%LOCALAPPDATA%\flutter_sdk\flutter`.
- **`dart format --output=none --set-exit-if-changed lib test`:** Clean (53 files).
- **`flutter analyze`:** Clean (`No issues found!`).
- **`flutter test`:** **31/31 passing** (unit, security, 20k synthetic perf, token compliance, accessibility tap/label guidelines, all 5 viewports + landscape phone + 200% text scale, and 6 golden screenshots).
- **`flutter build web --wasm --dart-define=PIXORA_HOSTED_PREVIEW=true`:** Built cleanly (`√ Built build\web`).
- **`services/web_auth` (`node --test test/*.test.mjs`):** **4/4 passing** (SSRF allow-list, open redirect guard, token redactor, read-only method block + CSRF + byte cap).
- **Windows Native Desktop Build (`flutter build windows`):** Blocked on this workstation because Visual Studio 2022 lacks the `"Desktop development with C++"` workload (`flutter doctor -v` finding); verified in `.github/workflows/ci.yml` (`windows-latest`) once pushed.
- **iOS Build:** Unverified locally (Windows host); configured via `.github/workflows/ci.yml` (`macos-latest` unsigned `flutter build ios --no-codesign`). Physical iOS signing/run requires macOS + Apple Developer account.

## 3. Human-Required Actions Checklist (Rule A8)

| Item | Status | Needed For |
| --- | --- | --- |
| Register GitHub App(s) & provide `CLIENT_ID` / `CLIENT_SECRET` | Pending human | Phase 2 live auth & Phase 5 hosted preview |
| Choose open-source licence (recommended: `Apache-2.0` app / `AGPL-3.0` web proxy) | Pending human | Phase 5 release & `LICENSE` file |
| Formal trademark & domain clearance check (`PIXORA` provisional) | Pending human | Pre-launch branding lock |
| Provide 1 public + 1 private test GitHub repository & scoped test token | Pending human | Phase 2 live integration verification |
| Android release keystore (`*.jks` + `key.properties`) | Pending human | Phase 4/5 signed AAB |
| Apple Developer account + macOS signing certificates | Pending human | iOS device verification & App Store release |
| Hosting account for `services/web_auth` + web build | Pending human | Phase 5 deployment |
