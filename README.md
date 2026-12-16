# Lumestead

> **Your memories. Your storage. Your rules.**

Lumestead is an open-source photo and video library app that lets you browse and organize photos stored in your own GitHub repositories—without cloud subscriptions or third-party media servers.

**Supported targets:** Windows 10/11 (x64), Android (API 24+), and the hosted read-only Web Preview (**"Try the demo"** with zero login, or **"Sign in with GitHub"**). iOS is **not planned** (out of scope; `ios/` directory kept dormant).

![Lumestead Onboarding](docs/design/screenshots/onboarding_1280x800_dark.png)
![Lumestead Library](docs/design/screenshots/desktop_1280x800_dark.png)

## Download and use

1. **Install Lumestead**
   Download and run the Windows installer (`Lumestead-Setup-x64.exe`) or portable ZIP from Releases, or open the hosted read-only web preview.
   *(While unsigned, Windows SmartScreen may ask you to click **More info → Run anyway**.)*
2. **Sign in to GitHub in your browser**
   Click **Sign in with GitHub** (or click **I don't have a GitHub account** to create one for free). Copy the short code shown in Lumestead and approve sign-in on GitHub.
3. **Allow your photo repository**
   Pick an existing private repository on GitHub (or click **Create a private repository for photos** inside setup) and start browsing your library.

---

## Documentation

- **For Everyday Users ([docs/user/](docs/user/)):**
  - [Getting Started](docs/user/GETTING_STARTED.md)
  - [Editing Test Checklist](docs/user/EDITING_TEST_CHECKLIST.md)
  - [Frequently Asked Questions](docs/user/FAQ.md)
  - [Troubleshooting](docs/user/TROUBLESHOOTING.md)
- **For Developers & Self-Hosters ([docs/dev/](docs/dev/)):**
  - [Local Setup & Doctor (`bootstrap.ps1`)](docs/dev/SETUP.md)
  - [GitHub App Registration](docs/dev/GITHUB_APP.md)
  - [Google Drive Setup & OAuth (`GOOGLE_DRIVE.md`)](docs/dev/GOOGLE_DRIVE.md)
  - [Environment Variables & Secrets](docs/dev/ENV.md)
  - [Self-Hosting Guide (Custom App / Hosted Web Proxy)](docs/dev/SELF_HOSTING.md)
  - [Hosting Costs & Free-Tier Limits](docs/dev/COSTS.md)
  - [Windows Packaging & Release Builds](docs/dev/RELEASE.md)
- **Architecture & Security:**
  - [Standing Rules](AGENTS.md) · [Architecture](docs/architecture/ARCHITECTURE.md) · [ADRs (`001`–`006`)](docs/architecture/decisions/) · [Security](docs/security/SECURITY.md) · [Verification Status](docs/development/STATUS.md)
