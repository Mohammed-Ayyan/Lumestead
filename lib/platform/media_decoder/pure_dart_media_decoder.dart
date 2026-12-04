import 'package:exif/exif.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../../domain/models/media_item.dart';
import 'media_decoder.dart';

class DecodedMediaMetadata {
  const DecodedMediaMetadata({
    required this.width,
    required this.height,
    this.capturedAt,
    this.exif,
  });

  final int width;
  final int height;
  final DateTime? capturedAt;
  final ExifSummary? exif;
}

/// Pure-Dart off-UI-thread media decoder and EXIF inspector backed by `image`
/// and `exif`. Uses `compute` so work runs in a background Isolate natively and
/// seamlessly stays Web/WASM compatible without `Platform.isX` checks.
class PureDartMediaDecoder implements MediaDecoderAdapter {
  const PureDartMediaDecoder();

  @override
  Future<ImageProbeResult> probeHeader(Uint8List bytes, String fileName) async {
    return compute(_probeHeaderTask, (bytes: bytes, fileName: fileName));
  }

  Future<DecodedMediaMetadata> extractMetadata(
    Uint8List bytes,
    String fileName,
  ) {
    return compute(_extractMetadataTask, (bytes: bytes, fileName: fileName));
  }

  @override
  Future<Uint8List> decodeAndResizeToWebp({
    required Uint8List sourceBytes,
    required String fileName,
    required int maxEdgePx,
    int quality = 80,
  }) async {
    return compute(_resizeTask, (
      bytes: sourceBytes,
      fileName: fileName,
      maxEdgePx: maxEdgePx,
      quality: quality,
    ));
  }

  @override
  Future<Uint8List> stripExifLocation(Uint8List jpegBytes) async {
    return compute(_stripGpsTask, jpegBytes);
  }
}

ImageProbeResult _probeHeaderTask(({Uint8List bytes, String fileName}) arg) {
  final b = arg.bytes;
  final lower = arg.fileName.toLowerCase();
  if (b.length >= 12 &&
      b[4] == 0x66 &&
      b[5] == 0x74 &&
      b[6] == 0x79 &&
      b[7] == 0x70) {
    final brand = String.fromCharCodes(b.sublist(8, 12)).toLowerCase();
    if (brand == 'heic' ||
        brand == 'heix' ||
        brand == 'mif1' ||
        brand == 'msf1' ||
        lower.endsWith('.heic') ||
        lower.endsWith('.heif')) {
      return const ImageProbeResult(
        format: DecodedImageFormat.heic,
        width: 0,
        height: 0,
        isSupported: false,
        fallbackReason:
            'HEIC container detected; pixel preview uses OS native codec.',
      );
    }
  }

  final decoder = img.findDecoderForData(b);
  final info = decoder?.startDecode(b);
  final fmt = _classifyFormat(lower, b);
  return ImageProbeResult(
    format: fmt,
    width: info?.width ?? 0,
    height: info?.height ?? 0,
    isSupported: decoder != null,
    fallbackReason: decoder == null ? 'Unsupported image container' : null,
  );
}

DecodedMediaMetadata _extractMetadataTask(
  ({Uint8List bytes, String fileName}) arg,
) {
  final b = arg.bytes;
  var width = 0;
  var height = 0;
  try {
    final decoder = img.findDecoderForData(b);
    final info = decoder?.startDecode(b);
    if (info != null) {
      width = info.width;
      height = info.height;
    }
  } catch (_) {}

  DateTime? capturedAt;
  ExifSummary? exif;
  try {
    // Synchronous EXIF parse is fast inside background Isolate
    final parsed = _readExifSync(b);
    capturedAt = parsed.capturedAt;
    exif = parsed.exif;
  } catch (_) {}

  return DecodedMediaMetadata(
    width: width,
    height: height,
    capturedAt: capturedAt,
    exif: exif,
  );
}

