# Lumestead — Verification & Feature Status (`STATUS.md`)

Last updated: **2026-12-04**

Legend:
- **Not started** — Not yet implemented.
- **UI only (mock data)** — UI wired to `FakeStorageProvider`; real GitHub/backend integration pending Phase 2+.
- **Implemented** — Built ahead of phase or tested only against fakes/mocks; never marked `Verified` until tested against real targets/services.
- **Verified** — Tested on real target/runtime with cited evidence.

## 1. Feature × Platform Matrix

| Feature | Windows | Android | iOS | Hosted Web (Read-Only) | Evidence |
| --- | --- | --- | --- | --- | --- |
| Design System & Token Compliance | Implemented | Implemented | Implemented | **Verified** | `flutter analyze --fatal-infos` (0 issues), `token_compliance_test.dart`, `lucide_icons_flutter ^4.0.5`, `flutter run -d chrome` |
| Component Catalogue (7 states) | Implemented | Implemented | Implemented | **Verified** | `docs/design/screenshots/catalogue_1280x800.png`, `lumestead_app_test.dart` |
| Onboarding & First-Run Guide | UI only (mock data) | UI only (mock data) | UI only (mock data) | UI only (mock data) | 4-step mock walkthrough (`onboarding_1280x800_dark.png`, `after_onboarding_1280x800_dark.png`, `lumestead_app_test.dart`) |
| Adaptive Shell & Quiet Switcher | Implemented | Implemented | Implemented | **Verified** | `after_mobile_390x844_dark.png`, `after_tablet_768x1024_dark.png`, `after_desktop_1280x800_dark.png`, 6 viewport tests |
| Library Grid / Editorial / Timeline | UI only (mock data) | UI only (mock data) | UI only (mock data) | UI only (mock data) | `FakeStorageProvider` + year jump keys + Chrome `--profile` 20k scroll (`p95=7.90–10.10ms`) |
| Media Viewer (Zoom / Pan / Scrub / EXIF) | UI only (mock data) | UI only (mock data) | UI only (mock data) | UI only (mock data) | `lib/features/viewer/viewer_screen.dart` + inline scrub bar & tap-hide chrome test |
| Albums & Smart Albums | UI only (mock data) | UI only (mock data) | UI only (mock data) | UI only (mock data) | `lib/features/albums/albums_screen.dart` |
| Local Search & Filters | UI only (mock data) | UI only (mock data) | UI only (mock data) | UI only (mock data) | `lib/app/providers.dart` |
| Public Repo Blocking EXIF Gate | UI only (mock data) | UI only (mock data) | UI only (mock data) | UI only (mock data) | Tested against `FakeStorageProvider` in `security_gate_and_viewer_test.dart` |
| GitHub Auth Coordinator & Redactor | Implemented | Implemented | Implemented | Implemented | Phase 2/5 code tested against `InMemorySecureStorageAdapter` fake |
| GitHub Repo Sync & Conflict Merge | Implemented | Implemented | Implemented | Implemented | Phase 2/3 code tested against `FakeGitHubTransport` |
| Upload Validation & SHA-1 Dedup | Implemented | Implemented | Implemented | N/A (Read-only) | Phase 3 code unit-tested offline |
| Video Playback (`media_kit`) | Not started | Not started | Not started | Not started | `researched, unverified` (`PLATFORM_MATRIX.md`) |
| Hosted Read-Only Proxy (`services/web_auth`) | N/A | N/A | N/A | Implemented | Phase 5 code tested against mock `fetchImpl` (`node --test`: 4/4) |

## 2. Build, Benchmark & Audit Measurements (2026-12-04)

- **`flutter --version`:** `Flutter 3.50.1` / `Dart 3.14.0`
- **`dart format --output=none --set-exit-if-changed lib test spikes`:** Clean (55 files)
- **`flutter analyze --fatal-infos`:** Clean (`No issues found!`)
- **`flutter test`:** `35/35` passing (including `token_compliance_test.dart`, 7 golden views, accessibility guidelines, onboarding flow, inline video scrub preview)
- **`node --test services/web_auth/test/security.test.mjs`:** `4/4` passing
- **`flutter build web --wasm --dart-define=LUMESTEAD_HOSTED_PREVIEW=true`:** Built `build\web`
- **`flutter run -d chrome --profile --dart-define=LUMESTEAD_BENCHMARK_20K=true`:**
  - Run 1 (`486` frames): `p50=5.30ms`, `p95=7.90ms`, `p99=14.90ms`, `max=249.40ms`
  - Run 2 (`458` frames): `p50=6.00ms`, `p95=10.10ms`, `p99=11.90ms`, `max=184.20ms`
- **`spikes/tree_scan_5k_spike.dart`:** `5,000` entries hashed in `33 ms`, indexed in `5 ms`, `500`-item dedup in `1 ms`
- **`tools/verify_licenses.py`:** `44/44` demo assets verified (`HTTP 200` + live Wikimedia Commons `CC0` / `Public domain`)
- **Windows / Android / iOS native builds:** Windows C++ workload missing on host; Android APK not yet built; iOS unsigned CI only (`macos-latest`).

## 3. Human-Required Actions Checklist (Rule A8)

| Item | Status | Needed For |
| --- | --- | --- |
| Register GitHub App(s) & provide `CLIENT_ID` / `CLIENT_SECRET` | Pending human | Phase 2 live auth & Phase 5 hosted preview |
| Choose open-source licence (recommended: `Apache-2.0` app / `AGPL-3.0` web proxy) | Pending human | Phase 5 release & `LICENSE` file |
| Formal trademark & domain clearance check (`Lumestead` provisional) | Pending human | Pre-launch branding lock |
| Provide 1 public + 1 private test GitHub repository & scoped test token | Pending human | Phase 2 live integration verification |
| Android release keystore (`*.jks` + `key.properties`) | Pending human | Phase 4/5 signed AAB |
| Apple Developer account + macOS signing certificates | Pending human | iOS device verification & App Store release |
| Hosting account for `services/web_auth` + web build | Pending human | Phase 5 deployment |
