# Building & Verifying Lumestead for Web (`BUILD_WEB.md`)

Lumestead compiles cleanly to both **WebAssembly (`skwasm` / `--wasm`)** and **JavaScript (`dart2js` / CanvasKit fallback)**, running exclusively in **Read-Only Preview** mode (`LUMESTEAD_HOSTED_PREVIEW=true`).

## Prerequisites
- Flutter SDK `3.50.1` (`Dart 3.14.0`)
- Node.js `22+` (for `services/web_auth` stateless OAuth proxy & `tools/verify_web_targets.mjs`)
- Drift web database assets present in `web/`: `sqlite3.wasm` and `drift_worker.js`

## Build Commands
- **WASM (primary):**
  ```powershell
  flutter build web --wasm --dart-define=LUMESTEAD_HOSTED_PREVIEW=true --dart-define-from-file=env/flutter.official.json
  ```
- **JS Fallback:**
  ```powershell
  flutter build web --dart-define=LUMESTEAD_HOSTED_PREVIEW=true --dart-define-from-file=env/flutter.official.json
  ```

## Verification (`Chrome` + `Edge` + `services/web_auth`)
```powershell
node --test services/web_auth/test/security.test.mjs
node tools/verify_web_targets.mjs wasm
```
Verifies:
- Zero tokens, secrets, or Management Mode (`/enable-editing`) routes compiled into `build/web`.
- Clean mount of `flutter-view` in headless Chrome & Microsoft Edge with zero uncaught runtime exceptions.
- IndexedDB persistence across reload.
- Live `web_auth` security headers (`Content-Security-Policy`, `Strict-Transport-Security`, `X-Content-Type-Options: nosniff`, `Referrer-Policy: no-referrer`, `X-Frame-Options: DENY`) and HTTP `405` rejection on write methods.

For production container hosting instructions (`deploy/docker-compose.yml`), see [DEPLOY_WEB.md](DEPLOY_WEB.md).
