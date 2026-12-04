# ADR-003: Thumbnail & Video Poster Strategy

- **Status:** Locked (Phase 0)
- **Date:** 2026-12-04

## Context

GitHub serves raw repository files only and does not offer server-side image resizing or thumbnail endpoints. Fetching full 5–25 MB originals for every cell in a 20,000-item gallery would exhaust memory, destroy scroll frame budgets (`<= 16.6 ms`), and burn the 5,000 req/hr API rate limit.

Evaluated options:
- **(a) Commit Lumestead-generated thumbnails under `.lumestead/thumbs/`:** Fast subsequent syncs, increases Git repo size (approaching GitHub's 1–5 GB guidance faster), missing for pre-existing files not uploaded via Lumestead.
- **(b) Local-only LRU disk cache built from originals:** Zero repository mutation, works on read-only repos, heavy initial download on large un-cached repos.
- **(c) Hybrid (`(b)` default + `(a)` opt-in; stateless server resize on Hosted Web).**

## Decision

Adopt **Option (c) — Hybrid**:
1. **Native Default (`local_only`):**
   - Thumbnails are generated locally in background isolates when files are uploaded (before upload finishes) or lazily when indexed/scrolled into view, and stored in an **LRU-bounded OS cache directory** keyed by `<blobSha>_<size>.webp`.
   - Zero extra commits or repo bloat by default; works identically on repositories without `.lumestead/`.
2. **Native Opt-In (`repo_and_local`):**
   - Users can opt in per repository to store **`512px` WebP (q80)** thumbnails under `.lumestead/thumbs/<blobSha>.webp` (~15–35 KB each) during uploads or background indexing, giving instant fast browsing on second devices without downloading originals.
3. **Standardised Sizes & Format:**
   - Grid thumbnail: `256px` longest edge (`WebP` q78)
   - Masonry / detail card: `512px` longest edge (`WebP` q80)
   - Quick preview (viewer progressive load before full-res): `1600px` longest edge
   - Memory decoding uses `ResizeImage` / `cacheWidth` & `cacheHeight` scaled by `devicePixelRatio`.
4. **Video Poster Frames, Duration & Resolution:**
   - On upload (native): extract poster frame, duration, codec, and dimensions locally before upload via `fc_native_video_thumbnail` / `media_kit` probe, saving poster in the local thumbnail cache (or `.lumestead/thumbs/<blobSha>.webp` if repo-thumbs opt-in is enabled).
   - For pre-existing remote videos: verify `Accept-Ranges: bytes` on the authenticated download URL; if supported, fetch partial header/moov atom range or stream first segment into `fc_native_video_thumbnail` / `media_kit` off-screen frame grabber, caching the extracted poster locally so the video is never re-downloaded for grid display.
5. **Hosted Web Preview:**
   - `services/web_auth` exposes a **read-only stateless thumbnail proxy** with strict allow-listed GitHub upstream hosts, decoding/resizing in memory to `512px` WebP with a short-lived LRU in-memory cache (`max 256 MB`, zero disk persistence) and strict item/byte caps (`PREVIEW_MAX_ITEMS`, `PREVIEW_MAX_THUMB_BYTES`).

## Consequences

- Repositories stay clean and lean by default, while multi-device users who want instant cold-start thumbnails can explicitly opt in.
- Hosted web preview stays fast and bounded without storing user media on disk.
