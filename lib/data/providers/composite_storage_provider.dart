import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/logging/sensitive_redactor.dart';
import '../../domain/models/album.dart';
import '../../domain/models/media_item.dart';
import 'github/github_storage_provider.dart';
import 'google_drive/google_drive_storage_provider.dart';
import 'storage_provider.dart';

/// Unified [StorageProvider] delegating transparently between [GitHubStorageProvider]
/// and [GoogleDriveStorageProvider] without modifying gallery, viewer, or album logic.
class CompositeStorageProvider implements StorageProvider {
  CompositeStorageProvider({
    required this.github,
    required this.googleDrive,
    this.includeGithub = true,
    this.includeGoogleDrive = true,
    this.preferredGithubRepoResolver,
    this.sourceTimeout = const Duration(seconds: 25),
  });

  final GitHubStorageProvider github;
  final GoogleDriveStorageProvider googleDrive;
  final bool includeGithub;
  final bool includeGoogleDrive;
  final RepositoryDescriptor? Function()? preferredGithubRepoResolver;
  final Duration sourceTimeout;

  static const String unifiedRepoId = 'unified:all';

  static const RepositoryDescriptor unifiedDescriptor = RepositoryDescriptor(
    id: unifiedRepoId,
    owner: 'Unified',
    name: 'All Libraries',
    defaultBranch: 'all',
    visibility: RepositoryVisibility.privateRepo,
    approxSizeBytes: 0,
  );

  static bool isUnifiedRepo(RepositoryDescriptor repo) =>
      repo.id == unifiedRepoId;

  @override
  StorageCapabilities get capabilities => github.capabilities;

  StorageProvider providerForRepo(RepositoryDescriptor repo) =>
      GoogleDriveStorageProvider.isGoogleDriveRepo(repo) ? googleDrive : github;

  StorageProvider providerForItem(RepositoryDescriptor repo, MediaItem item) =>
      item.isGoogleDrive ? googleDrive : providerForRepo(repo);

  RepositoryDescriptor _repoForItem(
    RepositoryDescriptor fallbackRepo,
    MediaItem item,
  ) {
    if (item.isGoogleDrive && item.accountId != null) {
      return RepositoryDescriptor(
        id: GoogleDriveStorageProvider.repoIdForAccount(item.accountId!),
        owner: item.accountLabel ?? 'Google Drive',
        name: item.accountLabel ?? 'Google Drive',
        defaultBranch: 'drive',
        visibility: RepositoryVisibility.privateRepo,
        approxSizeBytes: 0,
      );
    }
    return fallbackRepo;
  }

  @override
  Future<List<RepositoryDescriptor>> listRepositories() async {
    final githubRepos = await github.listRepositories().catchError(
      (_) => const <RepositoryDescriptor>[],
    );
    if (!includeGoogleDrive) return githubRepos;
    final driveRepos = await googleDrive.listRepositories().catchError(
      (_) => const <RepositoryDescriptor>[],
    );
    return [...githubRepos, ...driveRepos];
  }

  @override
  Future<List<BranchDescriptor>> listBranches(RepositoryDescriptor repo) {
    if (isUnifiedRepo(repo)) {
      return Future.value(const [
        BranchDescriptor(
          name: 'all',
          headCommitSha: 'unified',
          isDefault: true,
        ),
      ]);
    }
    return providerForRepo(repo).listBranches(repo);
  }

