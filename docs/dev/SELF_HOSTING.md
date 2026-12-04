# Self-Hosting Lumestead (`docs/dev/SELF_HOSTING.md`)

You can run Lumestead against your own GitHub App registration on both native desktop/mobile and hosted web preview:

1. **Register your own Read-Only GitHub App:**
   Run `.\tools\bootstrap.ps1 setup` (or `node tools/setup_github_app.mjs --name="My Lumestead"`), tick **Enable Device Flow**, and install it on your repositories.
2. **Option A — Configure inside the native app (no rebuild needed):**
   Open **Settings → Advanced → Use my own GitHub App (self-hosting)**, enter your custom **Client ID** and **App Slug**, and click **Apply custom GitHub App**.
3. **Option B — Compile custom release/dev builds:**
   ```powershell
   .\tools\build_release.ps1 -DefineFile env/flutter.local.json
   ```
4. **Hosted Web Preview (`services/web_auth`):**
   Load `env/web_auth.local.env` and start the Node.js OAuth PKCE cookie proxy:
   ```powershell
   .\tools\bootstrap.ps1 web-auth
   ```
   Build web with `--dart-define=LUMESTEAD_HOSTED_PREVIEW=true` and `--dart-define=LUMESTEAD_GITHUB_AUTH_BROKER_URL=<your-https-broker-origin>`.
