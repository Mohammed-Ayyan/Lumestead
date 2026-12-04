import 'dart:typed_data';

import '../../core/security/media_validator.dart';
import '../../core/utils/git_blob_hash.dart';
import '../../domain/models/media_item.dart';

enum UploadItemStatus {
  queued,
  validating,
  duplicateSkipped,
  uploading,
  completed,
  failed,
  canceled,
}

class UploadQueueItem {
  const UploadQueueItem({
    required this.id,
    required this.targetPath,
    required this.fileName,
    required this.sizeBytes,
    required this.gitBlobSha1,
    required this.status,
    this.progress = 0,
    this.errorMessage,
    this.has50MiBWarning = false,
  });

  final String id;
  final String targetPath;
  final String fileName;
  final int sizeBytes;
  final String gitBlobSha1;
  final UploadItemStatus status;
  final double progress;
  final String? errorMessage;
  final bool has50MiBWarning;

  UploadQueueItem copyWith({
    UploadItemStatus? status,
    double? progress,
    String? errorMessage,
  }) {
    return UploadQueueItem(
      id: id,
      targetPath: targetPath,
      fileName: fileName,
      sizeBytes: sizeBytes,
      gitBlobSha1: gitBlobSha1,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      errorMessage: errorMessage ?? this.errorMessage,
      has50MiBWarning: has50MiBWarning,
    );
  }
}

/// Evaluates upload candidates offline-first: path sanitization, 100 MiB Git
/// limit check, and Git blob SHA-1 duplicate detection before any upload byte
/// leaves the device.
class UploadQueuePlanner {
  const UploadQueuePlanner._();

  static UploadQueueItem prepareCandidate({
    required String id,
    required String targetPath,
    required Uint8List bytes,
    required Iterable<MediaItem> existingLibraryItems,
  }) {
    final fileName = targetPath.split('/').last;
    final validation = MediaValidator.validateUpload(
      relativePath: targetPath,
      sizeBytes: bytes.length,
    );
    if (!validation.isAllowed) {
      final msg = switch (validation.issues.first) {
        MediaValidationIssue.exceeds100MiBLimit =>
          'Blocked: exceeds GitHub 100 MiB single-file limit.',
        MediaValidationIssue.unsupportedFormat =>
          'Unsupported or blocked file type.',
        MediaValidationIssue.pathTraversal ||
        MediaValidationIssue.forbiddenGitPath ||
        MediaValidationIssue.emptyPath => 'Invalid repository target path.',
        MediaValidationIssue.exceeds50MiBWarning => 'File size warning.',
      };
      return UploadQueueItem(
        id: id,
        targetPath: targetPath,
        fileName: fileName,
        sizeBytes: bytes.length,
        gitBlobSha1: '',
        status: UploadItemStatus.failed,
        progress: 1.0,
        errorMessage: msg,
      );
    }

    final blobSha = GitBlobHash.computeGitBlobSha1(bytes);
    final isDup = existingLibraryItems.any((m) => m.blobSha == blobSha);
    if (isDup) {
      return UploadQueueItem(
        id: id,
        targetPath: validation.normalizedPath!,
        fileName: fileName,
        sizeBytes: bytes.length,
        gitBlobSha1: blobSha,
        status: UploadItemStatus.duplicateSkipped,
        progress: 1.0,
        errorMessage: 'Already in repository (matching Git blob SHA-1).',
      );
    }

    return UploadQueueItem(
      id: id,
      targetPath: validation.normalizedPath!,
      fileName: fileName,
      sizeBytes: bytes.length,
      gitBlobSha1: blobSha,
      status: UploadItemStatus.queued,
      progress: 0.0,
      has50MiBWarning: validation.has50MiBWarning,
    );
  }
}
