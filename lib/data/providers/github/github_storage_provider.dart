import 'dart:convert';
import 'dart:typed_data';

import '../../../core/config/app_config.dart';
import '../../../core/logging/sensitive_redactor.dart';
import '../../../core/security/media_validator.dart';
import '../../../domain/models/album.dart';
import '../../../domain/models/media_item.dart';
import '../../metadata/lumestead_metadata_codec.dart';
import '../storage_provider.dart';
import 'rate_limit_policy.dart';

class HttpResponseData {
  const HttpResponseData({
    required this.statusCode,
    required this.bodyBytes,
    this.headers = const {},
  });

  final int statusCode;
  final Uint8List bodyBytes;
  final Map<String, String> headers;

  String get bodyText => utf8.decode(bodyBytes, allowMalformed: true);
  dynamic get jsonBody => jsonDecode(bodyText);
}

abstract interface class GitHubHttpTransport {
  Future<HttpResponseData> send({
    required String method,
    required Uri url,
    required Map<String, String> headers,
    Object? body,
  });
}

class GitHubStorageException implements Exception {
  GitHubStorageException(this.statusCode, String rawMessage)
    : message = SensitiveRedactor.redact(rawMessage);

  final int statusCode;
  final String message;

  @override
  String toString() => 'GitHubStorageException($statusCode): $message';
}

/// Concrete [StorageProvider] backed by GitHub REST & Git Database APIs.
///
/// Enforces:
/// - Conditional ETag caching (`If-None-Match`)
/// - Automatic non-recursive subtree traversal when `truncated: true`
/// - Non-forced Git Database API commits with 3x LWW conflict retry
/// - Strict read-only guard when `readOnlyPreview` is enabled
class GitHubStorageProvider implements StorageProvider {
  GitHubStorageProvider({
    required this._transport,
    required this._tokenProvider,
    this.readOnlyPreview = false,
    this.actorId = 'lumestead-client',
    this.rateLimitPolicy = const RateLimitPolicy(),
  });

  final GitHubHttpTransport _transport;
  final Future<String?> Function() _tokenProvider;
  final bool readOnlyPreview;
  final String actorId;
  final RateLimitPolicy rateLimitPolicy;

  final Map<String, String> _etagCache = {};
  final Map<String, LibrarySnapshot> _snapshotCache = {};

  static const _apiBase = 'https://api.github.com';

  @override
  StorageCapabilities get capabilities => StorageCapabilities(
    providerId: 'github',
    providerLabel: 'GitHub Repository Storage',
    canWrite: !readOnlyPreview,
    isReadOnlyPreview: readOnlyPreview,
    maxFileSizeBytes: AppConfig.maxUploadFileBytes,
    supportsRangeRequests: true,
  );

  @override
  Future<List<RepositoryDescriptor>> listRepositories() async {
    final resp = await _requestJson(
      method: 'GET',
      path: '/user/repos?per_page=100&sort=updated',
    );
    final list = resp.jsonBody as List<dynamic>;
    return list
        .map((raw) {
          final m = raw as Map<String, dynamic>;
          final owner = (m['owner'] as Map<String, dynamic>)['login'] as String;
          final isPrivate = m['private'] as bool? ?? true;
          final sizeKb = (m['size'] as num?)?.toInt() ?? 0;
          return RepositoryDescriptor(
            id: '${m['id']}',
            owner: owner,
            name: m['name'] as String,
            defaultBranch: m['default_branch'] as String? ?? 'main',
            visibility: isPrivate
                ? RepositoryVisibility.privateRepo
                : RepositoryVisibility.publicRepo,
            approxSizeBytes: sizeKb * 1024,
          );
        })
        .toList(growable: false);
  }

  @override
  Future<List<BranchDescriptor>> listBranches(RepositoryDescriptor repo) async {
    final resp = await _requestJson(
      method: 'GET',
      path: '/repos/${repo.owner}/${repo.name}/branches?per_page=100',
    );
    final list = resp.jsonBody as List<dynamic>;
    return list
        .map((raw) {
          final m = raw as Map<String, dynamic>;
          final commit = m['commit'] as Map<String, dynamic>;
          final name = m['name'] as String;
          return BranchDescriptor(
            name: name,
            headCommitSha: commit['sha'] as String,
            isDefault: name == repo.defaultBranch,
          );
        })
        .toList(growable: false);
  }

