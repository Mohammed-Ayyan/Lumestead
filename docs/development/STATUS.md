# Lumestead — Verification & Feature Status (`STATUS.md`)

Last updated: **2026-12-05**

Legend:
- **Not started** — Not yet implemented.
- **Implemented** — Built and verified hermetically (`flutter test` / fakes), awaiting live GitHub verification (`LUMESTEAD_LIVE=1`) or clean-machine target testing.
- **Verified** — Tested directly on real target/runtime or live GitHub / OAuth broker with cited evidence.

## 1. Feature × Platform Matrix

| Feature | Status (Win / Web / And / iOS) | Hermetic Evidence | Live / Target Evidence |
| --- | --- | --- | --- |
| Design System & Token Compliance | **Verified** (Win, Web) / **Implemented** (And, iOS) | `token_compliance_test.dart`, `flutter analyze --fatal-infos` | Chrome WASM & Win release build (`2026-12-05`) |
| No-Mock-Data Production Guarantee | **Verified** | `no_mock_data_test.dart`, `secret_scan.py --history` | Zero mock/demo strings in `lib/` & `build/web` |
| Official App Config & Settings Advanced Override | **Verified** (Win Release) / **Implemented** (And, iOS) | `lumestead_app_test.dart` (`missing client ID` + Settings Advanced), `env/flutter.official.json` | `.\tools\build_release.ps1` built `lumestead.exe` with `env/flutter.official.json` |
| Guided Zero-Setup Connect Flow & Error Catalogue | **Implemented** | `connect_flow_state_test.dart` (all states + 13 errors), 5 onboarding step goldens, `lumestead_app_test.dart` | Pending human: Device Flow login + allow-access polling + restart persistence |
| Session Persistence & Refresh Without Secret | **Implemented** | `token_coordinator_test.dart`, Drift `app_prefs` + `LumesteadLocalDatabase` (`lumestead_app_test.dart` re-auth preserves selection) | Pending human: live quit/relaunch/reboot + `get-user-token` refresh probe on Windows |
| Settings Connection Check & `doctor` | **Implemented** | `connection_diagnostics_test.dart` (6 checks + SAML/suspended/404) | `node tools/doctor.mjs` verified Windows Dev Mode + VS 2026 C++ workload; live `/user/installations` awaiting `get-user-token` |
| Windows Packaging (Inno Setup + ZIP) | **Implemented** | `ADR-006`, `packaging/windows/lumestead.iss`, `tools/build_release.ps1` | `dist\windows\Lumestead-windows-x64.zip` built; `.exe` skipped (ISCC missing); clean VM test unverified |
| Hosted Web PKCE + Read-Only Proxy (`services/web_auth`) | **Implemented** | `node --test services/web_auth/test/security.test.mjs` (`4/4` pass) | Pending human: live hosted OAuth callback |
| GitHub Repo Sync, Tree, ETag `304`, Drift & EXIF | **Implemented** | `github_storage_provider_test.dart` (`NativeDatabase.memory()`) | Pending human: `.\tools\bootstrap.ps1 get-user-token` & `.\tools\bootstrap.ps1 live-test` (`LUMESTEAD_LIVE=1`) |
| Phase 3 Writes (Upload, Album Commit, Rename, Delete) | **Not started** (Deferred to Phase 3) | Write UI disabled/hidden in Read-Only mode | — |

## 2. Host Verification Snapshot (`2026-12-05`)

- **`.\tools\bootstrap.ps1 check`:**
  - `python tools/secret_scan.py --history`: Clean (`185` files, `7` commits)
  - `dart format --output=none --set-exit-if-changed lib test spikes`: Clean (`75` files)
  - `flutter analyze --fatal-infos`: `0` issues
  - `flutter test`: **`52` passed, `5` skipped** (`LUMESTEAD_LIVE=1` suite)
  - `node --test services/web_auth/test/security.test.mjs`: **`4/4` passed**
- **`.\tools\build_release.ps1`:** Built `build\windows\x64\runner\Release\lumestead.exe` + `dist\windows\Lumestead-windows-x64.zip` inside OneDrive checkout without MSBuild lock errors (`ISCC.exe` absent).
- **`flutter run -d chrome`:** Smoke check verifying web launch.
- **Unverified / Blocked on Human:** Live Device Flow login (`get-user-token`), refresh-without-secret empirical probe, `/user/installations` polling on focus return, Windows quit/relaunch/reboot session persistence, clean Windows VM install, and second-GitHub-account installation check.
