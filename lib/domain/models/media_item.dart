import 'package:flutter/foundation.dart';

enum MediaType { image, video }

@immutable
class ExifSummary {
  const ExifSummary({
    this.cameraMake,
    this.cameraModel,
    this.lensModel,
    this.focalLengthMm,
    this.aperture,
    this.iso,
    this.shutterSpeed,
    this.hasGpsLocation = false,
  });

  final String? cameraMake;
  final String? cameraModel;
  final String? lensModel;
  final double? focalLengthMm;
  final double? aperture;
  final int? iso;
  final String? shutterSpeed;
  final bool hasGpsLocation;

  String get cameraDisplay {
    final parts = [
      if (cameraMake != null && cameraMake!.isNotEmpty) cameraMake!,
      if (cameraModel != null && cameraModel!.isNotEmpty) cameraModel!,
    ];
    return parts.isEmpty ? 'Unknown camera' : parts.join(' ');
  }

  String get exposureDisplay {
    final parts = <String>[];
    if (focalLengthMm != null) {
      parts.add('${focalLengthMm!.round()} mm');
    }
    if (aperture != null) {
      parts.add('f/${aperture!.toStringAsFixed(1)}');
    }
    if (shutterSpeed != null && shutterSpeed!.isNotEmpty) {
      parts.add('${shutterSpeed!}s');
    }
    if (iso != null) {
      parts.add('ISO $iso');
    }
    return parts.join(' · ');
  }

  Map<String, dynamic> toJson() => {
    if (cameraMake != null) 'cameraMake': cameraMake,
    if (cameraModel != null) 'cameraModel': cameraModel,
    if (lensModel != null) 'lensModel': lensModel,
    if (focalLengthMm != null) 'focalLengthMm': focalLengthMm,
    if (aperture != null) 'aperture': aperture,
    if (iso != null) 'iso': iso,
    if (shutterSpeed != null) 'shutterSpeed': shutterSpeed,
    'hasGpsLocation': hasGpsLocation,
  };

  factory ExifSummary.fromJson(Map<String, dynamic> json) {
    return ExifSummary(
      cameraMake: json['cameraMake'] as String?,
      cameraModel: json['cameraModel'] as String?,
      lensModel: json['lensModel'] as String?,
      focalLengthMm: (json['focalLengthMm'] as num?)?.toDouble(),
      aperture: (json['aperture'] as num?)?.toDouble(),
      iso: (json['iso'] as num?)?.toInt(),
      shutterSpeed: json['shutterSpeed'] as String?,
      hasGpsLocation: json['hasGpsLocation'] as bool? ?? false,
    );
  }
}

@immutable
class MediaItem {
  const MediaItem({
    required this.id,
    required this.blobSha,
    required this.path,
    required this.fileName,
    required this.title,
    required this.mediaType,
    required this.width,
    required this.height,
    required this.sizeBytes,
    required this.capturedAt,
    this.durationMs,
    this.codec,
    this.exif,
    this.isFavorite = false,
    this.albumIds = const [],
    this.posterBlobSha,
    this.license,
    this.author,
    this.providerId = 'github',
    this.accountId,
    this.accountLabel,
    this.thumbnailUrl,
    this.webViewUrl,
  });

  final String id;
  final String blobSha;
  final String path;
  final String fileName;
  final String title;
  final MediaType mediaType;
  final int width;
  final int height;
  final int sizeBytes;
  final DateTime capturedAt;
  final int? durationMs;
  final String? codec;
  final ExifSummary? exif;
  final bool isFavorite;
  final List<String> albumIds;
  final String? posterBlobSha;
  final String? license;
  final String? author;
  final String providerId;
  final String? accountId;
  final String? accountLabel;
  final String? thumbnailUrl;
  final String? webViewUrl;

  bool get isGoogleDrive => providerId == 'google_drive';

  bool get isVideo => mediaType == MediaType.video;
  double get aspectRatio => height <= 0 ? 1.0 : width / height;
  bool get isPanorama => aspectRatio >= 2.0;

  String get durationFormatted {
    final ms = durationMs ?? 0;
    final totalSeconds = (ms / 1000).round();
    final mins = totalSeconds ~/ 60;
    final secs = totalSeconds % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  String get sizeFormatted {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  MediaItem copyWith({
    String? path,
    String? fileName,
    String? title,
    int? width,
    int? height,
    DateTime? capturedAt,
    bool? isFavorite,
    List<String>? albumIds,
    ExifSummary? exif,
    String? posterBlobSha,
  }) {
    return MediaItem(
      id: id,
      blobSha: blobSha,
      path: path ?? this.path,
      fileName: fileName ?? this.fileName,
      title: title ?? this.title,
      mediaType: mediaType,
      width: width ?? this.width,
      height: height ?? this.height,
      sizeBytes: sizeBytes,
      capturedAt: capturedAt ?? this.capturedAt,
      durationMs: durationMs,
      codec: codec,
      exif: exif ?? this.exif,
      isFavorite: isFavorite ?? this.isFavorite,
      albumIds: albumIds ?? this.albumIds,
      posterBlobSha: posterBlobSha ?? this.posterBlobSha,
      license: license,
      author: author,
      providerId: providerId,
      accountId: accountId,
      accountLabel: accountLabel,
      thumbnailUrl: thumbnailUrl,
      webViewUrl: webViewUrl,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'blobSha': blobSha,
    'path': path,
    'fileName': fileName,
    'title': title,
    'mediaType': mediaType.name,
    'width': width,
    'height': height,
    'sizeBytes': sizeBytes,
    'capturedAt': capturedAt.toUtc().toIso8601String(),
    if (durationMs != null) 'durationMs': durationMs,
    if (codec != null) 'codec': codec,
    if (exif != null) 'exif': exif!.toJson(),
    'isFavorite': isFavorite,
    'albumIds': albumIds,
    if (posterBlobSha != null) 'posterBlobSha': posterBlobSha,
    if (license != null) 'license': license,
    if (author != null) 'author': author,
    if (providerId != 'github') 'providerId': providerId,
    if (accountId != null) 'accountId': accountId,
    if (accountLabel != null) 'accountLabel': accountLabel,
    if (thumbnailUrl != null) 'thumbnailUrl': thumbnailUrl,
    if (webViewUrl != null) 'webViewUrl': webViewUrl,
  };

  factory MediaItem.fromJson(Map<String, dynamic> json) {
    return MediaItem(
      id: json['id'] as String,
      blobSha: json['blobSha'] as String,
      path: json['path'] as String,
      fileName: json['fileName'] as String,
      title: json['title'] as String,
      mediaType: (json['mediaType'] as String?) == 'video'
          ? MediaType.video
          : MediaType.image,
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      capturedAt: DateTime.parse(json['capturedAt'] as String).toUtc(),
      durationMs: (json['durationMs'] as num?)?.toInt(),
      codec: json['codec'] as String?,
      exif: json['exif'] is Map<String, dynamic>
          ? ExifSummary.fromJson(json['exif'] as Map<String, dynamic>)
          : null,
      isFavorite: json['isFavorite'] as bool? ?? false,
      albumIds: ((json['albumIds'] as List<dynamic>?) ?? const [])
          .cast<String>(),
      posterBlobSha: json['posterBlobSha'] as String?,
      license: json['license'] as String?,
      author: json['author'] as String?,
      providerId: json['providerId'] as String? ?? 'github',
      accountId: json['accountId'] as String?,
      accountLabel: json['accountLabel'] as String?,
      thumbnailUrl: json['thumbnailUrl'] as String?,
      webViewUrl: json['webViewUrl'] as String?,
    );
  }
}