  @override
  Future<LibrarySnapshot> loadLibrary({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    String mediaRootPath = '',
  }) async {
    final cacheKey = '${repo.fullName}@${branch.name}:$mediaRootPath';
    final etag = _etagCache[cacheKey];

    final treeUrl = Uri.parse(
      '$_apiBase/repos/${repo.owner}/${repo.name}/git/trees/${branch.headCommitSha}?recursive=1',
    );
    final resp = await _sendWithRateLimit(
      method: 'GET',
      url: treeUrl,
      extraHeaders: {'If-None-Match': ?etag},
    );

    if (resp.statusCode == 304 && _snapshotCache.containsKey(cacheKey)) {
      return _snapshotCache[cacheKey]!;
    }
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw GitHubStorageException(resp.statusCode, resp.bodyText);
    }

    final nextEtag = resp.headers['etag'] ?? resp.headers['ETag'];
    if (nextEtag != null) {
      _etagCache[cacheKey] = nextEtag;
    }

    final treeMap = resp.jsonBody as Map<String, dynamic>;
    final truncated = treeMap['truncated'] as bool? ?? false;
    final entries = truncated
        ? await _traverseSubtrees(repo, branch.headCommitSha)
        : (treeMap['tree'] as List<dynamic>).cast<Map<String, dynamic>>();

    final hasLumestead = entries.any(
      (e) => (e['path'] as String? ?? '').startsWith('.lumestead/'),
    );

    final favShas = await _loadFavoriteShas(repo, branch, entries);
    final albums = await _loadAlbums(repo, branch, entries);

    final normalizedRoot =
        MediaValidator.normalizeRepoPath(mediaRootPath) ?? '';
    final items = <MediaItem>[];
    for (final entry in entries) {
      if (entry['type'] != 'blob') continue;
      final path = entry['path'] as String? ?? '';
      if (path.startsWith('.lumestead/')) continue;
      if (normalizedRoot.isNotEmpty && !path.startsWith('$normalizedRoot/')) {
        continue;
      }
      if (!MediaValidator.isSupportedMediaPath(path)) continue;

      final sha = entry['sha'] as String;
      final fileName = path.split('/').last;
      final ext = fileName.split('.').last.toLowerCase();
      final isVideo = MediaValidator.allowedVideoExtensions.contains(ext);
      items.add(
        MediaItem(
          id: sha,
          blobSha: sha,
          path: path,
          fileName: fileName,
          title: fileName.replaceFirst(RegExp(r'\.[^.]+$'), ''),
          mediaType: isVideo ? MediaType.video : MediaType.image,
          width: 0,
          height: 0,
          sizeBytes: (entry['size'] as num?)?.toInt() ?? 0,
          capturedAt: DateTime.now().toUtc(),
          isFavorite: favShas.contains(sha),
        ),
      );
    }

