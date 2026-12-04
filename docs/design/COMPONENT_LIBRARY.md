# Lumestead Component Library (`COMPONENT_LIBRARY.md`)

All components reside in `lib/design_system/components/` and are showcased interactively in the **Component Catalogue** route (`/catalogue`). Feature screens compose these components without overriding internal styling.

## Required States

Every interactive component explicitly models and renders all seven states:
1. `default`
2. `hover` (desktop pointer highlight)
3. `focus` (high-contrast `2 px` `accentSecondary` ring for keyboard navigation)
4. `pressed` (subtle opacity/scale response)
5. `disabled` (reduced opacity + `Semantics(enabled: false)`)
6. `loading` (quiet inline shimmer or progress indicator, fixed footprint)
7. `error` (semantic danger border/fill + concise recovery guidance)

## Component Inventory

| Component | Widget Name | Description & Notes |
| --- | --- | --- |
| **Buttons** | `LumesteadButton` | Variants: `primary` (`accentPrimary` fill), `secondary` (`surfaceRaised` + hairline), `ghost`, `danger`. Supports `isLoading`, leading icon, `>= 44 dp` min height. |
| **Icon Buttons** | `LumesteadIconButton` | Variants: `standard`, `tonal`, `overlay` (dark translucent pill over photography). Enforces `>= 44×44 dp` hit area + tooltip + semantic label. |
| **Tooltips** | `LumesteadTooltip` | Subtle raised dark/light pill with keyboard shortcut hint (e.g. `Favourite · F`). |
| **Inputs** | `LumesteadTextField` | Text input with label, helper/error text, clear button, prefix/suffix, and full focus/error states. |
| **Search Field** | `LumesteadSearchField` | Pill search bar with live query, filter chip triggers, clear button, and keyboard shortcut badge (`/` or `Ctrl+K`). |
| **Dropdowns** | `LumesteadDropdown<T>` | Keyboard-accessible anchor-positioned menu for sort order, media type filter, and branch selection. |
| **Context Menus** | `LumesteadContextMenu` | Right-click (desktop) / long-press (touch) menu for photo/album actions (Open, Favourite, Add to Album, Rename, Details, Delete). |
| **Dialogs** | `LumesteadDialog` | Centered editorial modal with explicit action hierarchy and destructive confirmation support. |
| **Bottom Sheets** | `LumesteadSheet` | Adaptive modal: bottom sheet on compact viewports, anchored dialog/drawer on expanded desktop. |
| **Navigation** | `LumesteadAppShell` | Adaptive shell switching cleanly between persistent desktop sidebar (`>= 1024`, quiet friendly-name switcher + status dot), tablet rail (`600–1023`), and single-row compact top bar + bottom navigation (`< 600`). |
| **Media Cards** | `LumesteadMediaTile` | Zero-jank photo/video tile (`4 px` corners) with display-size decoding, quiet top-right favourite mark (`48 dp` target, hover disc), hover metadata whisper & center play badge on clips, multi-select checkmark, and crisp duration pill. |
| **Album Cards** | `LumesteadAlbumCard` | Cover artwork with subtle border, item count, smart-album badge, and clean typography. |
| **Skeletons** | `LumesteadSkeleton` | Tokenized shimmer placeholders for grids, timelines, and inspector panels. |
| **Toasts** | `LumesteadToastHost` | Non-intrusive bottom-right (desktop) / top-floating (mobile) status notifications with optional Undo/Retry action. |
| **Empty & Error States** | `LumesteadStateView` | Unified editorial view for empty, offline, rate-limited, conflict, and error states with clear recovery CTAs. |
| **Upload Progress** | `LumesteadUploadRow` | Queue item showing thumbnail preview, validation status, progress bar, hash-duplicate badge, retry/cancel controls. |
| **Selection Controls** | `LumesteadSelectionBar` | Contextual floating/docked bar when items are selected: count, Select All, Add to Album, Favourite, Delete, Clear. |
| **Responsive Galleries** | `LumesteadGalleryGrid` | Virtualised `SliverGrid` / `SliverMasonry` supporting sticky date headers, keyboard arrow navigation, and rubber-band/drag selection. |
