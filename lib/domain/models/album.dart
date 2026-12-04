import 'package:flutter/foundation.dart';

import 'media_item.dart';

enum AlbumKind { curated, folder, smart }

@immutable
class SmartAlbumQuery {
  const SmartAlbumQuery({
    this.mediaType,
    this.favoritesOnly = false,
    this.minAspectRatio,
    this.cameraMake,
    this.year,
  });

  final MediaType? mediaType;
  final bool favoritesOnly;
  final double? minAspectRatio;
  final String? cameraMake;
  final int? year;

  bool matches(MediaItem item) {
    if (mediaType != null && item.mediaType != mediaType) return false;
    if (favoritesOnly && !item.isFavorite) return false;
    if (minAspectRatio != null && item.aspectRatio < minAspectRatio!) {
      return false;
    }
    if (cameraMake != null &&
        item.exif?.cameraMake?.toLowerCase() != cameraMake!.toLowerCase()) {
      return false;
    }
    if (year != null && item.capturedAt.year != year) return false;
    return true;
  }
}

@immutable
class Album {
  const Album({
    required this.id,
    required this.name,
    required this.kind,
    this.description = '',
    this.coverMediaId,
    this.folderPrefix,
    this.smartQuery,
    this.memberBlobShas = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final AlbumKind kind;
  final String description;
  final String? coverMediaId;
  final String? folderPrefix;
  final SmartAlbumQuery? smartQuery;
  final List<String> memberBlobShas;
  final DateTime createdAt;
  final DateTime updatedAt;

  Album copyWith({
    String? name,
    String? description,
    String? coverMediaId,
    List<String>? memberBlobShas,
    DateTime? updatedAt,
  }) {
    return Album(
      id: id,
      name: name ?? this.name,
      kind: kind,
      description: description ?? this.description,
      coverMediaId: coverMediaId ?? this.coverMediaId,
      folderPrefix: folderPrefix,
      smartQuery: smartQuery,
      memberBlobShas: memberBlobShas ?? this.memberBlobShas,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
