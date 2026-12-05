# Lumestead Architecture (`ARCHITECTURE.md`)

> **Your memories. Your storage. Your rules.**

## 1. Architectural Principles

Lumestead is built from a single Flutter codebase targeting **Windows 10/11**, **Android**, and a **read-only Hosted Web Preview** (iOS is **not planned**; `ios/` stays dormant), adhering to:

1. **Feature-first modular structure** with strict layer boundaries (`presentation` → `application` → `domain` → `data`).
2. **Design-system isolation:** Zero imports of deprecated `package:flutter/material.dart` or `package:flutter/cupertino.dart`. All UI is built on `package:flutter/widgets.dart` + Lumestead semantic tokens (`lib/design_system/`). `package:material_ui` and `package:cupertino_ui` are used strictly as internal implementation primitives where needed (e.g., localization delegates, platform scroll/text selection physics).
3. **Storage abstraction (`StorageProvider`):** UI, controllers, and domain services never reference GitHub URLs, headers, or REST shapes. GitHub is the first `StorageProvider` implementation (`GitHubStorageProvider`); future providers (Google Drive, Dropbox, S3, local WebDAV) implement the same contract without modifying the gallery, viewer, or metadata engine.
4. **Source of truth:** The remote repository is the canonical source of truth for media and `.lumestead/` metadata. Local SQLite (Drift) caches only indexed metadata, sync cursors, upload queues, and local thumbnail file references—never media blobs.
5. **Unidirectional data flow & MVVM:** Immutable state models, Riverpod 3 `Notifier`/`AsyncNotifier` view-models (`ADR-001`), and `go_router` declarative navigation (`ShellRoute` / `StatefulShellRoute`).
6. **Platform boundary isolation:** No `Platform.isX` or `dart:io` imports inside feature UI. Platform-specific capabilities (secure token storage, filesystem/picker, drag-and-drop, video playback, HEIC decoding, background isolates) sit behind abstract interfaces in `lib/platform/` with conditional imports (`platform/windows`, `android`, `web`, plus dormant stubs).
7. **Zero Lumestead backend on native apps:** Installed Windows and Android binaries must **never** reference `LUMESTEAD_GITHUB_AUTH_BROKER_URL` (`web_auth`) or contact any non-GitHub host (`native_no_lumestead_backend_test.dart`).

---

## 2. Repository & Module Layout

```text
lumestead/
├── AGENTS.md                        # Standing engineering & product rules
├── .env.example                     # Non-secret configuration template
├── pubspec.yaml
├── assets/
│   ├── fonts/                       # Bundled Inter + Fraunces (no runtime font fetch)
│   └── branding/                    # App icons and vector mark (no bundled demo media)
├── docs/
│   ├── architecture/
│   │   ├── ARCHITECTURE.md
│   │   ├── DEPENDENCIES.md
│   │   ├── METADATA_FORMAT.md
│   │   ├── PLATFORM_MATRIX.md
│   │   └── decisions/               # ADRs 001..005
│   ├── design/
│   │   ├── DESIGN_SYSTEM.md
│   │   ├── COMPONENT_LIBRARY.md
│   │   └── screenshots/             # Visual QA evidence per viewport
│   ├── development/
│   │   ├── ROADMAP.md
│   │   └── STATUS.md                # Feature × platform verification matrix
│   ├── legal/
│   │   └── THIRD_PARTY.md
│   └── security/
│       └── SECURITY.md              # Threat model & test-mapped mitigations
├── lib/
│   ├── main.dart
│   ├── app/                         # App shell, go_router, DI bootstrap
│   ├── core/
│   │   ├── config/                  # AppConfig (provisional brand/IDs/env defines)
│   │   ├── errors/                  # Typed failure hierarchy & redaction-safe messages
│   │   ├── logging/                 # Token-redacting logger
│   │   └── utils/                   # Git blob SHA-1, SHA-256, rate-limit backoff
│   ├── design_system/
│   │   ├── tokens/                  # Authoritative colours, type, spacing, motion, breakpoints
│   │   ├── theme/                   # LumesteadTheme InheritedWidget + light/dark schemes
│   │   └── components/              # Reusable UI components (all 7 states)
│   ├── data/
│   │   ├── local/                   # Drift SQLite schema, DAOs, web WASM opener
│   │   └── providers/
│   │       ├── storage_provider.dart     # Abstract StorageProvider contract
│   │       └── github/              # GitHub REST + Git Database API implementation
│   ├── platform/                    # Conditional platform adapters (no Platform.isX in UI)
│   │   ├── secure_storage/
│   │   ├── media_decoder/
│   │   ├── video_engine/
│   │   └── file_access/
│   └── features/
│       ├── onboarding/
│       ├── repositories/
│       ├── library/                 # Uniform & justified/masonry grids, timeline
│       ├── albums/                  # Manual, folder-based, and smart albums
│       ├── viewer/                  # Fullscreen zoom/pan, EXIF panel, video playback
│       ├── search/                  # Local Drift FTS / structured filter search
│       ├── uploads/                 # Queue, drag-drop, dup check, 100 MiB validation
│       ├── settings/
│       └── component_catalogue/     # In-app interactive design system showcase
├── services/
│   └── web_auth/                    # Optional auth broker + read-only stateless preview proxy
└── test/                            # Unit, widget, golden, security, and perf tests
```

