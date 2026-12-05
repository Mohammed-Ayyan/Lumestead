# Lumestead — Human-Required Actions (`HUMAN_TODO.md`)

> Updated overnight during Phase 3 (`phase-3` branch). Every item below requires real browser login/consent, GitHub App permissions, hardware signing, or interactive credentials that automation must never attempt.

1. **Register the Phase 3 Management GitHub App (`Contents: write`, `Metadata: read`)**
   - Command: `node tools/setup_github_app.mjs --mode management`
   - Post-manifest steps at the printed `https://github.com/settings/apps/<slug>` URL:
     - Tick **Enable Device Flow** and save changes.
     - Verify **Expire user authorization tokens** is enabled.
   - Install it only on `lumestead-test-private` and `lumestead-test-public` via `https://github.com/apps/<slug>/installations/new`.
   - Note: writes `LUMESTEAD_MANAGEMENT_CLIENT_ID` & `LUMESTEAD_MANAGEMENT_APP_SLUG` into `.env.local` and `env/flutter.local.json` (plus `env/flutter.official.json` when publishing official releases).

2. **Acquire a fresh Read-Only + Management User Token (`ghu_...`) for `LUMESTEAD_LIVE=1` tests**
   - Prior `.env.local` read-only user token returned HTTP `401` (`doctor.mjs`); management write token also requires interactive Device Flow consent.
   - Read-only command: `.\tools\bootstrap.ps1 get-user-token` (authorize at `https://github.com/login/device`).
   - Management command: `node tools/get_user_token.mjs --mode management` (writes `LUMESTEAD_MANAGEMENT_LIVE_USER_TOKEN` cleanly to `.env.local` without printing secrets).

3. **Run the Live Phase 3/4 Suites (`LUMESTEAD_LIVE=1`)**
   - First acquire a user token with `.\tools\bootstrap.ps1 get-user-token` (stores `LUMESTEAD_LIVE_USER_TOKEN` in `.env.local`). Ensure the GitHub App is installed on `lumestead-test-private`, `lumestead-test-public`, and `lumestead-test-large` (5,000 images).
   - Write & integration suite: `.\tools\bootstrap.ps1 live-test` (tests upload, SHA-1 dedup, rename/move, delete, undo, `.lumestead/` album sync, and concurrent-push conflict strictly on a temporary `test/run-<id>` branch inside `lumestead-test-private`).
   - Live 5,000-image Windows benchmark (`lumestead-test-large`): `flutter test -d windows integration_test/windows_live_bench_5k_test.dart --dart-define=LUMESTEAD_LIVE=1` — scrolls for 2 minutes, records peak RSS, network request counts, before/after `/rate_limit`, and verifies disk thumbnail cache prevents repeat blob downloads.

4. **Verify Empirical Refresh-Without-Secret & Windows Reboot Persistence**
   - Interactive Device Flow sign-in inside `lumestead.exe` / `get_user_token.mjs` logs whether `grant_type=refresh_token` succeeds without `client_secret`, plus test quit/relaunch/reboot credential restoration.

5. **Clean Windows VM Install, Inno Setup `.exe`, Second-Account Install, and Release Signing**
   - Launch `dist\windows\Lumestead-Setup-x64.exe` on a clean Windows VM / second user account, test interactive Explorer drag-and-drop onto the gallery, test the native OS file-picker dialog (`file_selector`), and test interactive Screen-on `CopyFromScreen` if desired.
   - Code-sign `lumestead.exe` & `Lumestead-Setup-x64.exe` for release distribution (Authenticode certificate required; human-owned per `Rule A8`).
   - Open-source licence choice (`Apache-2.0` app / `AGPL-3.0` web proxy), Apple/Android release signing, and legal trademark clearance remain human-owned (`Rule A8`).

6. **Android Release Keystore & Physical-Device Verification**
   - Generate an Android upload/release keystore outside the repository (`keytool -genkey -v -keystore lumestead-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias lumestead`), copy `android/key.properties.example` to `android/key.properties` (gitignored), and run `flutter build appbundle --release --dart-define-from-file=env/flutter.official.json`.
   - Smoke-test `app-release.apk` on a physical Android phone: biometric/PIN Keystore unlock, Photo Picker upload, hardware H.264/HEVC MP4 video playback (`MediaKitVideoEngine` fullscreen + audio/seek/speed), and portrait/landscape rotation while browsing & playing video.

7. **iOS Target — Not Planned (Out of Scope)**
   - iOS builds, App Store signing, and the CI `build-ios-unsigned` job are out of scope and marked **not planned** (`ios/` remains dormant in the repository without active maintenance).

8. **Hosted Web Read-Only Preview Deployment & TLS Hosting Secrets**
   - Provision a static site host + `services/web_auth` container/service behind HTTPS (`Rule A8`; see `docs/dev/COSTS.md`), supply `GITHUB_CLIENT_ID`, `GITHUB_CLIENT_SECRET`, `SESSION_COOKIE_SECRET`, `ALLOWED_WEB_ORIGIN`, `DEMO_MONTHLY_BYTES` (default `10737418240` = 10 GB), `PREVIEW_DAILY_IP_BYTES`, `PREVIEW_DAILY_USER_BYTES`, `USAGE_STATE_PATH` (on persistent volume across restarts), and `DOWNLOAD_APP_URL` via host secret manager, following `docs/dev/DEPLOY_WEB.md`.
   - Verify browser sign-in flow against the hosted Read-Only GitHub App and `navigator.storage.persist()` durability cleanly.

9. **Register the PRODUCTION Read-Only GitHub App (`"Any account"`), Update `env/flutter.official.json`, & Multi-Account Test**
   - Register the production **Read-Only** GitHub App (`Contents: read`, `Metadata: read`) configured for **"Any account"** (public installations), upload app description and brand logo (`assets/branding/lumestead_icon.png`), and enable **Device Flow** under App settings (`https://github.com/settings/apps/<slug>`).
   - Update `env/flutter.official.json` with the production `LUMESTEAD_GITHUB_CLIENT_ID` and `LUMESTEAD_GITHUB_APP_SLUG` (never commit any Client Secret).
   - Rebuild official Windows/Android/Web artifacts (`.\tools\build_release.ps1` / `flutter build`) and verify end-to-end onboarding + browsing from a **second GitHub account** not owning the GitHub App.

10. **Create & Seed the Public CC0 Demo Repository (`lumestead-demo-photos`)**
   - Create a public GitHub repository named `lumestead-demo-photos` (e.g. under the `lumestead` GitHub org or owner account; update `LUMESTEAD_DEMO_REPO` in `env/flutter.official.json` if using a different owner slug).
   - Populate it with the CC0 sample photos/videos and attribution manifest from `tools/seed_assets/` by running:
     - `GITHUB_TOKEN=<scoped_repo_token> node tools/create_demo_repo.mjs --owner <owner> --repo lumestead-demo-photos` (or create the public repo on `https://github.com/new` and push `tools/seed_assets/` contents to branch `main`).
   - Verify `"Try the demo"` in the Web Preview loads thumbnails directly from `api.github.com` and `raw.githubusercontent.com` with zero proxy traffic on `web_auth`.
