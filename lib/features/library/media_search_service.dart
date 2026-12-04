import '../../domain/models/album.dart';
import '../../domain/models/media_item.dart';

/// Parsed structured + full-text query supporting both SQLite FTS5 execution
/// and deterministic in-memory evaluation.
class ParsedMediaQuery {
  const ParsedMediaQuery({
    this.freeTerms = const [],
    this.cameraFilter,
    this.lensFilter,
    this.albumFilter,
    this.mediaType,
    this.year,
    this.favoritesOnly,
    this.afterDate,
    this.beforeDate,
  });

  final List<String> freeTerms;
  final String? cameraFilter;
  final String? lensFilter;
  final String? albumFilter;
  final MediaType? mediaType;
  final int? year;
  final bool? favoritesOnly;
  final DateTime? afterDate;
  final DateTime? beforeDate;

  bool get isEmpty =>
      freeTerms.isEmpty &&
      cameraFilter == null &&
      lensFilter == null &&
      albumFilter == null &&
      mediaType == null &&
      year == null &&
      favoritesOnly == null &&
      afterDate == null &&
      beforeDate == null;

  static ParsedMediaQuery parse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return const ParsedMediaQuery();

    final tokens = <String>[];
    final tokenPattern = RegExp(r'''([a-zA-Z]+:"[^"]+"|"[^"]+"|\S+)''');
    for (final m in tokenPattern.allMatches(trimmed)) {
      tokens.add(m.group(0)!);
    }

    final freeTerms = <String>[];
    String? cameraFilter;
    String? lensFilter;
    String? albumFilter;
    MediaType? mediaType;
    int? year;
    bool? favoritesOnly;
    DateTime? afterDate;
    DateTime? beforeDate;

    String unquote(String s) {
      if (s.length >= 2 && s.startsWith('"') && s.endsWith('"')) {
        return s.substring(1, s.length - 1);
      }
      return s;
    }

    for (final tok in tokens) {
      final colon = tok.indexOf(':');
      if (colon > 0 && colon < tok.length - 1) {
        final key = tok.substring(0, colon).toLowerCase();
        final val = unquote(tok.substring(colon + 1)).trim();
        switch (key) {
          case 'camera':
          case 'cam':
            cameraFilter = val.toLowerCase();
            continue;
          case 'lens':
            lensFilter = val.toLowerCase();
            continue;
          case 'album':
            albumFilter = val.toLowerCase();
            continue;
          case 'type':
            if (val.toLowerCase().startsWith('vid')) {
              mediaType = MediaType.video;
            } else if (val.toLowerCase().startsWith('pho') ||
                val.toLowerCase().startsWith('img')) {
              mediaType = MediaType.image;
            }
            continue;
          case 'year':
            year = int.tryParse(val);
            continue;
          case 'fav':
          case 'favorite':
          case 'favourite':
            favoritesOnly =
                val.toLowerCase() == 'true' ||
                val.toLowerCase() == 'yes' ||
                val == '1';
            continue;
          case 'after':
            afterDate = DateTime.tryParse(val)?.toUtc();
            continue;
          case 'before':
            final parsed = DateTime.tryParse(val)?.toUtc();
            if (parsed != null) {
              beforeDate = DateTime.utc(
                parsed.year,
                parsed.month,
                parsed.day,
                23,
                59,
                59,
              );
            }
            continue;
        }
      }
      final clean = unquote(tok).trim().toLowerCase();
      if (clean.isNotEmpty) freeTerms.add(clean);
    }

    return ParsedMediaQuery(
      freeTerms: freeTerms,
      cameraFilter: cameraFilter,
      lensFilter: lensFilter,
      albumFilter: albumFilter,
      mediaType: mediaType,
      year: year,
      favoritesOnly: favoritesOnly,
      afterDate: afterDate,
      beforeDate: beforeDate,
    );
  }

  /// Evaluates structured & free-text fields against a [MediaItem] and [albumNames].
  bool matches(MediaItem item, Iterable<String> albumNames) {
    if (mediaType != null && item.mediaType != mediaType) return false;
    if (favoritesOnly == true && !item.isFavorite) return false;
    if (year != null && item.capturedAt.year != year) return false;
    if (afterDate != null && item.capturedAt.isBefore(afterDate!)) return false;
    if (beforeDate != null && item.capturedAt.isAfter(beforeDate!)) {
      return false;
    }

    if (cameraFilter != null) {
      final cam = (item.exif?.cameraDisplay ?? '').toLowerCase();
      if (!cam.contains(cameraFilter!)) return false;
    }
    if (lensFilter != null) {
      final lens = (item.exif?.lensModel ?? '').toLowerCase();
      if (!lens.contains(lensFilter!)) return false;
    }
    if (albumFilter != null) {
      final matchedAlbum = albumNames.any(
        (n) => n.toLowerCase().contains(albumFilter!),
      );
      if (!matchedAlbum) return false;
    }

    if (freeTerms.isNotEmpty) {
      final haystack = [
        item.title,
        item.fileName,
        item.path,
        item.exif?.cameraDisplay ?? '',
        item.exif?.lensModel ?? '',
        item.codec ?? '',
        '${item.width}x${item.height}',
        '${item.capturedAt.year}',
        item.capturedAt.toIso8601String().split('T').first,
        ...albumNames,
      ].join(' ').toLowerCase();
      for (final term in freeTerms) {
        if (!haystack.contains(term)) return false;
      }
    }

    return true;
  }

  static List<String> albumNamesForItem(MediaItem item, List<Album> albums) {
    final out = <String>[];
    for (final album in albums) {
      if (album.kind == AlbumKind.curated &&
          album.memberBlobShas.contains(item.blobSha)) {
        out.add(album.name);
      } else if (album.kind == AlbumKind.folder &&
          album.folderPrefix != null &&
          item.path.startsWith(album.folderPrefix!)) {
        out.add(album.name);
      }
    }
    return out;
  }
}
