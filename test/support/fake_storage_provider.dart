import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:lumestead/core/config/app_config.dart';
import 'package:lumestead/core/folders/folder_tree.dart';
import 'package:lumestead/core/security/media_validator.dart';
import 'package:lumestead/data/providers/storage_provider.dart';
import 'package:lumestead/domain/models/album.dart';
import 'package:lumestead/domain/models/media_item.dart';

/// Hermetic test-only [StorageProvider] backed by `tools/seed_assets/` on disk.
///
/// Strictly confined to `test/support/` so production builds contain zero
/// fake accounts, demo repositories, or bundled media assets.
class FakeStorageProvider implements StorageProvider {
  FakeStorageProvider({
    this.readOnlyPreview = false,
    this.benchmark20k = false,
  });

  final bool readOnlyPreview;
  final bool benchmark20k;

  final List<RepositoryDescriptor> _repos = const [
    RepositoryDescriptor(
      id: 'repo-test-private',
      owner: 'test-owner',
      name: 'memories-archive',
      defaultBranch: 'main',
      visibility: RepositoryVisibility.privateRepo,
      approxSizeBytes: 428 * 1024 * 1024,
      hasLumesteadMetadata: true,
    ),
    RepositoryDescriptor(
      id: 'repo-test-public',
      owner: 'test-owner',
      name: 'field-notes-public',
      defaultBranch: 'main',
      visibility: RepositoryVisibility.publicRepo,
      approxSizeBytes: 94 * 1024 * 1024,
      hasLumesteadMetadata: false,
    ),
  ];

  final Map<String, List<MediaItem>> _repoItems = {};
  final Map<String, List<Album>> _repoAlbums = {};
  final Map<String, Set<String>> _repoPlaceholderFolders = {};
  final Map<String, String> _assetPathByItemId = {};
  bool _initialized = false;

  @override
  StorageCapabilities get capabilities => StorageCapabilities(
    providerId: 'hermetic-test',
    providerLabel: 'Hermetic Test Storage',
    canWrite: !readOnlyPreview,
    isReadOnlyPreview: readOnlyPreview,
    maxFileSizeBytes: AppConfig.maxUploadFileBytes,
    supportsRangeRequests: true,
  );

