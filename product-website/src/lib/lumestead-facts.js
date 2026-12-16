export const LUMESTEAD_LINKS = {
  repo: "https://github.com/Mohammed-Ayyan/Lumestead",
  releases: "https://github.com/Mohammed-Ayyan/Lumestead/releases/tag/V1",
  issues: "https://github.com/Mohammed-Ayyan/Lumestead/issues",
  discussions: "https://github.com/Mohammed-Ayyan/Lumestead/discussions",
  readme: "https://github.com/Mohammed-Ayyan/Lumestead#readme",
  privacyRoute: "/privacy",
  supportRoute: "/support",
  aboutRoute: "/about",
  downloadsRoute: "/downloads",
};

export const RELEASE_METADATA = {
  appVersion: "0.1.0",
  installerVersion: "0.2.5",
  branch: "phase-4",
  packageId: "app.lumestead.client",
  flutterSdk: "3.50+",
  windowsArtifacts: [
    {
      name: "Lumestead-Setup-x64.exe",
      kind: "Windows Installer (Inno Setup)",
      downloadUrl:
        "https://github.com/Mohammed-Ayyan/Lumestead/releases/download/V1/Lumestead-Setup-x64.exe",
      requirements: "Windows 10 / 11 (64-bit x64), no admin privileges required",
      notes:
        "Installs to %LOCALAPPDATA%\\Lumestead, enforces a 900x600 minimum window, and retains your local Drift SQLite index on uninstall.",
    },
    {
      name: "Lumestead-windows-x64.zip",
      kind: "Portable Archive",
      downloadUrl:
        "https://github.com/Mohammed-Ayyan/Lumestead/releases/download/V1/Lumestead-windows-x64.zip",
      requirements: "Windows 10 / 11 (64-bit x64)",
      notes:
        "Extract anywhere and launch lumestead.exe directly without modifying system registry entries.",
    },
  ],
  androidArtifacts: [
    {
      name: "app-arm64-v8a-release.apk",
      kind: "Recommended Split APK (64-bit ARM)",
      downloadUrl:
        "https://github.com/Mohammed-Ayyan/Lumestead/releases/download/V1/app-arm64-v8a-release.apk",
      requirements: "Android 7.0+ (API 24+), modern phones and tablets",
      notes:
        "Smallest footprint with hardware-accelerated libmpv playback and Android Photo Picker integration.",
    },
    {
      name: "app-release.apk",
      kind: "Universal APK",
      downloadUrl:
        "https://github.com/Mohammed-Ayyan/Lumestead/releases/download/V1/app-release.apk",
      requirements: "Android 7.0+ (API 24+, arm64-v8a / armeabi-v7a / x86_64)",
      notes:
        "Single package compatible across ARM and x86_64 Android devices when ABI is unknown.",
    },
  ],
};

export const CORE_FEATURES = [
  {
    id: "unified-storage",
    title: "GitHub + Multi-Account Google Drive",
    summary:
      "Browse private GitHub repositories alongside multiple independent Google Drive accounts from one unified timeline.",
    detail:
      "Filter all sources together or isolate GitHub or any single Google account without merging credentials.",
    image: "/screenshots/desktop_library_dark.png",
    imageAlt: "Lumestead desktop library displaying organised photo timeline and folder tree in dark mode",
    span: "lg:col-span-7",
  },
  {
    id: "smart-routing",
    title: "Explicit >100 MiB Upload Protection",
    summary:
      "GitHub rejects individual files over 100 MiB. Lumestead checks sizes beforehand and offers Google Drive instead.",
    detail:
      "Originals are never silently compressed or redirected without your confirmation.",
    image: "/screenshots/onboarding_dark.png",
    imageAlt: "Lumestead connection and repository setup walkthrough showing private repository defaults",
    span: "lg:col-span-5",
  },
  {
    id: "viewer-exif",
    title: "Full-Resolution Viewer & Video Playback",
    summary:
      "Inspect camera lens telemetry, zoom smoothly, and play H.264, HEVC, and VP9 clips natively with MediaKit.",
    detail:
      "JPEG GPS location tags are stripped losslessly before upload while camera metadata and pixels remain intact.",
    image: "/screenshots/viewer_dark.png",
    imageAlt: "Lumestead fullscreen media viewer with bottom filmstrip and lossless details controls",
    span: "lg:col-span-5",
  },
  {
    id: "adaptive-clients",
    title: "Native Windows & Android Apps",
    summary:
      "Built once in Flutter for real OS credential vaults, fast 60 Hz 20,000-item scrolling, and local Drift FTS5 search.",
    detail:
      "Daylight and Dark Studio themes adapt to desktop sidebars and Android bottom-bar thumb zones.",
    image: "/screenshots/desktop_library_light.png",
    imageAlt: "Lumestead desktop interface in light daylight theme with folder hierarchy and justified photo grid",
    span: "lg:col-span-7",
  },
];

export const GOOGLE_DRIVE_SCOPES = [
  {
    scope: "openid",
    purpose: "Establishes a unique, stable Google account identifier (sub) so multiple connected accounts remain strictly isolated.",
  },
  {
    scope: "email",
    purpose: "Displays your Google account address in source filter chips, upload destination pickers, and account disconnect controls.",
  },
  {
    scope: "profile",
    purpose: "Reads your display name for human-readable account labels inside Lumestead.",
  },
  {
    scope: "https://www.googleapis.com/auth/drive",
    purpose:
      "Required (instead of drive.file) to discover existing photos and videos inside your Drive folders, stream videos, download originals, upload files over GitHub's 100 MiB limit, create folders, rename, move, and trash or restore items.",
  },
];

export const FAQ_ITEMS = [
  {
    category: "Storage & Pricing",
    question: "Does Lumestead store my photos or charge for cloud space?",
    answer:
      "No. Lumestead never hosts, copies, or proxies your native media on Lumestead servers. Native Windows and Android apps connect straight to GitHub and Google Drive using your own accounts.",
  },
  {
    category: "GitHub Safety",
    question: "Can Lumestead edit or delete my repository without permission?",
    answer:
      "By default Lumestead signs in with a read-only GitHub App (Contents: read). Uploads, album edits, renames, moves, and deletions require explicitly enabling Management Mode in Settings.",
  },
  {
    category: "Google Drive",
    question: "Why does Google Drive ask for full Drive scope instead of drive.file?",
    answer:
      "The drive.file scope only sees files created by Lumestead itself. To browse existing photo and video folders already stored in your Google Drive alongside uploads, Google Drive API v3 requires the drive scope.",
  },
  {
    category: "Google Drive",
    question: "Are my multiple Google accounts kept separate?",
    answer:
      "Yes. Each Google account keeps its own OAuth token in Windows Credential Manager (DPAPI) or Android Keystore, its own SQLite cache key, and explicit per-upload destination selection. Free Google storage is shared across Drive, Gmail, and Google Photos.",
  },
  {
    category: "Windows",
    question: "Why does Windows SmartScreen show 'Windows protected your PC'?",
    answer:
      "Initial open-source builds are unsigned before Authenticode code signing is added. Click More info, then Run anyway once to run the installer, or build directly from source.",
  },
  {
    category: "Privacy",
    question: "Does stripping GPS EXIF recompress my JPEGs?",
    answer:
      "No. Lumestead strips GPS tags inside JPEG metadata segments and writes out the original image scan bytes bit-for-bit without re-encoding.",
  },
];