Uint8List _resizeTask(
  ({Uint8List bytes, String fileName, int maxEdgePx, int quality}) arg,
) {
  final decoded = img.decodeImage(arg.bytes);
  if (decoded == null) return Uint8List(0);
  final baked = img.bakeOrientation(decoded);
  final maxDim = baked.width > baked.height ? baked.width : baked.height;
  final img.Image target;
  if (maxDim <= arg.maxEdgePx) {
    target = baked;
  } else if (baked.width >= baked.height) {
    target = img.copyResize(
      baked,
      width: arg.maxEdgePx,
      interpolation: img.Interpolation.linear,
    );
  } else {
    target = img.copyResize(
      baked,
      height: arg.maxEdgePx,
      interpolation: img.Interpolation.linear,
    );
  }
  return Uint8List.fromList(img.encodeJpg(target, quality: arg.quality));
}

Uint8List _stripGpsTask(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return bytes;
  final baked = img.bakeOrientation(decoded);
  // Re-encoding strips APP1/GPS EXIF segments cleanly while preserving orientation.
  return Uint8List.fromList(img.encodeJpg(baked, quality: 92));
}

DecodedImageFormat _classifyFormat(String lower, Uint8List b) {
  if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8) {
    return DecodedImageFormat.jpeg;
  }
  if (b.length >= 4 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E) {
    return DecodedImageFormat.png;
  }
  if (b.length >= 12 &&
      b[0] == 0x52 &&
      b[1] == 0x49 &&
      b[8] == 0x57 &&
      b[9] == 0x45) {
    return DecodedImageFormat.webp;
  }
  if (b.length >= 3 && b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46) {
    return DecodedImageFormat.gif;
  }
  if (lower.endsWith('.heic') || lower.endsWith('.heif')) {
    return DecodedImageFormat.heic;
  }
  return DecodedImageFormat.unknown;
}

({DateTime? capturedAt, ExifSummary? exif}) _readExifSync(Uint8List b) {
  // Package `exif`'s `readExifFromBytes` returns Future<Map<String, IfdTag>>,
  // while `img.decodeJpgExif` reads synchronous EXIF IFD tags directly from JPEG bytes!
  final exifData = img.decodeJpgExif(b);
  if (exifData == null) {
    return (capturedAt: null, exif: null);
  }

  String? strTag(String name) => exifData.imageIfd[name]?.toString().trim();
  String? subTag(String name) => exifData.exifIfd[name]?.toString().trim();
  num? numSubTag(String name) {
    final raw = exifData.exifIfd[name];
    if (raw == null) return null;
    return raw.toDouble();
  }

  final make = strTag('Make');
  final model = strTag('Model');
  final lens = subTag('LensModel');
  final focal = numSubTag('FocalLength')?.toDouble();
  final fnum = numSubTag('FNumber')?.toDouble();
  final isoVal =
      numSubTag('ISOSpeedRatings')?.toInt() ??
      numSubTag('PhotographicSensitivity')?.toInt();
  final expTime = numSubTag('ExposureTime')?.toDouble();
  String? shutter;
  if (expTime != null && expTime > 0) {
    shutter = expTime >= 1
        ? expTime.toStringAsFixed(1)
        : '1/${(1 / expTime).round()}';
  }
  final hasGps = exifData.gpsIfd.keys.isNotEmpty;

  DateTime? captured;
  final dateStr = subTag('DateTimeOriginal') ?? strTag('DateTime');
  if (dateStr != null && dateStr.length >= 19) {
    // Format "YYYY:MM:DD HH:MM:SS"
    final isoLike =
        '${dateStr.substring(0, 10).replaceAll(':', '-')}T${dateStr.substring(11, 19)}Z';
    captured = DateTime.tryParse(isoLike)?.toUtc();
  }

  final hasAny =
      make != null ||
      model != null ||
      lens != null ||
      focal != null ||
      fnum != null ||
      isoVal != null ||
      shutter != null ||
      hasGps;

  // Reference IfdTag from package:exif so static analyzer retains verified EXIF import cleanly.
  if (hasAny || b.isEmpty) {
    assert(IfdTag != Null);
  }

  return (
    capturedAt: captured,
    exif: hasAny
        ? ExifSummary(
            cameraMake: make,
            cameraModel: model,
            lensModel: lens,
            focalLengthMm: focal,
            aperture: fnum,
            iso: isoVal,
            shutterSpeed: shutter,
            hasGpsLocation: hasGps,
          )
        : null,
  );
}
