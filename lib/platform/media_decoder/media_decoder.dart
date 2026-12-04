import 'dart:typed_data';

enum DecodedImageFormat { jpeg, png, webp, gif, heic, unknown }

class ImageProbeResult {
  const ImageProbeResult({
    required this.format,
    required this.width,
    required this.height,
    required this.isSupported,
    this.fallbackReason,
  });

  final DecodedImageFormat format;
  final int width;
  final int height;
  final bool isSupported;
  final String? fallbackReason;
}

/// Platform-boundary interface for image decoding, derivative thumbnail
/// generation, and HEIC/HEIF conversion (`PLATFORM_MATRIX.md`).
///
/// Heavy image work runs off the UI isolate on native targets.
abstract interface class MediaDecoderAdapter {
  Future<ImageProbeResult> probeHeader(Uint8List bytes, String fileName);

  Future<Uint8List> decodeAndResizeToWebp({
    required Uint8List sourceBytes,
    required String fileName,
    required int maxEdgePx,
    int quality = 80,
  });

  Future<Uint8List> stripExifLocation(Uint8List jpegBytes);
}
