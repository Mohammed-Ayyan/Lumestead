# Lumestead Design System (`DESIGN_SYSTEM.md`)

> **Direction:** Apple Photos meets a premium editorial photography platform, in a refined modern desktop app. Quiet chrome, generous space, content first. Photography is the hero.

---

## 1. Authoritative Token Architecture

All visual values reside exclusively in `lib/design_system/tokens/`. Raw `Color(...)` literals and hard-coded font sizes anywhere outside `lib/design_system/tokens/` are forbidden and enforced by an automated repository lint test.

### 1.1 Colour Tokens & WCAG AA Verification

Every text/surface pair was audited against **WCAG 2.1 AA** (`>= 4.5:1` for normal text, `>= 3.0:1` for UI components and large text).

#### Dark Theme (Default Studio Mode)
| Semantic Role | Token Name | Hex | Contrast on `background` (`#17191B`) | Contrast on `surface` (`#202326`) | Contrast on `surfaceRaised` (`#292D30`) | Status |
| --- | --- | --- | --- | --- | --- | --- |
| Background | `background` | `#17191B` | — | — | — | Starting value kept |
| Surface | `surface` | `#202326` | — | — | — | Starting value kept |
| Raised surface | `surfaceRaised` | `#292D30` | — | — | — | Starting value kept |
| Text primary | `textPrimary` | `#F4F3EF` | `15.88:1` | `14.22:1` | `12.51:1` | Pass AA |
| Text secondary | `textSecondary` | `#A5AAAD` | `7.52:1` | `6.73:1` | `5.92:1` | Pass AA |
| Accent green | `accentPrimary` | `#A8D8B9` | `11.07:1` | `9.92:1` | `8.72:1` | Pass AA (uses `#17191B` ink on fill: `11.07:1`) |
| Accent lavender | `accentSecondary` | `#C9B8F0` | `9.74:1` | `8.72:1` | `7.67:1` | Pass AA (uses `#17191B` ink on fill: `9.74:1`) |

#### Light Theme (Gallery Daylight Mode)
> **WCAG AA Adjustment Record:** In the starting Light palette, `#71767B` (`textSecondary`) scored `4.13:1` on `#F4F3EF` and `3.81:1` on `#EBEAE5`; `#578A6B` (`accentGreen`) scored `3.60:1` on `#F4F3EF` and `4.00:1` on `#FFFFFF`; `#8871BB` (`accentLavender`) scored `3.69:1` on `#F4F3EF` and `4.10:1` on `#FFFFFF`. To pass **4.5:1** text contrast across *all* three light surfaces (`#FFFFFF`, `#F4F3EF`, `#EBEAE5`) while preserving identical hues, Light `textSecondary`, `accentPrimary`, and `accentSecondary` were deepened slightly; the original lighter tints are retained strictly as soft container fills (`accentPrimarySubtle`, `accentSecondarySubtle`).

| Semantic Role | Token Name | Hex | Contrast on `background` (`#F4F3EF`) | Contrast on `surface` (`#FFFFFF`) | Contrast on `surfaceRaised` (`#EBEAE5`) | Status |
| --- | --- | --- | --- | --- | --- | --- |
| Background | `background` | `#F4F3EF` | — | — | — | Starting value kept |
| Surface | `surface` | `#FFFFFF` | — | — | — | Starting value kept |
| Raised surface | `surfaceRaised` | `#EBEAE5` | — | — | — | Starting value kept |
| Text primary | `textPrimary` | `#202326` | `14.22:1` | `15.79:1` | `13.11:1` | Pass AA |
| Text secondary | `textSecondary` | `#5E6368` *(adjusted from `#71767B`)* | `5.47:1` | `6.08:1` | `5.04:1` | Pass AA |
| Accent green | `accentPrimary` | `#3F6D51` *(adjusted from `#578A6B`)* | `5.37:1` | `5.97:1` | `4.96:1` | Pass AA (`#FFFFFF` ink on fill: `5.97:1`) |
| Accent lavender | `accentSecondary` | `#68519A` *(adjusted from `#8871BB`)* | `5.84:1` | `6.50:1` | `5.39:1` | Pass AA (`#FFFFFF` ink on fill: `6.50:1`) |

