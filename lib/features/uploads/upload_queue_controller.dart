import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/errors/user_facing_error.dart';
import '../../core/security/media_validator.dart';
import '../../core/utils/git_blob_hash.dart';
import '../../core/utils/jpeg_gps_stripper.dart';
import '../../data/local/lumestead_database.dart';
import '../../data/providers/github/github_storage_provider.dart';
import '../../data/providers/google_drive/google_drive_models.dart';
import '../../data/providers/google_drive/google_drive_storage_provider.dart';
import '../../data/providers/storage_provider.dart';
import '../../domain/models/media_item.dart';
import '../../platform/file_transfer/file_transfer_adapter.dart';
import '../../platform/media_decoder/pure_dart_media_decoder.dart';
import 'upload_queue_service.dart';

const int maxFilesPerUploadCommit = 25;
const int maxBytesPerUploadCommit = 50 * 1024 * 1024;
const int maxConcurrentPrepWorkers = 2;

@immutable
class UploadQueueState {
  const UploadQueueState({
    this.items = const [],
    this.isPaused = false,
    this.isRunning = false,
    this.activeError,
    this.lastCommitSha,
  });

  final List<UploadQueueItem> items;
  final bool isPaused;
  final bool isRunning;
  final LumesteadUserError? activeError;
  final String? lastCommitSha;

  int get pendingCount => items
      .where(
        (i) =>
            i.status == UploadItemStatus.queued ||
            i.status == UploadItemStatus.validating ||
            i.status == UploadItemStatus.uploading,
      )
      .length;

  int get completedCount =>
      items.where((i) => i.status == UploadItemStatus.completed).length;

  int get failedCount =>
      items.where((i) => i.status == UploadItemStatus.failed).length;

  UploadQueueState copyWith({
    List<UploadQueueItem>? items,
    bool? isPaused,
    bool? isRunning,
    LumesteadUserError? activeError,
    bool clearError = false,
    String? lastCommitSha,
  }) {
    return UploadQueueState(
      items: items ?? this.items,
      isPaused: isPaused ?? this.isPaused,
      isRunning: isRunning ?? this.isRunning,
      activeError: clearError ? null : (activeError ?? this.activeError),
      lastCommitSha: lastCommitSha ?? this.lastCommitSha,
    );
  }
}

class _PreparedUploadPayload {
  const _PreparedUploadPayload({
    required this.entry,
    required this.blobSha,
    this.warning,
  });

  final UploadBatchEntry entry;
  final String blobSha;
  final String? warning;
}

class UploadQueueController extends Notifier<UploadQueueState> {
  final Map<String, PickedMediaCandidate> _candidatesById = {};
  final Set<String> _canceledIds = {};
  bool _draining = false;
  int _seq = 1;

  @override
  UploadQueueState build() => const UploadQueueState();

  LumesteadLocalDatabase? get _db {
    try {
      return ref.read(localDatabaseProvider);
    } catch (_) {
      return null;
    }
  }

  /// Restores persisted queue items from SQLite metadata rows on launch/repo change.
  Future<void> restoreForRepo({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    Iterable<MediaItem> existingItems = const [],
  }) async {
    final db = _db;
    if (db == null) return;
    try {
      final rows = await db.loadUploadQueueRows(repo.id);
      if (!ref.mounted || rows.isEmpty) return;

      final restored = <UploadQueueItem>[];
      final transfer = ref.read(fileTransferAdapterProvider);

      for (final r in rows) {
        final id = r['id'] as String;
        final statusStr = r['status'] as String;
        final localPath = r['local_source_path'] as String?;
        var status = UploadItemStatus.values.firstWhere(
          (s) => s.name == statusStr,
          orElse: () => UploadItemStatus.failed,
        );
        var errorMsg = r['error_message'] as String?;

        if (status == UploadItemStatus.queued ||
            status == UploadItemStatus.validating ||
            status == UploadItemStatus.uploading) {
          final candidate = localPath != null
              ? await transfer.candidateFromPath(localPath)
              : null;
          if (candidate != null) {
            _candidatesById[id] = candidate;
            status = UploadItemStatus.queued;
            errorMsg = null;
          } else {
            status = UploadItemStatus.failed;
            errorMsg = 'App restarted before upload finished. Re-select file to retry.';
          }
        }

        restored.add(
          UploadQueueItem(
            id: id,
            targetPath: r['target_path'] as String,
            fileName: (r['target_path'] as String).split('/').last,
            sizeBytes: (r['size_bytes'] as num).toInt(),
            gitBlobSha1: (r['blob_sha'] as String?) ?? '',
            status: status,
            progress: status == UploadItemStatus.completed ? 1.0 : 0.0,
            errorMessage: errorMsg,
            localSourcePath: localPath,
            stripGps: (r['strip_gps'] as num?)?.toInt() != 0,
            commitThumb: (r['commit_thumb'] as num?)?.toInt() == 1,
            retryCount: (r['retry_count'] as num?)?.toInt() ?? 0,
          ),
        );
      }

      if (!ref.mounted) return;
      state = state.copyWith(items: restored);
      if (restored.any((i) => i.status == UploadItemStatus.queued)) {
        unawaited(
          processQueue(
            repo: repo,
            branch: branch,
            existingItems: existingItems,
          ),
        );
      }
    } catch (_) {
      // Headless widget tests may run without file-backed SQLite.
    }
  }

