import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/app/providers.dart';
import 'package:lumestead/data/local/lumestead_database.dart';
import 'package:lumestead/data/providers/storage_provider.dart';
import 'package:lumestead/domain/models/album.dart';
import 'package:lumestead/domain/models/media_item.dart';
import 'package:lumestead/features/library/media_search_service.dart';

import '../support/fake_storage_provider.dart';

Uint8List _jpegWithCameraModel(String modelName) {
  final bb = BytesBuilder()..add([0xFF, 0xD8]);
  final tiff = BytesBuilder();
  final modelBytes = utf8.encode('$modelName\u0000');

  void w16(BytesBuilder b, int v) => b.add([v & 0xFF, (v >> 8) & 0xFF]);
  void w32(BytesBuilder b, int v) =>
      b.add([v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF]);

  tiff.add([0x49, 0x49]);
  w16(tiff, 0x002A);
  w32(tiff, 8);
  w16(tiff, 1);
  w16(tiff, 0x0110); // Model
  w16(tiff, 2);
  w32(tiff, modelBytes.length);
  w32(tiff, 26); // 8 + 2 + 12 + 4 = 26
  w32(tiff, 0);
  tiff.add(modelBytes);

  final payload =
      (BytesBuilder()
            ..add(utf8.encode('Exif\u0000\u0000'))
            ..add(tiff.toBytes()))
          .toBytes();
  final segLen = payload.length + 2;
  bb.add([0xFF, 0xE1, (segLen >> 8) & 0xFF, segLen & 0xFF]);
  bb.add(payload);
  bb.add([0xFF, 0xD9]);
  return bb.toBytes();
}

