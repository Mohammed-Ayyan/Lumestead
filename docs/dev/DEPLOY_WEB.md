# Deploying Lumestead Hosted Web Preview (`services/web_auth` + Static Web Bundle)

Lumestead's hosted web preview is **strictly read-only** (`LUMESTEAD_HOSTED_PREVIEW=true`) and offers two modes:
- **Try the demo (no login):** Reads public CC0 repo `LUMESTEAD_DEMO_REPO` (default `lumestead/lumestead-demo-photos`) directly from `api.github.com` & `raw.githubusercontent.com` in the browser so `web_auth` serves **zero** image bytes.
- **Sign in with GitHub:** Proxies the user's own repositories through `services/web_auth/src/server.mjs`, which keeps short-lived read-only GitHub App tokens inside `HttpOnly`, `Secure`, `SameSite=Lax` HMAC-signed cookies and enforces monthly/daily bandwidth caps with zero media caching.

## Prerequisites (Human Action Required — Rule A8)

1. Register a **Read-Only** GitHub App (`Contents: read`, `Metadata: read`, web callback URL `https://<your-domain>/auth/callback`). Never reuse a Management (`Contents: write`) client ID or secret here.
2. Create and seed the public CC0 demo repo (`node tools/create_demo_repo.mjs --owner <owner> --repo lumestead-demo-photos`).
3. Supply environment variables via your hosting platform's secret manager (never commit `.env` files):
   - `GITHUB_CLIENT_ID` — GitHub App client ID
   - `GITHUB_CLIENT_SECRET` — GitHub App client secret
   - `SESSION_COOKIE_SECRET` — 32+ random bytes (e.g. `openssl rand -hex 32`)
   - `ALLOWED_WEB_ORIGIN` — exact HTTPS origin (`https://preview.lumestead.example`)
   - `LUMESTEAD_DEMO_REPO` — build-time `--dart-define` for public demo (`lumestead/lumestead-demo-photos`)
   - `DEMO_MONTHLY_BYTES` — default `10737418240` (10 GB per calendar month; 80% warning notice, 100% hard cutoff returning HTTP `503` + `"Demo limit reached this month. Download the app"`)
   - `PREVIEW_DAILY_IP_BYTES` — default `524288000` (500 MiB/day per IP)
   - `PREVIEW_DAILY_USER_BYTES` — default `262144000` (250 MiB/day per user)
   - `USAGE_STATE_PATH` — path on a persistent volume so monthly/daily counters survive restarts (e.g. `/data/usage_state.json`)
   - `DOWNLOAD_APP_URL` — release download link shown when the monthly cap is reached (`https://github.com/lumestead/lumestead/releases`)
   - `PREVIEW_MAX_ITEMS` — default `250`
   - `PREVIEW_MAX_THUMB_BYTES` — default `5242880` (5 MiB max per proxied image/object)
   - `PREVIEW_RATE_LIMIT_PER_MIN` — default `120`

See [`docs/dev/COSTS.md`](COSTS.md) for hosting architecture choices and verified free-tier limits.

## Build & Run with Docker Compose

1. Build the hosted read-only Flutter Web bundle:
   ```powershell
   flutter build web --wasm --dart-define=LUMESTEAD_HOSTED_PREVIEW=true --dart-define-from-file=env/flutter.official.json
   ```
2. Start `web_auth` + `nginx` locally or on any container host (Fly.io, Cloud Run, Render, VPS behind TLS):
   ```powershell
   docker compose -f deploy/docker-compose.yml up --build -d
   ```
3. Verify health & security headers behind HTTPS termination:
   - `GET /healthz` returns `{"ok":true,"mode":"read_only_preview"}`
   - `POST/PUT/PATCH/DELETE /api/*` returns HTTP `405 read_only_preview_no_writes`
   - `Content-Security-Policy` includes `frame-ancestors 'none'` and `'wasm-unsafe-eval'`
   - `Strict-Transport-Security`, `X-Content-Type-Options: nosniff`, `Referrer-Policy: no-referrer`, and `Cache-Control: no-store` for private APIs.