  /// Enqueues picked or dropped media candidates and immediately starts processing.
  Future<void> enqueueCandidates({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required List<PickedMediaCandidate> candidates,
    required Iterable<MediaItem> existingItems,
    String folderPrefix = 'photos',
    bool? stripLocationExifOverride,
    bool? commitThumbsOverride,
  }) async {
    if (candidates.isEmpty) return;

    final bool stripGps =
        stripLocationExifOverride ??
        (ref.read(stripLocationExifProvider) == true);
    final bool commitThumb =
        commitThumbsOverride ?? (ref.read(commitRepoThumbsProvider) == true);
    final cleanFolder = folderPrefix.replaceFirst(RegExp(r'^/+|/+$'), '');

    final nextItems = List<UploadQueueItem>.from(state.items);
    for (final candidate in candidates) {
      final rawTarget = cleanFolder.isEmpty
          ? candidate.fileName
          : '$cleanFolder/${candidate.fileName}';
      final validation = GoogleDriveStorageProvider.isGoogleDriveRepo(repo)
          ? MediaValidator.validateGoogleDriveUpload(
              relativePath: rawTarget,
              sizeBytes: candidate.sizeBytes,
            )
          : MediaValidator.validateUpload(
              relativePath: rawTarget,
              sizeBytes: candidate.sizeBytes,
            );

      final id = 'up_${DateTime.now().microsecondsSinceEpoch}_${_seq++}';
      if (!validation.isAllowed || validation.normalizedPath == null) {
        final msg = _validationMessage(validation.issues.first);
        final failed = UploadQueueItem(
          id: id,
          targetPath: rawTarget,
          fileName: candidate.fileName,
          sizeBytes: candidate.sizeBytes,
          gitBlobSha1: '',
          status: UploadItemStatus.failed,
          progress: 1.0,
          errorMessage: msg,
          localSourcePath: candidate.localPath,
          stripGps: stripGps,
          commitThumb: commitThumb,
        );
        nextItems.add(failed);
        unawaited(_persistRow(repo.id, branch.name, failed));
        continue;
      }

      _candidatesById[id] = candidate;
      final item = UploadQueueItem(
        id: id,
        targetPath: validation.normalizedPath!,
        fileName: candidate.fileName,
        sizeBytes: candidate.sizeBytes,
        gitBlobSha1: '',
        status: UploadItemStatus.queued,
        progress: 0.0,
        localSourcePath: candidate.localPath,
        has50MiBWarning: validation.has50MiBWarning,
        stripGps: stripGps,
        commitThumb: commitThumb,
      );
      nextItems.add(item);
      unawaited(_persistRow(repo.id, branch.name, item));
    }

    state = state.copyWith(items: nextItems, clearError: true);
    await processQueue(
      repo: repo,
      branch: branch,
      existingItems: existingItems,
    );
  }

  void pause() => state = state.copyWith(isPaused: true);

  Future<void> resume({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    Iterable<MediaItem> existingItems = const [],
  }) async {
    state = state.copyWith(isPaused: false, clearError: true);
    await processQueue(
      repo: repo,
      branch: branch,
      existingItems: existingItems,
    );
  }