  Future<void> _ensureSeeded() async {
    if (_initialized) return;
    _initialized = true;

    final catalogFile = File('tools/seed_assets/demo_catalog.json');
    final root =
        jsonDecode(catalogFile.readAsStringSync()) as Map<String, dynamic>;
    final rawPhotos = (root['photos'] as List<dynamic>? ?? const []);
    final rawVideos = (root['videos'] as List<dynamic>? ?? const []);
    final allRaw = [...rawPhotos, ...rawVideos];
    final allItems = <MediaItem>[];

    for (var i = 0; i < allRaw.length; i++) {
      final map = allRaw[i] as Map<String, dynamic>;
      final typeStr = map['mediaType'] as String? ?? 'image';
      final mediaType = typeStr == 'video' ? MediaType.video : MediaType.image;
      final rawAssetPath = (map['assetPath'] as String? ?? '').replaceFirst(
        'assets/demo/',
        'tools/seed_assets/',
      );
      final rawPosterPath = (map['posterAssetPath'] as String? ?? '')
          .replaceFirst('assets/demo/', 'tools/seed_assets/');
      final id = map['id'] as String;
      _assetPathByItemId[id] = mediaType == MediaType.video
          ? rawPosterPath
          : rawAssetPath;

      final capturedAt = DateTime.parse(map['capturedAt'] as String).toUtc();
      final fileName = map['fileName'] as String;
      final folderPrefix = mediaType == MediaType.video
          ? 'videos/${capturedAt.year}'
          : 'photos/${capturedAt.year}';
      final sha = 'aa${i.toRadixString(16).padLeft(38, '0')}';

      allItems.add(
        MediaItem(
          id: id,
          blobSha: sha,
          path: '$folderPrefix/$fileName',
          fileName: fileName,
          title: map['title'] as String,
          mediaType: mediaType,
          width: (map['width'] as num).toInt(),
          height: (map['height'] as num).toInt(),
          sizeBytes: (map['sizeBytes'] as num).toInt(),
          capturedAt: capturedAt,
          durationMs: (map['durationMs'] as num?)?.toInt(),
          codec: map['codec'] as String?,
          exif: mediaType == MediaType.image
              ? ExifSummary(
                  cameraMake: map['cameraMake'] as String?,
                  cameraModel: map['cameraModel'] as String?,
                  lensModel: map['lensModel'] as String?,
                  focalLengthMm: (map['focalLengthMm'] as num?)?.toDouble(),
                  aperture: (map['aperture'] as num?)?.toDouble(),
                  iso: (map['iso'] as num?)?.toInt(),
                  shutterSpeed: map['shutterSpeed'] as String?,
                )
              : null,
          isFavorite: i % 5 == 0,
          license: map['license'] as String?,
          author: map['author'] as String?,
        ),
      );
    }

    final List<MediaItem> primaryItems;
    if (benchmark20k && allItems.isNotEmpty) {
      primaryItems = List<MediaItem>.generate(20000, (idx) {
        final tpl = allItems[idx % allItems.length];
        final synId = 'bench_${idx.toString().padLeft(5, '0')}';
        _assetPathByItemId[synId] = _assetPathByItemId[tpl.id] ?? '';
        return MediaItem(
          id: synId,
          blobSha:
              '${tpl.blobSha.substring(0, 34)}${idx.toRadixString(16).padLeft(6, '0')}',
          path: 'bench/${idx ~/ 500}/${tpl.fileName}',
          fileName: '${idx}_${tpl.fileName}',
          title: '${tpl.title} #$idx',
          mediaType: tpl.mediaType,
          width: tpl.width,
          height: tpl.height,
          sizeBytes: tpl.sizeBytes,
          capturedAt: tpl.capturedAt.subtract(Duration(hours: idx)),
          durationMs: tpl.durationMs,
          codec: tpl.codec,
          exif: tpl.exif,
          isFavorite: idx % 10 == 0,
        );
      });
    } else {
      primaryItems = List<MediaItem>.from(allItems);
    }

    _repoItems[_repos[0].id] = primaryItems;
    _repoItems[_repos[1].id] = allItems.take(16).toList();

    final now = DateTime.now().toUtc();
    final photoItems = primaryItems
        .where((m) => m.mediaType == MediaType.image)
        .toList();

    _repoAlbums[_repos[0].id] = [
      Album(
        id: 'album-curated-selects',
        name: 'Editorial Selects',
        kind: AlbumKind.curated,
        description: 'Curated landscapes and architectural frames.',
        coverMediaId: photoItems.isNotEmpty ? photoItems.first.id : null,
        memberBlobShas: photoItems
            .take(10)
            .map((e) => e.blobSha)
            .toList(growable: false),
        createdAt: now.subtract(const Duration(days: 60)),
        updatedAt: now,
      ),
      Album(
        id: 'album-smart-panoramas',
        name: 'Wide & Panoramas',
        kind: AlbumKind.smart,
        description: 'Wide frames with aspect ratio >= 1.75.',
        smartQuery: const SmartAlbumQuery(minAspectRatio: 1.75),
        createdAt: now,
        updatedAt: now,
      ),
      Album(
        id: 'album-smart-videos',
        name: 'Motion & Clips',
        kind: AlbumKind.smart,
        description: 'All indexed video clips in this repository.',
        smartQuery: const SmartAlbumQuery(mediaType: MediaType.video),
        createdAt: now,
        updatedAt: now,
      ),
      Album(
        id: 'album-folder-2025',
        name: 'photos/2025',
        kind: AlbumKind.folder,
        description: 'Folder-backed collection synced from photos/2025.',
        folderPrefix: 'photos/2025/',
        createdAt: now,
        updatedAt: now,
      ),
    ];

    _repoAlbums[_repos[1].id] = [
      Album(
        id: 'album-pub-smart-favs',
        name: 'Favourites',
        kind: AlbumKind.smart,
        description: 'Starred items across this public repository.',
        smartQuery: const SmartAlbumQuery(favoritesOnly: true),
        createdAt: now,
        updatedAt: now,
      ),
    ];
  }

  @override
  Future<List<RepositoryDescriptor>> listRepositories() async {
    await _ensureSeeded();
    return _repos;
  }

