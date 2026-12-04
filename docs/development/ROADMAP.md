# Lumestead (formerly Pixora) — Roadmap & Phase Plan (`ROADMAP.md`)

## Phase 0 — Research & Architecture Lock (Completed)
- [x] Inspect workspace & verify Windows/Android/Web tooling (`Visual Studio 2022` folder present without C++ workload; `Android SDK 36.0.0`, `Chrome`, `Edge` verified).
- [x] Verify Flutter `3.50.1` / Dart `3.14.0` installation (`flutter --version`, `flutter doctor -v`).
- [x] Lock ADRs 001–005 (State Management, Auth, Thumbnails, Metadata Format, Video Stack).
- [x] Document Architecture, Platform Matrix, Dependencies, Metadata Format, Design System, Component Library, Security Threat Model.
- [x] Validate core engines via unit tests (single-flight token coordinator, Git blob SHA-1 dedup, 20,000-item synthetic index perf, truncated Git tree fallback & LWW conflict merge).
- [x] Record preliminary branding/domain conflict check (`Lumestead`).

## Phase 1 — Design-First Implementation with Mock Data (Completed & Verified)
- [x] Bundle `Inter`, `Fraunces`, and `MaterialIcons` fonts + 41 CC0/public-domain photos + 3 Public Domain videos with `assets/demo/LICENSES.md`.
- [x] Build `lib/design_system/` (tokens, light/dark themes, 7-state components, automated token-compliance test).
- [x] Build `FakeStorageProvider` implementing `StorageProvider` contract.
- [x] Build adaptive `LumesteadAppShell` (desktop sidebar, tablet rail, mobile bottom nav), Library (editorial/uniform + timeline), Albums, Viewer (zoom/pan, EXIF inspector, clip preview), Search, Settings, and interactive Component Catalogue.
- [x] Run Visual QA loop at `390×844`, `412×915`, `768×1024`, `1280×800`, `1440×900`, landscape phone (`844×390`), and `200%` text scale; save & inspect screenshots in `docs/design/screenshots/` + golden & accessibility tests.

## Phase 2 — Authentication & Repository Integration
- [ ] Implement `GitHubAuthService` (Device Flow + proactive 8h token refresh + BYO Client ID) & `SecureStorageAdapter`.
- [ ] Implement `GitHubStorageProvider` (repos, branches, recursive/subtree tree scan, ETag caching, rate-limit backoff) & Drift local index.
- [ ] Implement Onboarding & Repository Switcher with blocking public-repo warning.
- [ ] Verify against 1 public and 1 private test repository (human-supplied).

## Phase 3 — Complete Media Management
- [ ] Full `.lumestead/` album/favourite/smart-album sync with two-client conflict merge tests.
- [ ] Multi-file & drag-drop upload queue persisted in Drift, Git blob SHA-1 duplicate detection, 100 MiB validation, EXIF GPS strip option.
- [ ] Safe rename & mass-delete guarded deletion, full EXIF search, video playback & poster frames.

## Phase 4 — Platform Verification
- [ ] End-to-end verification across Windows 10/11, Android emulator/device, Web WASM preview, and iOS unsigned macOS CI build.
- [ ] Profile-mode performance verification (`20,000`-item scroll `<= 16.6 ms` p95, `~2 s` cold index render).

## Phase 5 — Hosted Demo & Distribution
- [ ] `services/web_auth` read-only stateless proxy + PKCE auth + strict CSP & SSRF/CSRF tests.
- [ ] GitHub Actions CI/CD (analyze, test, Windows, Android, Web WASM, macOS unsigned iOS), MSIX/installer docs, README, env docs, `THIRD_PARTY.md`.

---

## Provisional Brand & Domain Conflict Report (Non-Legal Preliminary Check)

Per Rule A3, a preliminary search was conducted on **2026-12-04** for `"lumestead"` across domains, GitHub, and mobile app stores (this is an engineering awareness summary, **not legal advice**):
- **Active GitHub repositories:** Several public projects already use the name (`pakhniuk/lumestead-app` local photo review, `rehmanNRY/Lumestead` image-sharing platform, `shivarawart/-Lumestead-AI`, `gns-fynd/lumestead`).
- **Active domains:** `lumestead.dev` is an active frontend interview platform; `.app`/`.io`/`.com` variants show commercial or boilerplate collisions.
- **App stores:** Multiple Google Play apps use `Lumestead` (e.g., *Lumestead Photo Editor*, *Lumestead: AI Photo & Video Maker*), indicating potential **Class 9** software/imaging trademark risk.
- **Engineering action:** All brand strings, package/bundle IDs (`app.lumestead.client`), repository defaults, and base URLs are isolated in a single `lib/core/config/app_config.dart` file so renaming before public launch requires changing one configuration file. A formal trademark clearance search by IP counsel is flagged under A8.
