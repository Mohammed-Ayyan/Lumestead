import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/config/app_config.dart';
import '../../../core/folders/folder_tree.dart';
import '../../../core/logging/sensitive_redactor.dart';
import '../../../core/security/media_validator.dart';
import '../../../domain/models/album.dart';
import '../../../domain/models/media_item.dart';
import '../../../platform/media_decoder/pure_dart_media_decoder.dart';
import '../../../platform/thumb_cache/thumb_cache.dart';
import '../../local/lumestead_database.dart';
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

class GitHubAuthRequiredException extends GitHubStorageException {
  GitHubAuthRequiredException([String? raw])
    : super(
        401,
        raw ?? 'GitHub session expired or was revoked. Please sign in again.',
      );
}

@immutable
class InstallationInspection {
  const InstallationInspection({
    required this.repositories,
    required this.activeInstallationCount,
    int? rawInstallationCount,
    this.lastHttpStatus,
    this.suspendedAccountLogins = const [],
    this.ssoOrganizations = const [],
    this.missingWritePermissionLogins = const [],
  }) : rawInstallationCount = rawInstallationCount ?? activeInstallationCount;

  final List<RepositoryDescriptor> repositories;
  final int activeInstallationCount;
  final int rawInstallationCount;
  final int? lastHttpStatus;
  final List<String> suspendedAccountLogins;
  final List<String> ssoOrganizations;
  final List<String> missingWritePermissionLogins;

  bool get hasSuspendedOnly =>
      activeInstallationCount == 0 && suspendedAccountLogins.isNotEmpty;
  bool get hasSsoPartial => ssoOrganizations.isNotEmpty;
  bool get hasUnacceptedWritePermission =>
      missingWritePermissionLogins.isNotEmpty;
}

typedef InspectionTelemetry = ({
  int? statusCode,
  int installationsFound,
  int repositoriesFound,
});

/// Concrete [StorageProvider] backed by GitHub REST & Git Database APIs.
///
/// Enforces:
/// - App installation discovery (`/user/installations` -> `/repositories`)
/// - Conditional ETag caching (`If-None-Match`) persisted in Drift (`LumesteadLocalDatabase`)
/// - Offline browse fallback from Drift local index
/// - Automatic non-recursive subtree traversal when `truncated: true`
/// - Local LRU thumbnail resizing & EXIF extraction off the UI isolate (ADR-003)
/// - Hosted stateless proxy routing (`/api/github/*` & `/api/media/*`) on web preview
class GitHubStorageProvider implements StorageProvider {
  GitHubStorageProvider({
    required this._transport,
    required this._tokenProvider,
    this.readOnlyPreview = false,
    this.hostedBrokerUrl = '',
    this.isPublicDemo = false,
    this.publicDemoRepoFullName = AppConfig.demoRepoFullName,
    this.publicDemoBranch = AppConfig.demoRepoBranch,
    this.testWritesOnly = AppConfig.testWritesOnly,
    this.actorId = 'lumestead-client',
    this.rateLimitPolicy = const RateLimitPolicy(),
    this.localDb,
    LocalThumbCache? thumbCache,
    PureDartMediaDecoder? decoder,
    this.onAuthInvalidated,
    this.onBudgetSignal,
  }) : thumbCache = thumbCache ?? createLocalThumbCache(),
       decoder = decoder ?? const PureDartMediaDecoder();

  final GitHubHttpTransport _transport;
  final Future<String?> Function() _tokenProvider;
  final bool readOnlyPreview;
  final String hostedBrokerUrl;
  final bool isPublicDemo;
  final String publicDemoRepoFullName;
  final String publicDemoBranch;
  final bool testWritesOnly;
  final String actorId;
  final RateLimitPolicy rateLimitPolicy;
  final LumesteadLocalDatabase? localDb;
  final LocalThumbCache thumbCache;
  final PureDartMediaDecoder decoder;
  final VoidCallback? onAuthInvalidated;
  final void Function(String status, {String? downloadUrl})? onBudgetSignal;

  final Map<String, String> _etagCache = {};
  final Map<String, LibrarySnapshot> _snapshotCache = {};
  final Map<String, Map<String, String>> _repoThumbShaMap = {};
  final Set<String> _schemaLockedRepos = {};
  final ValueNotifier<RateLimitStatus?> rateLimitNotifier = ValueNotifier(null);
  final ValueNotifier<InspectionTelemetry?> lastInspectionTelemetry =
      ValueNotifier(null);
  String? lastCommitSha;

  bool get _useBroker =>
      !isPublicDemo &&
      readOnlyPreview &&
      hostedBrokerUrl.replaceFirst(RegExp(r'/+$'), '').isNotEmpty;

  String get _apiBase {
    final cleanBroker = hostedBrokerUrl.replaceFirst(RegExp(r'/+$'), '');
    if (_useBroker) {
      return '$cleanBroker/api/github';
    }
    return 'https://api.github.com';
  }

  @override
  StorageCapabilities get capabilities => StorageCapabilities(
    providerId: 'github',
    providerLabel: readOnlyPreview
        ? 'GitHub (Hosted Read-Only Preview)'
        : 'GitHub Repository Storage',
    canWrite: !readOnlyPreview,
    isReadOnlyPreview: readOnlyPreview,
    maxFileSizeBytes: AppConfig.maxUploadFileBytes,
    supportsRangeRequests: true,
  );

