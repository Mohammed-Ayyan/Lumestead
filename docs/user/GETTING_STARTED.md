# Getting Started with Lumestead

Lumestead stores zero copies of your photos on Lumestead servers. Everything lives inside GitHub repositories that belong solely to you.

## Step 1 — Install & Open Lumestead

1. Download **Lumestead-Setup-x64.exe** (or the portable `.zip`) from Releases and launch Lumestead.
2. On first launch before code signing is added, Windows SmartScreen may display *"Windows protected your PC"*. Click **More info**, then click **Run anyway**.

## Step 2 — Sign in with GitHub

1. Click **Sign in with GitHub** (if you are new to GitHub, click **I don't have a GitHub account** first to create a free account).
2. Lumestead shows a short one-time code.
3. Click **Open GitHub**, paste the code, and approve sign-in. Lumestead finishes automatically within a few seconds.

## Step 3 — Allow Your Photo Repository

1. Choose whether to grant Lumestead access to all repositories or **Only select repositories** (recommended: pick a dedicated private repository for photos).
2. Don't have a photo repository yet? Click **Create a private repository for photos** inside Lumestead—GitHub opens pre-filled with **Private** selected so your memories stay private.
3. Return to Lumestead; it detects your allowed repository automatically.

## Step 4 — Enable Editing (Optional — Installed Apps Only)

By default Lumestead connects with **read-only** permission so browsing cannot touch your files. When you want to upload photos, rename or move files, curate albums, or delete items:

1. Open **Settings → Editing & Repository Writes** and click **Enable editing**.
2. Sign in to the separate **Lumestead Management** GitHub App (grants only repository **Contents: write** + **Metadata: read**).
3. To return to read-only browsing at any time without losing your signed-in library, click **Disable editing** in Settings.

> **Note:** The hosted web preview stays strictly read-only. Install the Windows or Android app to enable uploads and repository edits (iOS is not planned).

## Step 5 — Search, Upload & Safety Defaults

- **Upload safety:** JPEG GPS location tags are stripped losslessly on upload by default (image quality and camera tags stay untouched; non-JPEG files leave metadata unchanged with a notice). Commits are automatically batched (`<= 25` files and `<= 50 MiB` per commit), duplicate Git blob SHA-1 files are skipped automatically, and files `>= 100 MiB` are blocked per GitHub limits.
- **Search syntax:** Search filenames, folders, camera models, lenses, albums, and dates—e.g. `kyoto camera:fuji lens:35mm year:2026 fav:yes after:2026-01-01`.
- **Mass-delete & Undo:** Large deletions require typing `DELETE` before committing, and deleting shows an **Undo** action that restores deleted files in a new forward commit without rewriting Git history.
- **Disconnect anytime:** Revoke app access at [github.com/settings/installations](https://github.com/settings/installations) or clear local cache in **Settings → Disconnect**.

## Uninstalling on Windows (Your Library Index & Credentials)

- Uninstalling Lumestead removes the application binaries while **preserving** your local metadata index in `%APPDATA%\Lumestead Contributors\Lumestead\lumestead_index.sqlite` so reinstalling does not require re-indexing from scratch.
- To remove all local traces before or after uninstalling: click **Settings → Disconnect** inside Lumestead (clears your Windows Credential Manager session and deletes cached database tables), or delete `%APPDATA%\Lumestead Contributors\Lumestead\`. Your photos inside GitHub repositories remain completely untouched.
