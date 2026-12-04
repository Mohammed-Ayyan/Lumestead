import '../../core/config/app_config.dart';

enum MediaValidationIssue {
  emptyPath,
  pathTraversal,
  forbiddenGitPath,
  unsupportedFormat,
  exceeds100MiBLimit,
  exceeds50MiBWarning,
}

class MediaValidationResult {
  const MediaValidationResult._({
    required this.isAllowed,
    this.normalizedPath,
    this.issues = const [],
  });

  final bool isAllowed;
  final String? normalizedPath;
  final List<MediaValidationIssue> issues;

  bool get has50MiBWarning =>
      issues.contains(MediaValidationIssue.exceeds50MiBWarning);
}

/// Validates repository paths, file extensions, and Git size constraints
/// (Rule A6 & Threat Model T6/T7).
class MediaValidator {
  const MediaValidator._();

  static const Set<String> allowedImageExtensions = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
    'heic',
    'heif',
  };

  static const Set<String> allowedVideoExtensions = {
    'mp4',
    'mov',
    'webm',
    'mkv',
    'm4v',
  };

  static MediaValidationResult validateUpload({
    required String relativePath,
    required int sizeBytes,
  }) {
    final normalized = normalizeRepoPath(relativePath);
    if (normalized == null) {
      return const MediaValidationResult._(
        isAllowed: false,
        issues: [MediaValidationIssue.pathTraversal],
      );
    }
    if (normalized.isEmpty) {
      return const MediaValidationResult._(
        isAllowed: false,
        issues: [MediaValidationIssue.emptyPath],
      );
    }
    if (normalized == '.git' ||
        normalized.startsWith('.git/') ||
        normalized.contains('/.git/')) {
      return MediaValidationResult._(
        isAllowed: false,
        normalizedPath: normalized,
        issues: const [MediaValidationIssue.forbiddenGitPath],
      );
    }

    final ext = _extensionOf(normalized);
    final supported =
        allowedImageExtensions.contains(ext) ||
        allowedVideoExtensions.contains(ext);
    if (!supported) {
      return MediaValidationResult._(
        isAllowed: false,
        normalizedPath: normalized,
        issues: const [MediaValidationIssue.unsupportedFormat],
      );
    }

    if (sizeBytes > AppConfig.maxUploadFileBytes) {
      return MediaValidationResult._(
        isAllowed: false,
        normalizedPath: normalized,
        issues: const [MediaValidationIssue.exceeds100MiBLimit],
      );
    }

    final issues = <MediaValidationIssue>[
      if (sizeBytes > AppConfig.warnUploadFileBytes)
        MediaValidationIssue.exceeds50MiBWarning,
    ];
    return MediaValidationResult._(
      isAllowed: true,
      normalizedPath: normalized,
      issues: issues,
    );
  }

  /// Normalizes a repository-relative path and rejects traversal or control
  /// characters (`..`, null bytes, leading `/`, Windows `\`).
  static String? normalizeRepoPath(String rawPath) {
    if (rawPath.contains('\u0000') || rawPath.contains('\\')) {
      return null;
    }
    final trimmed = rawPath.trim();
    if (trimmed.startsWith('/')) return null;
    final parts = trimmed.split('/').where((p) => p.isNotEmpty).toList();
    for (final part in parts) {
      if (part == '.' || part == '..') return null;
    }
    return parts.join('/');
  }

  static bool isSupportedMediaPath(String path) {
    final ext = _extensionOf(path);
    return allowedImageExtensions.contains(ext) ||
        allowedVideoExtensions.contains(ext);
  }

  static String _extensionOf(String path) {
    final dot = path.lastIndexOf('.');
    if (dot == -1 || dot == path.length - 1) return '';
    return path.substring(dot + 1).toLowerCase();
  }
}
