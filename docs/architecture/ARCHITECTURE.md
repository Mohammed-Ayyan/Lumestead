# Lumestead Architecture (`ARCHITECTURE.md`)

> **Your memories. Your storage. Your rules.**

## 1. Architectural Principles

Lumestead is built from a single Flutter codebase targeting **Windows 10/11**, **Android**, **iOS**, and a **read-only Hosted Web Preview**, adhering to:

1. **Feature-first modular structure** with strict layer boundaries (`presentation` → `application` → `domain` → `data`).
2. **Design-system isolation:** Zero imports of deprecated `package:flutter/material.dart` or `package:flutter/cupertino.dart`. All UI is built on `package:flutter/widgets.dart` + Lumestead semantic tokens (`lib/design_system/`). `package:material_ui` and `package:cupertino_ui` are used strictly as internal implementation primitives where needed (e.g., localization delegates, platform scroll/text selection physics).
3. **Storage abstraction (`StorageProvider`):** UI, controllers, and domain services never reference GitHub URLs, headers, or REST shapes. GitHub is the first `StorageProvider` implementation (`GitHubStorageProvider`); future providers (Google Drive, Dropbox, S3, local WebDAV) implement the same contract without modifying the gallery, viewer, or metadata engine.
4. **Source of truth:** The remote repository is the canonical source of truth for media and `.lumestead/` metadata. Local SQLite (Drift) caches only indexed metadata, sync cursors, upload queues, and local thumbnail file references—never media blobs.
5. **Unidirectional data flow & MVVM:** Immutable state models, Riverpod 3 `Notifier`/`AsyncNotifier` view-models (`ADR-001`), and `go_router` declarative navigation (`ShellRoute` / `StatefulShellRoute`).
6. **Platform boundary isolation:** No `Platform.isX` or `dart:io` imports inside feature UI. Platform-specific capabilities (secure token storage, filesystem/picker, drag-and-drop, video playback, HEIC decoding, background isolates) sit behind abstract interfaces in `lib/platform/` with conditional imports (`platform/windows`, `android`, `ios`, `web`).

---

## 2. Repository & Module Layout

```text
lumestead/
├── AGENTS.md                        # Standing engineering & product rules
├── .env.example                     # Non-secret configuration template
├── pubspec.yaml
├── assets/
│   ├── fonts/                       # Bundled Inter + Fraunces (no runtime font fetch)
│   └── demo/                        # CC0 / Public-domain demo library + LICENSES.md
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
│   │       ├── fake_storage_provider.dart # Realistic demo/test provider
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