  /// Inspects GitHub App installations (`active`, `suspended_at`, and
  /// `X-GitHub-SSO` partial results) and fetches accessible repositories.
  Future<InstallationInspection> inspectInstallations({
    bool requireWritePermission = false,
  }) async {
    int? lastStatus;
    var rawInstallCount = 0;
    var activeCount = 0;
    final seenIds = <String>{};
    final repos = <RepositoryDescriptor>[];
    final suspendedLogins = <String>[];
    final missingWriteLogins = <String>[];
    final ssoOrgs = <String>{};

    try {
      var instPage = 1;
      final installations = <Map<String, dynamic>>[];

      while (true) {
        final instResp = await _requestJson(
          method: 'GET',
          path: '/user/installations?per_page=100&page=$instPage',
        );
        lastStatus = instResp.statusCode;

        final ssoHeader =
            instResp.headers['x-github-sso'] ??
            instResp.headers['X-GitHub-SSO'];
        ssoOrgs.addAll(_parseSsoOrganizations(ssoHeader));

        final decoded = instResp.jsonBody;
        final rawList = decoded is Map<String, dynamic>
            ? (decoded['installations'] as List<dynamic>? ?? const <dynamic>[])
            : const <dynamic>[];
        final pageInsts = rawList.whereType<Map<String, dynamic>>().toList(
          growable: false,
        );
        debugPrint(
          '[Lumestead][GitHub] GET /user/installations page=$instPage '
          'status=${instResp.statusCode} count=${pageInsts.length}',
        );
        installations.addAll(pageInsts);
        if (pageInsts.length < 100) break;
        instPage++;
      }

      rawInstallCount = installations.length;

      for (final inst in installations) {
        final instId = inst['id'];
        if (instId == null) continue;
        if (inst['suspended_at'] != null) {
          final acct = inst['account'] as Map<String, dynamic>?;
          final login = acct?['login'] as String?;
          suspendedLogins.add(
            (login != null && login.isNotEmpty) ? login : '#$instId',
          );
          continue;
        }

        if (requireWritePermission) {
          final perms = inst['permissions'];
          if (perms is Map<String, dynamic>) {
            final contentsPerm = perms['contents'] as String?;
            if (contentsPerm != null && contentsPerm != 'write') {
              final acct = inst['account'] as Map<String, dynamic>?;
              final login = acct?['login'] as String?;
              missingWriteLogins.add(
                (login != null && login.isNotEmpty) ? login : '#$instId',
              );
              continue;
            }
          }
        }

        activeCount++;
        var page = 1;
        while (true) {
          final HttpResponseData repoResp;
          try {
            repoResp = await _requestJson(
              method: 'GET',
              path:
                  '/user/installations/$instId/repositories?per_page=100&page=$page',
            );
          } on GitHubStorageException catch (e) {
            lastStatus = e.statusCode;
            debugPrint(
              '[Lumestead][GitHub] GET /user/installations/$instId/repositories '
              'page=$page status=${e.statusCode}',
            );
            // If only a single installation failed (or auth/rate-limit failed), surface error.
            if (installations.length == 1 && e.statusCode != 404) rethrow;
            break;
          }

          lastStatus = repoResp.statusCode;
          final body = repoResp.jsonBody;
          final list = body is Map<String, dynamic>
              ? (body['repositories'] as List<dynamic>? ?? const <dynamic>[])
              : const <dynamic>[];
          debugPrint(
            '[Lumestead][GitHub] GET /user/installations/$instId/repositories '
            'page=$page status=${repoResp.statusCode} count=${list.length}',
          );
          if (list.isEmpty) break;
          for (final raw in list) {
            if (raw is! Map<String, dynamic>) continue;
            final id = '${raw['id']}';
            if (!seenIds.add(id)) continue;
            final ownerMap = raw['owner'] as Map<String, dynamic>?;
            final owner =
                ownerMap?['login'] as String? ??
                (raw['full_name'] as String? ?? '').split('/').first;
            final name = raw['name'] as String? ?? id;
            final isPrivate = raw['private'] as bool? ?? true;
            final sizeKb = (raw['size'] as num?)?.toInt() ?? 0;
            repos.add(
              RepositoryDescriptor(
                id: id,
                owner: owner,
                name: name,
                defaultBranch: raw['default_branch'] as String? ?? 'main',
                visibility: isPrivate
                    ? RepositoryVisibility.privateRepo
                    : RepositoryVisibility.publicRepo,
                approxSizeBytes: sizeKb * 1024,
              ),
            );
          }
          if (list.length < 100) break;
          page++;
        }
      }

      if (localDb != null) {
        await localDb!.saveRepositories(repos);
      }

      lastInspectionTelemetry.value = (
        statusCode: lastStatus,
        installationsFound: rawInstallCount,
        repositoriesFound: repos.length,
      );

      return InstallationInspection(
        repositories: repos,
        activeInstallationCount: activeCount,
        rawInstallationCount: rawInstallCount,
        lastHttpStatus: lastStatus,
        suspendedAccountLogins: suspendedLogins,
        ssoOrganizations: ssoOrgs.toList(growable: false),
        missingWritePermissionLogins: missingWriteLogins,
      );
    } on GitHubStorageException catch (e) {
      lastInspectionTelemetry.value = (
        statusCode: e.statusCode,
        installationsFound: rawInstallCount,
        repositoriesFound: repos.length,
      );
      debugPrint(
        '[Lumestead][GitHub] inspectInstallations error '
        'status=${e.statusCode} installations=$rawInstallCount repos=${repos.length}',
      );
      rethrow;
    }
  }

  static List<String> _parseSsoOrganizations(String? header) {
    if (header == null || header.isEmpty) return const [];
    final m = RegExp(r'organizations=([0-9,]+)').firstMatch(header);
    if (m == null) return const [];
    return m
        .group(1)!
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
  }

