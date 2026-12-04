# ADR-002: GitHub Authentication & Token Lifecycle

- **Status:** Locked (Phase 0)
- **Date:** 2026-12-04

## Context

Lumestead targets Windows, Android, iOS (full read/write, no mandatory Lumestead backend) and Hosted Web (read-only preview). Per `docs.github.com` (verified 2026-12-04):
- GitHub's standard OAuth / GitHub App web authorization code exchange **requires `client_secret`** even when PKCE is enabled.
- GitHub's **Device Flow** (`POST /login/device/code`, `POST /login/oauth/access_token`) does **not** require `client_secret` and works natively on desktop/mobile apps, though GitHub notes device flow should show the verification URL and user code explicitly to mitigate phishing.
- New GitHub Apps default to expiring user-to-server tokens: **`access_token` (`ghu_...`) expires in 8 hours** (`28,800 s`), and **`refresh_token` (`ghr_...`) expires in 6 months** (`15,897,600 s`) with single-use rotation (refreshing immediately invalidates the prior `access_token` and `refresh_token`).

Evaluated options:
- **(a) Device Flow for native clients**
- **(b) Optional minimal token-exchange & refresh broker (`services/web_auth`) holding `client_secret`, while native remains standalone via Device Flow + BYO GitHub App Client ID**
- **(c) Shipping a `client_secret` inside the native app binary** — **REJECTED** (trivially extractable; violates security rules).

## Decision

Adopt a **dual-path architecture combining (a) and (b)**:
1. **Native apps (Windows, Android, iOS):**
   - Default to **GitHub App Device Flow** (zero server dependency, zero embedded `client_secret`, least-privilege repository selection).
   - Support **Bring-Your-Own GitHub App Client ID** in Settings/Onboarding for self-hosters, plus an optional configured `LUMESTEAD_GITHUB_AUTH_BROKER_URL` if a self-hoster prefers web-flow redirect via `services/web_auth`.
   - Persist `access_token`, `refresh_token`, and `expiresAt` in OS secure storage (`flutter_secure_storage` v11).
   - **Proactive single-flight token refresh:** Refresh 5 minutes before the 8-hour expiry using an in-memory mutex/Completer so concurrent API calls never race and invalidate rotating `refresh_token`s. On refresh failure or revocation (`401` / `bad_refresh_token`), clear stored credentials and prompt clean re-authentication.
   - **Phishing mitigation:** Always display the exact verification URI (`https://github.com/login/device`) and 8-character user code inside Lumestead with an explicit "Open GitHub in browser" action—never auto-redirect without user action.
   - **Least privilege (Two-App Architecture):**
     - **App 1 — Read-Only App (Phase 2, `tools/setup_github_app.mjs`):** `Metadata: read` + `Contents: read` only. Shared cleanly by **both** Hosted Web Preview and Phase 2 Native read-only browsing so read-only users and the web proxy never even hold write permissions on GitHub.
     - **App 2 — Management Mode App (Phase 3):** A separate GitHub App with `Metadata: read` + `Contents: read/write` registered in Phase 3 when native uploads, `.lumestead/` metadata writes, and safe rename/delete are activated.
   - **Device Flow Refresh Token Behaviour (`docs.github.com` verified 2026-12-04):**
     - Per official GitHub Docs, Device Flow `grant_type=refresh_token` (`POST /login/oauth/access_token`) does **not** require `client_secret` (pass `client_id`, `grant_type=refresh_token`, `refresh_token`).
     - Fallback: If an enterprise/app configuration ever rejects unauthenticated refresh, native prompts clean re-auth or optionally routes refresh through a self-hosted `services/web_auth` broker (`LUMESTEAD_GITHUB_AUTH_BROKER_URL`).
   - **Disconnect & Revocation:** Deleting local credentials removes `lumestead.github.session.v1` from OS secure storage immediately. Because GitHub's token revocation endpoint (`DELETE /applications/{client_id}/grant`) requires `client_secret`, native clients never bundle it and direct users to `https://github.com/settings/connections` to revoke server-side access.
2. **Hosted Web Preview:**
   - Uses `services/web_auth` exclusively: server-side Authorization Code + PKCE + cryptographic `state` validation, storing tokens encrypted inside **HTTP-only, `Secure`, `SameSite=Lax` cookies** (or server-side encrypted session store keyed by HTTP-only cookie).
   - Tokens **never** enter browser JS, localStorage, or Flutter web memory.
   - Requests only read-only scopes (`Metadata: Read`, `Contents: Read`); write endpoints do not exist on `services/web_auth`.

## Consequences

- Native apps remain 100% independent of Lumestead infrastructure.
- Hosted web preview protects tokens completely from XSS exfiltration.
- Single-flight refresh lock prevents accidental token-rotation invalidation under parallel thumbnail/tree fetches.
