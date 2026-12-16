import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/folders/folder_tree.dart';
import '../../../core/logging/sensitive_redactor.dart';
import '../../../core/security/media_validator.dart';
import '../../../domain/models/album.dart';
import '../../../domain/models/media_item.dart';
import '../../../platform/thumb_cache/thumb_cache.dart';
import '../../../platform/thumb_cache/thumb_cache_mem.dart';
import '../../local/lumestead_database.dart';
import '../github/github_storage_provider.dart';
import '../storage_provider.dart';
import 'google_drive_models.dart';

typedef GoogleAccessTokenProvider = Future<String> Function(
  String accountId, {
  bool forceRefresh,
});

typedef GoogleAccountsLoader = Future<List<GoogleAccountDescriptor>> Function();

typedef GoogleAccountQuotaUpdater = Future<void> Function(
  String accountId,
  DriveQuotaInfo quota,
  GoogleAccountStatus status,
);

/// Google Drive API v3 implementation of [StorageProvider].
///
/// Supports multiple independent Google accounts (`repo.id == 'gdrive:<accountId>'`),
/// paginated retrieval, lazy thumbnail caching, original-quality downloads,
/// resumable uploads, folder creation, rename, move, and trash-based undoable delete.
class GoogleDriveStorageProvider implements StorageProvider {
  GoogleDriveStorageProvider({
    required this._transport,
    required this._tokenProvider,
    required this._accountsLoader,
    this._quotaUpdater,
    this._localDb,
    LocalThumbCache? thumbCache,
    this._pageSize = 100,
    this._maxPages = 50,
  }) : _thumbCache = thumbCache ?? createPlatformThumbCache();

  final GitHubHttpTransport _transport;
  final GoogleAccessTokenProvider _tokenProvider;
  final GoogleAccountsLoader _accountsLoader;
  final GoogleAccountQuotaUpdater? _quotaUpdater;
  final LumesteadLocalDatabase? _localDb;
  final LocalThumbCache _thumbCache;
  final int _pageSize;
  final int _maxPages;

  static const String _driveApiBase = 'https://www.googleapis.com/drive/v3';
  static const String _uploadApiBase =
      'https://www.googleapis.com/upload/drive/v3';
  static const int _resumableChunkBytes = 2 * 1024 * 1024; // 2 MiB chunks

  @override
  StorageCapabilities get capabilities => const StorageCapabilities(
    providerId: 'google_drive',
    providerLabel: 'Google Drive',
    canWrite: true,
    isReadOnlyPreview: false,
    maxFileSizeBytes: 5 * 1024 * 1024 * 1024, // 5 TB Drive limit
    supportsRangeRequests: true,
  );

  static String repoIdForAccount(String accountId) => 'gdrive:$accountId';

  static String accountIdFromRepo(RepositoryDescriptor repo) {
    if (repo.id.startsWith('gdrive:')) {
      return repo.id.substring('gdrive:'.length);
    }
    return repo.id;
  }

  static bool isGoogleDriveRepo(RepositoryDescriptor repo) =>
      repo.id.startsWith('gdrive:');

  static String cacheKeyForAccount(String accountId) =>
      'gdrive:$accountId:drive';

