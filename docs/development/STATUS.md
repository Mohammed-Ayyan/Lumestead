# Lumestead — Verification & Feature Status (`STATUS.md`)

Last updated: **2026-12-05** (Phase 3 branch `phase-3`)

Legend:
- **Not started** — Not yet implemented.
- **Implemented** — Built and verified hermetically (`flutter test`, `GitFaithfulGitHubEmulator`, real `git` CLI cross-checks), awaiting human-gated live GitHub verification (`LUMESTEAD_LIVE=1`) or device target run.
- **Verified** — Tested directly on real target/runtime or live GitHub / OAuth broker with cited evidence.

## 1. Feature × Platform Matrix

| Feature | Status (Win / Web / And / iOS) | Hermetic Evidence | Live / Target Evidence |
| --- | --- | --- | --- |
| Design System & Token Compliance | **Verified** (Win, Web) / **Implemented** (And, iOS) | `token_compliance_test.dart`, `flutter analyze --fatal-infos` | Phase 2 Chrome WASM & Win release build; Phase 3 Chrome & `bootstrap.ps1 check` (`2026-12-05`) |
| No-Mock-Data Production Guarantee | **Verified** | `no_mock_data_test.dart`, `secret_scan.py --history` | Zero mock providers/placeholders in `lib/` |
| Git-Faithful GitHub Emulator | **Verified** | `git_faithful_emulator_test.dart` (`GitFaithfulGitHubEmulator`) | Blob/tree/commit SHA-1 verified bit-for-bit against `git hash-object` / `git mktree` / `git commit-tree` CLI |
| Two-App Auth & Management Mode | **Implemented** | `hosted_web_isolation_test.dart`, `tools/test/setup_github_app.test.mjs`, `services/web_auth/test/security.test.mjs`, `phase3_management_ui_test.dart` | Pending human (`HUMAN_TODO.md` #1–2): register `--mode management` App + Device Flow token |
| Lossless JPEG GPS EXIF Stripping | **Verified** (Engine) / **Implemented** (Upload UI) | `jpeg_gps_stripper_test.dart` (LE/BE + seed JPEGs via `exif` package + bit-for-bit `SOS..EOF` stream check), `write_engine_integration_test.dart` | Verified bit-for-bit scan stream preservation on real seed JPEGs |
| Hardened Upload Queue & Batch Commits | **Implemented** | `write_engine_integration_test.dart` (`25`-file commit split, SHA-1 dedup, concurrent push retry & conflict UI, Drift `upload_queue` table) | Pending human: `LUMESTEAD_LIVE=1` throwaway-branch run (`test/live/github_live_write_test.dart`) |
| Move / Rename / Delete / Undo / Bulk Actions | **Implemented** | `write_engine_integration_test.dart` (`.lumestead/` path updates + forward-commit Undo), `phase3_management_ui_test.dart` (typed `DELETE` mass-delete guard + Undo toast), `fileTransferAdapter` | Pending human: `LUMESTEAD_LIVE=1` throwaway-branch run (`HUMAN_TODO.md` #3) |
| `.lumestead/` Manifest, Schema Gate & CRDT Merge | **Implemented** | `metadata_merge_test.dart` (`A->B` / `B->A` commutativity, smart albums, missing folder, `minSupportedReader: 99` read-only lock, corrupt JSON resilience) | Pending human: multi-device live sync verification |
| Real SQLite FTS5 Search & Lazy Cached EXIF | **Verified** (DB Engine) / **Implemented** (Viewer Flow) | `sqlite_fts_search_test.dart` (`NativeDatabase.memory()` FTS5 `media_fts`, `camera:`/`lens:`/`after:`/`before:`, lazy isolate EXIF -> FTS update) | Real SQLite FTS5 engine executed in test |
| Real Video Playback (`media_kit`) | **Implemented** | `test/platform/video_engine_test.dart`, `lumestead_app_test.dart` (`FakeVideoPlayerEngine`), `viewer_screen.dart` (speed/seek/mute/fullscreen/unsupported card) | Pending desktop/mobile manual smoke with hardware audio/video output (`tools/seed_assets/lumestead_clip_*.mp4`) |
| Guided Zero-Setup Connect Flow & Refresh | **Implemented** | `connect_flow_state_test.dart`, `token_coordinator_test.dart` | Pending human (`HUMAN_TODO.md` #2 & #4) |
| Hosted Web Read-Only Isolation & Proxy | **Implemented** | `node --test services/web_auth/test/security.test.mjs` (4/4), `hosted_web_isolation_test.dart`, `flutter build web --wasm` | Chrome preview smoke check (`2026-12-05`); pending live OAuth broker |
| Live Write Integration Suite (`LUMESTEAD_LIVE=1`) | **Implemented** (Skipped without token) | `test/live/github_live_write_test.dart` (enforces `lumestead-test-*` + throwaway `test/run-<id>` branch) | Pending human (`HUMAN_TODO.md` #1–3) |

## 2. Host Verification Snapshot (`phase-3`)

- **`.\tools\bootstrap.ps1 check`:**
  - `python tools/secret_scan.py --history`: Clean (`206` non-ignored files, `15` commits)
  - `dart format --output=none --set-exit-if-changed lib test spikes`: Clean (`92` files, `0` changed)
  - `flutter analyze --fatal-infos`: `0` issues (`3.6s`)
  - `flutter test`: **`80` passed, `6` skipped** (`LUMESTEAD_LIVE=1` read/write suites skipped without live token)
  - `node --test tools/test/setup_github_app.test.mjs`: **`3/3` passed**
  - `node --test services/web_auth/test/security.test.mjs`: **`4/4` passed**
- **`flutter build web --wasm --dart-define=LUMESTEAD_HOSTED_PREVIEW=true`:** Built `build/web` (`56.3s`), zero `/enable-editing` or Management App UI strings in compiled bundle.
- **`flutter run -d chrome --dart-define=LUMESTEAD_GITHUB_CLIENT_ID=Iv_smoke_test`:** Launched in `30.0s`, VM debug service attached, process and browser stopped cleanly.
- **Unverified / Blocked on Human:** Items 1–5 in `docs/development/HUMAN_TODO.md` (Management GitHub App registration, fresh read-only + management user tokens, `LUMESTEAD_LIVE=1` throwaway-branch write run, refresh-without-secret / reboot persistence, Inno Setup `.exe` + clean VM + signing + legal trademark clearance).
