import 'dart:convert';

import '../../domain/models/album.dart';

enum MembershipState { active, tombstone }

class MetadataItemEntry {
  const MetadataItemEntry({
    required this.path,
    required this.state,
    required this.modifiedAt,
    required this.actor,
    this.addedAt,
  });

  final String path;
  final MembershipState state;
  final DateTime modifiedAt;
  final String actor;
  final DateTime? addedAt;

  MetadataItemEntry copyWith({
    String? path,
    MembershipState? state,
    DateTime? modifiedAt,
    String? actor,
    DateTime? addedAt,
  }) {
    return MetadataItemEntry(
      path: path ?? this.path,
      state: state ?? this.state,
      modifiedAt: modifiedAt ?? this.modifiedAt,
      actor: actor ?? this.actor,
      addedAt: addedAt ?? this.addedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'path': path,
    'state': state.name,
    if (addedAt != null) 'addedAt': addedAt!.toUtc().toIso8601String(),
    'modifiedAt': modifiedAt.toUtc().toIso8601String(),
    'actor': actor,
  };

  factory MetadataItemEntry.fromJson(Map<String, dynamic> json) {
    return MetadataItemEntry(
      path: json['path'] as String? ?? '',
      state: (json['state'] as String?) == 'tombstone'
          ? MembershipState.tombstone
          : MembershipState.active,
      addedAt: json['addedAt'] != null
          ? DateTime.parse(json['addedAt'] as String).toUtc()
          : null,
      modifiedAt: DateTime.parse(json['modifiedAt'] as String).toUtc(),
      actor: json['actor'] as String? ?? 'unknown',
    );
  }
}

class FavoritesDocument {
  const FavoritesDocument({
    this.schemaVersion = 1,
    required this.updatedAt,
    required this.entries,
  });

  final int schemaVersion;
  final DateTime updatedAt;
  final Map<String, MetadataItemEntry> entries;

  String toJsonString() => const JsonEncoder.withIndent('  ').convert({
    'schemaVersion': schemaVersion,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'entries': {for (final e in entries.entries) e.key: e.value.toJson()},
  });

  factory FavoritesDocument.fromJsonString(String source) {
    final map = jsonDecode(source) as Map<String, dynamic>;
    final rawEntries = map['entries'] as Map<String, dynamic>? ?? const {};
    return FavoritesDocument(
      schemaVersion: (map['schemaVersion'] as num?)?.toInt() ?? 1,
      updatedAt: map['updatedAt'] != null
          ? DateTime.parse(map['updatedAt'] as String).toUtc()
          : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      entries: {
        for (final e in rawEntries.entries)
          e.key: MetadataItemEntry.fromJson(e.value as Map<String, dynamic>),
      },
    );
  }
}

class AlbumDocument {
  const AlbumDocument({
    this.schemaVersion = 1,
    required this.id,
    required this.name,
    this.description = '',
    this.coverBlobSha,
    required this.createdAt,
    required this.updatedAt,
    this.deleted = false,
    required this.items,
  });

  final int schemaVersion;
  final String id;
  final String name;
  final String description;
  final String? coverBlobSha;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool deleted;
  final Map<String, MetadataItemEntry> items;

  String toJsonString() => const JsonEncoder.withIndent('  ').convert({
    'schemaVersion': schemaVersion,
    'id': id,
    'name': name,
    'description': description,
    if (coverBlobSha != null) 'coverBlobSha': coverBlobSha,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'deleted': deleted,
    'items': {for (final e in items.entries) e.key: e.value.toJson()},
  });

  factory AlbumDocument.fromJsonString(String source) {
    final map = jsonDecode(source) as Map<String, dynamic>;
    final rawItems = map['items'] as Map<String, dynamic>? ?? const {};
    return AlbumDocument(
      schemaVersion: (map['schemaVersion'] as num?)?.toInt() ?? 1,
      id: map['id'] as String,
      name: map['name'] as String,
      description: map['description'] as String? ?? '',
      coverBlobSha: map['coverBlobSha'] as String?,
      createdAt: DateTime.parse(map['createdAt'] as String).toUtc(),
      updatedAt: DateTime.parse(map['updatedAt'] as String).toUtc(),
      deleted: map['deleted'] as bool? ?? false,
      items: {
        for (final e in rawItems.entries)
          e.key: MetadataItemEntry.fromJson(e.value as Map<String, dynamic>),
      },
    );
  }
}

class ManifestSmartAlbumEntry {
  const ManifestSmartAlbumEntry({
    required this.id,
    required this.name,
    required this.query,
    required this.createdAt,
    required this.updatedAt,
    this.deleted = false,
  });

