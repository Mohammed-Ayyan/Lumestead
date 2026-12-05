# Deploying Lumestead Hosted Web Preview (`services/web_auth` + Static Web Bundle)

Lumestead's hosted web preview is **strictly read-only** (`LUMESTEAD_HOSTED_PREVIEW=true`): it renders the Flutter web bundle (`--wasm` with JS fallback) behind a stateless Node 22 OAuth PKCE proxy (`services/web_auth/src/server.mjs`) that keeps short-lived read-only GitHub App tokens inside `HttpOnly`, `Secure`, `SameSite=Lax` HMAC-signed cookies.

## Prerequisites (Human Action Required — Rule A8)

1. Register a **Read-Only** GitHub App (`Contents: read`, `Metadata: read`, web callback URL `https://<your-domain>/auth/callback`). Never reuse a Management (`Contents: write`) client ID or secret here.
2. Supply environment variables via your hosting platform's secret manager (never commit `.env` files):
   - `GITHUB_CLIENT_ID` — GitHub App client ID
   - `GITHUB_CLIENT_SECRET` — GitHub App client secret
   - `SESSION_COOKIE_SECRET` — 32+ random bytes (e.g. `openssl rand -hex 32`)
   - `ALLOWED_WEB_ORIGIN` — exact HTTPS origin (`https://preview.lumestead.example`)
   - `PREVIEW_MAX_ITEMS` — default `250`
   - `PREVIEW_MAX_THUMB_BYTES` — default `5242880` (5 MiB per proxied media object)
   - `PREVIEW_RATE_LIMIT_PER_MIN` — default `120`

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