  @override
  Future<List<RepositoryDescriptor>> listRepositories() async {
    final accounts = await _accountsLoader();
    return accounts
        .map(
          (a) => RepositoryDescriptor(
            id: repoIdForAccount(a.accountId),
            owner: a.email,
            name: a.effectiveName,
            defaultBranch: 'drive',
            visibility: RepositoryVisibility.privateRepo,
            approxSizeBytes: a.quota?.usedBytes ?? 0,
            hasLumesteadMetadata: true,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<List<BranchDescriptor>> listBranches(RepositoryDescriptor repo) async {
    return const [
      BranchDescriptor(
        name: 'drive',
        headCommitSha: 'drive-live',
        isDefault: true,
      ),
    ];
  }

  Future<DriveQuotaInfo> fetchQuota(String accountId) async {
    final res = await _authorizedRequest(
      accountId: accountId,
      method: 'GET',
      url: Uri.parse('$_driveApiBase/about?fields=user,storageQuota'),
    );
    final data = jsonDecode(res.bodyText) as Map<String, dynamic>;
    final sq = data['storageQuota'] as Map<String, dynamic>? ?? const {};
    final quota = DriveQuotaInfo(
      usedBytes: int.tryParse('${sq['usage'] ?? 0}') ?? 0,
      limitBytes: int.tryParse('${sq['limit'] ?? 0}') ?? 0,
      usageInDriveBytes: int.tryParse('${sq['usageInDrive'] ?? 0}') ?? 0,
      usageInTrashBytes: int.tryParse('${sq['usageInDriveTrash'] ?? 0}') ?? 0,
    );
    if (_quotaUpdater != null) {
      await _quotaUpdater(
        accountId,
        quota,
        quota.isExhausted
            ? GoogleAccountStatus.quotaExceeded
            : GoogleAccountStatus.connected,
      );
    }
    return quota;
  }

  @override
  Future<LibrarySnapshot> loadLibrary({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    String mediaRootPath = '',
  }) async {
    final accountId = accountIdFromRepo(repo);
    final cacheKey = cacheKeyForAccount(accountId);
    final accounts = await _accountsLoader();
    final account = accounts.cast<GoogleAccountDescriptor?>().firstWhere(
      (a) => a?.accountId == accountId,
      orElse: () => null,
    );
    final accountLabel = account?.email ?? repo.owner;
    final sw = Stopwatch()..start();
    debugPrint(
      SensitiveRedactor.redact(
        '[Lumestead][GDrive] loadStarted account=$accountLabel accountId=$accountId',
      ),
    );

    try {
      // Refresh quota best-effort without failing library load
      unawaited(
        fetchQuota(
          accountId,
        ).catchError((_) => const DriveQuotaInfo(usedBytes: 0, limitBytes: 0)),
      );

      final folderNamesById = <String, String>{};
      final folderParentsById = <String, String?>{};
      final rawMedia = <Map<String, dynamic>>[];

      String? pageToken;
      final seenPageTokens = <String>{};
      var page = 0;
      var totalRawFiles = 0;
      do {
        const query =
            "trashed = false and (mimeType = 'application/vnd.google-apps.folder' or mimeType contains 'image/' or mimeType contains 'video/')";
        final uri = Uri.parse('$_driveApiBase/files').replace(
          queryParameters: {
            'q': query,
            'spaces': 'drive',
            'pageSize': '$_pageSize',
            'supportsAllDrives': 'true',
            'includeItemsFromAllDrives': 'true',
            'fields': 'nextPageToken,files(id,name,mimeType,size,parents,createdTime,modifiedTime,thumbnailLink,webViewLink,imageMediaMetadata,videoMediaMetadata,appProperties,md5Checksum)',
            if (pageToken != null && pageToken.isNotEmpty)
              'pageToken': pageToken,
          },
        );
        final res = await _authorizedRequest(
          accountId: accountId,
          method: 'GET',
          url: uri,
        );
        final body = jsonDecode(res.bodyText) as Map<String, dynamic>;
        final files = (body['files'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>();
        totalRawFiles += files.length;
        for (final f in files) {
          final mime = (f['mimeType'] as String? ?? '').toLowerCase();
          final name = f['name'] as String? ?? '';
          if (mime == 'application/vnd.google-apps.folder') {
            final fid = f['id'] as String;
            folderNamesById[fid] = name.isEmpty ? 'Folder' : name;
            final parents = (f['parents'] as List<dynamic>? ?? const [])
                .cast<String>();
            folderParentsById[fid] = parents.isNotEmpty ? parents.first : null;
          } else if (mime != 'image/x-icon' &&
              (mime.startsWith('image/') ||
                  mime.startsWith('video/') ||
                  MediaValidator.isSupportedMediaPath(name))) {
            rawMedia.add(f);
          }
        }
        final nextToken = body['nextPageToken'] as String?;
        page++;
        debugPrint(
          SensitiveRedactor.redact(
            '[Lumestead][GDrive] account=$accountLabel endpoint=/drive/v3/files page=$page status=${res.statusCode} rawFiles=${files.length} hasNext=${nextToken != null}',
          ),
        );
        if (nextToken == null ||
            nextToken.isEmpty ||
            !seenPageTokens.add(nextToken)) {
          break;
        }
        pageToken = nextToken;
      } while (page < _maxPages);

      String resolveFolderPath(String? folderId) {
        if (folderId == null || !folderNamesById.containsKey(folderId)) {
          return '';
        }
        final parts = <String>[];
        final seen = <String>{};
        String? curr = folderId;
        while (curr != null &&
            folderNamesById.containsKey(curr) &&
            !seen.contains(curr)) {
          seen.add(curr);
          parts.add(folderNamesById[curr]!);
          curr = folderParentsById[curr];
        }
        return parts.reversed.join('/');
      }

      final items = <MediaItem>[];
      for (final f in rawMedia) {
        final id = f['id'] as String;
        final name = f['name'] as String? ?? 'unnamed';
        final mime = f['mimeType'] as String? ?? '';
        final isVideo = mime.startsWith('video/');
        final parents = (f['parents'] as List<dynamic>? ?? const [])
            .cast<String>();
        final folderPath = parents.isNotEmpty
            ? resolveFolderPath(parents.first)
            : '';
        final relPath = folderPath.isEmpty ? name : '$folderPath/$name';

        if (mediaRootPath.isNotEmpty &&
            !relPath.startsWith('$mediaRootPath/') &&
            relPath != mediaRootPath) {
          continue;
        }

        final imgMeta =
            f['imageMediaMetadata'] as Map<String, dynamic>? ?? const {};
        final vidMeta =
            f['videoMediaMetadata'] as Map<String, dynamic>? ?? const {};
        final width =
            (imgMeta['width'] as num?)?.toInt() ??
            (vidMeta['width'] as num?)?.toInt() ??
            0;
        final height =
            (imgMeta['height'] as num?)?.toInt() ??
            (vidMeta['height'] as num?)?.toInt() ??
            0;
        final durationMs = (vidMeta['durationMillis'] != null)
            ? int.tryParse('${vidMeta['durationMillis']}')
            : null;
        final appProps =
            f['appProperties'] as Map<String, dynamic>? ?? const {};
        final isFavorite = appProps['lumesteadFavorite'] == 'true';
        final capturedRaw =
            (imgMeta['time'] as String?) ??
            (f['createdTime'] as String?) ??
            (f['modifiedTime'] as String?);
        final capturedAt = _parseDriveDate(capturedRaw);

        items.add(
          MediaItem(
            id: 'gdrive:$accountId:$id',
            blobSha: id, // Store Drive fileId in blobSha for provider ops
            path: relPath,
            fileName: name,
            title: _stripExtension(name),
            mediaType: isVideo ? MediaType.video : MediaType.image,
            width: width,
            height: height,
            sizeBytes: int.tryParse('${f['size'] ?? 0}') ?? 0,
            capturedAt: capturedAt,
            durationMs: durationMs,
            codec: isVideo ? mime : null,
            exif: imgMeta.isNotEmpty
                ? ExifSummary(
                    cameraMake: imgMeta['cameraMake'] as String?,
                    cameraModel: imgMeta['cameraModel'] as String?,
                    lensModel: imgMeta['lens'] as String?,
                    focalLengthMm: (imgMeta['focalLength'] as num?)?.toDouble(),
                    aperture: (imgMeta['aperture'] as num?)?.toDouble(),
                    iso: (imgMeta['isoSpeed'] as num?)?.toInt(),
                    hasGpsLocation: imgMeta['location'] != null,
                  )
                : null,
            isFavorite: isFavorite,
            providerId: 'google_drive',
            accountId: accountId,
            accountLabel: accountLabel,
            thumbnailUrl: f['thumbnailLink'] as String?,
            webViewUrl: f['webViewLink'] as String?,
          ),
        );
      }

      final placeholderFolders =
          folderNamesById.keys
              .map(resolveFolderPath)
              .where((p) => p.isNotEmpty)
              .toSet()
              .toList()
            ..sort();

      final folderNodes = deriveFolderTree(
        mediaPaths: items.map((e) => e.path),
        placeholderFolderPaths: placeholderFolders,
      );
      final albums = buildFolderAlbums(folderNodes);

      final imgCount = items.where((m) => !m.isVideo).length;
      final vidCount = items.where((m) => m.isVideo).length;
      sw.stop();
      debugPrint(
        SensitiveRedactor.redact(
          '[Lumestead][GDrive] summary account=$accountLabel pages=$page rawFiles=$totalRawFiles folders=${folderNamesById.length} images=$imgCount videos=$vidCount libraryItems=${items.length} durationMs=${sw.elapsedMilliseconds}',
        ),
      );

      final snapshot = LibrarySnapshot(
        repository: repo,
        branch: branch,
        items: items,
        albums: albums,
        syncedAt: DateTime.now().toUtc(),
        hasLumesteadFolder: false,
        placeholderFolders: placeholderFolders,
      );

      if (_localDb != null) {
        await _localDb.saveLibrarySnapshot(
          cacheKey: cacheKey,
          etag: 'gdrive-${snapshot.syncedAt.millisecondsSinceEpoch}',
          snapshot: snapshot,
        );
      }
      return snapshot;
    } on GoogleDriveStorageException {
      rethrow;
    } catch (e) {
      if (_localDb != null) {
        final cached = await _localDb.loadLibrarySnapshot(
          cacheKey: cacheKey,
          repo: repo,
          branch: branch,
        );
        if (cached != null) {
          return cached;
        }
      }
      throw GoogleDriveStorageException(
        'Unable to sync Google Drive for $accountLabel: $e',
        accountId: accountId,
      );
    }
  }

  @override
  Future<Uint8List> fetchMediaBytes({
    required RepositoryDescriptor repo,
    required MediaItem item,
    ThumbnailSize? preferredSize,
  }) async {
    final accountId = item.accountId ?? accountIdFromRepo(repo);
    final fileId = item.blobSha;
    final edge = preferredSize?.maxEdgePx ?? 0;
    final cacheId = 'gdrive_${accountId}_$fileId';

    final cached = await _thumbCache.get(cacheId, edge);
    if (cached != null) return cached;

    if (preferredSize != null &&
        item.thumbnailUrl != null &&
        item.thumbnailUrl!.isNotEmpty) {
      final sizedUrl = _sizedThumbnailUrl(
        item.thumbnailUrl!,
        preferredSize.maxEdgePx,
      );
      try {
        final res = await _authorizedRequest(
          accountId: accountId,
          method: 'GET',
          url: Uri.parse(sizedUrl),
        );
        if (res.bodyBytes.isNotEmpty) {
          await _thumbCache.put(cacheId, edge, res.bodyBytes);
          return res.bodyBytes;
        }
      } catch (e) {
        debugPrint(
          SensitiveRedactor.redact(
            '[Lumestead][GDrive] thumbnailLink failed for ${item.fileName} ($accountId): $e',
          ),
        );
        // Fallback to alt=media below when thumbnailLink expires.
      }
    }

    final mediaUri = Uri.parse('$_driveApiBase/files/$fileId?alt=media');
    final res = await _authorizedRequest(
      accountId: accountId,
      method: 'GET',
      url: mediaUri,
    );
    await _thumbCache.put(cacheId, edge, res.bodyBytes);
    return res.bodyBytes;
  }

  @override
  Future<({Uri uri, Map<String, String> headers})?> resolveVideoPlaybackSource({
    required RepositoryDescriptor repo,
    required MediaItem item,
  }) async {
    final accountId = item.accountId ?? accountIdFromRepo(repo);
    final token = await _tokenProvider(accountId, forceRefresh: false);
    return (
      uri: Uri.parse('$_driveApiBase/files/${item.blobSha}?alt=media'),
      headers: {'Authorization': 'Bearer $token'},
    );
  }

  @override
  Future<void> setFavorite({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required MediaItem item,
    required bool isFavorite,
  }) async {
    final accountId = item.accountId ?? accountIdFromRepo(repo);
    await _authorizedRequest(
      accountId: accountId,
      method: 'PATCH',
      url: Uri.parse('$_driveApiBase/files/${item.blobSha}'),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({
        'appProperties': {'lumesteadFavorite': isFavorite ? 'true' : 'false'},
      }),
    );
  }

  @override
  Future<Album> createAlbum({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required String name,
    String description = '',
    List<MediaItem> initialItems = const [],
  }) async {
    final folderPath = await createFolder(
      repo: repo,
      branch: branch,
      folderPath: name,
    );
    final now = DateTime.now().toUtc();
    return Album(
      id: 'folder:$folderPath',
      name: name,
      kind: AlbumKind.folder,
      description: description,
      folderPrefix: '$folderPath/',
      memberBlobShas: [for (final i in initialItems) i.blobSha],
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<void> addToAlbum({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required String albumId,
    required List<MediaItem> items,
  }) async {
    final folderName = albumId.startsWith('folder:')
        ? albumId.substring('folder:'.length)
        : albumId;
    await moveItems(
      repo: repo,
      branch: branch,
      destinationPathsByItem: {
        for (final item in items) item: '$folderName/${item.fileName}',
      },
    );
  }

  Future<bool> hasDuplicateInFolder({
    required String accountId,
    required String? folderId,
    required String fileName,
    required int sizeBytes,
  }) async {
    final escapedName = fileName.replaceAll("'", "\\'");
    final parentClause = folderId != null
        ? "'$folderId' in parents and "
        : "'root' in parents and ";
    final uri = Uri.parse('$_driveApiBase/files').replace(
      queryParameters: {
        'q': "${parentClause}name = '$escapedName' and trashed = false",
        'fields': 'files(id,name,size)',
        'pageSize': '10',
      },
    );
    final res = await _authorizedRequest(
      accountId: accountId,
      method: 'GET',
      url: uri,
    );
    final files =
        (jsonDecode(res.bodyText) as Map<String, dynamic>)['files']
            as List<dynamic>? ??
        const [];
    for (final f in files.cast<Map<String, dynamic>>()) {
      final existingSize = int.tryParse('${f['size'] ?? 0}') ?? 0;
      if (existingSize == sizeBytes) return true;
    }
    return false;
  }

  @override
  Future<UploadCommitReceipt> uploadBatch({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required List<UploadBatchEntry> entries,
    String? commitMessage,
    void Function(int completed, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final accountId = accountIdFromRepo(repo);
    final accounts = await _accountsLoader();
    final account = accounts.cast<GoogleAccountDescriptor?>().firstWhere(
      (a) => a?.accountId == accountId,
      orElse: () => null,
    );
    final uploaded = <MediaItem>[];

    for (var i = 0; i < entries.length; i++) {
      if (isCancelled != null && isCancelled()) {
        throw const GoogleDriveStorageException(
          'Upload cancelled by user.',
          reason: 'cancelled',
        );
      }
      final entry = entries[i];
      final parts = entry.targetPath.split('/');
      final fileName = parts.last;
      final folderPath = parts.length > 1
          ? parts.sublist(0, parts.length - 1).join('/')
          : '';
      final parentId = folderPath.isNotEmpty
          ? await _ensureFolderHierarchy(accountId, folderPath)
          : null;

      final isDup = await hasDuplicateInFolder(
        accountId: accountId,
        folderId: parentId,
        fileName: fileName,
        sizeBytes: entry.bytes.length,
      );
      if (isDup) {
        onProgress?.call(i + 1, entries.length);
        continue;
      }

      final mimeType = _mimeTypeForFileName(fileName, entry.isVideo);
      final sessionRes = await _authorizedRequest(
        accountId: accountId,
        method: 'POST',
        url: Uri.parse(
          '$_uploadApiBase/files?uploadType=resumable&fields=id,name,mimeType,size,createdTime,thumbnailLink,webViewLink',
        ),
        headers: {
          'Content-Type': 'application/json; charset=UTF-8',
          'X-Upload-Content-Type': mimeType,
          'X-Upload-Content-Length': '${entry.bytes.length}',
        },
        body: jsonEncode({
          'name': fileName,
          if (parentId != null) 'parents': [parentId],
        }),
      );

      final uploadUrl =
          sessionRes.headers['location'] ??
          '$_uploadApiBase/files?uploadType=media';

      HttpResponseData finalRes;
      if (entry.bytes.length <= _resumableChunkBytes) {
        finalRes = await _sendWithRetry(
          accountId: accountId,
          method: 'PUT',
          url: Uri.parse(uploadUrl),
          headers: {
            'Content-Type': mimeType,
            'Content-Length': '${entry.bytes.length}',
          },
          body: entry.bytes,
        );
      } else {
        finalRes = await _uploadInChunks(
          accountId: accountId,
          uploadUri: Uri.parse(uploadUrl),
          bytes: entry.bytes,
          mimeType: mimeType,
          isCancelled: isCancelled,
        );
      }

      final created = jsonDecode(finalRes.bodyText) as Map<String, dynamic>;
      final createdId = created['id'] as String? ?? 'gdrive-$i';
      uploaded.add(
        MediaItem(
          id: 'gdrive:$accountId:$createdId',
          blobSha: createdId,
          path: entry.targetPath,
          fileName: fileName,
          title: _stripExtension(fileName),
          mediaType: entry.isVideo ? MediaType.video : MediaType.image,
          width: entry.width,
          height: entry.height,
          sizeBytes: entry.bytes.length,
          capturedAt: entry.capturedAt ?? DateTime.now().toUtc(),
          providerId: 'google_drive',
          accountId: accountId,
          accountLabel: account?.email ?? repo.owner,
          thumbnailUrl: created['thumbnailLink'] as String?,
          webViewUrl: created['webViewLink'] as String?,
        ),
      );
      onProgress?.call(i + 1, entries.length);
    }

    return UploadCommitReceipt(
      commitSha: 'gdrive-upload-${DateTime.now().millisecondsSinceEpoch}',
      parentCommitSha: 'drive-live',
      uploadedItems: uploaded,
    );
  }

  Future<HttpResponseData> _uploadInChunks({
    required String accountId,
    required Uri uploadUri,
    required Uint8List bytes,
    required String mimeType,
    bool Function()? isCancelled,
  }) async {
    final total = bytes.length;
    var offset = 0;
    late HttpResponseData lastRes;

    while (offset < total) {
      if (isCancelled != null && isCancelled()) {
        throw const GoogleDriveStorageException(
          'Upload cancelled by user.',
          reason: 'cancelled',
        );
      }
      final end = (offset + _resumableChunkBytes < total)
          ? offset + _resumableChunkBytes
          : total;
      final chunk = Uint8List.sublistView(bytes, offset, end);
      lastRes = await _sendWithRetry(
        accountId: accountId,
        method: 'PUT',
        url: uploadUri,
        headers: {
          'Content-Type': mimeType,
          'Content-Length': '${chunk.length}',
          'Content-Range': 'bytes $offset-${end - 1}/$total',
        },
        body: chunk,
        acceptedStatuses: const {200, 201, 308},
      );
      offset = end;
    }
    return lastRes;
  }

  @override
  Future<MediaItem> renameItem({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required MediaItem item,
    required String newFileName,
  }) async {
    final accountId = item.accountId ?? accountIdFromRepo(repo);
    await _authorizedRequest(
      accountId: accountId,
      method: 'PATCH',
      url: Uri.parse('$_driveApiBase/files/${item.blobSha}'),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({'name': newFileName}),
    );
    final slash = item.path.lastIndexOf('/');
    final newPath = slash == -1
        ? newFileName
        : '${item.path.substring(0, slash)}/$newFileName';
    return item.copyWith(
      fileName: newFileName,
      path: newPath,
      title: _stripExtension(newFileName),
    );
  }

  @override
  Future<List<MediaItem>> moveItems({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required Map<MediaItem, String> destinationPathsByItem,
  }) async {
    final accountId = accountIdFromRepo(repo);
    final updated = <MediaItem>[];

    for (final entry in destinationPathsByItem.entries) {
      final item = entry.key;
      final destPath = entry.value;
      final parts = destPath.split('/');
      final newFileName = parts.last;
      final destFolderPath = parts.length > 1
          ? parts.sublist(0, parts.length - 1).join('/')
          : '';
      final newParentId = destFolderPath.isNotEmpty
          ? await _ensureFolderHierarchy(accountId, destFolderPath)
          : 'root';

      final metaRes = await _authorizedRequest(
        accountId: accountId,
        method: 'GET',
        url: Uri.parse('$_driveApiBase/files/${item.blobSha}?fields=parents'),
      );
      final oldParents =
          ((jsonDecode(metaRes.bodyText) as Map<String, dynamic>)['parents']
                      as List<dynamic>? ??
                  const [])
              .cast<String>()
              .join(',');

      final patchUri = Uri.parse('$_driveApiBase/files/${item.blobSha}')
          .replace(
            queryParameters: {
              'addParents': newParentId,
              if (oldParents.isNotEmpty) 'removeParents': oldParents,
            },
          );
      await _authorizedRequest(
        accountId: accountId,
        method: 'PATCH',
        url: patchUri,
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({'name': newFileName}),
      );

      updated.add(
        item.copyWith(
          path: destPath,
          fileName: newFileName,
          title: _stripExtension(newFileName),
        ),
      );
    }

    return updated;
  }

  @override
  Future<String> createFolder({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required String folderPath,
  }) async {
    final accountId = accountIdFromRepo(repo);
    await _ensureFolderHierarchy(accountId, folderPath);
    return folderPath;
  }

  @override
  Future<DeleteCommitReceipt> deleteItems({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required List<MediaItem> items,
  }) async {
    for (final item in items) {
      final accountId = item.accountId ?? accountIdFromRepo(repo);
      await _authorizedRequest(
        accountId: accountId,
        method: 'PATCH',
        url: Uri.parse('$_driveApiBase/files/${item.blobSha}'),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({'trashed': true}),
      );
    }
    return DeleteCommitReceipt(
      commitSha: 'gdrive-trash-${DateTime.now().millisecondsSinceEpoch}',
      parentCommitSha: 'drive-live',
      deletedItems: items,
    );
  }

  @override
  Future<void> undoDeleteCommit({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required DeleteCommitReceipt receipt,
  }) async {
    for (final item in receipt.deletedItems) {
      final accountId = item.accountId ?? accountIdFromRepo(repo);
      await _authorizedRequest(
        accountId: accountId,
        method: 'PATCH',
        url: Uri.parse('$_driveApiBase/files/${item.blobSha}'),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({'trashed': false}),
      );
    }
  }

  Future<String> _ensureFolderHierarchy(
    String accountId,
    String folderPath,
  ) async {
    final segments = folderPath
        .split('/')
        .where((s) => s.trim().isNotEmpty)
        .toList();
    var parentId = 'root';
    for (final seg in segments) {
      final escaped = seg.replaceAll("'", "\\'");
      final queryUri = Uri.parse('$_driveApiBase/files').replace(
        queryParameters: {
          'q':
              "'$parentId' in parents and name = '$escaped' and mimeType = 'application/vnd.google-apps.folder' and trashed = false",
          'fields': 'files(id,name)',
          'pageSize': '1',
        },
      );
      final res = await _authorizedRequest(
        accountId: accountId,
        method: 'GET',
        url: queryUri,
      );
      final files =
          (jsonDecode(res.bodyText) as Map<String, dynamic>)['files']
              as List<dynamic>? ??
          const [];
      if (files.isNotEmpty) {
        parentId = (files.first as Map<String, dynamic>)['id'] as String;
      } else {
        final createRes = await _authorizedRequest(
          accountId: accountId,
          method: 'POST',
          url: Uri.parse('$_driveApiBase/files'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'name': seg,
            'mimeType': 'application/vnd.google-apps.folder',
            'parents': [parentId],
          }),
        );
        final created = jsonDecode(createRes.bodyText) as Map<String, dynamic>;
        parentId = created['id'] as String;
      }
    }
    return parentId;
  }

  Future<HttpResponseData> _authorizedRequest({
    required String accountId,
    required String method,
    required Uri url,
    Map<String, String> headers = const {},
    Object? body,
  }) async {
    return _sendWithRetry(
      accountId: accountId,
      method: method,
      url: url,
      headers: headers,
      body: body,
    );
  }

  Future<HttpResponseData> _sendWithRetry({
    required String accountId,
    required String method,
    required Uri url,
    Map<String, String> headers = const {},
    Object? body,
    Set<int> acceptedStatuses = const {200, 201, 204},
  }) async {
    var forceRefresh = false;
    for (var attempt = 0; attempt < 3; attempt++) {
      final token = await _tokenProvider(accountId, forceRefresh: forceRefresh);
      final mergedHeaders = <String, String>{
        ...headers,
        'Authorization': 'Bearer $token',
      };

      try {
        final res = await _transport
            .send(method: method, url: url, headers: mergedHeaders, body: body)
            .timeout(const Duration(seconds: 25));
        if (acceptedStatuses.contains(res.statusCode) ||
            (res.statusCode >= 200 && res.statusCode < 300)) {
          return res;
        }
        if (res.statusCode == 401 && !forceRefresh) {
          forceRefresh = true;
          continue;
        }
        if (res.statusCode == 429 || res.statusCode >= 500) {
          await Future<void>.delayed(
            Duration(milliseconds: 250 * (attempt + 1)),
          );
          continue;
        }
        throw _parseDriveError(res, accountId);
      } on GoogleDriveStorageException {
        rethrow;
      } catch (e) {
        if (attempt == 2) {
          throw GoogleDriveStorageException(
            'Network error communicating with Google Drive: $e',
            accountId: accountId,
          );
        }
        await Future<void>.delayed(Duration(milliseconds: 200 * (attempt + 1)));
      }
    }
    throw GoogleDriveStorageException(
      'Google Drive request failed after retries.',
      accountId: accountId,
    );
  }

  GoogleDriveStorageException _parseDriveError(
    HttpResponseData res,
    String accountId,
  ) {
    String? reason;
    String message = 'Google Drive request failed (${res.statusCode}).';
    try {
      final map = jsonDecode(res.bodyText) as Map<String, dynamic>;
      final err = map['error'] as Map<String, dynamic>?;
      if (err != null) {
        message = err['message'] as String? ?? message;
        final errors = err['errors'] as List<dynamic>?;
        if (errors != null && errors.isNotEmpty) {
          reason = (errors.first as Map<String, dynamic>)['reason'] as String?;
        }
      }
    } catch (_) {}

    if (reason == 'storageQuotaExceeded' || reason == 'quotaExceeded') {
      message = 'This Google account has run out of storage. Free up space or select another account.';
    } else if (res.statusCode == 401) {
      reason = 'authExpired';
      message = 'Google Drive session expired. Reconnect this account.';
    }
    return GoogleDriveStorageException(
      message,
      statusCode: res.statusCode,
      reason: reason,
      accountId: accountId,
    );
  }

  static String _sizedThumbnailUrl(String url, int px) {
    final idx = url.lastIndexOf('=s');
    if (idx != -1) {
      return '${url.substring(0, idx)}=s$px';
    }
    return url;
  }

  static DateTime _parseDriveDate(String? raw) {
    if (raw == null || raw.isEmpty) return DateTime.now().toUtc();
    // EXIF format "YYYY:MM:DD HH:MM:SS" or ISO-8601
    final exifFixed = raw.replaceFirstMapped(
      RegExp(r'^(\d{4}):(\d{2}):(\d{2})'),
      (m) => '${m[1]}-${m[2]}-${m[3]}',
    );
    return DateTime.tryParse(exifFixed)?.toUtc() ?? DateTime.now().toUtc();
  }

  static String _stripExtension(String name) {
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
  }

  static String _mimeTypeForFileName(String name, bool isVideo) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.heic') || lower.endsWith('.heif')) return 'image/heic';
    if (lower.endsWith('.mp4') || lower.endsWith('.m4v')) return 'video/mp4';
    if (lower.endsWith('.mov')) return 'video/quicktime';
    if (lower.endsWith('.webm')) return 'video/webm';
    return isVideo ? 'video/mp4' : 'image/jpeg';
  }
}