  void cancelItem(String id) {
    _canceledIds.add(id);
    _candidatesById.remove(id);
    _updateItem(
      id,
      (old) => old.copyWith(
        status: UploadItemStatus.canceled,
        errorMessage: 'Canceled by user',
      ),
    );
  }

  Future<void> retryFailed({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    Iterable<MediaItem> existingItems = const [],
  }) async {
    final updated = [
      for (final item in state.items)
        if (item.status == UploadItemStatus.failed &&
            _candidatesById.containsKey(item.id))
          item.copyWith(
            status: UploadItemStatus.queued,
            progress: 0.0,
            errorMessage: null,
          )
        else
          item,
    ];
    state = state.copyWith(items: updated, isPaused: false, clearError: true);
    await processQueue(
      repo: repo,
      branch: branch,
      existingItems: existingItems,
    );
  }

  Future<void> clearFinished(String repoId) async {
    state = state.copyWith(
      items: state.items
          .where(
            (i) =>
                i.status != UploadItemStatus.completed &&
                i.status != UploadItemStatus.duplicateSkipped &&
                i.status != UploadItemStatus.canceled,
          )
          .toList(growable: false),
    );
    await _db?.clearCompletedUploadQueueRows(repoId);
  }

  Future<void> processQueue({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    Iterable<MediaItem> existingItems = const [],
  }) async {
    if (_draining || state.isPaused) return;
    _draining = true;
    state = state.copyWith(isRunning: true);

    try {
      final storage = ref.read(storageProvider);
      if (!storage.capabilities.canWrite) {
        final err = LumesteadUserError.fromKind(
          LumesteadErrorKind.managementPermissionRequired,
        );
        state = state.copyWith(activeError: err, isRunning: false);
        return;
      }

      final knownShas = <String>{
        for (final item in existingItems) item.blobSha,
      };
      final decoder = ref.read(mediaDecoderProvider);
      var anyUploaded = false;

      while (!state.isPaused && ref.mounted) {
        final queued = state.items
            .where((i) => i.status == UploadItemStatus.queued)
            .toList();
        if (queued.isEmpty) break;

        // Gather one commit batch bounded by <= 25 files and <= 50 MiB.
        final batchItems = <UploadQueueItem>[];
        var batchBytes = 0;
        for (final q in queued) {
          if (batchItems.length >= maxFilesPerUploadCommit) break;
          if (batchItems.isNotEmpty &&
              batchBytes + q.sizeBytes > maxBytesPerUploadCommit) {
            break;
          }
          batchItems.add(q);
          batchBytes += q.sizeBytes;
        }

        // Prepare batch payloads with bounded concurrency (= 2 workers)
        final preparedEntries = <String, _PreparedUploadPayload>{};
        var cursor = 0;
        Future<void> prepWorker() async {
          while (true) {
            if (state.isPaused || !ref.mounted) return;
            final idx = cursor++;
            if (idx >= batchItems.length) return;
            final item = batchItems[idx];
            if (_canceledIds.contains(item.id)) continue;

            final cand = _candidatesById[item.id];
            if (cand == null) {
              _updateAndPersist(
                repo.id,
                branch.name,
                item.id,
                (old) => old.copyWith(
                  status: UploadItemStatus.failed,
                  errorMessage:
                      'Original file handle missing. Pick file again.',
                ),
              );
              continue;
            }

            _updateItem(
              item.id,
              (old) => old.copyWith(
                status: UploadItemStatus.validating,
                progress: 0.15,
              ),
            );

            try {
              final rawBytes = await cand.readBytes();
              if (_canceledIds.contains(item.id)) continue;

              final magic = rawBytes.length >= 4
                  ? rawBytes.sublist(0, 4)
                  : Uint8List(0);
              final check = MediaValidator.validateUpload(
                relativePath: item.targetPath,
                sizeBytes: rawBytes.length,
                magicBytes: magic,
              );
              if (!check.isAllowed) {
                _updateAndPersist(
                  repo.id,
                  branch.name,
                  item.id,
                  (old) => old.copyWith(
                    status: UploadItemStatus.failed,
                    progress: 1.0,
                    errorMessage: _validationMessage(check.issues.first),
                  ),
                );
                continue;
              }

              final stripped = await compute(_prepareUploadTask, (
                bytes: rawBytes,
                fileName: item.fileName,
                stripGps: item.stripGps,
              ));

              if (knownShas.contains(stripped.blobSha)) {
                _candidatesById.remove(item.id);
                _updateAndPersist(
                  repo.id,
                  branch.name,
                  item.id,
                  (old) => old.copyWith(
                    gitBlobSha1: stripped.blobSha,
                    status: UploadItemStatus.duplicateSkipped,
                    progress: 1.0,
                    errorMessage:
                        'Already in repository (matching Git blob SHA-1).',
                  ),
                );
                continue;
              }
              knownShas.add(stripped.blobSha);

              final lower = item.fileName.toLowerCase();
              final isVideo = MediaValidator.allowedVideoExtensions.any(
                (ext) => lower.endsWith('.$ext'),
              );
              Uint8List? thumbBytes;
              var width = 0;
              var height = 0;
              DateTime? capturedAt;

              if (!isVideo && decoder is PureDartMediaDecoder) {
                final meta = await decoder.extractMetadata(
                  stripped.bytes,
                  item.fileName,
                );
                width = meta.width;
                height = meta.height;
                capturedAt = meta.capturedAt;
                if (item.commitThumb) {
                  final resized = await decoder.decodeAndResizeToWebp(
                    sourceBytes: stripped.bytes,
                    fileName: item.fileName,
                    maxEdgePx: 512,
                    quality: 80,
                  );
                  if (resized.isNotEmpty) thumbBytes = resized;
                }
              }

              preparedEntries[item.id] = _PreparedUploadPayload(
                blobSha: stripped.blobSha,
                warning: stripped.warning,
                entry: UploadBatchEntry(
                  targetPath: item.targetPath,
                  bytes: stripped.bytes,
                  thumbnailWebpBytes: thumbBytes,
                  width: width,
                  height: height,
                  capturedAt: capturedAt,
                  isVideo: isVideo,
                ),
              );
            } catch (e) {
              _updateAndPersist(
                repo.id,
                branch.name,
                item.id,
                (old) => old.copyWith(
                  status: UploadItemStatus.failed,
                  errorMessage: e.toString(),
                ),
              );
            }
          }
        }

        await Future.wait([
          for (var w = 0; w < maxConcurrentPrepWorkers; w++) prepWorker(),
        ]);

        if (state.isPaused || !ref.mounted) break;

        final readyIds = batchItems
            .map((e) => e.id)
            .where(
              (id) =>
                  preparedEntries.containsKey(id) && !_canceledIds.contains(id),
            )
            .toList(growable: false);

        if (readyIds.isEmpty) continue;

        for (final id in readyIds) {
          final p = preparedEntries[id]!;
          _updateItem(
            id,
            (old) => old.copyWith(
              gitBlobSha1: p.blobSha,
              status: UploadItemStatus.uploading,
              progress: 0.45,
              warningMessage: p.warning,
            ),
          );
        }

        try {
          final receipt = await storage.uploadBatch(
            repo: repo,
            branch: branch,
            entries: [for (final id in readyIds) preparedEntries[id]!.entry],
            onProgress: (completed, total) {
              final ratio = 0.45 + 0.50 * (completed / max(total, 1));
              for (var i = 0; i < readyIds.length; i++) {
                final itemProgress = i < completed ? 0.95 : ratio;
                _updateItem(
                  readyIds[i],
                  (old) => old.copyWith(progress: itemProgress),
                );
              }
            },
          );

          anyUploaded = true;
          for (final id in readyIds) {
            _candidatesById.remove(id);
            _updateAndPersist(
              repo.id,
              branch.name,
              id,
              (old) => old.copyWith(
                status: UploadItemStatus.completed,
                progress: 1.0,
              ),
            );
          }
          state = state.copyWith(lastCommitSha: receipt.commitSha);
          if (!GoogleDriveStorageProvider.isGoogleDriveRepo(repo) &&
              storage.capabilities.providerId == 'github') {
            ref
                .read(writeActivityProvider.notifier)
                .recordCommit(
                  action: 'Upload',
                  summary: readyIds.length == 1
                      ? 'Uploaded ${preparedEntries[readyIds.first]!.entry.targetPath.split('/').last}'
                      : 'Uploaded ${readyIds.length} files',
                  repoFullName: repo.fullName,
                  commitSha: receipt.commitSha,
                );
          }
        } on GitHubAuthRequiredException {
          for (final id in readyIds) {
            _updateAndPersist(
              repo.id,
              branch.name,
              id,
              (old) => old.copyWith(
                status: UploadItemStatus.failed,
                errorMessage: 'Session expired. Re-authorize editing to retry.',
              ),
            );
          }
          rethrow;
        } catch (e) {
          final statusCode = e is GitHubStorageException
              ? e.statusCode
              : (e is GoogleDriveStorageException ? e.statusCode : null);
          final userErr = e is GoogleDriveStorageException
              ? LumesteadUserError(
                  kind: e.isAuthError
                      ? LumesteadErrorKind.revoked
                      : LumesteadErrorKind.unknown,
                  title: e.isQuotaError
                      ? 'Google Drive storage full'
                      : 'Google Drive upload failed',
                  message: e.message,
                  primaryFixLabel: 'Retry',
                )
              : LumesteadUserError.fromException(e, statusCode: statusCode);
          for (final id in readyIds) {
            _updateAndPersist(
              repo.id,
              branch.name,
              id,
              (old) => old.copyWith(
                status: UploadItemStatus.failed,
                errorMessage: userErr.message,
                retryCount: old.retryCount + 1,
              ),
            );
          }
          state = state.copyWith(activeError: userErr);
          break;
        }
      }

      if (anyUploaded && ref.mounted) {
        ref.invalidate(libraryControllerProvider);
      }
    } finally {
      _draining = false;
      if (ref.mounted) {
        state = state.copyWith(isRunning: false);
      }
    }
  }