  final String id;
  final String name;
  final SmartAlbumQuery query;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool deleted;

  Album toAlbum() => Album(
    id: id,
    name: name,
    kind: AlbumKind.smart,
    smartQuery: query,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'query': query.toJson(),
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    if (deleted) 'deleted': true,
  };

  factory ManifestSmartAlbumEntry.fromJson(Map<String, dynamic> json) {
    final now = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    return ManifestSmartAlbumEntry(
      id: json['id'] as String,
      name: json['name'] as String,
      query: SmartAlbumQuery.fromJson(
        (json['query'] as Map<String, dynamic>?) ?? const {},
      ),
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String).toUtc()
          : now,
      updatedAt: json['updatedAt'] != null
          ? DateTime.parse(json['updatedAt'] as String).toUtc()
          : now,
      deleted: json['deleted'] as bool? ?? false,
    );
  }
}

class LumesteadManifestDocument {
  const LumesteadManifestDocument({
    this.schemaVersion = 1,
    this.minSupportedReader = 1,
    required this.createdAt,
    required this.updatedAt,
    this.mediaRoots = const ['photos', 'videos'],
    this.thumbnailStorage = 'local_only',
    this.smartAlbums = const [],
  });

  final int schemaVersion;
  final int minSupportedReader;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<String> mediaRoots;
  final String thumbnailStorage;
  final List<ManifestSmartAlbumEntry> smartAlbums;

  String toJsonString() => const JsonEncoder.withIndent('  ').convert({
    'schemaVersion': schemaVersion,
    'minSupportedReader': minSupportedReader,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'mediaRoots': mediaRoots,
    'thumbnailStorage': thumbnailStorage,
    'smartAlbums': [for (final s in smartAlbums) s.toJson()],
  });

  factory LumesteadManifestDocument.fromJsonString(String source) {
    final map = jsonDecode(source) as Map<String, dynamic>;
    final now = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final rawSmart = map['smartAlbums'] as List<dynamic>? ?? const [];
    return LumesteadManifestDocument(
      schemaVersion: (map['schemaVersion'] as num?)?.toInt() ?? 1,
      minSupportedReader: (map['minSupportedReader'] as num?)?.toInt() ?? 1,
      createdAt: map['createdAt'] != null
          ? DateTime.parse(map['createdAt'] as String).toUtc()
          : now,
      updatedAt: map['updatedAt'] != null
          ? DateTime.parse(map['updatedAt'] as String).toUtc()
          : now,
      mediaRoots:
          (map['mediaRoots'] as List<dynamic>? ?? const ['photos', 'videos'])
              .map((e) => e.toString())
              .toList(growable: false),
      thumbnailStorage: map['thumbnailStorage'] as String? ?? 'local_only',
      smartAlbums: [
        for (final entry in rawSmart)
          if (entry is Map<String, dynamic>)
            ManifestSmartAlbumEntry.fromJson(entry),
      ],
    );
  }
}

/// Deterministic LWW-Element-Set merge engine for `.lumestead/` documents (ADR-004).
class LumesteadMetadataMerger {
  const LumesteadMetadataMerger._();

  static const int currentSupportedVersion = 1;

  static bool canWriteSchema(int minSupportedReader) {
    return minSupportedReader <= currentSupportedVersion;
  }

  static Map<String, MetadataItemEntry> mergeEntries(
    Map<String, MetadataItemEntry> remote,
    Map<String, MetadataItemEntry> local,
  ) {
    final merged = Map<String, MetadataItemEntry>.from(remote);
    for (final entry in local.entries) {
      final existing = merged[entry.key];
      if (existing == null) {
        merged[entry.key] = entry.value;
      } else {
        merged[entry.key] = _pickNewer(existing, entry.value);
      }
    }
    return merged;
  }

