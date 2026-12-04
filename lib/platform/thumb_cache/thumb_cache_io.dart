import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'thumb_cache.dart';
import 'thumb_cache_mem.dart';

/// Hybrid in-memory + OS temporary directory LRU cache for decoded thumbnail
/// derivatives (`<temp>/lumestead_thumbs/<sha>_<edge>.bin`).
class DiskAndMemoryThumbCache implements LocalThumbCache {
  DiskAndMemoryThumbCache({
    required int maxMemoryBytes,
    this.maxDiskBytes = 256 * 1024 * 1024,
  }) : _mem = InMemoryThumbCache(maxMemoryBytes: maxMemoryBytes);

  final InMemoryThumbCache _mem;
  final int maxDiskBytes;
  Directory? _dir;

  Future<Directory?> _resolveDir() async {
    if (_dir != null) return _dir;
    try {
      final tmp = await getTemporaryDirectory();
      final d = Directory(p.join(tmp.path, 'lumestead_thumbs'));
      if (!await d.exists()) {
        await d.create(recursive: true);
      }
      _dir = d;
      return d;
    } catch (_) {
      return null;
    }
  }

  File _fileFor(Directory dir, String sha, int edge) {
    final safeSha = sha.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    return File(p.join(dir.path, '${safeSha}_$edge.bin'));
  }

  @override
  Future<Uint8List?> get(String blobSha, int maxEdgePx) async {
    final memHit = await _mem.get(blobSha, maxEdgePx);
    if (memHit != null) return memHit;
    final dir = await _resolveDir();
    if (dir == null) return null;
    final file = _fileFor(dir, blobSha, maxEdgePx);
    if (await file.exists()) {
      final bytes = await file.readAsBytes();
      await _mem.put(blobSha, maxEdgePx, bytes);
      return bytes;
    }
    return null;
  }

  @override
  Future<void> put(String blobSha, int maxEdgePx, Uint8List bytes) async {
    await _mem.put(blobSha, maxEdgePx, bytes);
    final dir = await _resolveDir();
    if (dir == null || bytes.isEmpty) return;
    final file = _fileFor(dir, blobSha, maxEdgePx);
    await file.writeAsBytes(bytes, flush: false);
    await _evictDiskIfNeeded(dir);
  }

  Future<void> _evictDiskIfNeeded(Directory dir) async {
    try {
      final entries = <({File file, int size, DateTime modified})>[];
      var total = 0;
      await for (final entity in dir.list()) {
        if (entity is File) {
          final stat = await entity.stat();
          total += stat.size;
          entries.add((file: entity, size: stat.size, modified: stat.modified));
        }
      }
      if (total <= maxDiskBytes) return;
      entries.sort((a, b) => a.modified.compareTo(b.modified));
      for (final e in entries) {
        if (total <= maxDiskBytes) break;
        await e.file.delete();
        total -= e.size;
      }
    } catch (_) {
      // Best-effort LRU disk eviction
    }
  }

  @override
  Future<void> clear() async {
    await _mem.clear();
    final dir = await _resolveDir();
    if (dir != null && await dir.exists()) {
      await dir.delete(recursive: true);
      _dir = null;
    }
  }
}

LocalThumbCache createPlatformThumbCache({
  int maxMemoryBytes = 64 * 1024 * 1024,
}) => DiskAndMemoryThumbCache(maxMemoryBytes: maxMemoryBytes);