  @override
  Future<LibrarySnapshot> loadLibrary({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    String mediaRootPath = '',
  }) async {
    if (!isUnifiedRepo(repo)) {
      final isDrive = GoogleDriveStorageProvider.isGoogleDriveRepo(repo);
      final providerLabel = isDrive ? 'google_drive' : 'github';
      final sw = Stopwatch()..start();
      debugPrint(
        SensitiveRedactor.redact(
          '[Lumestead][Unified] providerLoadStarted source=${repo.fullName} provider=$providerLabel',
        ),
      );
      try {
        final snap = await providerForRepo(repo)
            .loadLibrary(
              repo: repo,
              branch: branch,
              mediaRootPath: mediaRootPath,
            )
            .timeout(sourceTimeout);
        sw.stop();
        debugPrint(
          SensitiveRedactor.redact(
            '[Lumestead][Unified] providerLoadCompleted source=${repo.fullName} provider=$providerLabel durationMs=${sw.elapsedMilliseconds} items=${snap.items.length} folders=${snap.placeholderFolders.length}',
          ),
        );
        return snap;
      } catch (e) {
        sw.stop();
        debugPrint(
          SensitiveRedactor.redact(
            '[Lumestead][Unified] providerLoadFailed source=${repo.fullName} provider=$providerLabel durationMs=${sw.elapsedMilliseconds} error=$e',
          ),
        );
        rethrow;
      }
    }

    final totalSw = Stopwatch()..start();
    final discoveryWarnings = <String>[];
    final discoveryErrors = <Object>[];

    Future<List<RepositoryDescriptor>> resolveGithubTargets() async {
      if (!includeGithub) return const [];
      final preferred = preferredGithubRepoResolver?.call();
      if (preferred != null &&
          !isUnifiedRepo(preferred) &&
          !GoogleDriveStorageProvider.isGoogleDriveRepo(preferred)) {
        return [preferred];
      }
      final sw = Stopwatch()..start();
      try {
        final repos = await github.listRepositories().timeout(sourceTimeout);
        sw.stop();
        if (repos.isEmpty) return const [];
        return [repos.first];
      } catch (e) {
        sw.stop();
        final safeMsg = SensitiveRedactor.redact(
          'Unable to list GitHub repositories: $e',
        );
        debugPrint(
          '[Lumestead][Unified] providerLoadFailed source=GitHub provider=github durationMs=${sw.elapsedMilliseconds} error=$safeMsg',
        );
        discoveryWarnings.add(safeMsg);
        discoveryErrors.add(e);
        return const [];
      }
    }

    Future<List<RepositoryDescriptor>> resolveDriveTargets() async {
      if (!includeGoogleDrive) return const [];
      final sw = Stopwatch()..start();
      try {
        return await googleDrive.listRepositories().timeout(sourceTimeout);
      } catch (e) {
        sw.stop();
        final safeMsg = SensitiveRedactor.redact(
          'Unable to list Google Drive accounts: $e',
        );
        debugPrint(
          '[Lumestead][Unified] providerLoadFailed source=GoogleDrive provider=google_drive durationMs=${sw.elapsedMilliseconds} error=$safeMsg',
        );
        discoveryWarnings.add(safeMsg);
        discoveryErrors.add(e);
        return const [];
      }
    }

    final discovered = await Future.wait([
      resolveGithubTargets(),
      resolveDriveTargets(),
    ]);
    final targets = [
      ...discovered[0],
      ...discovered[1],
    ].where((r) => !isUnifiedRepo(r)).toList(growable: false);

    if (targets.isEmpty) {
      totalSw.stop();
      if (discoveryErrors.isNotEmpty) {
        throw discoveryErrors.first;
      }
      return LibrarySnapshot(
        repository: repo,
        branch: branch,
        items: const [],
        albums: const [],
        syncedAt: DateTime.now().toUtc(),
        metadataWarnings: discoveryWarnings,
      );
    }

    final results = await Future.wait(
      targets.map((r) async {
        final isDrive = GoogleDriveStorageProvider.isGoogleDriveRepo(r);
        final providerLabel = isDrive ? 'google_drive' : 'github';
        final sw = Stopwatch()..start();
        debugPrint(
          SensitiveRedactor.redact(
            '[Lumestead][Unified] providerLoadStarted source=${r.fullName} provider=$providerLabel',
          ),
        );
        try {
          final prov = providerForRepo(r);
          final branches = await prov.listBranches(r).timeout(sourceTimeout);
          if (branches.isEmpty) {
            sw.stop();
            debugPrint(
              SensitiveRedactor.redact(
                '[Lumestead][Unified] providerLoadCompleted source=${r.fullName} provider=$providerLabel durationMs=${sw.elapsedMilliseconds} items=0 folders=0 (no branches)',
              ),
            );
            return _UnifiedSourceResult(
              snapshot: LibrarySnapshot(
                repository: r,
                branch: branch,
                items: const [],
                albums: const [],
                syncedAt: DateTime.now().toUtc(),
              ),
            );
          }
          final b = branches.firstWhere(
            (br) => br.isDefault,
            orElse: () => branches.first,
          );
          final snap = await prov
              .loadLibrary(
                repo: r,
                branch: b,
                mediaRootPath: isDrive ? '' : mediaRootPath,
              )
              .timeout(sourceTimeout);
          sw.stop();
          debugPrint(
            SensitiveRedactor.redact(
              '[Lumestead][Unified] providerLoadCompleted source=${r.fullName} provider=$providerLabel durationMs=${sw.elapsedMilliseconds} items=${snap.items.length} folders=${snap.placeholderFolders.length}',
            ),
          );
          return _UnifiedSourceResult(snapshot: snap);
        } catch (e) {
          sw.stop();
          final msg = SensitiveRedactor.redact(
            'Unable to load ${r.fullName}: $e',
          );
          debugPrint(
            SensitiveRedactor.redact(
              '[Lumestead][Unified] providerLoadFailed source=${r.fullName} provider=$providerLabel durationMs=${sw.elapsedMilliseconds} error=$e',
            ),
          );
          return _UnifiedSourceResult(error: e, warningMessage: msg);
        }
      }),
    );

    final items = <MediaItem>[];
    final seenIds = <String>{};
    final albums = <Album>[];
    final placeholders = <String>{};
    final warnings = <String>[...discoveryWarnings];
    final errors = <Object>[...discoveryErrors];
    var succeededCount = 0;

    for (final res in results) {
      final snap = res.snapshot;
      if (snap != null) {
        succeededCount++;
        for (final item in snap.items) {
          if (seenIds.add(item.id)) {
            items.add(item);
          }
        }
        albums.addAll(snap.albums);
        placeholders.addAll(snap.placeholderFolders);
        warnings.addAll(snap.metadataWarnings);
      } else {
        if (res.warningMessage != null) warnings.add(res.warningMessage!);
        if (res.error != null) errors.add(res.error!);
      }
    }

    totalSw.stop();
    debugPrint(
      '[Lumestead][Unified] mergeCompleted succeeded=$succeededCount failed=${errors.length} totalItems=${items.length} durationMs=${totalSw.elapsedMilliseconds}',
    );

    if (succeededCount == 0 && errors.isNotEmpty) {
      throw errors.first;
    }

    items.sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
    return LibrarySnapshot(
      repository: repo,
      branch: branch,
      items: items,
      albums: albums,
      syncedAt: DateTime.now().toUtc(),
      metadataWarnings: warnings,
      placeholderFolders: placeholders.toList()..sort(),
    );
  }

