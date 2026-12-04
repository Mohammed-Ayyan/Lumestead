import 'dart:typed_data';

import 'thumb_cache_mem.dart'
    if (dart.library.io) 'thumb_cache_io.dart'
    as impl;

/// Bounded local thumbnail derivative cache keyed by `<blobSha>_<maxEdgePx>`
/// (ADR-003). Never stored in Drift SQLite blobs.
abstract interface class LocalThumbCache {
  Future<Uint8List?> get(String blobSha, int maxEdgePx);
  Future<void> put(String blobSha, int maxEdgePx, Uint8List bytes);
  Future<void> clear();
}

LocalThumbCache createLocalThumbCache({
  int maxMemoryBytes = 64 * 1024 * 1024,
}) => impl.createPlatformThumbCache(maxMemoryBytes: maxMemoryBytes);
