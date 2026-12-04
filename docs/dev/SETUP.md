# Developer Setup (`docs/dev/SETUP.md`)

1. **Toolchain prerequisites:**
   - Flutter `3.50.1` / Dart `3.14.0`
   - Node.js `20+` and Python `3.10+`
   - On Windows: **Developer Mode** enabled (`start ms-settings:developers`) and Visual Studio **"Desktop development with C++"** workload installed.
   - Clone outside OneDrive (e.g. `C:\src\lumestead`) to avoid MSBuild/OneDrive file locking during Windows C++ builds.
2. **One-command developer setup:**
   ```powershell
   .\tools\bootstrap.ps1 setup
   ```
   Registers the least-privilege Read-Only GitHub App via GitHub's App Manifest flow and populates gitignored `.env.local`, `env/web_auth.local.env`, `env/flutter.local.json`, and PEM private key.
3. **Verify environment & Windows toolchain:**
   ```powershell
   .\tools\bootstrap.ps1 doctor
   ```
4. **Acquire a live App user token (`ghu_...`) for live integration tests:**
   ```powershell
   .\tools\bootstrap.ps1 get-user-token
   ```
   *(Uses GitHub Device Flow and writes `LUMESTEAD_LIVE_USER_TOKEN` without printing secrets; replaces PATs which receive `403` on `/user/installations`.)*
5. **Run all hermetic checks:**
   ```powershell
   .\tools\bootstrap.ps1 check
   ```
6. **Run live GitHub tests (opt-in `LUMESTEAD_LIVE=1`):**
   ```powershell
   .\tools\bootstrap.ps1 live-test
   ```