    final snapshot = LibrarySnapshot(
      repository: repo,
      branch: branch,
      items: items,
      albums: albums,
      syncedAt: DateTime.now().toUtc(),
      hasLumesteadFolder: hasLumestead,
    );
    _snapshotCache[cacheKey] = snapshot;
    return snapshot;
  }

  /// Fallback breadth-first non-recursive traversal when GitHub truncates
  /// a recursive tree (>100,000 entries or >7 MB payload).
  Future<List<Map<String, dynamic>>> _traverseSubtrees(
    RepositoryDescriptor repo,
    String rootSha,
  ) async {
    final result = <Map<String, dynamic>>[];
    final queue = <({String sha, String prefix})>[(sha: rootSha, prefix: '')];

    while (queue.isNotEmpty) {
      final current = queue.removeAt(0);
      final resp = await _requestJson(
        method: 'GET',
        path: '/repos/${repo.owner}/${repo.name}/git/trees/${current.sha}',
      );
      final map = resp.jsonBody as Map<String, dynamic>;
      final nodes = (map['tree'] as List<dynamic>).cast<Map<String, dynamic>>();
      for (final node in nodes) {
        final name = node['path'] as String;
        final fullPath = current.prefix.isEmpty
            ? name
            : '${current.prefix}/$name';
        if (node['type'] == 'tree') {
          queue.add((sha: node['sha'] as String, prefix: fullPath));
        } else {
          result.add({...node, 'path': fullPath});
        }
      }
    }
    return result;
  }

  Future<Set<String>> _loadFavoriteShas(
    RepositoryDescriptor repo,
    BranchDescriptor branch,
    List<Map<String, dynamic>> entries,
  ) async {
    final favEntry = entries
        .where((e) => e['path'] == '.lumestead/favorites.json')
        .firstOrNull;
    if (favEntry == null) return const {};
    final raw = await _fetchBlobUtf8(repo, favEntry['sha'] as String);
    final doc = FavoritesDocument.fromJsonString(raw);
    return doc.entries.entries
        .where((e) => e.value.state == MembershipState.active)
        .map((e) => e.key)
        .toSet();
  }

  Future<List<Album>> _loadAlbums(
    RepositoryDescriptor repo,
    BranchDescriptor branch,
    List<Map<String, dynamic>> entries,
  ) async {
    final albumEntries = entries.where((e) {
      final p = e['path'] as String? ?? '';
      return p.startsWith('.lumestead/albums/') && p.endsWith('.json');
    });
    final albums = <Album>[];
    for (final entry in albumEntries) {
      final raw = await _fetchBlobUtf8(repo, entry['sha'] as String);
      final doc = AlbumDocument.fromJsonString(raw);
      if (doc.deleted) continue;
      albums.add(
        Album(
          id: doc.id,
          name: doc.name,
          kind: AlbumKind.curated,
          description: doc.description,
          coverMediaId: doc.coverBlobSha,
          memberBlobShas: doc.items.entries
              .where((e) => e.value.state == MembershipState.active)
              .map((e) => e.key)
              .toList(growable: false),
          createdAt: doc.createdAt,
          updatedAt: doc.updatedAt,
        ),
      );
    }
    return albums;
  }

  Future<String> _fetchBlobUtf8(RepositoryDescriptor repo, String sha) async {
    final resp = await _sendWithRateLimit(
      method: 'GET',
      url: Uri.parse(
        '$_apiBase/repos/${repo.owner}/${repo.name}/git/blobs/$sha',
      ),
      extraHeaders: const {'Accept': 'application/vnd.github.raw+json'},
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw GitHubStorageException(resp.statusCode, resp.bodyText);
    }
    return resp.bodyText;
  }

  @override
  Future<Uint8List> fetchMediaBytes({
    required RepositoryDescriptor repo,
    required MediaItem item,
    ThumbnailSize? preferredSize,
  }) async {
    final resp = await _sendWithRateLimit(
      method: 'GET',
      url: Uri.parse(
        '$_apiBase/repos/${repo.owner}/${repo.name}/git/blobs/${item.blobSha}',
      ),
      extraHeaders: const {'Accept': 'application/vnd.github.raw+json'},
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw GitHubStorageException(resp.statusCode, resp.bodyText);
    }
    return resp.bodyBytes;
  }

  @override
  Future<void> setFavorite({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required MediaItem item,
    required bool isFavorite,
  }) async {
    _assertWritable();
    await _commitWithConflictRetry(
      repo: repo,
      branchName: branch.name,
      commitMessage: isFavorite
          ? 'lumestead: favourite ${item.fileName}'
          : 'lumestead: unfavourite ${item.fileName}',
      buildChanges: (currentHeadSha, treeEntries) async {
        final existingEntry = treeEntries
            .where((e) => e['path'] == '.lumestead/favorites.json')
            .firstOrNull;
        final now = DateTime.now().toUtc();
        final remoteDoc = existingEntry == null
            ? FavoritesDocument(updatedAt: now, entries: const {})
            : FavoritesDocument.fromJsonString(
                await _fetchBlobUtf8(repo, existingEntry['sha'] as String),
              );
        final localDoc = FavoritesDocument(
          updatedAt: now,
          entries: {
            item.blobSha: MetadataItemEntry(
              path: item.path,
              state: isFavorite
                  ? MembershipState.active
                  : MembershipState.tombstone,
              addedAt: isFavorite ? now : null,
              modifiedAt: now,
              actor: actorId,
            ),
          },
        );
        final merged = LumesteadMetadataMerger.mergeFavorites(
          remoteDoc,
          localDoc,
        );
        return {
          '.lumestead/favorites.json': utf8.encode(merged.toJsonString()),
        };
      },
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
    _assertWritable();
    final now = DateTime.now().toUtc();
    final albumId = 'alb-${now.microsecondsSinceEpoch}';
    final doc = AlbumDocument(
      id: albumId,
      name: name,
      description: description,
      coverBlobSha: initialItems.isNotEmpty ? initialItems.first.blobSha : null,
      createdAt: now,
      updatedAt: now,
      items: {
        for (final item in initialItems)
          item.blobSha: MetadataItemEntry(
            path: item.path,
            state: MembershipState.active,
            addedAt: now,
            modifiedAt: now,
            actor: actorId,
          ),
      },
    );

    await _commitWithConflictRetry(
      repo: repo,
      branchName: branch.name,
      commitMessage: 'lumestead: create album "$name"',
      buildChanges: (_, _) async => {
        '.lumestead/albums/$albumId.json': utf8.encode(doc.toJsonString()),
      },
    );

    return Album(
      id: albumId,
      name: name,
      kind: AlbumKind.curated,
      description: description,
      coverMediaId: doc.coverBlobSha,
      memberBlobShas: initialItems
          .map((e) => e.blobSha)
          .toList(growable: false),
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
    _assertWritable();
    final albumPath = '.lumestead/albums/$albumId.json';
    await _commitWithConflictRetry(
      repo: repo,
      branchName: branch.name,
      commitMessage: 'lumestead: add ${items.length} item(s) to album',
      buildChanges: (_, treeEntries) async {
        final entry = treeEntries
            .where((e) => e['path'] == albumPath)
            .firstOrNull;
        if (entry == null) {
          throw GitHubStorageException(404, 'Album $albumId not found');
        }
        final now = DateTime.now().toUtc();
        final remoteDoc = AlbumDocument.fromJsonString(
          await _fetchBlobUtf8(repo, entry['sha'] as String),
        );
        final localDoc = AlbumDocument(
          id: remoteDoc.id,
          name: remoteDoc.name,
          description: remoteDoc.description,
          coverBlobSha:
              remoteDoc.coverBlobSha ??
              (items.isNotEmpty ? items.first.blobSha : null),
          createdAt: remoteDoc.createdAt,
          updatedAt: now,
          items: {
            for (final item in items)
              item.blobSha: MetadataItemEntry(
                path: item.path,
                state: MembershipState.active,
                addedAt: now,
                modifiedAt: now,
                actor: actorId,
              ),
          },
        );
        final merged = LumesteadMetadataMerger.mergeAlbum(remoteDoc, localDoc);
        return {albumPath: utf8.encode(merged.toJsonString())};
      },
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
    final parts = item.path.split('/');
    parts[parts.length - 1] = newFileName;
    final newPath = parts.join('/');
    final validation = MediaValidator.validateUpload(
      relativePath: newPath,
      sizeBytes: item.sizeBytes,
    );
    if (!validation.isAllowed || validation.normalizedPath == null) {
      throw GitHubStorageException(400, 'Invalid target path for rename');
    }

    await _commitWithConflictRetry(
      repo: repo,
      branchName: branch.name,
      commitMessage: 'lumestead: rename ${item.fileName} -> $newFileName',
      buildTreeEdits: (_, _) async => [
        {'path': item.path, 'mode': '100644', 'type': 'blob', 'sha': null},
        {
          'path': validation.normalizedPath!,
          'mode': '100644',
          'type': 'blob',
          'sha': item.blobSha,
        },
      ],
    );
    return item.copyWith(
      fileName: newFileName,
      path: validation.normalizedPath,
    );
  }

  @override
  Future<void> deleteItems({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required List<MediaItem> items,
  }) async {
    _assertWritable();
    await _commitWithConflictRetry(
      repo: repo,
      branchName: branch.name,
      commitMessage: 'lumestead: remove ${items.length} file(s) from branch',
      buildTreeEdits: (_, _) async => [
        for (final item in items)
          {'path': item.path, 'mode': '100644', 'type': 'blob', 'sha': null},
      ],
    );
  }

  /// Atomic Git Database API commit pipeline with optimistic concurrency (`force: false`)
  /// and up to 3 automatic conflict retries on HTTP 409 / 422.
  Future<void> _commitWithConflictRetry({
    required RepositoryDescriptor repo,
    required String branchName,
    required String commitMessage,
    Future<Map<String, List<int>>> Function(
      String headSha,
      List<Map<String, dynamic>> treeEntries,
    )?
    buildChanges,
    Future<List<Map<String, dynamic>>> Function(
      String headSha,
      List<Map<String, dynamic>> treeEntries,
    )?
    buildTreeEdits,
  }) async {
    for (var attempt = 0; attempt < 3; attempt++) {
      final refResp = await _requestJson(
        method: 'GET',
        path: '/repos/${repo.owner}/${repo.name}/git/ref/heads/$branchName',
      );
      final refObj =
          (refResp.jsonBody as Map<String, dynamic>)['object']
              as Map<String, dynamic>;
      final headSha = refObj['sha'] as String;

      final commitResp = await _requestJson(
        method: 'GET',
        path: '/repos/${repo.owner}/${repo.name}/git/commits/$headSha',
      );
      final baseTreeSha =
          ((commitResp.jsonBody as Map<String, dynamic>)['tree']
                  as Map<String, dynamic>)['sha']
              as String;

      final treeResp = await _requestJson(
        method: 'GET',
        path:
            '/repos/${repo.owner}/${repo.name}/git/trees/$baseTreeSha?recursive=1',
      );
      final treeEntries =
          ((treeResp.jsonBody as Map<String, dynamic>)['tree'] as List<dynamic>)
              .cast<Map<String, dynamic>>();

      final treeItems = <Map<String, dynamic>>[];

      if (buildChanges != null) {
        final fileContents = await buildChanges(headSha, treeEntries);
        for (final entry in fileContents.entries) {
          final blobResp = await _requestJson(
            method: 'POST',
            path: '/repos/${repo.owner}/${repo.name}/git/blobs',
            body: {'content': base64Encode(entry.value), 'encoding': 'base64'},
          );
          final blobSha =
              (blobResp.jsonBody as Map<String, dynamic>)['sha'] as String;
          treeItems.add({
            'path': entry.key,
            'mode': '100644',
            'type': 'blob',
            'sha': blobSha,
          });
        }
      }

      if (buildTreeEdits != null) {
        treeItems.addAll(await buildTreeEdits(headSha, treeEntries));
      }

      final newTreeResp = await _requestJson(
        method: 'POST',
        path: '/repos/${repo.owner}/${repo.name}/git/trees',
        body: {'base_tree': baseTreeSha, 'tree': treeItems},
      );
      final newTreeSha =
          (newTreeResp.jsonBody as Map<String, dynamic>)['sha'] as String;

      final newCommitResp = await _requestJson(
        method: 'POST',
        path: '/repos/${repo.owner}/${repo.name}/git/commits',
        body: {
          'message': commitMessage,
          'tree': newTreeSha,
          'parents': [headSha],
        },
      );
      final newCommitSha =
          (newCommitResp.jsonBody as Map<String, dynamic>)['sha'] as String;

      final patchResp = await _sendWithRateLimit(
        method: 'PATCH',
        url: Uri.parse(
          '$_apiBase/repos/${repo.owner}/${repo.name}/git/refs/heads/$branchName',
        ),
        body: {'sha': newCommitSha, 'force': false},
      );

      if (patchResp.statusCode >= 200 && patchResp.statusCode < 300) {
        return;
      }
      if (patchResp.statusCode == 409 || patchResp.statusCode == 422) {
        continue; // Refetch head, merge LWW intent, and retry
      }
      throw GitHubStorageException(patchResp.statusCode, patchResp.bodyText);
    }

    throw GitHubStorageException(
      409,
      'Branch updated concurrently 3 times. Open Conflict Resolution to review changes.',
    );
  }

  Future<HttpResponseData> _requestJson({
    required String method,
    required String path,
    Object? body,
  }) async {
    final resp = await _sendWithRateLimit(
      method: method,
      url: Uri.parse('$_apiBase$path'),
      body: body,
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw GitHubStorageException(resp.statusCode, resp.bodyText);
    }
    return resp;
  }

  Future<HttpResponseData> _sendWithRateLimit({
    required String method,
    required Uri url,
    Map<String, String> extraHeaders = const {},
    Object? body,
  }) async {
    for (var attempt = 0; attempt < rateLimitPolicy.maxAttempts; attempt++) {
      final token = await _tokenProvider();
      final headers = <String, String>{
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        if (body != null) 'Content-Type': 'application/json',
        ...extraHeaders,
      };
      final resp = await _transport.send(
        method: method,
        url: url,
        headers: headers,
        body: body != null ? jsonEncode(body) : null,
      );

      if (resp.statusCode == 403 || resp.statusCode == 429) {
        final retryAfter = int.tryParse(resp.headers['retry-after'] ?? '');
        final remaining = int.tryParse(
          resp.headers['x-ratelimit-remaining'] ?? '',
        );
        final reset = int.tryParse(resp.headers['x-ratelimit-reset'] ?? '');
        if (attempt < rateLimitPolicy.maxAttempts - 1 &&
            (retryAfter != null || remaining == 0 || resp.statusCode == 429)) {
          final wait = rateLimitPolicy.computeDelay(
            attempt: attempt,
            retryAfterSeconds: retryAfter,
            rateLimitRemaining: remaining,
            rateLimitResetEpochSeconds: reset,
          );
          await Future<void>.delayed(wait);
          continue;
        }
      }
      return resp;
    }
    throw GitHubStorageException(429, 'GitHub rate limit retries exhausted');
  }

  void _assertWritable() {
    if (readOnlyPreview) {
      throw GitHubStorageException(
        405,
        'Repository writes are disabled in read-only preview mode.',
      );
    }
  }
}
