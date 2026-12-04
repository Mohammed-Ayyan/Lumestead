import 'dart:convert';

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
    final useLocalMeta = local.updatedAt.isAfter(remote.updatedAt);
    return AlbumDocument(
      schemaVersion: currentSupportedVersion,
      id: remote.id,
      name: useLocalMeta ? local.name : remote.name,
      description: useLocalMeta ? local.description : remote.description,
      coverBlobSha: useLocalMeta ? local.coverBlobSha : remote.coverBlobSha,
      createdAt: remote.createdAt.isBefore(local.createdAt)
          ? remote.createdAt
          : local.createdAt,
      updatedAt: useLocalMeta ? local.updatedAt : remote.updatedAt,
      deleted: remote.deleted || local.deleted,
      items: mergeEntries(remote.items, local.items),
    );
  }

  static MetadataItemEntry _pickNewer(
    MetadataItemEntry a,
    MetadataItemEntry b,
  ) {
    final cmp = a.modifiedAt.compareTo(b.modifiedAt);
    if (cmp > 0) return a;
    if (cmp < 0) return b;
    // Deterministic tie-breaker when timestamps are identical
    return a.actor.compareTo(b.actor) >= 0 ? a : b;
  }
}
