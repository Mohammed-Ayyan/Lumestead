# Troubleshooting

Use **Settings → Connection Check → Run Check** inside Lumestead to see exactly which step needs attention and click its **Fix** button.

## Common Situations

- **"You appear to be offline"**
  Check Wi-Fi or Ethernet, then click **Try again**. Previously opened photos stay viewable from local cache while offline.

- **"That sign-in code expired"**
  Lumestead automatically requests a fresh code if a code times out. Click **Copy code** and **Open GitHub** to enter the newest code shown on screen.

- **"No photo repositories allowed yet"**
  Click **Allow repositories on GitHub**, choose at least one repository under **Only select repositories**, save on GitHub, and return to the Lumestead window.

- **"GitHub App access is paused (suspended)"**
  Open [github.com/settings/installations](https://github.com/settings/installations), open Lumestead, and unsuspend access.

- **"Organization Single Sign-On required"**
  If your photo repository belongs to a work/organization account with SAML SSO, authorize SSO at [github.com/settings/connections](https://github.com/settings/connections) and click **Refresh list**.

- **"Your GitHub session needs a quick sign-in"**
  If your authorization expired or was revoked on GitHub, click **Sign in again**. Your chosen repository and local cache remain intact.
