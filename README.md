# Lumestead

> **Your memories. Your storage. Your rules.**

Lumestead is an open-source, self-hostable, cross-platform photo and video manager built with Flutter (`3.50.1` / Dart `3.14.0`) that turns your own GitHub repositories into fast, editorial, searchable libraries—without Lumestead ever hosting or paying for your original media.

## Architecture & Documentation

- [Standing Engineering Rules](AGENTS.md)
- [Architecture Overview](docs/architecture/ARCHITECTURE.md)
- [Platform Support Matrix](docs/architecture/PLATFORM_MATRIX.md)
- [Verified Dependencies & GitHub Limits](docs/architecture/DEPENDENCIES.md)
- [Metadata Format (`.lumestead/`)](docs/architecture/METADATA_FORMAT.md)
- [ADRs (`001`–`005`)](docs/architecture/decisions/)
- [Design System & Component Library](docs/design/DESIGN_SYSTEM.md)
- [Security Threat Model](docs/security/SECURITY.md)
- [Verification Matrix (`STATUS.md`)](docs/development/STATUS.md)

## Quick Start

1. Verify Flutter `3.50.x`:
   ```bash
   flutter --version
   ```
2. Copy `.env.example` and configure `--dart-define` values as needed (never commit secrets).
3. Fetch packages and run tests:
   ```bash
   flutter pub get
   flutter analyze
   flutter test
   ```
4. Run on Windows, Web, or Android:
   ```bash
   flutter run -d windows
   flutter run -d chrome
   ```
5. Run the read-only hosted web auth & proxy tests:
   ```bash
   cd services/web_auth && npm test
   ```

## Environment Variables (`--dart-define` / `.env.example`)

| Variable | Target | Purpose |
| --- | --- | --- |
| `LUMESTEAD_APP_NAME` | App | Provisional display name (`Lumestead`) |
| `LUMESTEAD_BUNDLE_ID` | App | Provisional package/bundle ID (`app.lumestead.client`) |
| `LUMESTEAD_GITHUB_CLIENT_ID` | Native | GitHub App Client ID for Device Flow (BYO supported) |
| `LUMESTEAD_GITHUB_AUTH_BROKER_URL` | Optional | Self-hosted `services/web_auth` URL |
| `LUMESTEAD_HOSTED_PREVIEW` | Web | Enforces read-only preview mode (`true` / `false`) |
| `GITHUB_CLIENT_ID` / `GITHUB_CLIENT_SECRET` | `services/web_auth` | Server-side OAuth PKCE exchange |
| `SESSION_COOKIE_SECRET` | `services/web_auth` | 32-byte HMAC secret for HTTP-only cookies |
| `ALLOWED_WEB_ORIGIN` | `services/web_auth` | Strict redirect & CORS origin allow-list |
