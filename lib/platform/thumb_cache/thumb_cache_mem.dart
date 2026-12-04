import 'dart:collection';
import 'dart:typed_data';

import 'thumb_cache.dart';

class InMemoryThumbCache implements LocalThumbCache {
  InMemoryThumbCache({required this.maxMemoryBytes});

  final int maxMemoryBytes;
  final LinkedHashMap<String, Uint8List> _lru = LinkedHashMap();
  int _currentBytes = 0;

  String _key(String sha, int edge) => '${sha}_$edge';

  @override
  Future<Uint8List?> get(String blobSha, int maxEdgePx) async {
    final k = _key(blobSha, maxEdgePx);
    final hit = _lru.remove(k);
    if (hit != null) {
      _lru[k] = hit;
    }
    return hit;
  }

  @override
  Future<void> put(String blobSha, int maxEdgePx, Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > maxMemoryBytes) return;
    final k = _key(blobSha, maxEdgePx);
    final old = _lru.remove(k);
    if (old != null) _currentBytes -= old.length;
    while (_currentBytes + bytes.length > maxMemoryBytes && _lru.isNotEmpty) {
      final oldestKey = _lru.keys.first;
      final removed = _lru.remove(oldestKey);
      if (removed != null) _currentBytes -= removed.length;
    }
    _lru[k] = bytes;
    _currentBytes += bytes.length;
  }

  @override
  Future<void> clear() async {
    _lru.clear();
    _currentBytes = 0;
  }
}

LocalThumbCache createPlatformThumbCache({
  int maxMemoryBytes = 64 * 1024 * 1024,
}) => InMemoryThumbCache(maxMemoryBytes: maxMemoryBytes);
