import 'dart:typed_data';

import '../config/app_config.dart';

enum MediaValidationIssue {
  emptyPath,
  pathTraversal,
  forbiddenGitPath,
  unsupportedFormat,
  exceeds50MiBWarning,
  exceeds100MiBLimit,
}

class MediaValidationResult {
  const MediaValidationResult({
    required this.normalizedPath,
    required this.issues,
  });

  final String? normalizedPath;
  final List<MediaValidationIssue> issues;

  bool get isAllowed =>
      normalizedPath != null &&
      !issues.contains(MediaValidationIssue.pathTraversal) &&
      !issues.contains(MediaValidationIssue.forbiddenGitPath) &&
      !issues.contains(MediaValidationIssue.unsupportedFormat) &&
      !issues.contains(MediaValidationIssue.exceeds100MiBLimit) &&
      !issues.contains(MediaValidationIssue.emptyPath);

  bool get has50MiBWarning =>
      issues.contains(MediaValidationIssue.exceeds50MiBWarning);

  bool get hasWarnings => has50MiBWarning;
}

class FolderValidationResult {
  const FolderValidationResult({this.normalizedPath, this.errorMessage});

  final String? normalizedPath;
  final String? errorMessage;

  bool get isValid => normalizedPath != null && errorMessage == null;
}

/// Validates and normalizes repository media paths and Git size guardrails.
class MediaValidator {
  const MediaValidator._();

  static const int maxRepoPathLength = 240;
  static const int maxFolderPathLength = 220;
  static final RegExp _invalidSegmentChars = RegExp(r'[<>:"|?*]');

