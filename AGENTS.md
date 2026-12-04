# Lumestead — Standing Engineering & Product Rules (AGENTS.md)

> **Your memories. Your storage. Your rules.**

These standing rules govern all design, architecture, implementation, security, verification, and documentation work in this repository.

---

## A1. Role and Mission

Build **Lumestead** — *"Your memories. Your storage. Your rules."* — a premium, open-source, self-hostable photo and video manager that turns the user's own GitHub repositories into beautifully organised, searchable libraries. Lumestead never hosts or pays for original media.

- **Targets:** Windows 10/11, Android, iOS, and a hosted web app from one shared Flutter codebase with adaptive presentation and one visual identity.
- **Hosted web app:** Limited, read-only preview.
- **Installed apps:** Full management (within GitHub's limits); never depend on a Lumestead backend to reach the user's repository.
- **Standard:** Serious production product, not a tutorial or prototype. Visual quality is an engineering requirement, weighted equally with correctness.

---

## A2. How We Work

1. **Act, don't just plan.** Implement, run, inspect, test, and fix. Stop for a human only for the items in A8 or for a decision with real product, security, or legal consequences (give options and a recommendation, and keep working on anything unblocked).
2. **Verify before relying on memory.** Before using any Flutter, Dart, package, or GitHub API behaviour, check current official sources (`docs.flutter.dev`, `pub.dev`, `docs.github.com`). Log what was verified, with source and date, in `docs/architecture/DEPENDENCIES.md`.
3. **Evidence over claims.** "Compiles", "runs", and "tested" are different claims. Maintain `docs/development/STATUS.md`: a feature × platform matrix (`Not started` / `UI only (mock data)` / `Implemented` / `Verified`), with every `Verified` cell citing concrete evidence (command, test name, or screenshot path). Never mark an untested build as successful. A feature without a working backend is hidden or visibly disabled with an explanation—never a decorative control.
4. **Locked means locked.** Decisions in A3 change only for a genuine technical blocker, after writing an ADR (`docs/architecture/decisions/NNN-title.md`: context, decision, alternatives, consequences). Never swap frameworks, routers, state management, or styling systems because another route looks easier.
5. **Hygiene.** `dart format` and `flutter analyze` clean (zero issues), tests passing, and the repository compiling at the end of every phase. Small commits with clear messages. No secrets in the repo: configuration comes from `--dart-define` or environment variables, with a committed `.env.example`. Inspect the workspace first and never overwrite existing work.
6. **Dependencies.** Before adding a package, check maintenance, Flutter 3.50 compatibility, Windows/Android/iOS/Web support, licence, and whether the existing stack already solves the problem. If a plugin lacks a target, write a platform adapter behind an interface or choose an alternative. Never change the UI framework.

---

## A3. Locked Decisions

| Area | Decision |
| --- | --- |
| **UI framework** | Flutter stable + Dart, one shared app. Target Flutter 3.50 / Dart 3.14; confirm with `flutter --version`; don't downgrade without an ADR. |
| **Forbidden** | React Native, Electron, Tauri as the shell, Compose Multiplatform, WebView wrappers, a separate React UI. |
| **Design libraries** | Never import `package:flutter/material.dart` or `package:flutter/cupertino.dart`: both are formally deprecated in Flutter 3.50. Build the Lumestead design system on `package:flutter/widgets.dart`. Use standalone `package:material_ui` and `package:cupertino_ui` (1.x) only as implementation primitives where they save real work; localisation delegates come from those packages. Prefer third-party packages that have migrated. If old imports appear, migrate with `dart fix --apply --code=migrate_design_widgets`. |
| **Architecture** | Feature-first modules, MVVM, repository pattern, service abstractions, dependency injection, unidirectional data flow, immutable models, `go_router`. |
| **State management** | Locked in `ADR-001` (Phase 0). Shortlist: Riverpod vs official Flutter architecture-guide pattern (`ChangeNotifier`/`ListenableBuilder` + commands). Evaluated on testability, async list performance, and DI ergonomics. No re-evaluation afterwards. |
| **Storage** | Abstract `StorageProvider` contract; GitHub is the first implementation. UI and view-models never call GitHub endpoints. A future Drive or Dropbox provider must not require gallery or media-engine changes. |
| **Local data** | SQLite via Drift (with verified web/WASM setup) for the metadata index and cache references. Never store media blobs in the database. Repository files stay the source of truth. |
| **Platform code** | Platform interfaces plus conditional implementations at the adapter boundary (`platform/windows`, `android`, `ios`, `web`). No `Platform.isX` checks inside feature UI. |
| **Branding** | The name Lumestead is provisional. Keep app name, bundle/package IDs, and URLs in one config (`lib/core/config/app_config.dart`). Preliminary name/domain conflict search recorded (not legal advice). |

---

## A4. Design System (Highest Priority)

- **Direction:** Apple Photos meets a premium editorial photography platform, in a refined modern desktop app. Not an admin dashboard, default Flutter demo, generic SaaS template, file manager, or GitHub browser with a gallery attached. Photography is the hero: quiet chrome, generous space, content first.
- **Tokens:** One authoritative token system with semantic names and no magic values, covering colour, typography, spacing, radius, borders, elevation, opacity, durations, curves, breakpoints, icon sizes, and component dimensions.
  - Breakpoints: compact `< 600`, medium `600–1023`, expanded `>= 1024`.
  - Starting palette (WCAG AA 4.5:1 text, 3:1 UI verified and adjusted if needed, with adjustments recorded):
    - Dark: Background `#17191B`, Surface `#202326`, Raised `#292D30`, Text primary `#F4F3EF`, Text secondary `#A5AAAD`, Accent green `#A8D8B9`, Accent lavender `#C9B8F0`.
    - Light: Background `#F4F3EF`, Surface `#FFFFFF`, Raised `#EBEAE5`, Text primary `#202326`, Text secondary `#71767B`, Accent green `#578A6B`, Accent lavender `#8871BB`.
  - Raw colour literals and hard-coded font sizes outside `lib/design_system/tokens/` are forbidden and enforced by an automated test/lint.
- **Typography:** `Inter` for the interface plus at most one editorial display face (`Fraunces` or `Instrument Serif` — bundled open-licensed assets, no runtime font downloads). Four weights at most, explicit size scale, line heights, tracking, responsive scaling, and clamped system text scale.
- **Components:** Documented in `docs/design/COMPONENT_LIBRARY.md` and showcased in an in-app component catalogue covering every state (`default`, `hover`, `focus`, `pressed`, `disabled`, `loading`, `error`). Screens compose components and never restyle them.
- **Motion:** Duration and curve tokens for navigation, image reveal, selection, viewer controls, sheets/dialogs, hover/press, upload progress, skeletons, and hero transitions. No bounce, no decorative motion, nothing that hurts scrolling. Honour reduced-motion settings.

---

## A5. Adaptive UX

Design each form factor deliberately; never shrink the desktop layout onto a phone.

- **Desktop:** Persistent sidebar, toolbar and search, multi-column galleries, context menus, hover states, keyboard navigation and shortcuts, multi-select, drag-and-drop upload, fullscreen viewing, responsive panels.
- **Tablet:** Adaptive rail, comfortable density, touch-friendly controls, adaptive side panels.
- **Mobile:** Bottom navigation, compact top bars, large thumbnails, 2–3 column grids, native-feeling sheets and dialogs, swipe and pinch-zoom viewer, pull-to-refresh, safe areas, portrait and landscape.

Verify at `390×844`, `412×915`, `768×1024`, `1280×800`, and `1440×900`, plus landscape phone and `200%` text scale on key screens. Fail on overflow, clipped controls, overlapping text, distorted aspect ratios, broken navigation, touch targets under `44 dp`, and unintended blank space.

---

## A6. Engineering and Security Rules

1. No repository or business logic in widgets.
2. Tokens never appear in logs, URLs, error messages, crash reports, or committed files. Native credentials live in OS secure storage (Keychain, Keystore, Windows Credential Manager).
3. Request the least privilege, and only when needed.
4. Never make a user's repository public. If the chosen repository is public, show a blocking warning that every photo—including EXIF location data—is world-readable, and require explicit acknowledgement. Offer to strip location data on upload.
5. Never overwrite or delete user files without an explicit user action. Destructive operations show exactly what will change, require confirmation, and are capped by a mass-delete guard. No force pushes.
6. Never claim capabilities that don't exist: no unlimited storage, no unverified codec support, no visual-AI search or face recognition.
7. Telemetry is off by default. No media or token leaves the device except to GitHub or, for the hosted preview, through its stateless proxy.
8. Threat model maintained in `docs/security/SECURITY.md` with mitigations tied to automated tests where possible.

---

## A7. Performance and Accessibility

- **Techniques:** Virtualised grids, thumbnail-first rendering, decoding at display size (`cacheWidth`/`cacheHeight`), bounded image cache, limited prefetch, cancellation of obsolete requests, heavy work (decode, hashing, EXIF) off the UI isolate, efficient state updates.
- **Targets:** Confirmed in Phase 0 and enforced with profile-mode measurements: 20,000-item synthetic library scrolls with p95 frame time `<= 16.6 ms`; image memory within stated budget; first grid renders from local index within `~2 s` of launch on desktop.
- **Accessibility:** Semantic labels, screen-reader support, full keyboard navigation with visible focus, WCAG AA contrast, adequate touch targets (`>= 44×44` / `>= 48×48`), reduced motion, dynamic text. Enforce Flutter's accessibility-guideline matchers in widget tests.

---

## A8. Human-Required Actions

Prepare exact instructions and clearly marked placeholders; never invent credentials or work around the gap:
- Registering GitHub App(s) and supplying client IDs and secrets
- Choosing the open-source licence (recommendation: Apache-2.0 for app, AGPL-3.0 for hosted service)
- Legal trademark and domain clearance check
- Apple Developer account and signing certificates
- Android release keystore
- Hosting accounts
- Test repositories (one public, one private) and a scoped test token
