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
    this.bundledAssetPath,
    this.bundledPosterAssetPath,
    this.license,
    this.author,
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
  final String? bundledAssetPath;
  final String? bundledPosterAssetPath;
  final String? license;
  final String? author;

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
    bool? isFavorite,
    List<String>? albumIds,
    ExifSummary? exif,
  }) {
    return MediaItem(
      id: id,
      blobSha: blobSha,
      path: path ?? this.path,
      fileName: fileName ?? this.fileName,
      title: title ?? this.title,
      mediaType: mediaType,
      width: width,
      height: height,
      sizeBytes: sizeBytes,
      capturedAt: capturedAt,
      durationMs: durationMs,
      codec: codec,
      exif: exif ?? this.exif,
      isFavorite: isFavorite ?? this.isFavorite,
      albumIds: albumIds ?? this.albumIds,
      bundledAssetPath: bundledAssetPath,
      bundledPosterAssetPath: bundledPosterAssetPath,
      license: license,
      author: author,
    );
  }
}