  void _updateItem(
    String id,
    UploadQueueItem Function(UploadQueueItem old) fn,
  ) {
    if (!ref.mounted) return;
    state = state.copyWith(
      items: [for (final item in state.items) item.id == id ? fn(item) : item],
    );
  }

  void _updateAndPersist(
    String repoId,
    String branchName,
    String id,
    UploadQueueItem Function(UploadQueueItem old) fn,
  ) {
    _updateItem(id, fn);
    final found = state.items.where((e) => e.id == id).firstOrNull;
    if (found != null) {
      unawaited(_persistRow(repoId, branchName, found));
    }
  }

  Future<void> _persistRow(
    String repoId,
    String branchName,
    UploadQueueItem item,
  ) async {
    final db = _db;
    if (db == null) return;
    final now = DateTime.now().toUtc();
    try {
      await db.upsertUploadQueueRow(
        id: item.id,
        repoId: repoId,
        branchName: branchName,
        targetPath: item.targetPath,
        localSourcePath: item.localSourcePath,
        blobSha: item.gitBlobSha1.isEmpty ? null : item.gitBlobSha1,
        sizeBytes: item.sizeBytes,
        status: item.status.name,
        errorMessage: item.errorMessage,
        stripGps: item.stripGps,
        commitThumb: item.commitThumb,
        retryCount: item.retryCount,
        createdAt: now,
        updatedAt: now,
      );
    } catch (_) {}
  }

