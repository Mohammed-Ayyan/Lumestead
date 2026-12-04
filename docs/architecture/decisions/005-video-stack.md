# ADR-005: Video Playback & Codec Stack

- **Status:** Locked (Phase 0)
- **Date:** 2026-12-04

## Context

Lumestead must detect, generate thumbnails for, and play videos across **Windows 10/11**, **Android**, **iOS**, and **Hosted Web**, supporting inline preview, fullscreen playback, playback speed, seeking, and metadata display, while surfacing clear messages for unsupported codecs rather than crashing or failing silently.

Evaluated options:
1. **`video_player` (official Flutter plugin):** Uses ExoPlayer (Android), AVPlayer (iOS), HTML5 `<video>` (Web), and lacks first-party Windows desktop support without third-party platform implementations.
2. **`media_kit` (`^1.2.6` + `media_kit_video: ^1.3.1` + `media_kit_libs_video`):** Uses `libmpv` on Windows, Android, iOS, macOS, and Linux (wide codec coverage: H.264, HEVC/H.265, VP9, AV1, MP4, MOV, MKV, WebM) and HTML5 `<video>` on Web.

## Decision

Adopt **`media_kit`** wrapped behind Lumestead's abstract **`VideoPlayerEngine`** interface in `lib/platform/video_engine/`:
- **Native (Windows, Android, iOS):** `MediaKitVideoEngine` backed by `libmpv`, supporting authenticated HTTP headers (`Authorization: Bearer ...` passed natively without leaking tokens to URLs) and HTTP Range seeking.
- **Web (Hosted Preview):** `WebVideoEngine` backed by browser `<video>` / `media_kit` web adapter streaming through the stateless `services/web_auth` Range-supporting proxy (never embedding tokens in URLs; cookies authenticate the same-origin proxy).
- **Codec Verification & Graceful Fallback:** Before/during playback, `VideoCapabilityProbe` checks container/codec compatibility per platform (e.g., MKV or HEVC on Chromium Web). Unsupported formats display an explicit, calm card explaining why the browser/device cannot play the codec and offering **Download Original** (where permitted).

## Consequences

- Consistent playback API across all four targets (`Windows`, `Android`, `iOS`, `Web`) with rich desktop codec support via `libmpv`.
- Native bundle size includes `libmpv` shared libraries (~15–25 MB per ABI on Android/Windows), which is acceptable for a dedicated desktop/mobile media manager and split per-ABI in release AAB/MSI builds.
- Web remains cleanly bounded by browser codec capabilities with honest user messaging (`A6.6`).