  static FavoritesDocument mergeFavorites(
    FavoritesDocument remote,
    FavoritesDocument local,
  ) {
    final updatedAt = remote.updatedAt.isAfter(local.updatedAt)
        ? remote.updatedAt
        : local.updatedAt;
    return FavoritesDocument(
      schemaVersion: currentSupportedVersion,
      updatedAt: updatedAt,
      entries: mergeEntries(remote.entries, local.entries),
    );
  }

  static AlbumDocument mergeAlbum(AlbumDocument remote, AlbumDocument local) {
    final timeCmp = local.updatedAt.compareTo(remote.updatedAt);
    final useLocalMeta =
        timeCmp > 0 || (timeCmp == 0 && local.name.compareTo(remote.name) > 0);
    return AlbumDocument(
      schemaVersion: currentSupportedVersion,
      id: remote.id,
      name: useLocalMeta ? local.name : remote.name,
      description: useLocalMeta ? local.description : remote.description,
      coverBlobSha: useLocalMeta ? local.coverBlobSha : remote.coverBlobSha,
      createdAt: remote.createdAt.isBefore(local.createdAt)
          ? remote.createdAt
          : local.createdAt,
      updatedAt: timeCmp >= 0 ? local.updatedAt : remote.updatedAt,
      deleted: remote.deleted || local.deleted,
      items: mergeEntries(remote.items, local.items),
    );
  }

  static LumesteadManifestDocument mergeManifest(
    LumesteadManifestDocument remote,
    LumesteadManifestDocument local,
  ) {
    final smartById = <String, ManifestSmartAlbumEntry>{
      for (final s in remote.smartAlbums) s.id: s,
    };
    for (final s in local.smartAlbums) {
      final existing = smartById[s.id];
      if (existing == null) {
        smartById[s.id] = s;
      } else {
        final cmp = s.updatedAt.compareTo(existing.updatedAt);
        final pickS =
            cmp > 0 || (cmp == 0 && s.name.compareTo(existing.name) > 0);
        final chosen = pickS ? s : existing;
        smartById[s.id] = ManifestSmartAlbumEntry(
          id: chosen.id,
          name: chosen.name,
          query: chosen.query,
          createdAt: existing.createdAt.isBefore(s.createdAt)
              ? existing.createdAt
              : s.createdAt,
          updatedAt: cmp >= 0 ? s.updatedAt : existing.updatedAt,
          deleted: existing.deleted || s.deleted,
        );
      }
    }
    final smartSorted = smartById.values.toList()
      ..sort((a, b) => a.id.compareTo(b.id));

    return LumesteadManifestDocument(
      schemaVersion: currentSupportedVersion,
      minSupportedReader: remote.minSupportedReader > local.minSupportedReader
          ? remote.minSupportedReader
          : local.minSupportedReader,
      createdAt: remote.createdAt.isBefore(local.createdAt)
          ? remote.createdAt
          : local.createdAt,
      updatedAt: remote.updatedAt.isAfter(local.updatedAt)
          ? remote.updatedAt
          : local.updatedAt,
      mediaRoots: {...remote.mediaRoots, ...local.mediaRoots}.toList()..sort(),
      thumbnailStorage:
          (remote.thumbnailStorage == 'repo_and_local' ||
              local.thumbnailStorage == 'repo_and_local')
          ? 'repo_and_local'
          : 'local_only',
      smartAlbums: smartSorted,
    );
  }

  static MetadataItemEntry _pickNewer(
    MetadataItemEntry a,
    MetadataItemEntry b,
  ) {
    final cmp = a.modifiedAt.compareTo(b.modifiedAt);
    if (cmp > 0) return a;
    if (cmp < 0) return b;
    final actorCmp = a.actor.compareTo(b.actor);
    if (actorCmp != 0) return actorCmp > 0 ? a : b;
    if (a.state != b.state) {
      return a.state == MembershipState.tombstone ? a : b;
    }
    return a.path.compareTo(b.path) >= 0 ? a : b;
  }
}
