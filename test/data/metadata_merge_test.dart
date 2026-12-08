import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/data/metadata/lumestead_metadata_codec.dart';
import 'package:lumestead/data/providers/github/github_storage_provider.dart';
import 'package:lumestead/data/providers/storage_provider.dart';
import 'package:lumestead/domain/models/album.dart';
import 'package:lumestead/domain/models/media_item.dart';

import '../support/git_faithful_github_emulator.dart';

void main() {
  group('LumesteadMetadataMerger (two-client conflict resolution)', () {
    test('merges concurrent album edits preserving newer adds and tombstones identically in A->B and B->A orders', () {
      final t1 = DateTime.utc(2026, 12, 1, 10, 0);
      final t2 = DateTime.utc(2026, 12, 1, 10, 5);
      final t3 = DateTime.utc(2026, 12, 1, 10, 10);

      final clientA = AlbumDocument(
        id: 'alb-1',
        name: 'Kyoto Autumn',
        createdAt: t1,
        updatedAt: t2,
        items: {
          'sha-a': MetadataItemEntry(
            path: 'photos/a.jpg',
            state: MembershipState.active,
            addedAt: t1,
            modifiedAt: t1,
            actor: 'win-a',
          ),
          'sha-b': MetadataItemEntry(
            path: 'photos/b.jpg',
            state: MembershipState.tombstone, // removed by Client A at t2
            modifiedAt: t2,
            actor: 'win-a',
          ),
        },
      );

      final clientB = AlbumDocument(
        id: 'alb-1',
        name: 'Kyoto Autumn Selects', // renamed later at t3
        createdAt: t1,
        updatedAt: t3,
        items: {
          'sha-a': MetadataItemEntry(
            path: 'photos/a.jpg',
            state: MembershipState.active,
            addedAt: t1,
            modifiedAt: t1,
            actor: 'win-a',
          ),
          'sha-b': MetadataItemEntry(
            path: 'photos/b.jpg',
            state: MembershipState.active,
            addedAt: t1,
            modifiedAt: t1,
            actor: 'android-b',
          ),
          'sha-c': MetadataItemEntry(
            path: 'photos/c.jpg',
            state: MembershipState.active, // added concurrently by Client B
            addedAt: t3,
            modifiedAt: t3,
            actor: 'android-b',
          ),
        },
      );

      final mergedAB = LumesteadMetadataMerger.mergeAlbum(clientA, clientB);
      final mergedBA = LumesteadMetadataMerger.mergeAlbum(clientB, clientA);

      expect(mergedAB.name, 'Kyoto Autumn Selects');
      expect(mergedAB.items['sha-a']?.state, MembershipState.active);
      expect(mergedAB.items['sha-b']?.state, MembershipState.tombstone);
      expect(mergedAB.items['sha-c']?.state, MembershipState.active);
      expect(mergedAB.toJsonString(), equals(mergedBA.toJsonString()));
    });

    test('mergeFavorites and mergeManifest converge identically in both orders including smart albums', () {
      final t1 = DateTime.utc(2026, 12, 1, 9, 0);
      final t2 = DateTime.utc(2026, 12, 1, 9, 5);

      final favA = FavoritesDocument(
        updatedAt: t2,
        entries: {
          'sha1': MetadataItemEntry(
            path: 'photos/1.jpg',
            state: MembershipState.tombstone,
            modifiedAt: t2,
            actor: 'win',
          ),
        },
      );
      final favB = FavoritesDocument(
        updatedAt: t1,
        entries: {
          'sha1': MetadataItemEntry(
            path: 'photos/1.jpg',
            state: MembershipState.active,
            modifiedAt: t2,
            actor: 'android',
          ),
          'sha2': MetadataItemEntry(
            path: 'photos/2.jpg',
            state: MembershipState.active,
            modifiedAt: t1,
            actor: 'android',
          ),
        },
      );

      expect(
        LumesteadMetadataMerger.mergeFavorites(favA, favB).toJsonString(),
        equals(
          LumesteadMetadataMerger.mergeFavorites(favB, favA).toJsonString(),
        ),
      );

      final manA = LumesteadManifestDocument(
        createdAt: t1,
        updatedAt: t1,
        smartAlbums: [
          ManifestSmartAlbumEntry(
            id: 'smart-pano',
            name: 'Panoramas',
            query: const SmartAlbumQuery(
              mediaType: MediaType.image,
              minAspectRatio: 2.0,
            ),
            createdAt: t1,
            updatedAt: t1,
          ),
        ],
      );
      final manB = LumesteadManifestDocument(
        createdAt: t1,
        updatedAt: t2,
        smartAlbums: [
          ManifestSmartAlbumEntry(
            id: 'smart-vid-2026',
            name: '2026 Clips',
            query: const SmartAlbumQuery(
              mediaType: MediaType.video,
              year: 2026,
            ),
            createdAt: t2,
            updatedAt: t2,
          ),
        ],
      );

      final manAB = LumesteadMetadataMerger.mergeManifest(manA, manB);
      final manBA = LumesteadMetadataMerger.mergeManifest(manB, manA);
      expect(manAB.smartAlbums.length, 2);
      expect(manAB.toJsonString(), equals(manBA.toJsonString()));
    });
  });

  group('GitHubStorageProvider .lumestead/ resilience', () {
    const repo = RepositoryDescriptor(
      id: '42',
      owner: 'bob',
      name: 'lumestead-test-meta',
      defaultBranch: 'main',
      visibility: RepositoryVisibility.privateRepo,
      approxSizeBytes: 1000,
    );

    test(
      'gracefully browses repository with missing .lumestead/ directory',
      () async {
        final emulator = GitFaithfulGitHubEmulator(initialUserLogin: 'bob');
        emulator.seedRepository(
          id: '42',
          owner: 'bob',
          name: 'lumestead-test-meta',
          initialFiles: {
            'photos/plain.jpg': Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]),
          },
        );
        final storage = GitHubStorageProvider(
          transport: emulator,
          tokenProvider: () async => '${'ghu'}_tok',
        );
        final branch = (await storage.listBranches(repo)).first;
        final snap = await storage.loadLibrary(repo: repo, branch: branch);
        expect(snap.hasLumesteadFolder, isFalse);
        expect(snap.metadataRequiresNewerReader, isFalse);
        expect(snap.items.length, 1);
        expect(snap.albums.where((a) => a.kind != AlbumKind.folder), isEmpty);
        expect(
          snap.albums.where((a) => a.kind == AlbumKind.folder).single.name,
          'photos',
        );
      },
    );

    test('unknown newer minSupportedReader opens read-only and blocks writes without corrupting repo', () async {
      final emulator = GitFaithfulGitHubEmulator(initialUserLogin: 'bob');
      final futureManifest = LumesteadManifestDocument(
        schemaVersion: 5,
        minSupportedReader: 99,
        createdAt: DateTime.utc(2026, 12, 1),
        updatedAt: DateTime.utc(2026, 12, 1),
        smartAlbums: [
          ManifestSmartAlbumEntry(
            id: 'smart-favs',
            name: 'Best Shots',
            query: const SmartAlbumQuery(favoritesOnly: true),
            createdAt: DateTime.utc(2026, 12, 1),
            updatedAt: DateTime.utc(2026, 12, 1),
          ),
        ],
      );
      emulator.seedRepository(
        id: '42',
        owner: 'bob',
        name: 'lumestead-test-meta',
        initialFiles: {
          'photos/a.jpg': Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]),
          '.lumestead/manifest.json': Uint8List.fromList(
            utf8.encode(futureManifest.toJsonString()),
          ),
        },
      );
      final storage = GitHubStorageProvider(
        transport: emulator,
        tokenProvider: () async => '${'ghu'}_tok',
        readOnlyPreview: false,
      );
      final branch = (await storage.listBranches(repo)).first;
      final snap = await storage.loadLibrary(repo: repo, branch: branch);
      expect(snap.metadataRequiresNewerReader, isTrue);
      expect(snap.minSupportedReader, 99);
      final nonFolder = snap.albums
          .where((a) => a.kind != AlbumKind.folder)
          .toList();
      expect(nonFolder.single.kind, AlbumKind.smart);
      expect(nonFolder.single.name, 'Best Shots');

      await expectLater(
        storage.createAlbum(repo: repo, branch: branch, name: 'Should Fail'),
        throwsA(isA<GitHubStorageException>()),
      );
    });

    test(
      'tolerates corrupt manifest, favorites, and album JSON without crashing',
      () async {
        final emulator = GitFaithfulGitHubEmulator(initialUserLogin: 'bob');
        emulator.seedRepository(
          id: '42',
          owner: 'bob',
          name: 'lumestead-test-meta',
          initialFiles: {
            'photos/a.jpg': Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]),
            '.lumestead/manifest.json': Uint8List.fromList(
              utf8.encode('{bad json'),
            ),
            '.lumestead/favorites.json': Uint8List.fromList(
              utf8.encode('not json'),
            ),
            '.lumestead/albums/broken.json': Uint8List.fromList(
              utf8.encode('{"id": 123'),
            ),
          },
        );
        final storage = GitHubStorageProvider(
          transport: emulator,
          tokenProvider: () async => '${'ghu'}_tok',
        );
        final branch = (await storage.listBranches(repo)).first;
        final snap = await storage.loadLibrary(repo: repo, branch: branch);
        expect(snap.items.length, 1);
        expect(snap.metadataWarnings.length, 3);
        expect(snap.metadataRequiresNewerReader, isFalse);
      },
    );
  });
}
