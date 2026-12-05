# Lumestead Editing Test Checklist

Use this plain-language checklist to test **Editing Mode (Management Mode)** end-to-end on a test repository (for example, `lumestead-test-private`).

> **Before you start:** Install the Windows build (`Lumestead-Setup-x64.exe`) or the Android APK (`app-arm64-v8a-release.apk`) and sign in with the **Read-Only** app first so your library is open. Keep your test photos in a test repository rather than your irreplaceable main photo library.

---

## 1. Turn Editing ON (Guided Setup)

1. In the library header next to your repository name, look for the status badge saying `<repo> · Read-only · Tap to enable editing` (or open **Settings → Editing Mode → Enable editing**).
2. Tap it to open the guided **Enable editing** flow.
3. Click **Sign in with GitHub** (copies the short 8-character code and opens `github.com/login/device`).
4. Paste the code on GitHub and approve access.
5. On the **Allow access to photos** step:
   - Click **Choose repositories on GitHub** and grant the **Lumestead Management** app access to your test repository.
   - Click **Check again** (or switch back to the Lumestead window). If needed, click **Show details** to inspect signed-in account, installations found, and last HTTP status.
6. **Expected result:** Setup finishes cleanly, returning to your library where the header badge now reads `<repo> · Editing ON` and the **Upload** button is visible. *(Switching to another repository where you did not grant the editing app still shows `<other-repo> · Read-only · Tap to enable editing`.)*

---

## 2. Upload 3 Photos (Duplicate + Over 100 MB + Normal Photo)

1. Prepare three test files on your device:
   - **File A:** A normal JPEG photo taken with GPS location data (under 100 MiB).
   - **File B:** An exact copy of a photo that is already in the repository (duplicate).
   - **File C:** Any file larger than **100 MiB** (GitHub’s hard single-file limit).
2. Click **Upload** in the library header (or drag and drop the 3 files onto the desktop window).
3. Review the upload queue and confirm **Strip GPS Location EXIF on Upload** is ON.
4. **Expected result:**
   - **File A** uploads and commits cleanly; a green toast appears with **View commit on GitHub**. Clicking it opens that exact commit in your browser.
   - **File B** is detected as an exact duplicate (same Git SHA-1) and is skipped without creating duplicate bloat.
   - **File C** is flagged clearly as exceeding GitHub’s **100 MiB** limit and does not crash or stall the queue.
   - Opening **Settings → Activity (last 20 changes)** lists the upload with its commit short SHA and **View commit on GitHub** button.

---

## 3. Rename a Photo

1. Open a photo in the viewer or right-click / select a photo and choose **Rename**.
2. Enter a new filename (for example, `sunset-renamed.jpg`) and confirm.
3. **Expected result:**
   - The library updates to show `sunset-renamed.jpg`.
   - A toast appears with **View commit on GitHub** pointing to the rename commit (new file + `.lumestead/` metadata updated).
   - **Settings → Activity (last 20 changes)** adds a `Rename` entry.

---

## 4. Delete a Photo

1. Select 1 photo and click **Delete → Delete from branch** (note: selecting more than 10% of the library or 25+ files activates the **Type DELETE to confirm** guard).
2. **Expected result:**
   - The photo disappears from the library immediately after commit.
   - A toast appears with **both** an **Undo** button and a **View commit on GitHub** link.
   - **Settings → Activity (last 20 changes)** adds a `Delete` entry. *(Reminder: Git history keeps older commits; Lumestead never rewrites history.)*

---

## 5. Undo the Delete

1. Click **Undo** directly on the delete toast banner (or confirm the commit hash was recorded).
2. **Expected result:**
   - Lumestead creates a **new forward commit** restoring the deleted photo and its `.lumestead/` metadata without rewriting Git history.
   - The photo reappears in the library, a toast with **View commit on GitHub** appears, and **Settings → Activity** adds an `Undo` entry.

---

## 6. Create an Album & Add Photos

1. Open **Albums → New album**, enter a name (for example, `Weekend Hike`), and click **Create album**.
2. Return to **Memories**, select 1–2 photos, choose **Add to album**, and pick `Weekend Hike`.
3. **Expected result:**
   - Both operations commit cleanly to `.lumestead/albums/`.
   - After each commit, a **View commit on GitHub** toast appears and **Settings → Activity** records `Album` / `Album update`.
   - Opening `Weekend Hike` under **Albums** shows the added photos.

---

## 7. Favourite & Unfavourite a Photo

1. Open a photo (or hover over its tile) and click the heart (**Favourite**) icon.
2. Open the **Favourites** tab, confirm the photo appears, then unfavourite it.
3. **Expected result:**
   - Each toggle writes a commit, displays a **View commit on GitHub** toast, and records a `Favourite` row in **Settings → Activity (last 20 changes)**.

---

## 8. External Edit Conflict (github.com + App Open)

1. Leave Lumestead open on your repository.
2. In your browser on `github.com`, open the same repository and edit `.lumestead/metadata.json` (or add a commit modifying `.lumestead/albums/<album>.json` on the same branch) and commit it on GitHub.
3. Wait a moment without refreshing Lumestead, then quickly create an album or edit metadata from Lumestead (if local `main` head differs from remote `main`, or force a concurrent edit while uploading/updating `.lumestead/`).
4. **Expected result:**
   - On simple fast-forward conflicts where retrying is safe, Lumestead automatically fetches the latest branch head and retries once cleanly.
   - If repeated concurrent edits persist, Lumestead never silently overwrites the remote commit—it displays an actionable **concurrent update / conflict** message with **Refresh & retry** instead of corrupting the branch.

---

## 9. Verify GPS Removal

1. Take a fresh JPEG containing real GPS latitude/longitude EXIF tags and upload it with **Strip GPS Location EXIF on Upload** set to **Enabled** (default).
2. Click **View commit on GitHub** on the upload toast, download the committed raw file from GitHub, and inspect its EXIF properties (Windows File Properties → Details, macOS Preview Inspector, or `exiftool`).
3. **Expected result:**
   - Camera make/model and capture date remain intact, while **GPS Latitude / Longitude / Altitude tags are absent** from the uploaded file on GitHub.

---

## 10. Quit and Reopen Persistence

1. Completely quit Lumestead and relaunch it.
2. **Expected result:**
   - You remain signed in without needing to re-enter any device code.
   - `<repo> · Editing ON` stays active automatically.
   - Your renamed photo, `Weekend Hike` album, favourites, and **Settings → Activity (last 20 changes)** entries are still present.

---

## 11. Turn Editing Off

1. Open **Settings → Editing Mode → Disable editing**.
2. **Expected result:**
   - Editing credentials are cleared and a confirmation toast says editing is disabled while read-only browsing remains connected.
   - Returning to **Memories** shows `<repo> · Read-only · Tap to enable editing`, and **Upload** / **Rename** / **Delete** controls are hidden.
   - Browsing photos, timeline, and albums continues to work normally.
