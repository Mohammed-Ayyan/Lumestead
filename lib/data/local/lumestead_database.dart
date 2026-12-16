import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/models/album.dart';
import '../../domain/models/media_item.dart';
import '../../features/library/media_search_service.dart';
import '../providers/google_drive/google_drive_models.dart';
import '../providers/storage_provider.dart';
import 'connection.dart';

/// Drift-backed local metadata index & ETag/preference store (Rule A3).
///
/// Strictly stores lightweight index rows and preferences—never media blobs.
class LumesteadLocalDatabase extends GeneratedDatabase {
  LumesteadLocalDatabase([QueryExecutor? executor])
    : super(executor ?? connectLumesteadDatabase());

  bool _ftsAvailable = true;

  @override
  int get schemaVersion => 4;

  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await _createCoreTables();
    },
    onUpgrade: (m, from, to) async {
      await _createCoreTables();
    },
  );

  Future<void> _createCoreTables() async {
    await customStatement('''
        CREATE TABLE IF NOT EXISTS cached_repos (
          id TEXT PRIMARY KEY,
          owner TEXT NOT NULL,
          name TEXT NOT NULL,
          default_branch TEXT NOT NULL,
          is_private INTEGER NOT NULL,
          approx_size_bytes INTEGER NOT NULL,
          has_lumestead_meta INTEGER NOT NULL DEFAULT 0
        );
      ''');
    await customStatement('''
        CREATE TABLE IF NOT EXISTS etag_cache (
          cache_key TEXT PRIMARY KEY,
          etag TEXT NOT NULL,
          branch_head TEXT NOT NULL,
          synced_at TEXT NOT NULL
        );
      ''');
    await customStatement('''
        CREATE TABLE IF NOT EXISTS cached_media (
          cache_key TEXT NOT NULL,
          id TEXT NOT NULL,
          json_payload TEXT NOT NULL,
          PRIMARY KEY (cache_key, id)
        );
      ''');
    await customStatement('''
        CREATE TABLE IF NOT EXISTS cached_albums (
          cache_key TEXT NOT NULL,
          id TEXT NOT NULL,
          json_payload TEXT NOT NULL,
          PRIMARY KEY (cache_key, id)
        );
      ''');
    await customStatement('''
        CREATE TABLE IF NOT EXISTS app_prefs (
          pref_key TEXT PRIMARY KEY,
          pref_value TEXT NOT NULL
        );
      ''');
    await customStatement('''
        CREATE TABLE IF NOT EXISTS upload_queue (
          id TEXT PRIMARY KEY,
          repo_id TEXT NOT NULL,
          branch_name TEXT NOT NULL,
          target_path TEXT NOT NULL,
          local_source_path TEXT,
          blob_sha TEXT,
          size_bytes INTEGER NOT NULL,
          status TEXT NOT NULL,
          error_message TEXT,
          strip_gps INTEGER NOT NULL DEFAULT 1,
          commit_thumb INTEGER NOT NULL DEFAULT 0,
          retry_count INTEGER NOT NULL DEFAULT 0,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        );
      ''');
    await customStatement('''
        CREATE TABLE IF NOT EXISTS media_search_docs (
          cache_key TEXT NOT NULL,
          id TEXT NOT NULL,
          title TEXT NOT NULL,
          file_name TEXT NOT NULL,
          path TEXT NOT NULL,
          camera TEXT NOT NULL,
          lens TEXT NOT NULL,
          codec TEXT NOT NULL,
          albums_text TEXT NOT NULL,
          capture_date TEXT NOT NULL,
          capture_year INTEGER NOT NULL,
          media_type TEXT NOT NULL,
          is_favorite INTEGER NOT NULL DEFAULT 0,
          search_blob TEXT NOT NULL,
          PRIMARY KEY (cache_key, id)
        );
      ''');
    await customStatement('''
        CREATE TABLE IF NOT EXISTS google_accounts (
          account_id TEXT PRIMARY KEY,
          email TEXT NOT NULL,
          display_name TEXT,
          avatar_url TEXT,
          status TEXT NOT NULL DEFAULT 'connected',
          quota_used_bytes INTEGER NOT NULL DEFAULT 0,
          quota_limit_bytes INTEGER NOT NULL DEFAULT 0,
          quota_usage_in_drive_bytes INTEGER NOT NULL DEFAULT 0,
          quota_usage_in_trash_bytes INTEGER NOT NULL DEFAULT 0,
          last_synced_at TEXT,
          created_at TEXT NOT NULL
        );
      ''');
    try {
      await customStatement('''
        CREATE VIRTUAL TABLE IF NOT EXISTS media_fts USING fts5(
          cache_key UNINDEXED,
          media_id UNINDEXED,
          title,
          file_name,
          path,
          camera,
          lens,
          codec,
          albums_text,
          capture_year,
          capture_date,
          media_type
        );
      ''');
    } catch (_) {
      _ftsAvailable = false;
    }
  }

  Future<void> saveRepositories(List<RepositoryDescriptor> repos) async {
    await transaction(() async {
      await customStatement('DELETE FROM cached_repos');
      for (final r in repos) {
        await customStatement(
          'INSERT OR REPLACE INTO cached_repos (id, owner, name, default_branch, is_private, approx_size_bytes, has_lumestead_meta) VALUES (?, ?, ?, ?, ?, ?, ?)',
          [
            r.id,
            r.owner,
            r.name,
            r.defaultBranch,
            r.isPublic ? 0 : 1,
            r.approxSizeBytes,
            r.hasLumesteadMetadata ? 1 : 0,
          ],
        );
      }
    });
  }

  Future<List<RepositoryDescriptor>> loadRepositories() async {
    final rows = await customSelect(
      'SELECT id, owner, name, default_branch, is_private, approx_size_bytes, has_lumestead_meta FROM cached_repos',
    ).get();
    return rows
        .map(
          (r) => RepositoryDescriptor(
            id: r.read<String>('id'),
            owner: r.read<String>('owner'),
            name: r.read<String>('name'),
            defaultBranch: r.read<String>('default_branch'),
            visibility: r.read<int>('is_private') == 0
                ? RepositoryVisibility.publicRepo
                : RepositoryVisibility.privateRepo,
            approxSizeBytes: r.read<int>('approx_size_bytes'),
            hasLumesteadMetadata: r.read<int>('has_lumestead_meta') == 1,
          ),
        )
        .toList(growable: false);
  }

  Future<String?> getEtag(String cacheKey) async {
    final rows = await customSelect(
      'SELECT etag FROM etag_cache WHERE cache_key = ?',
      variables: [Variable.withString(cacheKey)],
    ).get();
    if (rows.isEmpty) return null;
    return rows.first.read<String>('etag');
  }

  Future<void> saveLibrarySnapshot({
    required String cacheKey,
    required String? etag,
    required LibrarySnapshot snapshot,
  }) async {
    await transaction(() async {
      if (etag != null && etag.isNotEmpty) {
        await customStatement(
          'INSERT OR REPLACE INTO etag_cache (cache_key, etag, branch_head, synced_at) VALUES (?, ?, ?, ?)',
          [
            cacheKey,
            etag,
            snapshot.branch.headCommitSha,
            snapshot.syncedAt.toUtc().toIso8601String(),
          ],
        );
      }
      await customStatement('DELETE FROM cached_media WHERE cache_key = ?', [
        cacheKey,
      ]);
      await customStatement(
        'DELETE FROM media_search_docs WHERE cache_key = ?',
        [cacheKey],
      );
      if (_ftsAvailable) {
        try {
          await customStatement('DELETE FROM media_fts WHERE cache_key = ?', [
            cacheKey,
          ]);
        } catch (_) {
          _ftsAvailable = false;
        }
      }
      for (final m in snapshot.items) {
        await customStatement(
          'INSERT OR REPLACE INTO cached_media (cache_key, id, json_payload) VALUES (?, ?, ?)',
          [cacheKey, m.id, jsonEncode(m.toJson())],
        );
        await _upsertSearchRow(
          cacheKey,
          m,
          ParsedMediaQuery.albumNamesForItem(m, snapshot.albums),
        );
      }
      await customStatement('DELETE FROM cached_albums WHERE cache_key = ?', [
        cacheKey,
      ]);
      for (final a in snapshot.albums) {
        await customStatement(
          'INSERT OR REPLACE INTO cached_albums (cache_key, id, json_payload) VALUES (?, ?, ?)',
          [
            cacheKey,
            a.id,
            jsonEncode({
              'id': a.id,
              'name': a.name,
              'kind': a.kind.name,
              'description': a.description,
              'coverMediaId': a.coverMediaId,
              'folderPrefix': a.folderPrefix,
              'memberBlobShas': a.memberBlobShas,
              'createdAt': a.createdAt.toUtc().toIso8601String(),
              'updatedAt': a.updatedAt.toUtc().toIso8601String(),
            }),
          ],
        );
      }
    });
  }

  Future<void> updateMediaItemMetadata(
    String cacheKey,
    MediaItem item, {
    List<String> albumNames = const [],
  }) async {
    await customStatement(
      'INSERT OR REPLACE INTO cached_media (cache_key, id, json_payload) VALUES (?, ?, ?)',
      [cacheKey, item.id, jsonEncode(item.toJson())],
    );
    await _upsertSearchRow(cacheKey, item, albumNames);
  }

  Future<void> _upsertSearchRow(
    String cacheKey,
    MediaItem item,
    List<String> albumNames,
  ) async {
    final cam = item.exif?.cameraDisplay ?? '';
    final lens = item.exif?.lensModel ?? '';
    final codec = item.codec ?? '';
    final albumsText = albumNames.join(' ');
    final captureDate = item.capturedAt
        .toUtc()
        .toIso8601String()
        .split('T')
        .first;
    final captureYear = item.capturedAt.year;
    final mediaTypeStr = item.mediaType == MediaType.video ? 'video' : 'photo';
    final blob = [
      item.title,
      item.fileName,
      item.path,
      cam,
      lens,
      codec,
      albumsText,
      captureDate,
      '$captureYear',
      mediaTypeStr,
    ].join(' ').toLowerCase();

    await customStatement(
      '''
      INSERT OR REPLACE INTO media_search_docs (
        cache_key, id, title, file_name, path, camera, lens, codec,
        albums_text, capture_date, capture_year, media_type, is_favorite, search_blob
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        cacheKey,
        item.id,
        item.title,
        item.fileName,
        item.path,
        cam,
        lens,
        codec,
        albumsText,
        captureDate,
        captureYear,
        mediaTypeStr,
        item.isFavorite ? 1 : 0,
        blob,
      ],
    );

    if (_ftsAvailable) {
      try {
        await customStatement(
          'DELETE FROM media_fts WHERE cache_key = ? AND media_id = ?',
          [cacheKey, item.id],
        );
        await customStatement(
          '''
          INSERT INTO media_fts (
            cache_key, media_id, title, file_name, path, camera, lens, codec,
            albums_text, capture_year, capture_date, media_type
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
          ''',
          [
            cacheKey,
            item.id,
            item.title,
            item.fileName,
            item.path,
            cam,
            lens,
            codec,
            albumsText,
            '$captureYear',
            captureDate,
            mediaTypeStr,
          ],
        );
      } catch (_) {
        _ftsAvailable = false;
      }
    }
  }

  /// Queries indexed library items using SQLite FTS5 (`media_fts`) plus
  /// structured filters (`year:`, `camera:`, `lens:`, `album:`, `type:`, `fav:`,
  /// `after:`, `before:`), falling back to `media_search_docs` when FTS5 is absent.
  Future<Set<String>> searchMediaIds({
    required String cacheKey,
    required String rawQuery,
  }) async {
    final parsed = ParsedMediaQuery.parse(rawQuery);
    if (parsed.isEmpty) {
      final all = await customSelect(
        'SELECT id FROM media_search_docs WHERE cache_key = ?',
        variables: [Variable.withString(cacheKey)],
      ).get();
      return {for (final r in all) r.read<String>('id')};
    }

    final whereClauses = <String>['d.cache_key = ?'];
    final vars = <Variable>[Variable.withString(cacheKey)];

    if (parsed.mediaType != null) {
      whereClauses.add('d.media_type = ?');
      vars.add(
        Variable.withString(
          parsed.mediaType == MediaType.video ? 'video' : 'photo',
        ),
      );
    }
    if (parsed.favoritesOnly == true) {
      whereClauses.add('d.is_favorite = 1');
    }
    if (parsed.year != null) {
      whereClauses.add('d.capture_year = ?');
      vars.add(Variable.withInt(parsed.year!));
    }
    if (parsed.cameraFilter != null) {
      whereClauses.add('LOWER(d.camera) LIKE ?');
      vars.add(Variable.withString('%${parsed.cameraFilter!}%'));
    }
    if (parsed.lensFilter != null) {
      whereClauses.add('LOWER(d.lens) LIKE ?');
      vars.add(Variable.withString('%${parsed.lensFilter!}%'));
    }
    if (parsed.albumFilter != null) {
      whereClauses.add('LOWER(d.albums_text) LIKE ?');
      vars.add(Variable.withString('%${parsed.albumFilter!}%'));
    }
    if (parsed.afterDate != null) {
      final d = parsed.afterDate!.toUtc().toIso8601String().split('T').first;
      whereClauses.add('d.capture_date >= ?');
      vars.add(Variable.withString(d));
    }
    if (parsed.beforeDate != null) {
      final d = parsed.beforeDate!.toUtc().toIso8601String().split('T').first;
      whereClauses.add('d.capture_date <= ?');
      vars.add(Variable.withString(d));
    }

    if (_ftsAvailable && parsed.freeTerms.isNotEmpty) {
      try {
        final ftsExpr = parsed.freeTerms
            .map((t) => '"${t.replaceAll('"', '""')}"*')
            .join(' AND ');
        final ftsRows = await customSelect(
          '''
          SELECT d.id
          FROM media_search_docs d
          JOIN media_fts f
            ON f.cache_key = d.cache_key AND f.media_id = d.id
          WHERE ${whereClauses.join(' AND ')}
            AND media_fts MATCH ?
          ''',
          variables: [...vars, Variable.withString(ftsExpr)],
        ).get();
        return {for (final r in ftsRows) r.read<String>('id')};
      } catch (_) {
        // Fall back safely to LIKE search if punctuation/FTS5 unavailable.
      }
    }

    for (final term in parsed.freeTerms) {
      whereClauses.add('d.search_blob LIKE ?');
      vars.add(Variable.withString('%$term%'));
    }
    final rows = await customSelect(
      'SELECT d.id FROM media_search_docs d WHERE ${whereClauses.join(' AND ')}',
      variables: vars,
    ).get();
    return {for (final r in rows) r.read<String>('id')};
  }

  Future<LibrarySnapshot?> loadLibrarySnapshot({
    required String cacheKey,
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
  }) async {
    final etagRows = await customSelect(
      'SELECT synced_at FROM etag_cache WHERE cache_key = ?',
      variables: [Variable.withString(cacheKey)],
    ).get();
    final mediaRows = await customSelect(
      'SELECT json_payload FROM cached_media WHERE cache_key = ?',
      variables: [Variable.withString(cacheKey)],
    ).get();
    if (mediaRows.isEmpty && etagRows.isEmpty) return null;

    final items = mediaRows
        .map(
          (r) => MediaItem.fromJson(
            jsonDecode(r.read<String>('json_payload')) as Map<String, dynamic>,
          ),
        )
        .toList(growable: false);

    final albumRows = await customSelect(
      'SELECT json_payload FROM cached_albums WHERE cache_key = ?',
      variables: [Variable.withString(cacheKey)],
    ).get();
    final albums = albumRows
        .map((r) {
          final m = jsonDecode(
            r.read<String>('json_payload'),
          ) as Map<String, dynamic>;
          final kindStr = m['kind'] as String? ?? 'curated';
          final kind = AlbumKind.values.firstWhere(
            (k) => k.name == kindStr,
            orElse: () => AlbumKind.curated,
          );
          return Album(
            id: m['id'] as String,
            name: m['name'] as String,
            kind: kind,
            description: m['description'] as String? ?? '',
            coverMediaId: m['coverMediaId'] as String?,
            folderPrefix: m['folderPrefix'] as String?,
            memberBlobShas:
                ((m['memberBlobShas'] as List<dynamic>?) ?? const [])
                    .cast<String>(),
            createdAt: DateTime.parse(m['createdAt'] as String).toUtc(),
            updatedAt: DateTime.parse(m['updatedAt'] as String).toUtc(),
          );
        })
        .toList(growable: false);

    final syncedAt = etagRows.isNotEmpty
        ? DateTime.parse(etagRows.first.read<String>('synced_at')).toUtc()
        : DateTime.now().toUtc();

    return LibrarySnapshot(
      repository: repo,
      branch: branch,
      items: items,
      albums: albums,
      syncedAt: syncedAt,
      hasLumesteadFolder: repo.hasLumesteadMetadata,
    );
  }

  Future<void> setPref(String key, String value) async {
    await customStatement(
      'INSERT OR REPLACE INTO app_prefs (pref_key, pref_value) VALUES (?, ?)',
      [key, value],
    );
  }

  Future<String?> getPref(String key) async {
    final rows = await customSelect(
      'SELECT pref_value FROM app_prefs WHERE pref_key = ?',
      variables: [Variable.withString(key)],
    ).get();
    if (rows.isEmpty) return null;
    return rows.first.read<String>('pref_value');
  }

  Future<void> deletePref(String key) async {
    await customStatement('DELETE FROM app_prefs WHERE pref_key = ?', [key]);
  }

  Future<void> upsertUploadQueueRow({
    required String id,
    required String repoId,
    required String branchName,
    required String targetPath,
    String? localSourcePath,
    String? blobSha,
    required int sizeBytes,
    required String status,
    String? errorMessage,
    required bool stripGps,
    required bool commitThumb,
    required int retryCount,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) async {
    await customStatement(
      '''
      INSERT OR REPLACE INTO upload_queue (
        id, repo_id, branch_name, target_path, local_source_path, blob_sha,
        size_bytes, status, error_message, strip_gps, commit_thumb,
        retry_count, created_at, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        id,
        repoId,
        branchName,
        targetPath,
        localSourcePath,
        blobSha,
        sizeBytes,
        status,
        errorMessage,
        stripGps ? 1 : 0,
        commitThumb ? 1 : 0,
        retryCount,
        createdAt.toUtc().toIso8601String(),
        updatedAt.toUtc().toIso8601String(),
      ],
    );
  }

  Future<List<Map<String, dynamic>>> loadUploadQueueRows(String repoId) async {
    final rows = await customSelect(
      'SELECT * FROM upload_queue WHERE repo_id = ? ORDER BY created_at ASC',
      variables: [Variable.withString(repoId)],
    ).get();
    return [for (final r in rows) r.data];
  }

  Future<void> deleteUploadQueueRow(String id) async {
    await customStatement('DELETE FROM upload_queue WHERE id = ?', [id]);
  }

  Future<void> clearCompletedUploadQueueRows(String repoId) async {
    await customStatement(
      "DELETE FROM upload_queue WHERE repo_id = ? AND status IN ('completed', 'duplicateSkipped')",
      [repoId],
    );
  }

  Future<void> clearAllCache() async {
    await transaction(() async {
      await customStatement('DELETE FROM cached_repos');
      await customStatement('DELETE FROM etag_cache');
      await customStatement('DELETE FROM cached_media');
      await customStatement('DELETE FROM cached_albums');
      await customStatement('DELETE FROM upload_queue');
      await customStatement('DELETE FROM media_search_docs');
      if (_ftsAvailable) {
        try {
          await customStatement('DELETE FROM media_fts');
        } catch (_) {}
      }
    });
  }

  Future<void> saveGoogleAccount(GoogleAccountDescriptor account) async {
    await customStatement(
      '''
      INSERT OR REPLACE INTO google_accounts (
        account_id, email, display_name, avatar_url, status,
        quota_used_bytes, quota_limit_bytes, quota_usage_in_drive_bytes,
        quota_usage_in_trash_bytes, last_synced_at, created_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        account.accountId,
        account.email,
        account.displayName,
        account.avatarUrl,
        account.status.name,
        account.quota?.usedBytes ?? 0,
        account.quota?.limitBytes ?? 0,
        account.quota?.usageInDriveBytes ?? 0,
        account.quota?.usageInTrashBytes ?? 0,
        account.lastSyncedAt?.toUtc().toIso8601String(),
        account.createdAt.toUtc().toIso8601String(),
      ],
    );
  }

  Future<List<GoogleAccountDescriptor>> loadGoogleAccounts() async {
    final rows = await customSelect(
      'SELECT * FROM google_accounts ORDER BY created_at ASC',
    ).get();
    return rows
        .map((r) {
          final statusStr = r.read<String>('status');
          final used = r.read<int>('quota_used_bytes');
          final limit = r.read<int>('quota_limit_bytes');
          final driveUsed = r.read<int>('quota_usage_in_drive_bytes');
          final trashUsed = r.read<int>('quota_usage_in_trash_bytes');
          final lastSyncedRaw = r.readNullable<String>('last_synced_at');
          return GoogleAccountDescriptor(
            accountId: r.read<String>('account_id'),
            email: r.read<String>('email'),
            displayName: r.readNullable<String>('display_name'),
            avatarUrl: r.readNullable<String>('avatar_url'),
            status: GoogleAccountStatus.values.firstWhere(
              (s) => s.name == statusStr,
              orElse: () => GoogleAccountStatus.connected,
            ),
            quota: (used > 0 || limit > 0)
                ? DriveQuotaInfo(
                    usedBytes: used,
                    limitBytes: limit,
                    usageInDriveBytes: driveUsed,
                    usageInTrashBytes: trashUsed,
                  )
                : null,
            lastSyncedAt: lastSyncedRaw != null
                ? DateTime.parse(lastSyncedRaw).toUtc()
                : null,
            createdAt: DateTime.parse(r.read<String>('created_at')).toUtc(),
          );
        })
        .toList(growable: false);
  }

  Future<void> deleteGoogleAccount(String accountId) async {
    final cacheKey = 'gdrive:$accountId:drive';
    await transaction(() async {
      await customStatement(
        'DELETE FROM google_accounts WHERE account_id = ?',
        [accountId],
      );
      await customStatement('DELETE FROM cached_media WHERE cache_key = ?', [
        cacheKey,
      ]);
      await customStatement('DELETE FROM cached_albums WHERE cache_key = ?', [
        cacheKey,
      ]);
      await customStatement('DELETE FROM etag_cache WHERE cache_key = ?', [
        cacheKey,
      ]);
      await customStatement(
        'DELETE FROM media_search_docs WHERE cache_key = ?',
        [cacheKey],
      );
      if (_ftsAvailable) {
        try {
          await customStatement('DELETE FROM media_fts WHERE cache_key = ?', [
            cacheKey,
          ]);
        } catch (_) {}
      }
    });
  }
}
