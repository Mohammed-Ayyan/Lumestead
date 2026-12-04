# Lumestead — Metadata Format Specification (`.lumestead/`)

Version: `1.0` (`schemaVersion: 1`)

## 1. Design Goals

1. **Non-invasive:** Lumestead MUST open and browse any GitHub repository containing photos/videos even when **no `.lumestead/` directory exists**.
2. **Low-conflict:** Splitting albums into one JSON file per album (`albums/<album_id>.json`) and favourites into `favorites.json` avoids single-file write contention across concurrent clients.
3. **Rename-resilient:** Media items are referenced by a stable `mediaId` (derived from `blobSha` at import or UUIDv4 mapped to `path` + `blobSha`), allowing renames and folder moves without losing album membership or favourites.
4. **CRDT-inspired set merging:** Album memberships and favourites carry explicit `added` / `removed` (tombstone) entries with UTC ISO-8601 timestamps and client IDs so two concurrent clients can merge deterministically on non-fast-forward conflicts.
5. **No binary duplication:** Albums never copy image/video files in Git; they reference indexed items.

---

## 2. Directory Layout Inside the User's Repository

```text
.lumestead/
├── manifest.json                 # Format version, repo settings, smart albums
├── favorites.json                # Set + tombstones of favourited media items
├── albums/
│   └── <uuid-v4>.json            # One file per user-created album
└── thumbs/                       # OPTIONAL (only when user opts in per ADR-003)
    └── <git-blob-sha>.webp       # 512px WebP thumbnail (never written in default local-cache mode)
```

---

## 3. File Schemas

### 3.1 `.lumestead/manifest.json`
```json
{
  "schemaVersion": 1,
  "minSupportedReader": 1,
  "createdAt": "2026-12-04T10:00:00Z",
  "updatedAt": "2026-12-04T10:00:00Z",
  "mediaRoots": ["photos", "videos"],
  "thumbnailStorage": "local_only",
  "smartAlbums": [
    {
      "id": "smart-raw-panoramas",
      "name": "Panoramas",
      "query": {
        "minAspectRatio": 2.0,
        "mediaTypes": ["image"]
      },
      "createdAt": "2026-12-04T10:00:00Z",
      "updatedAt": "2026-12-04T10:00:00Z"
    }
  ]
}
```

### 3.2 `.lumestead/favorites.json`
```json
{
  "schemaVersion": 1,
  "updatedAt": "2026-12-04T10:15:00Z",
  "entries": {
    "a94a8fe5ccb19ba61c4c0873d391e987982fbbd3": {
      "path": "photos/2026/kyoto-01.jpg",
      "state": "active",
      "modifiedAt": "2026-12-04T10:15:00Z",
      "actor": "win-desktop-8f2a"
    },
    "0beec7b5ea3f0fdbc95d0dd47f3c5bc275da8a33": {
      "path": "photos/2025/draft.png",
      "state": "tombstone",
      "modifiedAt": "2026-12-04T10:12:00Z",
      "actor": "android-3c19"
    }
  }
}
```
- Map key is the **Git blob SHA-1** (immutable for identical file bytes across renames/moves!).
- `path` is stored as a secondary lookup hint in case the user edits metadata/re-encodes in place.

### 3.3 `.lumestead/albums/<album_id>.json`
```json
{
  "schemaVersion": 1,
  "id": "7f9c2d1e-4b12-4c3a-9e81-11aa22bb33cc",
  "name": "Autumn in Kyoto",
  "description": "November film and digital selects.",
  "coverBlobSha": "a94a8fe5ccb19ba61c4c0873d391e987982fbbd3",
  "createdAt": "2026-12-04T09:00:00Z",
  "updatedAt": "2026-12-04T10:20:00Z",
  "deleted": false,
  "items": {
    "a94a8fe5ccb19ba61c4c0873d391e987982fbbd3": {
      "path": "photos/2026/kyoto-01.jpg",
      "state": "active",
      "addedAt": "2026-12-04T09:05:00Z",
      "modifiedAt": "2026-12-04T09:05:00Z",
      "actor": "win-desktop-8f2a"
    }
  }
}
```

---

## 4. Concurrency, Conflict Merging & Migration Policy

1. **Optimistic concurrency:** Every `.lumestead/` commit targets an expected branch head `baseCommitSha`. Force-push (`force: true`) is **never** used.
2. **Non-fast-forward handling (`422` / `409`):**
   - Refetch remote head `commitSha` and `.lumestead/` files.
   - Re-apply local intent using **LWW-Element-Set** merge rules per `blobSha` key:
     - For each item key, pick the entry with the newer `modifiedAt` timestamp (tie-break: `active` vs `tombstone` deterministically by lexicographical `actor` ID).
     - For scalar album fields (`name`, `description`, `coverBlobSha`, `deleted`), use `updatedAt` last-writer-wins.
   - Retry automatically up to **3 times** with jittered backoff. If still conflicted or a target media blob was deleted remotely, surface the **Conflict Resolution UI** so the user decides.
3. **Tombstone compaction:** Tombstones older than 90 days may be pruned on user-initiated maintenance, never silently during normal sync.
4. **Forward migration policy:**
   - Readers check `minSupportedReader`. If `minSupportedReader > clientSupportedVersion`, Lumestead enters **Metadata Read-Only Safeguard** mode and prompts the user to update the app rather than risking corruption of newer metadata.
   - Older `schemaVersion` files are upgraded lazily in memory and written back in the latest format only when the user modifies that file.