  @override
  Future<List<BranchDescriptor>> listBranches(RepositoryDescriptor repo) async {
    return [
      BranchDescriptor(
        name: repo.defaultBranch,
        headCommitSha: 'head-${repo.id}',
        isDefault: true,
      ),
      const BranchDescriptor(
        name: 'archive-2024',
        headCommitSha: 'archive-2024-head',
        isDefault: false,
      ),
    ];
  }

  @override
  Future<LibrarySnapshot> loadLibrary({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    String mediaRootPath = '',
  }) async {
    await _ensureSeeded();
    final rawItems = _repoItems[repo.id] ?? const <MediaItem>[];
    final filtered = mediaRootPath.isEmpty
        ? List<MediaItem>.from(rawItems)
        : rawItems
              .where((m) => m.path.startsWith('$mediaRootPath/'))
              .toList(growable: false);
    final nonFolderAlbums = List<Album>.from(
      (_repoAlbums[repo.id] ?? const <Album>[]).where(
        (a) => a.kind != AlbumKind.folder,
      ),
    );
    final placeholders = _repoPlaceholderFolders[repo.id] ?? const <String>{};
    final folderNodes = deriveFolderTree(
      mediaPaths: filtered.map((m) => m.path),
      placeholderFolderPaths: placeholders,
    );
    final albums = [...nonFolderAlbums, ...buildFolderAlbums(folderNodes)];
    return LibrarySnapshot(
      repository: repo,
      branch: branch,
      items: filtered,
      albums: albums,
      syncedAt: DateTime.now().toUtc(),
      hasLumesteadFolder: repo.hasLumesteadMetadata,
      placeholderFolders: placeholders.toList()..sort(),
    );
  }

  @override
  Future<Uint8List> fetchMediaBytes({
    required RepositoryDescriptor repo,
    required MediaItem item,
    ThumbnailSize? preferredSize,
  }) async {
    await _ensureSeeded();
    final diskPath = _assetPathByItemId[item.id];
    if (diskPath != null && diskPath.isNotEmpty) {
      final f = File(diskPath);
      if (f.existsSync()) {
        return f.readAsBytesSync();
      }
    }
    return Uint8List(0);
  }

  @override
  Future<void> setFavorite({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required MediaItem item,
    required bool isFavorite,
  }) async {
    _assertWritable();
    final items = _repoItems[repo.id];
    if (items == null) return;
    final idx = items.indexWhere((e) => e.id == item.id);
    if (idx != -1) {
      items[idx] = items[idx].copyWith(isFavorite: isFavorite);
    }
  }

  @override
  Future<({Uri uri, Map<String, String> headers})?> resolveVideoPlaybackSource({
    required RepositoryDescriptor repo,
    required MediaItem item,
  }) async => null;

  @override
  Future<Album> createAlbum({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required String name,
    String description = '',
    List<MediaItem> initialItems = const [],
  }) async {
    _assertWritable();
    final now = DateTime.now().toUtc();
    final album = Album(
      id: 'album-${now.microsecondsSinceEpoch}',
      name: name,
      kind: AlbumKind.curated,
      description: description,
      coverMediaId: initialItems.isNotEmpty ? initialItems.first.id : null,
      memberBlobShas: initialItems
          .map((e) => e.blobSha)
          .toList(growable: false),
      createdAt: now,
      updatedAt: now,
    );
    _repoAlbums.putIfAbsent(repo.id, () => []).insert(0, album);
    return album;
  }

  @override
  Future<void> addToAlbum({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required String albumId,
    required List<MediaItem> items,
  }) async {
    _assertWritable();
    final list = _repoAlbums[repo.id];
    if (list == null) return;
    final idx = list.indexWhere((a) => a.id == albumId);
    if (idx == -1) return;
    final merged = {
      ...list[idx].memberBlobShas,
      ...items.map((e) => e.blobSha),
    };
    list[idx] = list[idx].copyWith(
      memberBlobShas: merged.toList(growable: false),
      updatedAt: DateTime.now().toUtc(),
    );
  }