  @override
  Future<Uint8List> fetchMediaBytes({
    required RepositoryDescriptor repo,
    required MediaItem item,
    ThumbnailSize? preferredSize,
  }) {
    return providerForItem(repo, item).fetchMediaBytes(
      repo: _repoForItem(repo, item),
      item: item,
      preferredSize: preferredSize,
    );
  }

  @override
  Future<({Uri uri, Map<String, String> headers})?> resolveVideoPlaybackSource({
    required RepositoryDescriptor repo,
    required MediaItem item,
  }) {
    return providerForItem(
      repo,
      item,
    ).resolveVideoPlaybackSource(repo: _repoForItem(repo, item), item: item);
  }

  @override
  Future<void> setFavorite({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required MediaItem item,
    required bool isFavorite,
  }) {
    return providerForItem(repo, item).setFavorite(
      repo: _repoForItem(repo, item),
      branch: branch,
      item: item,
      isFavorite: isFavorite,
    );
  }

  @override
  Future<Album> createAlbum({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required String name,
    String description = '',
    List<MediaItem> initialItems = const [],
  }) {
    return providerForRepo(repo).createAlbum(
      repo: repo,
      branch: branch,
      name: name,
      description: description,
      initialItems: initialItems,
    );
  }

  @override
  Future<void> addToAlbum({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required String albumId,
    required List<MediaItem> items,
  }) {
    return providerForRepo(repo)
        .addToAlbum(repo: repo, branch: branch, albumId: albumId, items: items);
  }

  @override
  Future<UploadCommitReceipt> uploadBatch({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required List<UploadBatchEntry> entries,
    String? commitMessage,
    void Function(int completed, int total)? onProgress,
  }) {
    return providerForRepo(repo).uploadBatch(
      repo: repo,
      branch: branch,
      entries: entries,
      commitMessage: commitMessage,
      onProgress: onProgress,
    );
  }