  static const Set<String> allowedImageExtensions = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
    'bmp',
    'tif',
    'tiff',
    'heic',
    'heif',
    'avif',
  };

  static const Set<String> allowedVideoExtensions = {
    'mp4',
    'mov',
    'm4v',
    'webm',
    'mkv',
    'avi',
  };

  static const Set<String> _windowsReservedNames = {
    'CON',
    'PRN',
    'AUX',
    'NUL',
    'COM1',
    'COM2',
    'COM3',
    'COM4',
    'COM5',
    'COM6',
    'COM7',
    'COM8',
    'COM9',
    'LPT1',
    'LPT2',
    'LPT3',
    'LPT4',
    'LPT5',
    'LPT6',
    'LPT7',
    'LPT8',
    'LPT9',
  };

  static MediaValidationResult validateUpload({
    required String relativePath,
    required int sizeBytes,
    Uint8List? magicBytes,
  }) {
    final issues = <MediaValidationIssue>[];
    final normalized = normalizeRepoPath(relativePath);

    if (normalized == null || normalized.isEmpty) {
      if (relativePath.trim().isEmpty) {
        issues.add(MediaValidationIssue.emptyPath);
      } else {
        issues.add(MediaValidationIssue.pathTraversal);
      }
      return MediaValidationResult(normalizedPath: null, issues: issues);
    }

    if (normalized == '.git' ||
        normalized.startsWith('.git/') ||
        normalized.split('/').any((s) => s == '.git')) {
      issues.add(MediaValidationIssue.forbiddenGitPath);
    }

    if (!isSupportedMediaPath(normalized) ||
        (magicBytes != null && _looksLikeExecutable(magicBytes))) {
      issues.add(MediaValidationIssue.unsupportedFormat);
    }

    if (sizeBytes <= 0 || sizeBytes > AppConfig.maxUploadFileBytes) {
      issues.add(MediaValidationIssue.exceeds100MiBLimit);
    } else if (sizeBytes > AppConfig.warnUploadFileBytes) {
      issues.add(MediaValidationIssue.exceeds50MiBWarning);
    }

    return MediaValidationResult(
      normalizedPath:
          issues.any((i) => i != MediaValidationIssue.exceeds50MiBWarning)
          ? null
          : normalized,
      issues: issues,
    );
  }

  /// Validates a media upload targeting Google Drive (no 100 MiB Git limit;
  /// enforces safe filename, allowed media extensions, and executable guard).
  static MediaValidationResult validateGoogleDriveUpload({
    required String relativePath,
    required int sizeBytes,
    Uint8List? magicBytes,
  }) {
    final issues = <MediaValidationIssue>[];
    final normalized = normalizeRepoPath(relativePath);
    if (normalized == null || normalized.isEmpty) {
      issues.add(
        relativePath.trim().isEmpty
            ? MediaValidationIssue.emptyPath
            : MediaValidationIssue.pathTraversal,
      );
      return MediaValidationResult(normalizedPath: null, issues: issues);
    }
    if (!isSupportedMediaPath(normalized) ||
        (magicBytes != null && _looksLikeExecutable(magicBytes))) {
      issues.add(MediaValidationIssue.unsupportedFormat);
    }
    return MediaValidationResult(
      normalizedPath: issues.isEmpty ? normalized : null,
      issues: issues,
    );
  }

  static bool isOverGitHubHardLimit(int sizeBytes) =>
      sizeBytes > AppConfig.maxUploadFileBytes;

  static bool isOverGitHubSafetyThreshold(int sizeBytes) =>
      sizeBytes > AppConfig.githubSafeLimitBytes;

  /// Validates a user-chosen repository folder path with explicit reasons for
  /// Windows reserved names, trailing dots/spaces, invalid slashes, length,
  /// NFC normalization, and case-insensitive collisions.
  static FolderValidationResult validateFolderPath(
    String rawPath, {
    Iterable<String> existingFolders = const [],
  }) {
    if (rawPath.contains('\u0000') || _containsUnsafeUnicode(rawPath)) {
      return const FolderValidationResult(
        errorMessage: 'Folder name contains unsupported control or directional characters.',
      );
    }
    if (rawPath.contains('\\')) {
      return const FolderValidationResult(
        errorMessage: 'Use "/" instead of "\\" for nested folder paths.',
      );
    }
    if (rawPath.trim().isEmpty) {
      return const FolderValidationResult(errorMessage: 'Enter a folder name.');
    }
    if (rawPath.startsWith('/') ||
        rawPath.endsWith('/') ||
        rawPath.contains('//')) {
      return const FolderValidationResult(
        errorMessage: 'Use "/" only between nested folders (no leading, trailing, or repeated slashes).',
      );
    }

    final segments = rawPath.split('/');
    final normalizedSegments = <String>[];
    for (final rawSeg in segments) {
      if (rawSeg.trim().isEmpty) {
        return const FolderValidationResult(
          errorMessage: 'Folder path segments cannot be empty.',
        );
      }
      if (rawSeg != rawSeg.trimLeft() || RegExp(r'[. ]+$').hasMatch(rawSeg)) {
        return const FolderValidationResult(
          errorMessage: 'Folder names cannot start with a space or end with a dot or space.',
        );
      }
      if (rawSeg == '.' || rawSeg == '..') {
        return const FolderValidationResult(
          errorMessage: 'Folder name cannot be "." or "..".',
        );
      }
      if (_invalidSegmentChars.hasMatch(rawSeg)) {
        return const FolderValidationResult(
          errorMessage:
              'Folder name contains invalid characters (< > : " | ? *).',
        );
      }
      final nfc = _normalizeLatinNfc(rawSeg);
      if (nfc == '.git' || nfc == '.lumestead') {
        return const FolderValidationResult(
          errorMessage:
              '".git" and ".lumestead" are reserved repository folders.',
        );
      }
      final dot = nfc.indexOf('.');
      final stem = dot == -1 ? nfc : nfc.substring(0, dot);
      if (_windowsReservedNames.contains(stem.toUpperCase())) {
        return FolderValidationResult(
          errorMessage:
              'Folder name "$nfc" is reserved on Windows. Choose another name.',
        );
      }
      normalizedSegments.add(nfc);
    }

    final joined = normalizedSegments.join('/');
    if (joined.length > maxFolderPathLength) {
      return const FolderValidationResult(
        errorMessage:
            'Folder path is too long (maximum $maxFolderPathLength characters).',
      );
    }

    final lower = joined.toLowerCase();
    for (final existing in existingFolders) {
      final cleanExisting = existing.replaceFirst(RegExp(r'^/+|/+$'), '');
      if (cleanExisting.toLowerCase() == lower) {
        return FolderValidationResult(
          errorMessage: 'Folder "$joined" already exists.',
        );
      }
    }

    return FolderValidationResult(normalizedPath: joined);
  }

  /// Validates an existing repository media destination path during move/rename
  /// (without size limits since the blob already exists in Git).
  static FolderValidationResult validateMoveTargetPath(String rawPath) {
    final clean = rawPath.trim();
    if (clean.isEmpty) {
      return const FolderValidationResult(
        errorMessage: 'Destination path cannot be empty.',
      );
    }
    final normalized = normalizeRepoPath(clean);
    if (normalized == null || !isSupportedMediaPath(normalized)) {
      return FolderValidationResult(
        errorMessage: 'Invalid destination path "$rawPath".',
      );
    }
    return FolderValidationResult(normalizedPath: normalized);
  }

  /// Normalizes a repository-relative path and rejects traversal or control
  /// characters (`..`, null bytes, leading `/`, Windows `\`, bidi overrides),
  /// strips trailing dots/spaces per segment, escapes Windows reserved names
  /// (`CON`, `PRN`, `AUX`, `NUL`, `COM1..9`, `LPT1..9`), applies basic Latin NFC
  /// normalization, and enforces [maxRepoPathLength].
  static String? normalizeRepoPath(String rawPath) {
    if (rawPath.contains('\u0000') || rawPath.contains('\\')) {
      return null;
    }
    if (_containsUnsafeUnicode(rawPath)) {
      return null;
    }
    final trimmed = rawPath.trim();
    if (trimmed.isEmpty || trimmed.startsWith('/')) return null;

    final rawParts = trimmed.split('/').where((p) => p.isNotEmpty).toList();
    if (rawParts.isEmpty) return null;

    final safeParts = <String>[];
    for (final rawPart in rawParts) {
      if (rawPart == '.' || rawPart == '..') return null;
      var clean = _normalizeLatinNfc(rawPart).trim();
      clean = clean.replaceFirst(RegExp(r'[. ]+$'), '');
      if (clean.isEmpty || clean == '.' || clean == '..') return null;
      clean = _escapeWindowsReserved(clean);
      safeParts.add(clean);
    }

    var joined = safeParts.join('/');
    if (joined.length > maxRepoPathLength) {
      final truncated = _truncateKeepingExtension(joined, maxRepoPathLength);
      if (truncated == null || truncated.isEmpty) return null;
      joined = truncated;
    }
    return joined;
  }

  /// Resolves path collisions deterministically (`photo.jpg` -> `photo (2).jpg`).
  static String resolveCollisionPath(
    String targetPath,
    Set<String> existingPaths,
  ) {
    final normalizedLower = {for (final p in existingPaths) p.toLowerCase()};
    if (!normalizedLower.contains(targetPath.toLowerCase())) {
      return targetPath;
    }

    final slash = targetPath.lastIndexOf('/');
    final dir = slash == -1 ? '' : '${targetPath.substring(0, slash)}/';
    final fileName = slash == -1 ? targetPath : targetPath.substring(slash + 1);
    final dot = fileName.lastIndexOf('.');
    final base = dot == -1 ? fileName : fileName.substring(0, dot);
    final ext = dot == -1 ? '' : fileName.substring(dot);

    var index = 2;
    while (true) {
      final candidate = '$dir$base ($index)$ext';
      if (!normalizedLower.contains(candidate.toLowerCase())) {
        return candidate;
      }
      index++;
    }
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

  static bool _containsUnsafeUnicode(String value) {
    for (final code in value.runes) {
      if (code < 0x20 || code == 0x7F) return true;
      if ((code >= 0x202A && code <= 0x202E) ||
          (code >= 0x2066 && code <= 0x2069)) {
        return true;
      }
    }
    return false;
  }

  static String _escapeWindowsReserved(String segment) {
    final dot = segment.indexOf('.');
    final stem = dot == -1 ? segment : segment.substring(0, dot);
    if (_windowsReservedNames.contains(stem.toUpperCase())) {
      return '_$segment';
    }
    return segment;
  }

  static String? _truncateKeepingExtension(String path, int maxLen) {
    final slash = path.lastIndexOf('/');
    final dir = slash == -1 ? '' : '${path.substring(0, slash)}/';
    final file = slash == -1 ? path : path.substring(slash + 1);
    final dot = file.lastIndexOf('.');
    final ext = dot == -1 ? '' : file.substring(dot);
    final budget = maxLen - dir.length - ext.length;
    if (budget < 1) return null;
    final stem = (dot == -1 ? file : file.substring(0, dot)).substring(
      0,
      budget.clamp(1, file.length),
    );
    return '$dir$stem$ext'.replaceFirst(RegExp(r'[. ]+$'), '');
  }

  static String _normalizeLatinNfc(String input) {
    const replacements = {
      'a\u0300': 'à',
      'a\u0301': 'á',
      'a\u0302': 'â',
      'a\u0303': 'ã',
      'a\u0308': 'ä',
      'a\u030A': 'å',
      'c\u0327': 'ç',
      'e\u0300': 'è',
      'e\u0301': 'é',
      'e\u0302': 'ê',
      'e\u0308': 'ë',
      'i\u0300': 'ì',
      'i\u0301': 'í',
      'i\u0302': 'î',
      'i\u0308': 'ï',
      'n\u0303': 'ñ',
      'o\u0300': 'ò',
      'o\u0301': 'ó',
      'o\u0302': 'ô',
      'o\u0303': 'õ',
      'o\u0308': 'ö',
      'u\u0300': 'ù',
      'u\u0301': 'ú',
      'u\u0302': 'û',
      'u\u0308': 'ü',
      'A\u0300': 'À',
      'A\u0301': 'Á',
      'A\u0302': 'Â',
      'A\u0303': 'Ã',
      'A\u0308': 'Ä',
      'A\u030A': 'Å',
      'C\u0327': 'Ç',
      'E\u0300': 'È',
      'E\u0301': 'É',
      'E\u0302': 'Ê',
      'E\u0308': 'Ë',
      'I\u0300': 'Ì',
      'I\u0301': 'Í',
      'I\u0302': 'Î',
      'I\u0308': 'Ï',
      'N\u0303': 'Ñ',
      'O\u0300': 'Ò',
      'O\u0301': 'Ó',
      'O\u0302': 'Ô',
      'O\u0303': 'Õ',
      'O\u0308': 'Ö',
      'U\u0300': 'Ù',
      'U\u0301': 'Ú',
      'U\u0302': 'Û',
      'U\u0308': 'Ü',
    };
    var result = input;
    replacements.forEach((k, v) {
      if (result.contains(k)) {
        result = result.replaceAll(k, v);
      }
    });
    return result;
  }

  static bool _looksLikeExecutable(Uint8List bytes) {
    if (bytes.length < 2) return false;
    if (bytes[0] == 0x4D && bytes[1] == 0x5A) return true;
    if (bytes.length >= 4 &&
        bytes[0] == 0x7F &&
        bytes[1] == 0x45 &&
        bytes[2] == 0x4C &&
        bytes[3] == 0x46) {
      return true;
    }
    if (bytes[0] == 0x23 && bytes[1] == 0x21) return true;
    return false;
  }
}
