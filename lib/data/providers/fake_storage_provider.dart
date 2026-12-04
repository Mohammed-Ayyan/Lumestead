import 'dart:convert';

import 'package:flutter/services.dart';

import '../../core/config/app_config.dart';
import '../../core/utils/git_blob_hash.dart';
import '../../domain/models/album.dart';
import '../../domain/models/media_item.dart';
import 'storage_provider.dart';

/// Realistic mock [StorageProvider] backed by bundled CC0 / Public Domain
/// photography & video assets.
///
/// Swapped cleanly for `GitHubStorageProvider` in Phase 2 without modifying UI
/// or view-models.
class FakeStorageProvider implements StorageProvider {
  FakeStorageProvider({
    this.readOnlyPreview = false,
    this.benchmark20k = false,
  });

  final bool readOnlyPreview;
  final bool benchmark20k;

  final List<RepositoryDescriptor> _repos = const [
    RepositoryDescriptor(
      id: 'repo-demo-private',
      owner: 'studio-lumestead',
      name: 'memories-archive',
      defaultBranch: 'main',
      visibility: RepositoryVisibility.privateRepo,
      approxSizeBytes: 428 * 1024 * 1024,
      hasLumesteadMetadata: true,
    ),
    RepositoryDescriptor(
      id: 'repo-demo-public',
      owner: 'studio-lumestead',
      name: 'field-notes-public',
      defaultBranch: 'main',
      visibility: RepositoryVisibility.publicRepo,
      approxSizeBytes: 94 * 1024 * 1024,
      hasLumesteadMetadata: false,
    ),
  ];

  final Map<String, List<MediaItem>> _repoItems = {};
  final Map<String, List<Album>> _repoAlbums = {};
  bool _initialized = false;

  @override
  StorageCapabilities get capabilities => StorageCapabilities(
    providerId: 'demo-local',
    providerLabel: 'Demo Archive (CC0 Local)',
    canWrite: !readOnlyPreview,
    isReadOnlyPreview: readOnlyPreview,
    maxFileSizeBytes: AppConfig.maxUploadFileBytes,
    supportsRangeRequests: true,
  );

  static String? _cachedCatalogJson;