  static String _validationMessage(MediaValidationIssue issue) {
    return switch (issue) {
      MediaValidationIssue.exceeds100MiBLimit =>
        'Blocked: exceeds GitHub 100 MiB single-file limit.',
      MediaValidationIssue.unsupportedFormat =>
        'Unsupported or disguised executable file type.',
      MediaValidationIssue.pathTraversal ||
      MediaValidationIssue.forbiddenGitPath ||
      MediaValidationIssue.emptyPath => 'Invalid repository target path.',
      MediaValidationIssue.exceeds50MiBWarning => 'File exceeds 50 MiB.',
    };
  }
}

({Uint8List bytes, String blobSha, String? warning}) _prepareUploadTask(
  ({Uint8List bytes, String fileName, bool stripGps}) arg,
) {
  var finalBytes = arg.bytes;
  String? warning;
  if (arg.stripGps) {
    final res = JpegGpsStripper.stripGpsMetadata(arg.bytes);
    finalBytes = res.bytes;
    warning = res.warning;
  }
  final blobSha = GitBlobHash.computeGitBlobSha1(finalBytes);
  return (bytes: finalBytes, blobSha: blobSha, warning: warning);
}

final uploadQueueControllerProvider =
    NotifierProvider<UploadQueueController, UploadQueueState>(
      UploadQueueController.new,
    );
