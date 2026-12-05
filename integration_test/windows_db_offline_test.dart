import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lumestead/data/local/lumestead_database.dart';
import 'package:lumestead/data/providers/github/github_storage_provider.dart';
import 'package:lumestead/data/providers/storage_provider.dart';
import 'package:lumestead/domain/models/album.dart';
import 'package:lumestead/domain/models/media_item.dart';
import 'package:path_provider/path_provider.dart';

class _OfflineFailingTransport implements GitHubHttpTransport {
  @override
  Future<HttpResponseData> send({
    required String method,
    required Uri url,
    required Map<String, String> headers,
    Object? body,
  }) async {
    throw const SocketException('Simulated offline network failure');
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Drift SQLite resolves outside OneDrive in AppData and serves offline cache',
    (tester) async {
      final supportDir = await getApplicationSupportDirectory();
      final normalized = supportDir.path.replaceAll('/', '\\').toLowerCase();
      expect(normalized, isNot(contains('onedrive')));
      expect(normalized, contains('appdata'));

      const repo = RepositoryDescriptor(
        id: 'repo-offline-test',
        owner: 'lumestead-test-owner',
        name: 'lumestead-test-offline',
        defaultBranch: 'main',
        visibility: RepositoryVisibility.privateRepo,
        approxSizeBytes: 1024,
        hasLumesteadMetadata: true,
      );
      const branch = BranchDescriptor(
        name: 'main',
        headCommitSha: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        isDefault: true,
      );
      final cacheKey = '${repo.fullName}@${branch.name}:';

      final seededItems = [
        MediaItem(
          id: 'offline-img-1',
          blobSha: '1111111111111111111111111111111111111111',
          path: 'photos/2025/sunset.jpg',
          fileName: 'sunset.jpg',
          title: 'Sunset Peak',
          mediaType: MediaType.image,
          width: 1600,
          height: 1200,
          sizeBytes: 245000,
          capturedAt: DateTime.utc(2025, 8, 12, 18, 30),
        ),
        MediaItem(
          id: 'offline-vid-2',
          blobSha: '2222222222222222222222222222222222222222',
          path: 'videos/2025/stream.mp4',
          fileName: 'stream.mp4',
          title: 'Mountain Stream',
          mediaType: MediaType.video,
          width: 1920,
          height: 1080,
          sizeBytes: 980000,
          durationMs: 9000,
          capturedAt: DateTime.utc(2025, 8, 13, 9, 15),
        ),
      ];
      final seededAlbums = [
        Album(
          id: 'album-summer',
          name: 'Summer Trail',
          kind: AlbumKind.curated,
          memberBlobShas: const [
            '1111111111111111111111111111111111111111',
            '2222222222222222222222222222222222222222',
          ],
          createdAt: DateTime.utc(2025, 8, 12),
          updatedAt: DateTime.utc(2025, 8, 13),
        ),
      ];

      final db1 = LumesteadLocalDatabase();
      await db1.saveRepositories([repo]);
      await db1.saveLibrarySnapshot(
        cacheKey: cacheKey,
        etag: '"p4-offline-etag"',
        snapshot: LibrarySnapshot(
          repository: repo,
          branch: branch,
          items: seededItems,
          albums: seededAlbums,
          syncedAt: DateTime.utc(2025, 8, 14),
          hasLumesteadFolder: true,
        ),
      );
      await db1.close();

      final dbFile = File('${supportDir.path}\\lumestead_index.sqlite');
      expect(await dbFile.exists(), isTrue);
      debugPrint(
        '[P4_WIN_DB] path=${dbFile.path} bytes=${await dbFile.length()}',
      );

      // Reopen in fresh database instance and read via offline-failing provider
      final db2 = LumesteadLocalDatabase();
      final offlineProvider = GitHubStorageProvider(
        transport: _OfflineFailingTransport(),
        tokenProvider: () async => 'dummy-offline-test',
        localDb: db2,
      );

      final loadedRepos = await db2.loadRepositories();
      expect(loadedRepos.map((r) => r.id), contains(repo.id));

      final offlineSnapshot = await offlineProvider.loadLibrary(
        repo: repo,
        branch: branch,
      );
      expect(offlineSnapshot.isFromOfflineCache, isTrue);
      expect(offlineSnapshot.items.length, 2);
      expect(offlineSnapshot.albums.length, 1);

      await db2.close();
    },
  );
}