  /// Lists repositories accessible to the signed-in user through their
  /// Lumestead GitHub App installations (`/user/installations` -> `{id}/repositories`).
  @override
  Future<List<RepositoryDescriptor>> listRepositories() async {
    if (isPublicDemo) {
      final parts = publicDemoRepoFullName
          .split('/')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList(growable: false);
      if (parts.length != 2) {
        throw GitHubStorageException(
          400,
          'Invalid public demo repository name.',
        );
      }
      final resp = await _requestJson(
        method: 'GET',
        path: '/repos/${parts[0]}/${parts[1]}',
      );
      final map = resp.jsonBody as Map<String, dynamic>;
      final ownerObj = map['owner'] as Map<String, dynamic>?;
      final isPrivate = map['private'] as bool? ?? false;
      final sizeKb = (map['size'] as num?)?.toInt() ?? 0;
      final repo = RepositoryDescriptor(
        id: '${map['id'] ?? parts.join('/')}',
        owner: ownerObj?['login'] as String? ?? parts[0],
        name: map['name'] as String? ?? parts[1],
        defaultBranch: map['default_branch'] as String? ?? publicDemoBranch,
        visibility: isPrivate
            ? RepositoryVisibility.privateRepo
            : RepositoryVisibility.publicRepo,
        approxSizeBytes: sizeKb * 1024,
      );
      return [repo];
    }
    try {
      final inspection = await inspectInstallations();
      return inspection.repositories;
    } on GitHubAuthRequiredException {
      rethrow;
    } catch (e) {
      if (localDb != null) {
        final cached = await localDb!.loadRepositories();
        if (cached.isNotEmpty) return cached;
      }
      if (e is GitHubStorageException) rethrow;
      throw GitHubStorageException(0, e.toString());
    }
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
    var etag = _etagCache[cacheKey];
    if (etag == null && localDb != null) {
      etag = await localDb!.getEtag(cacheKey);
      if (etag != null) _etagCache[cacheKey] = etag;
    }

    final treeUrl = Uri.parse(
      '$_apiBase/repos/${repo.owner}/${repo.name}/git/trees/${branch.headCommitSha}?recursive=1',
    );

    final HttpResponseData resp;
    try {
      resp = await _sendWithRateLimit(
        method: 'GET',
        url: treeUrl,
        extraHeaders: {'If-None-Match': ?etag},
      );
    } on GitHubAuthRequiredException {
      rethrow;
    } catch (e) {
      // Offline browse fallback from Drift local SQLite index
      final offlineSnap =
          _snapshotCache[cacheKey] ??
          await localDb?.loadLibrarySnapshot(
            cacheKey: cacheKey,
            repo: repo,
            branch: branch,
          );
      if (offlineSnap != null) {
        final flagged = LibrarySnapshot(
          repository: offlineSnap.repository,
          branch: offlineSnap.branch,
          items: offlineSnap.items,
          albums: offlineSnap.albums,
          syncedAt: offlineSnap.syncedAt,
          hasLumesteadFolder: offlineSnap.hasLumesteadFolder,
          isFromOfflineCache: true,
        );
        _snapshotCache[cacheKey] = flagged;
        return flagged;
      }
      rethrow;
    }

    if (resp.statusCode == 304) {
      final cached =
          _snapshotCache[cacheKey] ??
          await localDb?.loadLibrarySnapshot(
            cacheKey: cacheKey,
            repo: repo,
            branch: branch,
          );
      if (cached != null) {
        _snapshotCache[cacheKey] = cached;
        return cached;
      }
    }
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw GitHubStorageException(resp.statusCode, resp.bodyText);
    }

    final nextEtag = resp.headers['etag'] ?? resp.headers['ETag'];
    if (nextEtag != null && nextEtag.isNotEmpty) {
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

    // Map opt-in `.lumestead/thumbs/<sha>.webp` derivatives (ADR-003)
    final thumbMap = <String, String>{};
    for (final entry in entries) {
      final path = entry['path'] as String? ?? '';
      if (path.startsWith('.lumestead/thumbs/') && entry['type'] == 'blob') {
        final fname = path.split('/').last;
        final shaPart = fname.split('.').first;
        if (shaPart.length == 40) {
          thumbMap[shaPart] = entry['sha'] as String;
        }
      }
    }
    _repoThumbShaMap[repo.fullName] = thumbMap;

    final metadataWarnings = <String>[];
    final manifestResult = await _loadManifest(
      repo,
      entries,
      warnings: metadataWarnings,
    );
    final minReader = manifestResult?.minSupportedReader ?? 1;
    final requiresNewer = !LumesteadMetadataMerger.canWriteSchema(minReader);
    if (requiresNewer) {
      _schemaLockedRepos.add(repo.fullName);
    } else {
      _schemaLockedRepos.remove(repo.fullName);
    }

    final favShas = await _loadFavoriteShas(
      repo,
      branch,
      entries,
      warnings: metadataWarnings,
    );
    final curatedAlbums = await _loadAlbums(
      repo,
      branch,
      entries,
      warnings: metadataWarnings,
    );
    final smartAlbums = [
      for (final s
          in manifestResult?.smartAlbums ?? const <ManifestSmartAlbumEntry>[])
        if (!s.deleted) s.toAlbum(),
    ];

    // Preserve any previously extracted real EXIF/dimensions from local cache
    final priorSnapshot =
        _snapshotCache[cacheKey] ??
        await localDb?.loadLibrarySnapshot(
          cacheKey: cacheKey,
          repo: repo,
          branch: branch,
        );
    final priorBySha = {
      for (final m in priorSnapshot?.items ?? const <MediaItem>[]) m.blobSha: m,
    };

    final normalizedRoot =
        MediaValidator.normalizeRepoPath(mediaRootPath) ?? '';
    final placeholderFolders = extractPlaceholderFolderPaths(entries)
        .where(
          (dir) =>
              normalizedRoot.isEmpty ||
              dir == normalizedRoot ||
              dir.startsWith('$normalizedRoot/'),
        )
        .toList(growable: false);

    final items = <MediaItem>[];
    for (final entry in entries) {
      if (entry['type'] != 'blob') continue;
      final path = entry['path'] as String? ?? '';
      if (path.startsWith('.lumestead/')) continue;
      if (path == '.gitkeep' || path.endsWith('/.gitkeep')) continue;
      if (normalizedRoot.isNotEmpty &&
          path != normalizedRoot &&
          !path.startsWith('$normalizedRoot/')) {
        continue;
      }
      if (!MediaValidator.isSupportedMediaPath(path)) continue;

      final sha = entry['sha'] as String;
      final fileName = path.split('/').last;
      final ext = fileName.split('.').last.toLowerCase();
      final isVideo = MediaValidator.allowedVideoExtensions.contains(ext);
      final prior = priorBySha[sha];
      items.add(
        MediaItem(
          id: sha,
          blobSha: sha,
          path: path,
          fileName: fileName,
          title: fileName.replaceFirst(RegExp(r'\.[^.]+$'), ''),
          mediaType: isVideo ? MediaType.video : MediaType.image,
          width: prior?.width ?? 0,
          height: prior?.height ?? 0,
          sizeBytes: (entry['size'] as num?)?.toInt() ?? 0,
          capturedAt: prior?.capturedAt ?? DateTime.now().toUtc(),
          exif: prior?.exif,
          durationMs: prior?.durationMs,
          codec: prior?.codec ?? (isVideo ? ext.toUpperCase() : null),
          isFavorite: favShas.contains(sha),
        ),
      );
    }

    final folderNodes = deriveFolderTree(
      mediaPaths: items.map((m) => m.path),
      placeholderFolderPaths: placeholderFolders,
    );
    final folderAlbums = buildFolderAlbums(folderNodes);
    final albums = [...curatedAlbums, ...smartAlbums, ...folderAlbums];

    final snapshot = LibrarySnapshot(
      repository: repo,
      branch: branch,
      items: items,
      albums: albums,
      syncedAt: DateTime.now().toUtc(),
      hasLumesteadFolder: hasLumestead,
      isFromOfflineCache: false,
      metadataRequiresNewerReader: requiresNewer,
      minSupportedReader: minReader,
      metadataWarnings: List.unmodifiable(metadataWarnings),
      placeholderFolders: placeholderFolders,
    );
    _snapshotCache[cacheKey] = snapshot;
    await localDb?.saveLibrarySnapshot(
      cacheKey: cacheKey,
      etag: nextEtag,
      snapshot: snapshot,
    );
    return snapshot;
  }

