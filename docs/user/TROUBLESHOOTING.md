# Troubleshooting

Use **Settings → Connection Check → Run Check** inside Lumestead to see exactly which step needs attention and click its **Fix** button.

## Common Situations

- **"You appear to be offline"**
  Check Wi-Fi or Ethernet, then click **Try again**. Previously opened photos stay viewable from local cache while offline.

- **"That sign-in code expired"**
  Lumestead automatically requests a fresh code if a code times out. Click **Copy code** and **Open GitHub** to enter the newest code shown on screen.

- **"Enable editing to make repository changes"**
  Open **Settings → Editing & Repository Writes → Enable editing** to authorize Management Mode (`Contents: write`) on your installed app.

- **"This repository is archived (read-only)" / "Branch protection blocked this change"**
  Archived GitHub repositories and protected branches block commits. Choose another repository or switch to a writable branch.

- **"Another device updated this branch" (Conflict)**
  Two devices or external Git commits updated the branch at the same time. Album & favourite `.lumestead/` edits merge automatically; click **Refresh & retry** if branch head moved faster than 3 automatic retries.

- **"This repository uses metadata format v… Opened read-only"**
  A newer version of Lumestead wrote `.lumestead/manifest.json` with a higher `minSupportedReader`. Update Lumestead before writing from this device.

- **"No photo repositories allowed yet"**
  Click **Allow repositories on GitHub**, choose at least one repository under **Only select repositories**, save on GitHub, and return to Lumestead.

- **"GitHub App access is paused (suspended)" / "Organization Single Sign-On required"**
  Unsuspend access at [github.com/settings/installations](https://github.com/settings/installations) or authorize SAML SSO at [github.com/settings/connections](https://github.com/settings/connections) and click **Refresh list**.

- **"Your GitHub session needs a quick sign-in"**
  If your authorization expired or was revoked on GitHub, click **Sign in again**. Your chosen repository and local cache remain intact.

- **"Codec not supported on this device"**
  Click **Download original** in the viewer to save the video locally and play it in your system media player.