---

## 3. Core Contracts

### 3.1 `StorageProvider` Contract
All repository operations go through `StorageProvider`:
- **Auth & Capability:** `authSession`, `capabilities` (`canWrite`, `isReadOnlyPreview`, `maxFileSizeBytes`, `supportsRangeRequests`)
- **Discovery:** `listRepositories()`, `listBranches(repo)`, `getTree(repo, branch, {recursive, treeSha})`
- **Read:** `getFileMetadata(repo, path, ref)`, `fetchBytes(repo, blobSha, {range})`, `fetchThumbnail(repo, item, size)`
- **Write (disabled in Hosted Preview):** `createBlob(...)`, `createTree(...)`, `createCommit(...)`, `updateRef(...)`, `uploadFiles(...)`, `renameItem(...)`, `deleteItems(...)`
- **Sync:** `syncMetadata(repo, branch, lastCommitSha)`

### 3.2 Data & Isolate Pipeline
- **Indexing:** Incremental tree diff keyed by `commitSha` / `treeSha`. Conditional HTTP requests (`If-None-Match` ETag) preserve the 5,000 req/hr authenticated budget. Truncated trees (`truncated: true`, >100,000 entries or >7 MB) fall back automatically to breadth-first non-recursive subtree traversal.
- **Heavy Compute Offload:** Image decoding, WebP thumbnail generation, EXIF parsing, Git blob SHA-1 (`blob <len>\0<bytes>`), and SHA-256 hashing run in background Dart isolates (`Isolate.run` / worker pool on native; Web Workers / chunked async on Web) to keep scrolling within the **16.6 ms p95** frame budget.
- **Thumbnail-First Rendering:** Grids always request `256px` / `512px` thumbnails (`cacheWidth`/`cacheHeight` matched to device pixel ratio) and cancel out-of-viewport requests when scrolling fast.

---

## 4. Security & Privacy Architecture

- **Zero secret leaks:** Logs pass through `SensitiveRedactor` stripping `ghu_`, `ghr_`, `ghp_`, `github_pat_`, `Bearer ...`, and query tokens. Tested via automated unit tests.
- **Native credential storage:** Windows Credential Manager / DPAPI, Android Keystore, iOS Keychain via `flutter_secure_storage` (`^11.1.1`).
- **Hosted web read-only boundary:** `services/web_auth` holds the GitHub OAuth secret, performs PKCE + `state` verification, sets HTTP-only `Secure` `SameSite=Lax` cookies, exposes **zero write endpoints**, proxies private media solely from allow-listed GitHub hosts, strips cookies/auth upstream except to GitHub API, and enforces item/byte caps.
- **Public repository guard:** Connecting a public repo triggers a blocking acknowledgement modal warning that all media and EXIF GPS data are world-readable, and defaults EXIF location stripping to **ON** for uploads.

---

## 5. Desktop Performance & Memory Budget

- **Frame-Time Target (`Rule A7`):** Maintain **`p95 <= 16.6 ms`** (60 Hz) during sustained scrolling over a 20,000-item library on Windows `--profile` (observed across 3 × 543–544 frame runs on `lumestead.exe` `--profile`: `p50 = 12.02–12.10 ms`, `p95 = 16.44–17.10 ms`, `p99 = 18.37–19.96 ms`).
- **Working-Set Memory Budget (Windows x64 Desktop, 20,000-Item Library):**
  - **Target Budget:** **`<= 800 MiB` Peak RSS** (`<= 750 MiB` steady working set) during sustained 500+ frame scrolling of a 20,000-item library (`lib/main.dart` caps `ImageCache` at `250` items / `64 MiB`, and `mediaBytesProvider` uses `FutureProvider.autoDispose.family` so scrolled-past byte buffers are released automatically).
  - **Fix Impact Measured:** Before adding `autoDispose` and the 64 MiB `ImageCache` cap, 540-frame scrolling retained scrolled item byte buffers in Riverpod and reached **`1,850.3 MiB`** peak RSS (`p95 = 20.18–21.42 ms`); after the fix, peak RSS dropped by ~60% to **`737.8–751.4 MiB`** (`689.7–716.8 MiB` steady) within budget across 3 runs.
  - **Breakdown:** Flutter engine + Dart VM profile runtime + `libmpv` dynamic library (~240–300 MiB), 20,000 indexed `MediaItem` models + sliver viewport caches (~260–340 MiB), and bounded decoded `ImageCache` (`<= 64 MiB`) plus transient isolate decode buffers.
  - **Drift SQLite invariant:** Media blobs never enter SQLite (`lumestead_index.sqlite`); only metadata rows, FTS5 search tokens, upload queue state, and thumbnail path references are stored.