  /// Extracts all nested + `.gitkeep` folder paths present across [snapshot].
  List<String> listFoldersFromSnapshot(LibrarySnapshot snapshot) {
    final albumEmptyDirs = snapshot.albums
        .where((a) => a.kind == AlbumKind.folder && a.folderPrefix != null)
        .map((a) => a.folderPrefix!.replaceFirst(RegExp(r'^/+|/+$'), ''));
    return deriveFolderTree(
      mediaPaths: snapshot.items.map((m) => m.path),
      placeholderFolderPaths: [
        ...snapshot.placeholderFolders,
        ...albumEmptyDirs,
      ],
    ).map((n) => n.path).toList(growable: false);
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

  Future<LumesteadManifestDocument?> _loadManifest(
    RepositoryDescriptor repo,
    List<Map<String, dynamic>> entries, {
    required List<String> warnings,
  }) async {
    final entry = entries
        .where((e) => e['path'] == '.lumestead/manifest.json')
        .firstOrNull;
    if (entry == null) return null;
    try {
      final raw = await _fetchBlobUtf8(repo, entry['sha'] as String);
      return LumesteadManifestDocument.fromJsonString(raw);
    } catch (_) {
      warnings.add('Ignored malformed .lumestead/manifest.json');
      return null;
    }
  }

  Future<Set<String>> _loadFavoriteShas(
    RepositoryDescriptor repo,
    BranchDescriptor branch,
    List<Map<String, dynamic>> entries, {
    required List<String> warnings,
  }) async {
    final favEntry = entries
        .where((e) => e['path'] == '.lumestead/favorites.json')
        .firstOrNull;
    if (favEntry == null) return const {};
    try {
      final raw = await _fetchBlobUtf8(repo, favEntry['sha'] as String);
      final doc = FavoritesDocument.fromJsonString(raw);
      return doc.entries.entries
          .where((e) => e.value.state == MembershipState.active)
          .map((e) => e.key)
          .toSet();
    } catch (_) {
      warnings.add('Ignored malformed .lumestead/favorites.json');
      return const {};
    }
  }

  Future<List<Album>> _loadAlbums(
    RepositoryDescriptor repo,
    BranchDescriptor branch,
    List<Map<String, dynamic>> entries, {
    required List<String> warnings,
  }) async {
    final albumEntries = entries.where((e) {
      final p = e['path'] as String? ?? '';
      return p.startsWith('.lumestead/albums/') && p.endsWith('.json');
    });
    final albums = <Album>[];
    for (final entry in albumEntries) {
      final path = entry['path'] as String? ?? '';
      try {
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
      } catch (_) {
        warnings.add('Ignored malformed album file $path');
      }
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
    final edge = preferredSize?.maxEdgePx ?? 0;
    final cached = await thumbCache.get(item.blobSha, edge);
    if (cached != null && cached.isNotEmpty) {
      return cached;
    }

    if (isPublicDemo) {
      final branch = repo.defaultBranch.isNotEmpty
          ? repo.defaultBranch
          : publicDemoBranch;
      final encodedPath = item.path
          .split('/')
          .where((s) => s.isNotEmpty)
          .map(Uri.encodeComponent)
          .join('/');
      final rawUrl = Uri.parse(
        'https://raw.githubusercontent.com/${repo.owner}/${repo.name}/$branch/$encodedPath',
      );
      // CORS simple GET directly from GitHub with zero Lumestead proxy bytes.
      final resp = await _transport.send(
        method: 'GET',
        url: rawUrl,
        headers: const <String, String>{},
      );
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw GitHubStorageException(resp.statusCode, resp.bodyText);
      }
      await thumbCache.put(item.blobSha, 0, resp.bodyBytes);
      return resp.bodyBytes;
    }

    final cleanBroker = hostedBrokerUrl.replaceFirst(RegExp(r'/+$'), '');
    if (readOnlyPreview && cleanBroker.isNotEmpty) {
      final resp = await _sendWithRateLimit(
        method: 'GET',
        url: Uri.parse(
          '$cleanBroker/api/media/${repo.owner}/${repo.name}/${item.blobSha}',
        ),
        extraHeaders: const {'Accept': '*/*'},
      );
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw GitHubStorageException(resp.statusCode, resp.bodyText);
      }
      await thumbCache.put(item.blobSha, edge, resp.bodyBytes);
      return resp.bodyBytes;
    }

    // Opt-in repo thumbnail shortcut when requesting a thumbnail (ADR-003)
    final repoThumbSha = _repoThumbShaMap[repo.fullName]?[item.blobSha];
    if (preferredSize != null && repoThumbSha != null) {
      final thumbResp = await _sendWithRateLimit(
        method: 'GET',
        url: Uri.parse(
          '$_apiBase/repos/${repo.owner}/${repo.name}/git/blobs/$repoThumbSha',
        ),
        extraHeaders: const {'Accept': 'application/vnd.github.raw+json'},
      );
      if (thumbResp.statusCode >= 200 && thumbResp.statusCode < 300) {
        await thumbCache.put(item.blobSha, edge, thumbResp.bodyBytes);
        return thumbResp.bodyBytes;
      }
    }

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

    final rawBytes = resp.bodyBytes;
    if (item.isVideo) {
      // Cache raw clip header/bytes cleanly when requested; poster probe attaches in Phase 3
      await thumbCache.put(item.blobSha, 0, rawBytes);
      return rawBytes;
    }

    // Cache original bytes
    await thumbCache.put(item.blobSha, 0, rawBytes);

    // Enrich EXIF & dimensions off-UI isolate if not yet parsed
    if (item.width == 0 || item.exif == null) {
      final meta = await decoder.extractMetadata(rawBytes, item.fileName);
      if (meta.width > 0 || meta.exif != null || meta.capturedAt != null) {
        _enrichSnapshotItem(
          item.blobSha,
          width: meta.width > 0 ? meta.width : null,
          height: meta.height > 0 ? meta.height : null,
          capturedAt: meta.capturedAt,
          exif: meta.exif,
        );
      }
    }

    if (preferredSize != null) {
      final probe = await decoder.probeHeader(rawBytes, item.fileName);
      if (probe.isSupported) {
        final resized = await decoder.decodeAndResizeToWebp(
          sourceBytes: rawBytes,
          fileName: item.fileName,
          maxEdgePx: preferredSize.maxEdgePx,
        );
        if (resized.isNotEmpty) {
          await thumbCache.put(item.blobSha, edge, resized);
          return resized;
        }
      }
    }

    return rawBytes;
  }