#### Semantic Status & Overlay Tokens
- **Danger / Destructive:** Dark `#F28B82` (`#17191B` ink) / Light `#B3261E` (`#FFFFFF` ink)
- **Warning:** Dark `#F4C97A` / Light `#8A5A00`
- **Success:** Uses `accentPrimary` (`#A8D8B9` / `#3F6D51`)
- **Scrim / Glass:** Dark `rgba(15, 17, 19, 0.78)`, Light `rgba(244, 243, 239, 0.85)`
- **Hairline Border:** Dark `rgba(244, 243, 239, 0.10)`, Light `rgba(32, 35, 38, 0.12)`
- **Focus Ring:** `2.0 px` `accentSecondary` with `2.0 px` outer offset

---

## 2. Typography

- **Interface family:** `Inter` (bundled `.ttf` assets under `assets/fonts/inter/`, 4 weights max: `400` Regular, `500` Medium, `600` SemiBold, `700` Bold).
- **Editorial Display family:** `Fraunces` (bundled `.ttf` assets under `assets/fonts/fraunces/`, weight `500`, reserved strictly for the `Lumestead` brand mark and onboarding / featured hero moments).
- **Iconography:** Open-licensed `lucide_icons_flutter` (`^4.0.5`, MIT / ISC, uniform stroke weight) isolated behind `LumesteadIcons`. Stock `MaterialIcons` font removed.
- **System text scale clamp:** `1.0` to `2.0` (`MediaQuery.textScaler.clamp(minScaleFactor: 1.0, maxScaleFactor: 2.0)`), ensuring accessibility up to 200% without layout breakage.

| Token | Family | Size (sp) | Line Height | Weight | Letter Spacing | Usage |
| --- | --- | --- | --- | --- | --- | --- |
| `displayHero` | `Fraunces` | `30` (`24` compact) | `1.15` | `500` | `-0.5` | Brand mark, onboarding hero, empty-state display |
| `headlineLarge` | `Inter` | `24` (`20` compact) | `1.20` | `600` | `-0.4` | Section headers (`All Memories`, `Albums`, `Settings`) |
| `titleMedium` | `Inter` | `17` | `1.30` | `600` | `-0.2` | Month/year headings, dialogs, card titles |
| `bodyMedium` | `Inter` | `14` | `1.45` | `400` | `0.0` | Body copy, descriptions, settings |
| `labelMedium` | `Inter` | `13` | `1.25` | `500` | `0.1` | Buttons, nav items, filter chips |
| `caption` | `Inter` | `12` | `1.30` | `400` | `0.2` | EXIF metadata, timestamps, counts |
| `micro` | `Inter` | `11` | `1.20` | `600` | `0.4` | Video duration badges, uppercase eyebrows |

---

## 3. Spacing, Radius, Elevation & Breakpoints

- **Spacing scale (4 px base):** `xxs=4`, `gridGapCompact=4`, `gridGapExpanded=6`, `xs=8`, `sm=12`, `md=16`, `lg=24`, `xl=32`, `xxl=48`, `xxxl=64`.
- **Radius scale:** `none=0`, `xs=4` (`gridTileAll` photo/video contact-sheet tile), `sm=8` (buttons, inputs, sidebar items), `md=12` (cards, menus, albums), `lg=16` (dialogs, sheets), `pill=999` (badges, compact filter pills).
- **Breakpoints:**
  - `compact`: `width < 600` (Mobile: 2–3 column grid, `64 px` bottom nav, single-row `48 px` top bar, modal bottom sheets)
  - `medium`: `600 <= width < 1024` (Tablet: `72 px` navigation rail, 3–4 column grid, adaptive side sheet)
  - `expanded`: `width >= 1024` (Desktop: persistent `236 px` sidebar with quiet library switcher, `52 px` top bar, multi-column grid, keyboard shortcuts, slide-over inspector)
- **Touch targets:** Minimum `48×48 dp` interactive hit target wrapper (`LumesteadSizes.minTouchTarget`) around all actionable controls and compact visual chips (verified by accessibility tests).

---

## 4. Motion Tokens

- **Durations:** `instant=80ms`, `fast=140ms`, `normal=220ms`, `deliberate=320ms`, `hero=360ms`.
- **Curves:** `standard=Cubic(0.2, 0.0, 0.0, 1.0)`, `decelerate=Cubic(0.05, 0.7, 0.1, 1.0)`, `accelerate=Cubic(0.3, 0.0, 0.8, 0.15)`.
- **Rules:** Zero spring bounce, zero decorative parallax that interferes with fast scrolling, and every animation checks `MediaQuery.disableAnimationsOf(context)` to snap cleanly under Reduced Motion.
