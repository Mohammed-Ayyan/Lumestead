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

  Map<String, dynamic> toJson() => {
    if (mediaType != null)
      'mediaTypes': [mediaType == MediaType.video ? 'video' : 'image'],
    if (favoritesOnly) 'favoritesOnly': true,
    if (minAspectRatio != null) 'minAspectRatio': minAspectRatio,
    if (cameraMake != null && cameraMake!.isNotEmpty) 'cameraMake': cameraMake,
    if (year != null) 'year': year,
  };

  factory SmartAlbumQuery.fromJson(Map<String, dynamic> json) {
    final types = (json['mediaTypes'] as List<dynamic>? ?? const [])
        .map((e) => e.toString().toLowerCase())
        .toList();
    MediaType? mediaType;
    if (types.length == 1) {
      if (types.first == 'image') mediaType = MediaType.image;
      if (types.first == 'video') mediaType = MediaType.video;
    }
    return SmartAlbumQuery(
      mediaType: mediaType,
      favoritesOnly: json['favoritesOnly'] as bool? ?? false,
      minAspectRatio: (json['minAspectRatio'] as num?)?.toDouble(),
      cameraMake: json['cameraMake'] as String?,
      year: (json['year'] as num?)?.toInt(),
    );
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