  @override
  Future<MediaItem> renameItem({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required MediaItem item,
    required String newFileName,
  }) {
    return providerForItem(repo, item).renameItem(
      repo: _repoForItem(repo, item),
      branch: branch,
      item: item,
      newFileName: newFileName,
    );
  }

  @override
  Future<List<MediaItem>> moveItems({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required Map<MediaItem, String> destinationPathsByItem,
  }) async {
    final githubMap = <MediaItem, String>{};
    final driveByAccount = <String, Map<MediaItem, String>>{};
    for (final entry in destinationPathsByItem.entries) {
      if (entry.key.isGoogleDrive) {
        final acct =
            entry.key.accountId ??
            GoogleDriveStorageProvider.accountIdFromRepo(repo);
        driveByAccount.putIfAbsent(acct, () => {})[entry.key] = entry.value;
      } else {
        githubMap[entry.key] = entry.value;
      }
    }

    final results = <MediaItem>[];
    if (githubMap.isNotEmpty) {
      results.addAll(
        await github.moveItems(
          repo: repo,
          branch: branch,
          destinationPathsByItem: githubMap,
        ),
      );
    }
    for (final entry in driveByAccount.entries) {
      final driveRepo = RepositoryDescriptor(
        id: GoogleDriveStorageProvider.repoIdForAccount(entry.key),
        owner: 'Google Drive',
        name: 'Google Drive',
        defaultBranch: 'drive',
        visibility: RepositoryVisibility.privateRepo,
        approxSizeBytes: 0,
      );
      results.addAll(
        await googleDrive.moveItems(
          repo: driveRepo,
          branch: const BranchDescriptor(
            name: 'drive',
            headCommitSha: 'drive-live',
            isDefault: true,
          ),
          destinationPathsByItem: entry.value,
        ),
      );
    }
    return results;
  }

  @override
  Future<String> createFolder({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required String folderPath,
  }) {
    return providerForRepo(repo)
        .createFolder(repo: repo, branch: branch, folderPath: folderPath);
  }

  @override
  Future<DeleteCommitReceipt> deleteItems({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required List<MediaItem> items,
  }) async {
    final ghItems = items.where((i) => !i.isGoogleDrive).toList();
    final driveItems = items.where((i) => i.isGoogleDrive).toList();
    DeleteCommitReceipt? ghReceipt;
    DeleteCommitReceipt? driveReceipt;
    if (ghItems.isNotEmpty) {
      ghReceipt = await github.deleteItems(
        repo: repo,
        branch: branch,
        items: ghItems,
      );
    }
    if (driveItems.isNotEmpty) {
      driveReceipt = await googleDrive.deleteItems(
        repo: repo,
        branch: branch,
        items: driveItems,
      );
    }
    return DeleteCommitReceipt(
      commitSha: ghReceipt?.commitSha ?? driveReceipt?.commitSha ?? 'deleted',
      parentCommitSha:
          ghReceipt?.parentCommitSha ?? driveReceipt?.parentCommitSha ?? '',
      deletedItems: [
        ...?ghReceipt?.deletedItems,
        ...?driveReceipt?.deletedItems,
      ],
    );
  }

  @override
  Future<void> undoDeleteCommit({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required DeleteCommitReceipt receipt,
  }) async {
    final ghItems = receipt.deletedItems
        .where((i) => !i.isGoogleDrive)
        .toList();
    final driveItems = receipt.deletedItems
        .where((i) => i.isGoogleDrive)
        .toList();
    if (ghItems.isNotEmpty) {
      await github.undoDeleteCommit(
        repo: repo,
        branch: branch,
        receipt: DeleteCommitReceipt(
          commitSha: receipt.commitSha,
          parentCommitSha: receipt.parentCommitSha,
          deletedItems: ghItems,
        ),
      );
    }
    if (driveItems.isNotEmpty) {
      await googleDrive.undoDeleteCommit(
        repo: repo,
        branch: branch,
        receipt: DeleteCommitReceipt(
          commitSha: receipt.commitSha,
          parentCommitSha: receipt.parentCommitSha,
          deletedItems: driveItems,
        ),
      );
    }
  }
}

class _UnifiedSourceResult {
  const _UnifiedSourceResult({this.snapshot, this.error, this.warningMessage});

  final LibrarySnapshot? snapshot;
  final Object? error;
  final String? warningMessage;
}
