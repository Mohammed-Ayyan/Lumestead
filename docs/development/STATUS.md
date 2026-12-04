# Lumestead — Verification & Feature Status (`STATUS.md`)

Last updated: **2026-12-04**

Legend:
- **Not started** — Not yet implemented.
- **UI only (mock data)** — Never used in production (`lib/` has zero mock providers).
- **Implemented** — Real code wired end-to-end and tested hermetically (`flutter test` / `FakeGitHubTransport`), pending live GitHub App/token verification (`LUMESTEAD_LIVE=1`).
- **Verified** — Tested directly against real target runtime or live GitHub / OAuth broker with cited evidence.

## 1. Feature × Platform Matrix

| Feature | Status (Win / And / iOS / Web) | Hermetic Evidence | Live Evidence |
| --- | --- | --- | --- |
| Design System & Token Compliance | **Verified** (Web) / **Implemented** (Win, And, iOS) | `token_compliance_test.dart`, `flutter analyze --fatal-infos` | Chrome WASM & `--profile` build (`2026-12-04`) |
| No-Mock-Data Production Guarantee | **Verified** | `no_mock_data_test.dart` (scans `lib/` + `pubspec.yaml`), zero `FakeStorageProvider` / `assets/demo` in product | Checked compiled `build/web` bundle for zero demo/secret strings |
| GitHub Native Device Flow & Secure Storage | **Implemented** | `token_coordinator_test.dart`, `lumestead_app_test.dart` (Device Code UI), `github_storage_provider_test.dart` (`401` redaction) | Pending human: register GitHub App, tick Enable Device Flow, run `LUMESTEAD_LIVE=1` |
| Hosted Web PKCE + Read-Only Proxy (`services/web_auth`) | **Implemented** | `node --test services/web_auth/test/security.test.mjs` (4/4 pass) | Pending human: register GitHub App & live callback roundtrip |
| Installation Repo Discovery & Public EXIF Gate | **Implemented** | `github_storage_provider_test.dart` (`/user/installations`), `security_gate_and_viewer_test.dart` | Pending human: install app + run `github_live_integration_test.dart` |
| Git Tree Scan, Subtrees, ETag `304` & Drift Index | **Implemented** | `github_storage_provider_test.dart` (`NativeDatabase.memory()` offline fallback & `304`), `spikes/tree_scan_5k_spike.dart` | Pending human: seed repos via `tools/seed_repos.mjs` & compare `git ls-tree` |
| Media Thumbnail Cache, Local Resize & JPEG EXIF Decode | **Implemented** | `PureDartMediaDecoder` (`compute` isolate) + `LocalThumbCache` (`lumestead_cards.dart`, `viewer_screen.dart`) | Pending human: fetch real private/public JPEG/HEIC/MP4 in live test |
| Adaptive Shell, Onboarding, Albums, Search & Viewer | **Implemented** | `lumestead_app_test.dart` (6 viewports, 200% text scale, semantics guidelines) | Chrome live web preview tested Phase 1; Phase 2 awaiting live repo |
| Phase 3 Writes (Upload, Album Commit, Rename, Delete) | **Not started** (Deferred to Phase 3) | Write UI controls disabled/hidden in Phase 2 Read-Only mode | — |

## 2. Host Toolchain & Platform Constraints (`2026-12-04`)

- **Windows native desktop:** Blocked on host until Windows **Developer Mode** (`start ms-settings:developers`) and Visual Studio `"Desktop development with C++"` workload are enabled.
- **Android / iOS native:** Verify connected devices/emulators via `flutter devices`; iOS signed builds run on macOS (`macos-latest`).
- **Secret Hygiene:** `python tools/secret_scan.py --history` clean across working tree and full commit history.

## 3. Human-Required Actions Checklist (Rule A8)

| Item | Status | Needed For |
| --- | --- | --- |
| Run `node tools/setup_github_app.mjs` & click `Create GitHub App` | Pending human | Generates `.env.local`, `env/web_auth.local.env`, `env/flutter.local.json` |
| Tick `Enable Device Flow` + `Expire user authorization tokens` in GitHub App settings | Pending human | Live native sign-in & rotating refresh tokens |
| Install GitHub App on `lumestead-test-private`, `lumestead-test-public`, `lumestead-test-large` | Pending human | Live repository discovery |
| Provide `LUMESTEAD_TEST_GITHUB_TOKEN` (or `gh auth login`) & run `node tools/seed_repos.mjs` | Pending human | Seed media, unicode filenames, HEIC, video & 5,000-image repo |
| Run `tools/bootstrap.ps1 live-test` (`LUMESTEAD_LIVE=1`) | Pending human | Upgrade matrix cells to `Verified` |
| Choose open-source licence (`Apache-2.0` / `AGPL-3.0`), App Store/Keystore signing, Hosting | Pending human | Phase 4/5 release |
