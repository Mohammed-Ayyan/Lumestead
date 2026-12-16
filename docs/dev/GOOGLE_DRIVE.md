# Google Drive Setup & OAuth Configuration (`GOOGLE_DRIVE.md`)

Lumestead supports connecting **multiple Google accounts** alongside GitHub on **Windows** and **Android** using the **Google Drive API v3** (not the Google Photos Library API).

> **Shared Storage Notice:** Google account storage (e.g., 15 GB on free accounts) is **shared across Google Drive, Gmail, and Google Photos**. Lumestead displays live quota usage from `/drive/v3/about` and warns before uploads exhaust your quota.

---

## 1. OAuth Scopes & Google Verification Requirements

Lumestead requests:
- `openid`, `email`, `profile` — account email, display name, and stable `sub` identifier for multi-account isolation.
- `https://www.googleapis.com/auth/drive` (**Restricted** scope) — required to browse existing photo/video folders in Drive, stream videos, download originals, upload new/large files, create folders, rename, move, and trash/restore items.

### Why not `drive.file` or `drive.readonly`?
- `drive.file` (non-sensitive) only grants access to files created or explicitly opened by Lumestead; it **cannot** browse a user's existing Drive photo/video library.
- `drive.readonly` (sensitive) allows browsing existing media but **cannot** upload, create folders, rename, move, or delete.

### Verification Implications
- **Testing Mode (Personal / Development / Up to 100 users):** Add your Google accounts under **OAuth consent screen → Test users** in Google Cloud Console. Works immediately without Google review.
- **Public Production Release (>100 external users):** Because `https://www.googleapis.com/auth/drive` is a **Restricted** scope, Google requires:
  1. **OAuth Consent Screen Brand & Scope Verification** (privacy policy URL, YouTube demo video proving why `drive` is needed).
  2. **Annual CASA Tier 2 Security Assessment** via a Google-approved lab before lifting the 100-user cap.

---

## 2. Manual Google Cloud Console Setup (Required)

1. **Create / Select Project & Enable API:**
   - Open [Google Cloud Console](https://console.cloud.google.com/) → **APIs & Services → Library** → Enable **Google Drive API**.
2. **Configure OAuth Consent Screen:**
   - User Type: **External**.
   - App name: `Lumestead` (plus your support email).
   - Scopes: add `openid`, `email`, `profile`, `https://www.googleapis.com/auth/drive`.
   - Test users: add each Google email you want to connect while in Testing mode.
3. **Create Windows OAuth Client (`Desktop app`):**
   - **APIs & Services → Credentials → Create Credentials → OAuth client ID → Desktop app**.
   - Copy the Client ID into `LUMESTEAD_GOOGLE_WINDOWS_CLIENT_ID`.
   - *(Note: If Google Cloud Console enforces passing the Desktop client's public `client_secret` on `/token`, supply it via `--dart-define=LUMESTEAD_GOOGLE_WINDOWS_CLIENT_SECRET=...` — never commit it to source control.)*
   - Redirect URI used by Lumestead: RFC 8252 loopback `http://127.0.0.1:<ephemeral-port>/oauth2redirect`.
4. **Create Android OAuth Client (`Android`):**
   - **APIs & Services → Credentials → Create Credentials → OAuth client ID → Android**.
   - Package name: `app.lumestead.client`
   - SHA-1 signing certificate fingerprint (`keytool -list -v -keystore <your-keystore> -alias <alias>` for release and debug keystores).
   - Copy the Client ID into `LUMESTEAD_GOOGLE_ANDROID_CLIENT_ID`.
   - Lumestead's `android/app/build.gradle.kts` automatically binds `com.googleusercontent.apps.<CLIENT_ID_PREFIX>:/oauth2redirect` in `AndroidManifest.xml` when `LUMESTEAD_GOOGLE_ANDROID_CLIENT_ID` is passed via `--dart-define`.

---

## 3. Running / Building with Google Drive Enabled

Pass the client IDs via `--dart-define` (or your local untracked `env/flutter.local.json`):

```powershell
flutter run -d windows `
  --dart-define=LUMESTEAD_GOOGLE_WINDOWS_CLIENT_ID=<YOUR_WINDOWS_CLIENT_ID>

flutter build apk --release `
  --dart-define=LUMESTEAD_GOOGLE_ANDROID_CLIENT_ID=<YOUR_ANDROID_CLIENT_ID>
```

---

## 4. Known Limitations
- **Hosted Web Preview:** Google Drive integration is native Windows & Android only; the hosted web preview remains read-only GitHub-only.
- **Quota & Trash:** Deleting items in Google Drive moves them to Google Drive Trash (`trashed=true`) so one-click Undo can restore them; trashed items continue counting toward Google storage quota until emptied in Drive.
- **No Auto-Distribution:** Lumestead never silently moves or splits uploads across accounts without explicit user selection.
