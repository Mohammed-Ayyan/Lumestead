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

3. **Run the Live Phase 3 Throwaway-Branch Integration Suite (`LUMESTEAD_LIVE=1`)**
   - Command: `.\tools\bootstrap.ps1 live-test`
   - Tests upload, SHA-1 dedup, rename/move, delete, undo, `.lumestead/` album sync, and concurrent-push conflict strictly on a temporary `test/run-<id>` branch inside `lumestead-test-private` (never touches `main`).

4. **Verify Empirical Refresh-Without-Secret & Windows Reboot Persistence**
   - Interactive Device Flow sign-in inside `lumestead.exe` / `get_user_token.mjs` logs whether `grant_type=refresh_token` succeeds without `client_secret`, plus test quit/relaunch/reboot credential restoration.

5. **Clean Windows VM Install, Inno Setup `.exe`, Second-Account Install, and Release Signing**
   - Launch `dist\windows\Lumestead-Setup-x64.exe` on a clean Windows VM / second user account, test interactive Explorer drag-and-drop onto the gallery, test the native OS file-picker dialog (`file_selector`), and test interactive Screen-on `CopyFromScreen` if desired.
   - Code-sign `lumestead.exe` & `Lumestead-Setup-x64.exe` for release distribution (Authenticode certificate required; human-owned per `Rule A8`).
   - Open-source licence choice (`Apache-2.0` app / `AGPL-3.0` web proxy), Apple/Android release signing, and legal trademark clearance remain human-owned (`Rule A8`).

6. **Android Release Keystore & Physical-Device Verification**
   - Generate an Android upload/release keystore outside the repository (`keytool -genkey -v -keystore lumestead-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias lumestead`), copy `android/key.properties.example` to `android/key.properties` (gitignored), and run `flutter build appbundle --release --dart-define-from-file=env/flutter.official.json`.
   - Smoke-test `app-release.apk` on a physical Android phone (biometric/PIN Keystore unlock, Photo Picker upload, hardware H.264/HEVC video playback).

7. **iOS macOS Build, Signing & Simulator/Device Smoke Verification**
   - Push branch `phase-4` / open PR so GitHub Actions `build-ios-unsigned` (`macos-latest`) runs `flutter build ios --no-codesign`, or run `flutter build ios --no-codesign --dart-define-from-file=env/flutter.official.json` on a Mac with Xcode.
   - Assign Apple Developer Team ID & provisioning profiles in Xcode to produce a signed IPA and verify on iPhone/iPad simulator & physical hardware (Keychain accessibility policy, PHPicker, native HEIC/HEVC).

8. **Hosted Web Read-Only Preview Deployment & TLS Hosting Secrets**
   - Provision hosting account / VPS behind HTTPS (`Rule A8`), supply `GITHUB_CLIENT_ID`, `GITHUB_CLIENT_SECRET`, `SESSION_COOKIE_SECRET`, and `ALLOWED_WEB_ORIGIN` via host secret manager, and deploy `deploy/docker-compose.yml` (`deploy/web/Dockerfile` + `deploy/web/nginx.conf`) following `docs/dev/DEPLOY_WEB.md`.
   - Verify browser sign-in flow against the hosted Read-Only GitHub App and `navigator.storage.persist()` durability cleanly.

9. **Register the PRODUCTION Read-Only GitHub App (`"Any account"`), Update `env/flutter.official.json`, & Multi-Account Test**
   - Register the production **Read-Only** GitHub App (`Contents: read`, `Metadata: read`) configured for **"Any account"** (public installations), upload app description and brand logo (`assets/branding/lumestead_icon.png`), and enable **Device Flow** under App settings (`https://github.com/settings/apps/<slug>`).
   - Update `env/flutter.official.json` with the production `LUMESTEAD_GITHUB_CLIENT_ID` and `LUMESTEAD_GITHUB_APP_SLUG` (never commit any Client Secret).
   - Rebuild official Windows/Android/Web artifacts (`.\tools\build_release.ps1` / `flutter build`) and verify end-to-end onboarding + browsing from a **second GitHub account** not owning the GitHub App.
