import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lumestead/data/local/lumestead_database.dart';
import 'package:lumestead/data/providers/github/github_storage_provider.dart';
import 'package:lumestead/data/providers/storage_provider.dart';
import 'package:lumestead/domain/models/album.dart';
import 'package:lumestead/domain/models/media_item.dart';
import 'package:lumestead/platform/secure_storage/flutter_secure_storage_adapter.dart';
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
    'Android Keystore secure storage write/read/delete and Drift SQLite offline cache',
    (tester) async {
      const probeKey = 'lumestead_p4_android_cred_probe';
      final probeToken = ['LUMESTEAD', 'ANDROID', 'PROBE', '456789'].join('_');

      final storage = FlutterSecureStorageAdapter();
      await storage.write(key: probeKey, value: probeToken);
      final readBack = await storage.read(key: probeKey);
      expect(readBack, probeToken);
      await storage.delete(key: probeKey);
      expect(await storage.read(key: probeKey), isNull);

      final supportDir = await getApplicationSupportDirectory();
      final dbFile = File('${supportDir.path}/lumestead_index.sqlite');

      const repo = RepositoryDescriptor(
        id: 'repo-android-offline',
        owner: 'lumestead-test-owner',
        name: 'lumestead-test-android',
        defaultBranch: 'main',
        visibility: RepositoryVisibility.privateRepo,
        approxSizeBytes: 2048,
        hasLumesteadMetadata: true,
      );
      const branch = BranchDescriptor(
        name: 'main',
        headCommitSha: 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
        isDefault: true,
      );
      final cacheKey = '${repo.fullName}@${branch.name}:';

      final db1 = LumesteadLocalDatabase();
      await db1.saveRepositories([repo]);
      await db1.saveLibrarySnapshot(
        cacheKey: cacheKey,
        etag: '"p4-android-etag"',
        snapshot: LibrarySnapshot(
          repository: repo,
          branch: branch,
          items: [
            MediaItem(
              id: 'android-img-1',
              blobSha: '3333333333333333333333333333333333333333',
              path: 'photos/2025/canyon.jpg',
              fileName: 'canyon.jpg',
              title: 'Canyon Dusk',
              mediaType: MediaType.image,
              width: 1600,
              height: 1200,
              sizeBytes: 310000,
              capturedAt: DateTime.utc(2025, 9, 2),
            ),
          ],
          albums: [
            Album(
              id: 'album-canyon',
              name: 'Canyon',
              kind: AlbumKind.curated,
              memberBlobShas: const [
                '3333333333333333333333333333333333333333',
              ],
              createdAt: DateTime.utc(2025, 9, 2),
              updatedAt: DateTime.utc(2025, 9, 2),
            ),
          ],
          syncedAt: DateTime.utc(2025, 9, 3),
          hasLumesteadFolder: true,
        ),
      );
      await db1.close();
      expect(await dbFile.exists(), isTrue);

      final db2 = LumesteadLocalDatabase();
      final offlineProvider = GitHubStorageProvider(
        transport: _OfflineFailingTransport(),
        tokenProvider: () async => 'dummy-offline-test',
        localDb: db2,
      );
      final snap = await offlineProvider.loadLibrary(
        repo: repo,
        branch: branch,
      );
      expect(snap.isFromOfflineCache, isTrue);
      expect(snap.items.length, 1);
      await db2.close();

      debugPrint('[P4_ANDROID_RUNTIME] keyStore=PASS db=${dbFile.path}');
    },
  );
}
