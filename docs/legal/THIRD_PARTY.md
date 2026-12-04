# Third-Party Licences (`THIRD_PARTY.md`)

Last audited: **2026-12-04**

> Note: The Lumestead project licence itself is pending human decision (Rule A8; recommendation: `Apache-2.0` for the Flutter client and `AGPL-3.0` for `services/web_auth`).

## Bundled Fonts

| Font Family | Source | Licence | Bundled Path |
| --- | --- | --- | --- |
| **Inter** | Rasmus Andersson / Google Fonts | SIL Open Font License 1.1 (`OFL-1.1`) | `assets/fonts/inter/` |
| **Fraunces** | Undercase Type / Google Fonts | SIL Open Font License 1.1 (`OFL-1.1`) | `assets/fonts/fraunces/` |
| **Lucide Icons** | Lucide Contributors (`lucide_icons_flutter ^4.0.5`) | ISC License / MIT Package | Bundled via `lucide_icons_flutter` |

## Bundled Demo Media

See [assets/demo/LICENSES.md](../../assets/demo/LICENSES.md) for per-item CC0 / Public Domain provenance.

## Dart & Flutter Dependencies

| Package | Licence | Purpose |
| --- | --- | --- |
| Flutter SDK & Dart SDK | BSD-3-Clause | Core UI engine & runtime |
| `material_ui`, `cupertino_ui` | BSD-3-Clause | Decoupled Material & Cupertino implementation primitives |
| `go_router` | BSD-3-Clause | Declarative routing |
| `flutter_riverpod` | MIT | State management & DI |
| `drift`, `drift_flutter`, `sqlite3`, `sqlite3_flutter_libs` | MIT | Local SQLite metadata index |
| `flutter_secure_storage` | BSD-3-Clause | OS credential storage |
| `dio` | MIT | HTTP transport |
| `crypto` | BSD-3-Clause | Git blob SHA-1 & SHA-256 hashing |
| `exif` | BSD-3-Clause | Pure-Dart EXIF parser |
| `image` | MIT | Isolate-based image decoding/resizing |
| `media_kit`, `media_kit_video`, `media_kit_libs_video` | MIT (bundles `libmpv` LGPL/GPL-compatible dynamic libs — verify binary packaging per target in Phase 5) | Cross-platform video playback |
| `fc_native_video_thumbnail` | MIT | Native video poster extraction |
| `heic_to_png_jpg` | MIT | Cross-platform HEIC decoding |
| `file_picker`, `desktop_drop`, `path_provider` | MIT / BSD-3-Clause | Native file & drag-drop access |
| `intl` | BSD-3-Clause | Locale & date formatting |
