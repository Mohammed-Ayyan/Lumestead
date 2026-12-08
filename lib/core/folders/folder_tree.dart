import 'package:flutter/foundation.dart';

import '../../domain/models/album.dart';

/// Represents a single folder derived from the real Git repository tree
/// (either containing media or a `.gitkeep` placeholder).
@immutable
class FolderNode {
  const FolderNode({
    required this.path,
    required this.name,
    required this.depth,
    required this.directMediaCount,
    required this.recursiveMediaCount,
    this.isPlaceholderOnly = false,
  });

  final String path;
  final String name;
  final int depth;
  final int directMediaCount;
  final int recursiveMediaCount;
  final bool isPlaceholderOnly;

  String? get parentPath {
    final slash = path.lastIndexOf('/');
    return slash == -1 ? null : path.substring(0, slash);
  }
}

/// Derives the complete hierarchical folder list from media paths and
/// `.gitkeep`-only placeholder directory paths.
List<FolderNode> deriveFolderTree({
  required Iterable<String> mediaPaths,
  Iterable<String> placeholderFolderPaths = const [],
}) {
  final directCounts = <String, int>{};
  final recursiveCounts = <String, int>{};
  final allDirs = <String>{};
  final placeholderSet = <String>{};

  bool isSystemDir(String dir) =>
      dir.isEmpty ||
      dir == '.' ||
      dir == '.lumestead' ||
      dir.startsWith('.lumestead/') ||
      dir == '.git' ||
      dir.startsWith('.git/');

  void addAncestors(String dir) {
    final parts = dir.split('/').where((s) => s.isNotEmpty).toList();
    for (var i = 1; i <= parts.length; i++) {
      final prefix = parts.sublist(0, i).join('/');
      if (!isSystemDir(prefix)) {
        allDirs.add(prefix);
      }
    }
  }

  for (final raw in mediaPaths) {
    final path = raw.replaceFirst(RegExp(r'^/+'), '');
    final slash = path.lastIndexOf('/');
    if (slash == -1) continue; // Root-level media lives outside folders.
    final parent = path.substring(0, slash);
    if (isSystemDir(parent)) continue;
    directCounts[parent] = (directCounts[parent] ?? 0) + 1;
    final parts = parent.split('/').where((s) => s.isNotEmpty).toList();
    for (var i = 1; i <= parts.length; i++) {
      final prefix = parts.sublist(0, i).join('/');
      if (!isSystemDir(prefix)) {
        allDirs.add(prefix);
        recursiveCounts[prefix] = (recursiveCounts[prefix] ?? 0) + 1;
      }
    }
  }

  for (final rawDir in placeholderFolderPaths) {
    final dir = rawDir.replaceFirst(RegExp(r'^/+|/+$'), '');
    if (isSystemDir(dir)) continue;
    placeholderSet.add(dir);
    addAncestors(dir);
  }

  final sorted = allDirs.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

  return [
    for (final dir in sorted)
      FolderNode(
        path: dir,
        name: dir.contains('/') ? dir.split('/').last : dir,
        depth: dir.split('/').length - 1,
        directMediaCount: directCounts[dir] ?? 0,
        recursiveMediaCount: recursiveCounts[dir] ?? 0,
        isPlaceholderOnly:
            (recursiveCounts[dir] ?? 0) == 0 && placeholderSet.contains(dir),
      ),
  ];
}

/// Converts derived repository [FolderNode]s into virtual [AlbumKind.folder]
/// entries so Albums & offline Drift caches stay synchronized with the tree.
List<Album> buildFolderAlbums(List<FolderNode> nodes, {DateTime? timestamp}) {
  final ts = (timestamp ?? DateTime.now()).toUtc();
  return [
    for (final n in nodes)
      Album(
        id: 'folder:${n.path}',
        name: n.path,
        kind: AlbumKind.folder,
        description: n.recursiveMediaCount == 0
            ? 'Empty folder (.gitkeep)'
            : '${n.recursiveMediaCount} item(s) in ${n.path}',
        folderPrefix: '${n.path}/',
        createdAt: ts,
        updatedAt: ts,
      ),
  ];
}

/// Extracts `.gitkeep`-bearing folder paths from raw Git tree entries, ignoring
/// `.git/` and `.lumestead/`.
List<String> extractPlaceholderFolderPaths(
  Iterable<Map<String, dynamic>> entries,
) {
  final dirs = <String>{};
  for (final entry in entries) {
    if (entry['type'] != 'blob') continue;
    final path = entry['path'] as String? ?? '';
    if (path.startsWith('.lumestead/') || path.startsWith('.git/')) continue;
    if (path == '.gitkeep') continue;
    if (path.endsWith('/.gitkeep')) {
      final dir = path.substring(0, path.length - '/.gitkeep'.length);
      if (dir.isNotEmpty) dirs.add(dir);
    }
  }
  final out = dirs.toList()..sort();
  return out;
}