  @override
  Future<UploadCommitReceipt> uploadBatch({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required List<UploadBatchEntry> entries,
    String? commitMessage,
    void Function(int completed, int total)? onProgress,
  }) async {
    _assertWritable();
    final created = <MediaItem>[];
    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      final item = await uploadMedia(
        repo: repo,
        branch: branch,
        targetPath: entry.targetPath,
        bytes: entry.bytes,
      );
      created.add(item);
      onProgress?.call(i + 1, entries.length);
    }
    return UploadCommitReceipt(
      commitSha: 'fake-commit-${created.length}',
      parentCommitSha: branch.headCommitSha,
      uploadedItems: created,
    );
  }

  @override
  Future<MediaItem> renameItem({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required MediaItem item,
    required String newFileName,
  }) async {
    _assertWritable();
    final items = _repoItems[repo.id];
    if (items == null) return item;
    final idx = items.indexWhere((e) => e.id == item.id);
    if (idx == -1) return item;
    final dir = item.path.contains('/')
        ? item.path.substring(0, item.path.lastIndexOf('/'))
        : '';
    final newPath = dir.isEmpty ? newFileName : '$dir/$newFileName';
    final updated = items[idx].copyWith(
      fileName: newFileName,
      path: newPath,
      title: newFileName.replaceFirst(RegExp(r'\.[^.]+$'), ''),
    );
    items[idx] = updated;
    return updated;
  }

  @override
  Future<List<MediaItem>> moveItems({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required Map<MediaItem, String> destinationPathsByItem,
  }) async {
    _assertWritable();
    final items = _repoItems[repo.id];
    if (items == null) return destinationPathsByItem.keys.toList();
    final moved = <MediaItem>[];
    for (final entry in destinationPathsByItem.entries) {
      final idx = items.indexWhere((e) => e.id == entry.key.id);
      final fileName = entry.value.split('/').last;
      final updated = entry.key.copyWith(
        path: entry.value,
        fileName: fileName,
        title: fileName.replaceFirst(RegExp(r'\.[^.]+$'), ''),
      );
      if (idx != -1) items[idx] = updated;
      moved.add(updated);
    }
    return moved;
  }

  @override
  Future<String> createFolder({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required String folderPath,
  }) async {
    _assertWritable();
    final existing = deriveFolderTree(
      mediaPaths: (_repoItems[repo.id] ?? const []).map((m) => m.path),
      placeholderFolderPaths: _repoPlaceholderFolders[repo.id] ?? const {},
    ).map((n) => n.path);
    final check = MediaValidator.validateFolderPath(
      folderPath,
      existingFolders: existing,
    );
    if (!check.isValid || check.normalizedPath == null) {
      throw StateError(check.errorMessage ?? 'Invalid folder "$folderPath"');
    }
    _repoPlaceholderFolders
        .putIfAbsent(repo.id, () => {})
        .add(check.normalizedPath!);
    return 'fake-folder-${DateTime.now().millisecondsSinceEpoch}';
  }

  @override
  Future<DeleteCommitReceipt> deleteItems({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required List<MediaItem> items,
  }) async {
    _assertWritable();
    final ids = items.map((e) => e.id).toSet();
    _repoItems[repo.id]?.removeWhere((m) => ids.contains(m.id));
    return DeleteCommitReceipt(
      commitSha: 'fake-del-${DateTime.now().millisecondsSinceEpoch}',
      parentCommitSha: branch.headCommitSha,
      deletedItems: List.unmodifiable(items),
    );
  }

  @override
  Future<void> undoDeleteCommit({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required DeleteCommitReceipt receipt,
  }) async {
    _assertWritable();
    final list = _repoItems.putIfAbsent(repo.id, () => []);
    for (final item in receipt.deletedItems) {
      if (!list.any((e) => e.id == item.id)) {
        list.insert(0, item);
      }
    }
  }

  Future<MediaItem> uploadMedia({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required String targetPath,
    required Uint8List bytes,
    bool stripLocationExif = true,
  }) async {
    _assertWritable();
    final sha = 'upload-${bytes.length}-${targetPath.hashCode.abs()}';
    final fileName = targetPath.split('/').last;
    final item = MediaItem(
      id: 'upload-$sha',
      blobSha: sha,
      path: targetPath,
      fileName: fileName,
      title: fileName.replaceFirst(RegExp(r'\.[^.]+$'), ''),
      mediaType: MediaType.image,
      width: 1600,
      height: 1200,
      sizeBytes: bytes.length,
      capturedAt: DateTime.now().toUtc(),
    );
    _repoItems.putIfAbsent(repo.id, () => []).insert(0, item);
    return item;
  }

  void _assertWritable() {
    if (readOnlyPreview) {
      throw StateError('Hosted preview is strictly read-only.');
    }
  }
}
