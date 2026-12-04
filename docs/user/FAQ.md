# Frequently Asked Questions (FAQ)

### Do I need to pay for storage?
GitHub provides free private repositories within their usage limits. Lumestead never charges subscription fees and never hosts your photos.

### Can anyone else see my photos?
No—as long as you choose a **Private** repository. If you select a **Public** repository, Lumestead shows a blocking warning explaining that every photo and camera location tag (EXIF GPS) in a public repository is visible to anyone on the internet.

### Can Lumestead modify or delete photos without my permission?
No. Browsing uses a **read-only** GitHub App by default (`Contents: read`). Uploads, albums, renames, moves, and deletions require explicitly enabling **Management Mode** in **Settings → Editing & Repository Writes** (never available on the hosted web preview).

### Does deleting a photo rewrite Git history?
No. Deleting removes files from the current branch in a normal forward commit. Earlier Git commits still hold historical snapshots, which is also why the **Undo** button after deleting can restore your files safely in a new commit without `force` pushes.

### Does GPS EXIF stripping re-compress my JPEGs?
No. For JPEG files, Lumestead strips GPS tags (`GPSInfoIFDPointer` / XMP GPS fields) directly inside header segments and copies your compressed image scan stream bit-for-bit without re-encoding. Non-JPEG formats (PNG, WebP, HEIC, MP4, MOV) cannot yet have GPS stripped losslessly; Lumestead warns you when uploading those.

### What happens if I close Lumestead or restart my computer?
Your sign-in, selected repository, and interrupted upload queue rows stay saved securely on your device so reopening Lumestead resumes smoothly.

### What if I see a "Windows protected your PC" SmartScreen popup?
Initial Windows test builds are unsigned. Click **More info → Run anyway** once to launch the installer.

### How big can my photos or repositories be?
GitHub blocks individual files at **100 MiB**, warns above **50 MiB**, and recommends keeping repositories under **1–5 GB** (`2 GB` per push max). Lumestead caps each upload commit at **25 files / 50 MiB** and skips duplicates already in your repository via Git blob SHA-1. For multi-year archives, splitting into separate repositories by year keeps syncing fast.
