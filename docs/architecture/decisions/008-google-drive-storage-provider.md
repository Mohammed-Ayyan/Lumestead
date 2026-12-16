# ADR-008: Google Drive Multi-Account Storage Provider & OAuth Architecture

- **Status:** Accepted
- **Date:** 2026-12-10
- **Context:** Lumestead originally supported GitHub repositories as its only `StorageProvider`. Normal Git repositories enforce a strict 100 MB per-file ceiling and tie all media to repository limits. Users need a way to connect one or more Google accounts, browse existing Drive photo/video libraries alongside GitHub, and route oversized media (> 95 MiB safety threshold / 100 MB GitHub limit) to Google Drive without recompressing originals.

## Decision

1. **Coexistence via `CompositeStorageProvider`:**
   - Implemented `GoogleDriveStorageProvider` against the existing `StorageProvider` contract (`lib/data/providers/storage_provider.dart`).
   - Added `CompositeStorageProvider` (`lib/data/providers/composite_storage_provider.dart`) to combine GitHub repositories and connected Google Drive accounts (`id: 'gdrive:<accountId>'`) into a unified library (`id: 'unified:all'`) with provider/account filtering (`sourceFilterProvider`).
   - Users who only use GitHub experience zero behavioral changes.

2. **Google OAuth 2.0 + PKCE (Windows & Android Independent):**
   - **Windows (`Desktop app` OAuth client):** Ephemeral loopback HTTP server (`http://127.0.0.1:<port>/oauth2redirect`, RFC 8252) + system browser + PKCE S256 (`GoogleOAuthService`).
   - **Android (`Android` OAuth client):** Custom URI redirect (`com.googleusercontent.apps.<CLIENT_ID_PREFIX>:/oauth2redirect` / `app.lumestead.client:/oauth2redirect`) handled in `MainActivity.kt` (`MethodChannel('app.lumestead.client/oauth')`) + PKCE S256, with zero embedded secrets.
   - **Multi-Account Isolation:** Refresh/access tokens are stored per account in OS secure storage (`lumestead_gdrive_tokens_<accountId>`). Account descriptors and quotas are persisted in SQLite (`google_accounts` table, schema v4).

3. **OAuth Scope Selection:**
   - Requests `openid email profile` and `https://www.googleapis.com/auth/drive` (**Restricted** scope).
   - `drive.file` only accesses files created/picked by the app and cannot browse pre-existing Drive photo/video folders; `drive.readonly` is **Sensitive** and cannot upload, rename, move, create folders, or trash items.
   - Because `drive` is a Restricted scope, publishing externally beyond Google's 100-test-user limit requires Google OAuth Brand + Restricted Scope verification and an annual CASA Tier 2 security assessment (see `docs/dev/GOOGLE_DRIVE.md`).

4. **Smart Upload & 100 MB GitHub Guardrail:**
   - `MediaValidator` distinguishes the `95 MiB` safety threshold from GitHub's `100 MiB` hard limit.
   - `UploadSheet` inspects picked files before committing anything to GitHub, explains the 100 MB limit, preserves originals without recompression, and lets the user explicitly route oversized files (or split mixed batches) to a chosen Google Drive account.

## Consequences

- Zero changes required to gallery, album, or viewer UI architecture.
- Hosted web preview remains read-only GitHub-only (Google Drive OAuth is native Windows + Android).
- Google Cloud Console OAuth clients, consent screen test users / verification, and Android SHA-1 signing fingerprints must be supplied by the maintainer via `--dart-define` (see `docs/dev/GOOGLE_DRIVE.md`).
