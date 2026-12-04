# Live Chrome UX & Design Audit (`UX_AUDIT.md`)

Audited against the **running Lumestead Flutter web app in Chrome** (`flutter run -d chrome --profile`, zero console warnings/errors) at:
- Mobile: `390×844` (dark & light)
- Tablet: `768×1024` (dark)
- Desktop: `1280×800` & `1440×900` (dark, light, Videos filter, Viewer, Onboarding)

Reference UX patterns compared (interaction model, hierarchy, chrome restraint — never visual cloning): **Apple Photos**, **Google Photos**, **Immich**, **Ente**.

---

## Severity-Ranked Findings & Resolution

| Rank | Severity | Area | Observation & Before Evidence | Fix Implemented | After Verification |
| --- | --- | --- | --- | --- | --- |
| **1** | **Critical (P0)** | **Onboarding & First-Run Flow** | App dropped straight into mock grid with no intro, GitHub account preview, repo privacy screening, or Git storage limit guidance (`before_desktop_1280x800_dark.png`). | Built 4-step `OnboardingScreen` (`/onboarding`): editorial intro triptych, mock `@studio-lumestead` connect step, repo picker with Rule A6.4 public warning gate, and explicit `100 MiB/file` & `1–5 GB/repo` + GPS EXIF strip step; replayable in Settings. | **Fixed** (`after_onboarding_1280x800_dark.png`, `lumestead_app_test.dart`) |
| **2** | **High (P1)** | **Iconography Identity** | Stock bundled `MaterialIcons-Regular.otf` read like a generic Material demo across nav, viewer, and cards (`before_mobile_390x844_dark.png`). | Replaced `MaterialIcons-Regular.otf` everywhere via `LumesteadIcons` with MIT-licensed `lucide_icons_flutter ^4.0.5` (verified `lib/` free of `flutter/material.dart`). | **Fixed** (`after_mobile_390x844_dark.png`, `after_desktop_1280x800_dark.png`) |
| **3** | **High (P1)** | **Mobile & Desktop Header Density** | Mobile stacked top bar + repo slug twice + two-line header + filter chips pushing first photo to `y ≈ 365 px` (`before_mobile_390x844_dark.png`). | Consolidated compact top bar into 1 row, removed duplicate `owner/repo` string from headers, placed Title + Sort/Layout on one compact row, compact horizontal scrollable filter chips (`34 px` pill inside `48 dp` target). | **Fixed** (`after_mobile_390x844_dark.png`, `after_tablet_768x1024_dark.png`) |
| **4** | **High (P1)** | **Favourites Presentation & Tile Geometry** | Favourited tiles pinned heavy `40×40` dark rounded square blocks over photo corners; `8 px` radii/gutters loosened contact-sheet flow (`before_videos_1280x800_dark.png`). | Tightened gutters (`4 px` compact / `6 px` expanded) & tile corners (`4 px` `gridTileAll`), removed resting tile borders, replaced heavy square with delicate `22×22` halo heart (`48 dp` invisible target; full hover disc). | **Fixed** (`after_desktop_1280x800_dark.png`, `after_desktop_1280x800_light.png`) |
| **5** | **High (P1)** | **Video Player UI & Viewer Immersion** | Clicking Play in Viewer only showed a toast with no timeline scrubber, elapsed timer, mute state, or tap-to-hide chrome (`before_viewer_1280x800_dark.png`). | Added docked inline video control bar (play/pause, live `elapsed / total` preview timer, seek scrub bar, codec readout, mute toggle) cleanly outside zoomable `InteractiveViewer`, plus tap-stage chrome toggle. | **Fixed** (`lumestead_app_test.dart`, `after_viewer_1280x800_dark.png`) |
| **6** | **Medium (P2)** | **Sidebar & Repository Switcher** | Sidebar footer truncated `studio-lumestead/me...` and looked like a developer Git inspector (`before_desktop_1280x800_dark.png`). | Replaced with quiet `_QuietLibrarySwitcher` using human-friendly name (`Memories Archive`), `8 px` private/public status dot (`Synced · Private`), and full repo details tucked inside switcher sheet/tooltip. | **Fixed** (`after_desktop_1280x800_dark.png`) |
| **7** | **Medium (P2)** | **Timeline Year/Month Scrubber** | Desktop `_YearJumpRail` only triggered a toast rather than scrolling to sections. | Bound section `GlobalKey`s per year so tapping any year glides directly via `Scrollable.ensureVisible` with active year pill highlight and `48×48 dp` target wrapper. | **Fixed** (`lib/features/library/library_screen.dart`) |
| **8** | **Low (P3)** | **Desktop Hover Context & Type Restraint** | `Fraunces` was overused on utility headings (`All Memories`, `Albums`, `Settings`, sidebar); hovered tiles lacked quiet caption context. | Reserved `Fraunces` for brand colophon & Onboarding hero (`displayHero`); set library section headings (`headlineLarge`) to `Inter` SemiBold; added hover title whisper & play badge on clips. | **Fixed** (`DESIGN_SYSTEM.md`, `lumestead_cards.dart`) |

---

## Remaining Work (Deferred to Subsequent Phases by Design)

| Area | Status | Target Phase |
| --- | --- | --- |
| Real GitHub Device Flow & live repository sync | UI uses mock data (`FakeStorageProvider`); awaits Phase 2 implementation & real public/private repo tests. | Phase 2 |
| Native hardware video decoding (`media_kit`) & frame extraction | Viewer uses interactive poster + simulated timeline preview; hardware decoder & native posters attach in Phase 3. | Phase 3 |
| Multi-file & drag-and-drop upload queue rows in UI | Core upload planner unit-tested; live upload queue drawer attaches in Phase 3. | Phase 3 |
| On-device Android, Windows MSIX, and macOS/iOS live runs | Tested via desktop Chrome (`profile`) and Flutter widget/golden/accessibility tests pending native device runs. | Phase 4 |

---

## Screenshots Inventory (`docs/design/screenshots/`)
- **Before UI/UX pass:** `before_mobile_390x844_dark.png`, `before_mobile_390x844_light.png`, `before_tablet_768x1024_dark.png`, `before_desktop_1280x800_dark.png`, `before_desktop_1280x800_light.png`, `before_videos_1280x800_dark.png`, `before_viewer_1280x800_dark.png`.
- **After UI/UX pass (Chrome & Goldens):** `after_onboarding_1280x800_dark.png`, `after_mobile_390x844_dark.png`, `after_tablet_768x1024_dark.png`, `after_desktop_1280x800_dark.png`, `after_desktop_1280x800_light.png`, `after_viewer_1280x800_dark.png`, plus updated reference goldens (`mobile_390x844_dark.png`, `mobile_412x915_dark.png`, `tablet_768x1024_dark.png`, `desktop_1280x800_dark.png`, `desktop_1440x900_light.png`, `catalogue_1280x800.png`, `onboarding_1280x800_dark.png`).
