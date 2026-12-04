# GitHub App Registration (`docs/dev/GITHUB_APP.md`)

Lumestead uses a **two-app least-privilege model** (`ADR-002`):

- **App 1 (Phase 2 — Read-Only):** `Metadata: read` + `Contents: read` only. Used by native apps in read-only mode and by Hosted Web Preview (`services/web_auth`).
- **App 2 (Phase 3 — Management):** Separate app with `Contents: write` added in Phase 3 for native uploads and album commits.

## Creating App 1 via Manifest

Run:
```powershell
.\tools\bootstrap.ps1 setup
```
`tools/setup_github_app.mjs` starts a localhost callback server, posts the GitHub App manifest, exchanges the temporary code, and stores credentials into gitignored local files.

Because GitHub App Manifests do not expose the Device Flow checkbox, complete two quick toggles at the printed `https://github.com/settings/apps/<slug>` URL:
1. Tick **Enable Device Flow** → **Save changes**.
2. Keep **Expire user authorization tokens** enabled (default 8-hour access token + 6-month rotating refresh token).
3. Install the app only on test repositories via `https://github.com/apps/<slug>/installations/new`.