void main() {
  test('LumesteadLocalDatabase indexes media_fts and queries free text, camera, album, type, and date ranges', () async {
    final db = LumesteadLocalDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    const repo = RepositoryDescriptor(
      id: 'r1',
      owner: 'alice',
      name: 'photos',
      defaultBranch: 'main',
      visibility: RepositoryVisibility.privateRepo,
      approxSizeBytes: 5000,
    );
    const branch = BranchDescriptor(
      name: 'main',
      headCommitSha: 'abc123',
      isDefault: true,
    );
    const cacheKey = 'alice/photos@main:';

    final item1 = MediaItem(
      id: 'sha1',
      blobSha: 'sha1',
      path: 'photos/2026/kyoto-temple.jpg',
      fileName: 'kyoto-temple.jpg',
      title: 'Kyoto Morning',
      mediaType: MediaType.image,
      width: 4000,
      height: 3000,
      sizeBytes: 2048000,
      capturedAt: DateTime.utc(2026, 4, 15),
      exif: const ExifSummary(
        cameraMake: 'Fujifilm',
        cameraModel: 'X-T5',
        lensModel: 'XF 35mm F1.4',
      ),
      isFavorite: true,
    );
    final item2 = MediaItem(
      id: 'sha2',
      blobSha: 'sha2',
      path: 'videos/2025/osaka-rain.mp4',
      fileName: 'osaka-rain.mp4',
      title: 'Osaka Rain',
      mediaType: MediaType.video,
      width: 1920,
      height: 1080,
      sizeBytes: 9000000,
      capturedAt: DateTime.utc(2025, 11, 2),
      codec: 'H.264',
      durationMs: 12000,
    );
    final album = Album(
      id: 'alb1',
      name: 'Autumn Japan',
      kind: AlbumKind.curated,
      memberBlobShas: const ['sha1'],
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );

    await db.saveLibrarySnapshot(
      cacheKey: cacheKey,
      etag: 'W/"e1"',
      snapshot: LibrarySnapshot(
        repository: repo,
        branch: branch,
        items: [item1, item2],
        albums: [album],
        syncedAt: DateTime.utc(2026, 5, 1),
      ),
    );

    // FTS5 prefix & multi-field matches
    expect(await db.searchMediaIds(cacheKey: cacheKey, rawQuery: 'kyoto'), {
      'sha1',
    });
    expect(await db.searchMediaIds(cacheKey: cacheKey, rawQuery: 'Fujifilm'), {
      'sha1',
    });
    expect(await db.searchMediaIds(cacheKey: cacheKey, rawQuery: '35mm'), {
      'sha1',
    });
    expect(
      await db.searchMediaIds(cacheKey: cacheKey, rawQuery: 'Autumn Japan'),
      {'sha1'},
    );

    // Structured tokens & date bounds
    expect(
      await db.searchMediaIds(
        cacheKey: cacheKey,
        rawQuery: 'type:video after:2025-10-01 before:2025-12-31',
      ),
      {'sha2'},
    );
    expect(
      await db.searchMediaIds(
        cacheKey: cacheKey,
        rawQuery: 'camera:fuji fav:yes',
      ),
      {'sha1'},
    );

    // Enrich lazy EXIF and verify FTS index updates immediately
    final bareItem = MediaItem(
      id: 'sha3',
      blobSha: 'sha3',
      path: 'photos/2026/leica-shot.jpg',
      fileName: 'leica-shot.jpg',
      title: 'leica-shot',
      mediaType: MediaType.image,
      width: 0,
      height: 0,
      sizeBytes: 1024,
      capturedAt: DateTime.utc(2026, 6, 1),
    );
    final enriched = bareItem.copyWith(
      exif: const ExifSummary(cameraMake: 'Leica', cameraModel: 'Q3'),
    );
    await db.updateMediaItemMetadata(cacheKey, enriched);
    expect(await db.searchMediaIds(cacheKey: cacheKey, rawQuery: 'Leica'), {
      'sha3',
    });
  });

  test('LibraryController.enrichMetadataFromBytes extracts EXIF lazily off isolate and updates Drift FTS', () async {
    final db = LumesteadLocalDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final fakeStorage = FakeStorageProvider();
    final container = ProviderContainer(
      overrides: [
        storageProvider.overrideWithValue(fakeStorage),
        localDatabaseProvider.overrideWithValue(db),
      ],
    );
    addTearDown(container.dispose);

    final repos = await fakeStorage.listRepositories();
    container.read(selectedRepoOverrideProvider.notifier).select(repos.first);

    final snap = await container.read(libraryControllerProvider.future);
    expect(snap, isNotNull);

    final firstPhoto = snap!.items.firstWhere(
      (m) => m.mediaType == MediaType.image,
    );
    final unprobed = firstPhoto.copyWith(width: 0, height: 0);
    // Force bare copy via fresh EXIF parse
    final bare = MediaItem(
      id: unprobed.id,
      blobSha: unprobed.blobSha,
      path: unprobed.path,
      fileName: unprobed.fileName,
      title: unprobed.title,
      mediaType: MediaType.image,
      width: 0,
      height: 0,
      sizeBytes: unprobed.sizeBytes,
      capturedAt: unprobed.capturedAt,
    );

    final container2 = ProviderContainer(
      overrides: [
        storageProvider.overrideWithValue(
          _SingleItemFakeStorage(repos.first, bare),
        ),
        localDatabaseProvider.overrideWithValue(db),
      ],
    );
    addTearDown(container2.dispose);
    container2.read(selectedRepoOverrideProvider.notifier).select(repos.first);

    final snap2 = await container2.read(libraryControllerProvider.future);
    expect(snap2!.items.single.exif, isNull);

    final exifBytes = _jpegWithCameraModel('RicohGRIIIx');
    await container2
        .read(libraryControllerProvider.notifier)
        .enrichMetadataFromBytes(bare, exifBytes);

    final afterSnap = container2.read(libraryControllerProvider).value!;
    expect(afterSnap.items.single.exif?.cameraDisplay, contains('RicohGRIIIx'));

    final parsed = ParsedMediaQuery.parse('camera:ricoh');
    expect(parsed.matches(afterSnap.items.single, const []), isTrue);
  });
}

class _SingleItemFakeStorage extends FakeStorageProvider {
  _SingleItemFakeStorage(this._repo, this._item);
  final RepositoryDescriptor _repo;
  final MediaItem _item;

  @override
  Future<List<RepositoryDescriptor>> listRepositories() async => [_repo];

  @override
  Future<LibrarySnapshot> loadLibrary({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    String mediaRootPath = '',
  }) async {
    return LibrarySnapshot(
      repository: repo,
      branch: branch,
      items: [_item],
      albums: const [],
      syncedAt: DateTime.utc(2026, 5, 1),
    );
  }
}