  @override
  Future<({Uri uri, Map<String, String> headers})?> resolveVideoPlaybackSource({
    required RepositoryDescriptor repo,
    required MediaItem item,
  }) async {
    if (isPublicDemo) {
      final branch = repo.defaultBranch.isNotEmpty
          ? repo.defaultBranch
          : publicDemoBranch;
      final encodedPath = item.path
          .split('/')
          .where((s) => s.isNotEmpty)
          .map(Uri.encodeComponent)
          .join('/');
      return (
        uri: Uri.parse(
          'https://raw.githubusercontent.com/${repo.owner}/${repo.name}/$branch/$encodedPath',
        ),
        headers: const <String, String>{},
      );
    }
    final cleanBroker = hostedBrokerUrl.replaceFirst(RegExp(r'/+$'), '');
    if (readOnlyPreview && cleanBroker.isNotEmpty) {
      return (
        uri: Uri.parse(
          '$cleanBroker/api/media/${repo.owner}/${repo.name}/${item.blobSha}',
        ),
        headers: const <String, String>{},
      );
    }
    final token = await _tokenProvider();
    if (token == null || token.isEmpty) return null;
    final uri = Uri.parse(
      'https://api.github.com/repos/${repo.owner}/${repo.name}/git/blobs/${item.blobSha}',
    );
    // Probe 1-byte HTTP Range support cleanly before streaming.
    final probe = await _transport.send(
      method: 'GET',
      url: uri,
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/vnd.github.raw+json',
        'Range': 'bytes=0-0',
      },
    );
    if (probe.statusCode == 206 || probe.statusCode == 200) {
      return (
        uri: uri,
        headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/vnd.github.raw+json',
        },
      );
    }
    return null;
  }

  void _enrichSnapshotItem(
    String blobSha, {
    int? width,
    int? height,
    DateTime? capturedAt,
    ExifSummary? exif,
  }) {
    for (final entry in _snapshotCache.entries) {
      final snap = entry.value;
      final idx = snap.items.indexWhere((m) => m.blobSha == blobSha);
      if (idx == -1) continue;
      final updated = snap.items[idx].copyWith(
        width: width,
        height: height,
        capturedAt: capturedAt,
        exif: exif,
      );
      final nextItems = List<MediaItem>.from(snap.items)..[idx] = updated;
      _snapshotCache[entry.key] = LibrarySnapshot(
        repository: snap.repository,
        branch: snap.branch,
        items: nextItems,
        albums: snap.albums,
        syncedAt: snap.syncedAt,
        hasLumesteadFolder: snap.hasLumesteadFolder,
        isFromOfflineCache: snap.isFromOfflineCache,
      );
      localDb?.updateMediaItemMetadata(entry.key, updated);
    }
  }

  @override
  Future<void> setFavorite({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required MediaItem item,
    required bool isFavorite,
  }) async {
    _assertWritable(repo);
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
    _assertWritable(repo);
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
    _assertWritable(repo);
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
  Future<UploadCommitReceipt> uploadBatch({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required List<UploadBatchEntry> entries,
    String? commitMessage,
    void Function(int completed, int total)? onProgress,
  }) async {
    _assertWritable(repo);
    if (entries.isEmpty) {
      return UploadCommitReceipt(
        commitSha: branch.headCommitSha,
        parentCommitSha: branch.headCommitSha,
        uploadedItems: const [],
      );
    }

    final preparedBlobs =
        <
          ({
            UploadBatchEntry entry,
            String normalizedPath,
            String blobSha,
            String? thumbBlobSha,
          })
        >[];

    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      final validation = MediaValidator.validateUpload(
        relativePath: entry.targetPath,
        sizeBytes: entry.bytes.length,
        magicBytes: entry.bytes.length >= 4 ? entry.bytes.sublist(0, 4) : null,
      );
      if (!validation.isAllowed || validation.normalizedPath == null) {
        throw GitHubStorageException(
          422,
          'Invalid upload entry "${entry.targetPath}": ${validation.issues.join(', ')}',
        );
      }

      final blobResp = await _requestJson(
        method: 'POST',
        path: '/repos/${repo.owner}/${repo.name}/git/blobs',
        body: {'content': base64Encode(entry.bytes), 'encoding': 'base64'},
      );
      final blobSha =
          (blobResp.jsonBody as Map<String, dynamic>)['sha'] as String;

      String? thumbSha;
      if (entry.thumbnailWebpBytes != null &&
          entry.thumbnailWebpBytes!.isNotEmpty) {
        final tResp = await _requestJson(
          method: 'POST',
          path: '/repos/${repo.owner}/${repo.name}/git/blobs',
          body: {
            'content': base64Encode(entry.thumbnailWebpBytes!),
            'encoding': 'base64',
          },
        );
        thumbSha = (tResp.jsonBody as Map<String, dynamic>)['sha'] as String;
      }

      preparedBlobs.add((
        entry: entry,
        normalizedPath: validation.normalizedPath!,
        blobSha: blobSha,
        thumbBlobSha: thumbSha,
      ));
      onProgress?.call(i + 1, entries.length);
    }

    final defaultMsg = entries.length == 1
        ? 'Lumestead: add 1 ${entries.first.isVideo ? 'video' : 'photo'}'
        : 'Lumestead: add ${entries.length} media files';

    final finalPaths = <String>[];
    final commitResult = await _commitWithConflictRetry(
      repo: repo,
      branchName: branch.name,
      commitMessage: commitMessage ?? defaultMsg,
      buildTreeEdits: (_, treeEntries) async {
        final occupied = {
          for (final t in treeEntries)
            if (t['path'] is String) t['path'] as String,
        };
        finalPaths.clear();
        final edits = <Map<String, dynamic>>[];
        for (final item in preparedBlobs) {
          final uniquePath = MediaValidator.resolveCollisionPath(
            item.normalizedPath,
            occupied,
          );
          occupied.add(uniquePath);
          finalPaths.add(uniquePath);
          edits.add({
            'path': uniquePath,
            'mode': '100644',
            'type': 'blob',
            'sha': item.blobSha,
          });
          if (item.thumbBlobSha != null) {
            edits.add({
              'path': '.lumestead/thumbs/${item.blobSha}.webp',
              'mode': '100644',
              'type': 'blob',
              'sha': item.thumbBlobSha,
            });
          }
        }
        return edits;
      },
    );

    final uploadedItems = <MediaItem>[];
    for (var i = 0; i < preparedBlobs.length; i++) {
      final p = preparedBlobs[i];
      final path = finalPaths[i];
      final fileName = path.split('/').last;
      uploadedItems.add(
        MediaItem(
          id: p.blobSha,
          blobSha: p.blobSha,
          path: path,
          fileName: fileName,
          title: fileName.replaceFirst(RegExp(r'\.[^.]+$'), ''),
          mediaType: p.entry.isVideo ? MediaType.video : MediaType.image,
          width: p.entry.width > 0 ? p.entry.width : 1600,
          height: p.entry.height > 0 ? p.entry.height : 1200,
          sizeBytes: p.entry.bytes.length,
          capturedAt: p.entry.capturedAt ?? DateTime.now().toUtc(),
        ),
      );
    }

    return UploadCommitReceipt(
      commitSha: commitResult.commitSha,
      parentCommitSha: commitResult.parentCommitSha,
      uploadedItems: uploadedItems,
    );
  }

  @override
  Future<MediaItem> renameItem({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required MediaItem item,
    required String newFileName,
  }) async {
    final parts = item.path.split('/');
    parts[parts.length - 1] = newFileName;
    final newPath = parts.join('/');
    final moved = await moveItems(
      repo: repo,
      branch: branch,
      destinationPathsByItem: {item: newPath},
    );
    return moved.first;
  }

  @override
  Future<List<MediaItem>> moveItems({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required Map<MediaItem, String> destinationPathsByItem,
  }) async {
    _assertWritable(repo);
    if (destinationPathsByItem.isEmpty) return const [];

    final moves = <({MediaItem item, String newPath})>[];
    for (final entry in destinationPathsByItem.entries) {
      final validation = MediaValidator.validateMoveTargetPath(entry.value);
      if (!validation.isValid || validation.normalizedPath == null) {
        throw GitHubStorageException(
          422,
          validation.errorMessage ??
              'Invalid destination path "${entry.value}"',
        );
      }
      moves.add((item: entry.key, newPath: validation.normalizedPath!));
    }

    final commitMsg = moves.length == 1
        ? 'Lumestead: move ${moves.first.item.fileName} -> ${moves.first.newPath}'
        : 'Lumestead: move ${moves.length} media files';

    final pathBySha = {for (final m in moves) m.item.blobSha: m.newPath};

    await _commitWithConflictRetry(
      repo: repo,
      branchName: branch.name,
      commitMessage: commitMsg,
      buildChanges: (_, treeEntries) async {
        final changes = <String, List<int>>{};

        Future<void> rewriteMetaFile(
          String path,
          String? Function(String raw) transform,
        ) async {
          final entry = treeEntries.where((e) => e['path'] == path).firstOrNull;
          if (entry == null || entry['sha'] == null) return;
          final raw = await _fetchBlobUtf8(repo, entry['sha'] as String);
          final updated = transform(raw);
          if (updated != null && updated != raw) {
            changes[path] = utf8.encode(updated);
          }
        }

        await rewriteMetaFile('.lumestead/favorites.json', (raw) {
          final doc = FavoritesDocument.fromJsonString(raw);
          var touched = false;
          final nextEntries = <String, MetadataItemEntry>{};
          doc.entries.forEach((sha, meta) {
            final dest = pathBySha[sha];
            if (dest != null && dest != meta.path) {
              touched = true;
              nextEntries[sha] = meta.copyWith(path: dest);
            } else {
              nextEntries[sha] = meta;
            }
          });
          if (!touched) return null;
          return FavoritesDocument(
            schemaVersion: doc.schemaVersion,
            updatedAt: DateTime.now().toUtc(),
            entries: nextEntries,
          ).toJsonString();
        });

        for (final t in treeEntries) {
          final p = t['path'] as String? ?? '';
          if (!p.startsWith('.lumestead/albums/') || !p.endsWith('.json')) {
            continue;
          }
          await rewriteMetaFile(p, (raw) {
            final doc = AlbumDocument.fromJsonString(raw);
            var touched = false;
            final nextItems = <String, MetadataItemEntry>{};
            doc.items.forEach((sha, meta) {
              final dest = pathBySha[sha];
              if (dest != null && dest != meta.path) {
                touched = true;
                nextItems[sha] = meta.copyWith(path: dest);
              } else {
                nextItems[sha] = meta;
              }
            });
            if (!touched) return null;
            return AlbumDocument(
              id: doc.id,
              name: doc.name,
              description: doc.description,
              coverBlobSha: doc.coverBlobSha,
              createdAt: doc.createdAt,
              updatedAt: DateTime.now().toUtc(),
              schemaVersion: doc.schemaVersion,
              deleted: doc.deleted,
              items: nextItems,
            ).toJsonString();
          });
        }

        return changes;
      },
      buildTreeEdits: (_, treeEntries) async {
        final existingPaths = {
          for (final t in treeEntries)
            if (t['path'] is String) t['path'] as String,
        };
        for (final m in moves) {
          if (m.newPath != m.item.path && existingPaths.contains(m.newPath)) {
            throw GitHubStorageException(
              409,
              'Destination "${m.newPath}" already exists on branch.',
            );
          }
        }
        return [
          for (final m in moves) ...[
            if (m.newPath != m.item.path)
              {
                'path': m.item.path,
                'mode': '100644',
                'type': 'blob',
                'sha': null,
              },
            {
              'path': m.newPath,
              'mode': '100644',
              'type': 'blob',
              'sha': m.item.blobSha,
            },
          ],
        ];
      },
    );

    return [
      for (final m in moves)
        m.item.copyWith(
          path: m.newPath,
          fileName: m.newPath.split('/').last,
          title: m.newPath
              .split('/')
              .last
              .replaceFirst(RegExp(r'\.[^.]+$'), ''),
        ),
    ];
  }

  @override
  Future<String> createFolder({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required String folderPath,
  }) async {
    _assertWritable(repo);
    final check = MediaValidator.validateFolderPath(folderPath);
    if (!check.isValid || check.normalizedPath == null) {
      throw GitHubStorageException(
        422,
        check.errorMessage ?? 'Invalid folder name "$folderPath".',
      );
    }
    final cleanFolder = check.normalizedPath!;
    final result = await _commitWithConflictRetry(
      repo: repo,
      branchName: branch.name,
      commitMessage: 'Lumestead: create folder $cleanFolder',
      buildChanges: (_, treeEntries) async {
        final mediaPaths = <String>[
          for (final e in treeEntries)
            if (e['type'] == 'blob' &&
                !(e['path'] as String? ?? '').startsWith('.lumestead/') &&
                !(e['path'] as String? ?? '').endsWith('.gitkeep'))
              e['path'] as String,
        ];
        final emptyDirs = extractPlaceholderFolderPaths(treeEntries);
        final existingDirs = deriveFolderTree(
          mediaPaths: mediaPaths,
          placeholderFolderPaths: emptyDirs,
        ).map((n) => n.path);
        final liveCheck = MediaValidator.validateFolderPath(
          cleanFolder,
          existingFolders: existingDirs,
        );
        if (!liveCheck.isValid) {
          throw GitHubStorageException(
            409,
            liveCheck.errorMessage ?? 'Folder "$cleanFolder" already exists.',
          );
        }
        return {'$cleanFolder/.gitkeep': const <int>[]};
      },
    );
    return result.commitSha;
  }

  @override
  Future<DeleteCommitReceipt> deleteItems({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required List<MediaItem> items,
  }) async {
    _assertWritable(repo);
    final commitResult = await _commitWithConflictRetry(
      repo: repo,
      branchName: branch.name,
      commitMessage: 'Lumestead: remove ${items.length} file(s) from branch',
      buildTreeEdits: (_, _) async => [
        for (final item in items)
          {'path': item.path, 'mode': '100644', 'type': 'blob', 'sha': null},
      ],
    );
    return DeleteCommitReceipt(
      commitSha: commitResult.commitSha,
      parentCommitSha: commitResult.parentCommitSha,
      deletedItems: List.unmodifiable(items),
    );
  }

  @override
  Future<void> undoDeleteCommit({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required DeleteCommitReceipt receipt,
  }) async {
    _assertWritable(repo);
    if (receipt.deletedItems.isEmpty) return;
    await _commitWithConflictRetry(
      repo: repo,
      branchName: branch.name,
      commitMessage:
          'Lumestead: restore ${receipt.deletedItems.length} file(s)',
      buildTreeEdits: (_, _) async => [
        for (final item in receipt.deletedItems)
          {
            'path': item.path,
            'mode': '100644',
            'type': 'blob',
            'sha': item.blobSha,
          },
      ],
    );
  }

  /// Atomic Git Database API commit pipeline with optimistic concurrency (`force: false`)
  /// and up to 3 automatic conflict retries on HTTP 409 / 422.
  Future<({String commitSha, String parentCommitSha})>
  _commitWithConflictRetry({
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

      // Guard: refuse writes to repositories whose .lumestead/manifest.json
      // requires a newer reader version (ADR-004).
      if (_schemaLockedRepos.contains(repo.fullName)) {
        throw GitHubStorageException(
          422,
          'Repository uses a newer .lumestead/ metadata version; opened read-only.',
        );
      }
      final manifestEntry = treeEntries
          .where((e) => e['path'] == '.lumestead/manifest.json')
          .firstOrNull;
      if (manifestEntry != null && manifestEntry['sha'] != null) {
        try {
          final mRaw = await _fetchBlobUtf8(
            repo,
            manifestEntry['sha'] as String,
          );
          final mDoc = LumesteadManifestDocument.fromJsonString(mRaw);
          if (!LumesteadMetadataMerger.canWriteSchema(
            mDoc.minSupportedReader,
          )) {
            _schemaLockedRepos.add(repo.fullName);
            throw GitHubStorageException(
              422,
              'Repository uses newer metadata schema v${mDoc.minSupportedReader}; opened read-only.',
            );
          }
        } on GitHubStorageException {
          rethrow;
        } catch (_) {
          // Malformed manifest does not block writes; continue safely.
        }
      }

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
        lastCommitSha = newCommitSha;
        return (commitSha: newCommitSha, parentCommitSha: headSha);
      }
      if (patchResp.statusCode == 422 &&
          patchResp.bodyText.toLowerCase().contains('protected')) {
        throw GitHubStorageException(422, patchResp.bodyText);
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
      final sso = resp.headers['x-github-sso'] ?? resp.headers['X-GitHub-SSO'];
      if (resp.statusCode == 403 && sso != null && sso.isNotEmpty) {
        throw GitHubStorageException(
          403,
          'X-GitHub-SSO SAML enforcement ($sso): ${resp.bodyText}',
        );
      }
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
      final token = isPublicDemo ? null : await _tokenProvider();
      final headers = <String, String>{
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
        if (!_useBroker && !isPublicDemo && token != null && token.isNotEmpty)
          'Authorization': 'Bearer $token',
        if (body != null) 'Content-Type': 'application/json',
        ...extraHeaders,
      };
      final resp = await _transport.send(
        method: method,
        url: url,
        headers: headers,
        body: body != null ? jsonEncode(body) : null,
      );

      final budgetHeader = (resp.headers['x-lumestead-budget-notice'] ?? '')
          .trim();
      if (budgetHeader == 'warning-80pct') {
        onBudgetSignal?.call('warning');
      } else if (budgetHeader == 'exceeded-100pct') {
        onBudgetSignal?.call('exceeded');
      }
      if (resp.statusCode == 503 &&
          resp.bodyText.contains('monthly_budget_exceeded')) {
        String? dlUrl;
        try {
          final parsed = resp.jsonBody;
          if (parsed is Map<String, dynamic>) {
            dlUrl = parsed['downloadUrl'] as String?;
          }
        } catch (_) {}
        onBudgetSignal?.call('exceeded', downloadUrl: dlUrl);
      }

      final rlLimit = int.tryParse(resp.headers['x-ratelimit-limit'] ?? '');
      final rlRemaining = int.tryParse(
        resp.headers['x-ratelimit-remaining'] ?? '',
      );
      final rlReset = int.tryParse(resp.headers['x-ratelimit-reset'] ?? '');
      if (rlLimit != null && rlRemaining != null) {
        rateLimitNotifier.value = RateLimitStatus(
          limit: rlLimit,
          remaining: rlRemaining,
          resetAt: rlReset != null
              ? DateTime.fromMillisecondsSinceEpoch(rlReset * 1000, isUtc: true)
              : null,
          updatedAt: DateTime.now().toUtc(),
        );
      }

      if (resp.statusCode == 401) {
        onAuthInvalidated?.call();
        throw GitHubAuthRequiredException(resp.bodyText);
      }

      if (resp.statusCode == 403 || resp.statusCode == 429) {
        final retryAfter = int.tryParse(resp.headers['retry-after'] ?? '');
        final isSecondaryRateLimit =
            resp.statusCode == 403 &&
            resp.bodyText.toLowerCase().contains('secondary rate limit');
        if (attempt < rateLimitPolicy.maxAttempts - 1 &&
            (retryAfter != null ||
                rlRemaining == 0 ||
                isSecondaryRateLimit ||
                resp.statusCode == 429)) {
          final wait = rateLimitPolicy.computeDelay(
            attempt: attempt,
            retryAfterSeconds: retryAfter,
            rateLimitRemaining: rlRemaining,
            rateLimitResetEpochSeconds: rlReset,
          );
          await Future<void>.delayed(wait);
          continue;
        }
      }
      return resp;
    }
    throw GitHubStorageException(429, 'GitHub rate limit retries exhausted');
  }

  void _assertWritable([RepositoryDescriptor? repo]) {
    if (readOnlyPreview) {
      throw GitHubStorageException(
        405,
        'Repository writes are disabled in read-only preview mode.',
      );
    }
    if (testWritesOnly &&
        repo != null &&
        !repo.name.toLowerCase().startsWith('lumestead-test-')) {
      throw GitHubStorageException(
        403,
        'Dev safety rail active (LUMESTEAD_TEST_WRITES_ONLY=true): writes are blocked for "${repo.fullName}" (only lumestead-test-* repositories may be edited).',
      );
    }
  }
}