  Future<void> _ensureSeeded() async {
    if (_initialized) return;
    _initialized = true;

    final raw = _cachedCatalogJson ??= await rootBundle.loadString(
      'assets/demo/demo_catalog.json',
    );
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final photosJson = (decoded['photos'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    final videosJson = (decoded['videos'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();

    final allItems = <MediaItem>[];

    for (var i = 0; i < photosJson.length; i++) {
      final p = photosJson[i];
      final captured = DateTime.parse(p['capturedAt'] as String);
      final fileName = p['fileName'] as String;
      final year = captured.year;
      final sha = GitBlobHash.computeGitBlobSha1(
        Uint8List.fromList(utf8.encode('${p['id']}:$fileName')),
      );
      allItems.add(
        MediaItem(
          id: p['id'] as String,
          blobSha: sha,
          path: 'photos/$year/$fileName',
          fileName: fileName,
          title: p['title'] as String,
          mediaType: MediaType.image,
          width: (p['width'] as num).toInt(),
          height: (p['height'] as num).toInt(),
          sizeBytes: (p['sizeBytes'] as num).toInt(),
          capturedAt: captured,
          exif: ExifSummary.fromJson(p),
          isFavorite: i % 5 == 0,
          bundledAssetPath: p['assetPath'] as String,
          license: p['license'] as String?,
          author: p['author'] as String?,
        ),
      );
    }

    for (var i = 0; i < videosJson.length; i++) {
      final v = videosJson[i];
      final captured = DateTime.parse(v['capturedAt'] as String);
      final fileName = v['fileName'] as String;
      final sha = GitBlobHash.computeGitBlobSha1(
        Uint8List.fromList(utf8.encode('${v['id']}:$fileName')),
      );
      allItems.add(
        MediaItem(
          id: v['id'] as String,
          blobSha: sha,
          path: 'videos/${captured.year}/$fileName',
          fileName: fileName,
          title: v['title'] as String,
          mediaType: MediaType.video,
          width: (v['width'] as num).toInt(),
          height: (v['height'] as num).toInt(),
          sizeBytes: (v['sizeBytes'] as num).toInt(),
          capturedAt: captured,
          durationMs: (v['durationMs'] as num?)?.toInt() ?? 7000,
          codec: v['codec'] as String? ?? 'H.264 / MP4',
          isFavorite: i == 0,
          bundledAssetPath: v['assetPath'] as String,
          bundledPosterAssetPath: v['posterAssetPath'] as String?,
          license: v['license'] as String?,
          author: v['author'] as String?,
        ),
      );
    }

    allItems.sort((a, b) => b.capturedAt.compareTo(a.capturedAt));

    final List<MediaItem> primaryItems;
    if (benchmark20k && allItems.isNotEmpty) {
      final base = List<MediaItem>.from(allItems);
      primaryItems = List<MediaItem>.generate(20000, (idx) {
        final tpl = base[idx % base.length];
        return MediaItem(
          id: 'bench-$idx',
          blobSha: idx.toRadixString(16).padLeft(40, '0'),
          path: 'photos/${2020 + (idx % 7)}/bench_${idx}_${tpl.fileName}',
          fileName: 'bench_${idx}_${tpl.fileName}',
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
          bundledAssetPath: tpl.bundledAssetPath,
          bundledPosterAssetPath: tpl.bundledPosterAssetPath,
          license: tpl.license,
          author: tpl.author,
        );
      });
    } else {
      primaryItems = List<MediaItem>.from(allItems);
    }
    final secondaryItems = allItems.take(16).toList();

    _repoItems[_repos[0].id] = primaryItems;
    _repoItems[_repos[1].id] = secondaryItems;

    final now = DateTime.now().toUtc();
    final photoItems = primaryItems
        .where((m) => m.mediaType == MediaType.image)
        .toList();

    _repoAlbums[_repos[0].id] = [
      Album(
        id: 'album-curated-selects',
        name: 'Editorial Selects',
        kind: AlbumKind.curated,
        description:
            'Curated landscapes, light studies, and architectural frames.',
        coverMediaId: photoItems.isNotEmpty ? photoItems.first.id : null,
        memberBlobShas: photoItems
            .take(10)
            .map((e) => e.blobSha)
            .toList(growable: false),
        createdAt: now.subtract(const Duration(days: 60)),
        updatedAt: now,
      ),
      Album(
        id: 'album-curated-horizons',
        name: 'Horizons & Coastlines',
        kind: AlbumKind.curated,
        description: 'Open water, ridge lines, and evening mist.',
        coverMediaId: photoItems.length > 5 ? photoItems[5].id : null,
        memberBlobShas: photoItems
            .skip(5)
            .take(9)
            .map((e) => e.blobSha)
            .toList(growable: false),
        createdAt: now.subtract(const Duration(days: 35)),
        updatedAt: now,
      ),
      Album(
        id: 'album-smart-panoramas',
        name: 'Wide & Panoramas',
        kind: AlbumKind.smart,
        description:
            'Automatically matches wide frames with aspect ratio >= 1.75.',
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
      Album(
        id: 'album-folder-2024',
        name: 'photos/2024',
        kind: AlbumKind.folder,
        description: 'Folder-backed collection synced from photos/2024.',
        folderPrefix: 'photos/2024/',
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
        headCommitSha: 'demo-head-${repo.id}',
        isDefault: true,
      ),
      const BranchDescriptor(
        name: 'archive-2024',
        headCommitSha: 'demo-archive-2024',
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
    final items = List<MediaItem>.from(_repoItems[repo.id] ?? const []);
    final albums = List<Album>.from(_repoAlbums[repo.id] ?? const []);
    return LibrarySnapshot(
      repository: repo,
      branch: branch,
      items: items,
      albums: albums,
      syncedAt: DateTime.now().toUtc(),
      hasLumesteadFolder: repo.hasLumesteadMetadata,
    );
  }

  @override
  Future<Uint8List> fetchMediaBytes({
    required RepositoryDescriptor repo,
    required MediaItem item,
    ThumbnailSize? preferredSize,
  }) async {
    final path = item.bundledAssetPath;
    if (path == null) {
      throw StateError('No bundled asset available for ${item.path}');
    }
    final data = await rootBundle.load(path);
    return data.buffer.asUint8List();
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
    final albums = _repoAlbums[repo.id];
    if (albums == null) return;
    final idx = albums.indexWhere((a) => a.id == albumId);
    if (idx == -1) return;
    final target = albums[idx];
    final merged = {
      ...target.memberBlobShas,
      ...items.map((e) => e.blobSha),
    }.toList(growable: false);
    albums[idx] = target.copyWith(
      memberBlobShas: merged,
      coverMediaId:
          target.coverMediaId ?? (items.isNotEmpty ? items.first.id : null),
      updatedAt: DateTime.now().toUtc(),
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
    final segments = item.path.split('/');
    segments[segments.length - 1] = newFileName;
    final updated = item.copyWith(
      fileName: newFileName,
      path: segments.join('/'),
    );
    items[idx] = updated;
    return updated;
  }

  @override
  Future<void> deleteItems({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required List<MediaItem> items,
  }) async {
    _assertWritable();
    final list = _repoItems[repo.id];
    if (list == null) return;
    final ids = items.map((e) => e.id).toSet();
    list.removeWhere((e) => ids.contains(e.id));
  }

  void _assertWritable() {
    if (readOnlyPreview) {
      throw StateError(
        'Write operations are disabled in read-only preview mode.',
      );
    }
  }
}
