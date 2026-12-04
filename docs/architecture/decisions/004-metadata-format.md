# ADR-004: `.lumestead/` Metadata Format & Sync Conflict Policy

- **Status:** Locked (Phase 0)
- **Date:** 2026-12-04

## Context

Lumestead stores albums, favourites, and smart album queries directly inside the user's GitHub repository so there is zero vendor lock-in and no Lumestead backend. Multi-device editing requires low-conflict writes and deterministic merge semantics.

## Decision

1. **Per-entity file layout** (`docs/architecture/METADATA_FORMAT.md`):
   - `.lumestead/manifest.json` (format version, `minSupportedReader`, smart albums)
   - `.lumestead/favorites.json` (LWW-Element-Set keyed by Git `blobSha`)
   - `.lumestead/albums/<album_uuid>.json` (one file per album, LWW-Element-Set keyed by `blobSha`)
2. **Graceful fallback:** Repositories lacking `.lumestead/` open seamlessly in browse mode; `.lumestead/` is created lazily only on the first user metadata write (favourite, album creation, etc.).
3. **Optimistic concurrency & LWW-Element-Set merge:** Commits always supply the verified branch head `baseCommitSha` via the Git Database API (blobs → tree → commit → ref update, never forced). Non-fast-forward updates refetch `.lumestead/`, merge set entries using UTC `modifiedAt` timestamps + tombstones, and retry up to 3 times before presenting a conflict resolution sheet.
4. **Forward compatibility:** Clients refuse to overwrite metadata if `manifest.minSupportedReader` exceeds the client's supported schema version.

## Consequences

- Two clients editing different albums never collide at the file level.
- Two clients editing the same album or favourites merge cleanly via set + tombstone semantics.
- Renaming or moving a file preserves its Git blob SHA-1, keeping album and favourite associations intact.
