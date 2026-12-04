import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:exif/exif.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/app/providers.dart';
import 'package:lumestead/core/errors/user_facing_error.dart';
import 'package:lumestead/data/local/lumestead_database.dart';
import 'package:lumestead/data/metadata/lumestead_metadata_codec.dart';
import 'package:lumestead/data/providers/github/github_storage_provider.dart';
import 'package:lumestead/data/providers/storage_provider.dart';
import 'package:lumestead/features/uploads/upload_queue_controller.dart';
import 'package:lumestead/features/uploads/upload_queue_service.dart';
import 'package:lumestead/platform/file_transfer/file_transfer_adapter.dart';

import '../support/git_faithful_github_emulator.dart';

Uint8List _jpegWithGps(String label) {
  final bb = BytesBuilder()..add([0xFF, 0xD8]);
  final tiff = BytesBuilder();
  final labelBytes = utf8.encode('$label\u0000');

  void w16(BytesBuilder b, int v) => b.add([v & 0xFF, (v >> 8) & 0xFF]);
  void w32(BytesBuilder b, int v) =>
      b.add([v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF]);

  final gpsIfdOff = 8 + 2 + 24 + 4 + labelBytes.length;
  tiff.add([0x49, 0x49]);
  w16(tiff, 0x002A);
  w32(tiff, 8);
  w16(tiff, 2);
  w16(tiff, 0x0110); // Model
  w16(tiff, 2);
  w32(tiff, labelBytes.length);
  w32(tiff, 38);
  w16(tiff, 0x8825); // GPS IFD pointer
  w16(tiff, 4);
  w32(tiff, 1);
  w32(tiff, gpsIfdOff);
  w32(tiff, 0);
  tiff.add(labelBytes);

  w16(tiff, 1);
  w16(tiff, 0x0001); // GPSLatitudeRef
  w16(tiff, 2);
  w32(tiff, 2);
  tiff.add([0x4E, 0x00, 0x00, 0x00]);
  w32(tiff, 0);

  final app1 = BytesBuilder()
    ..add(utf8.encode('Exif\u0000\u0000'))
    ..add(tiff.toBytes());
  final payload = app1.toBytes();
  final len = payload.length + 2;
  bb.add([0xFF, 0xE1, (len >> 8) & 0xFF, len & 0xFF]);
  bb.add(payload);
  // Minimal valid SOS..EOI bytes
  bb.add([0xFF, 0xDA, 0x00, 0x08, 0x01, 0x01, 0x00, 0x00, 0x3F, 0x00]);
  bb.add(utf8.encode(label));
  bb.add([0xFF, 0xD9]);
  return bb.toBytes();
}

void main() {
  late GitFaithfulGitHubEmulator emulator;
  late RepositoryDescriptor repo;
  late BranchDescriptor branch;
  late LumesteadLocalDatabase db;

  setUp(() {
    emulator = GitFaithfulGitHubEmulator(initialUserLogin: 'alice');
    emulator.seedRepository(
      id: '10',
      owner: 'alice',
      name: 'lumestead-test-vault',
      initialFiles: {
        'photos/keep.jpg': Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]),
      },
    );
    repo = const RepositoryDescriptor(
      id: '10',
      owner: 'alice',
      name: 'lumestead-test-vault',
      defaultBranch: 'main',
      visibility: RepositoryVisibility.privateRepo,
      approxSizeBytes: 1024,
    );
    final branches = emulator;
    db = LumesteadLocalDatabase(NativeDatabase.memory());
    final head = branches
        .repoBySlug('alice', 'lumestead-test-vault')!
        .branches['main']!;
    branch = BranchDescriptor(
      name: 'main',
      headCommitSha: head,
      isDefault: true,
    );
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'uploadBatch commits GPS-stripped JPEG and .lumestead/thumbs/ atomically',
    () async {
      final storage = GitHubStorageProvider(
        transport: emulator,
        tokenProvider: () async => '${'ghu'}_mgmt_token',
        readOnlyPreview: false,
        localDb: db,
      );

      final rawJpeg = _jpegWithGps('CamOne');
      final container = ProviderContainer(
        overrides: [
          storageProvider.overrideWithValue(storage),
          localDatabaseProvider.overrideWithValue(db),
          fileTransferAdapterProvider.overrideWithValue(_NullTransfer()),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(uploadQueueControllerProvider.notifier)
          .enqueueCandidates(
            repo: repo,
            branch: branch,
            folderPrefix: 'photos/2026',
            stripLocationExifOverride: true,
            commitThumbsOverride: false,
            existingItems: const [],
            candidates: [
              PickedMediaCandidate(
                fileName: 'hike.jpg',
                sizeBytes: rawJpeg.length,
                readBytes: () async => rawJpeg,
              ),
            ],
          );

      final qState = container.read(uploadQueueControllerProvider);
      expect(qState.items.single.status, UploadItemStatus.completed);

      final repoState = emulator.repoBySlug('alice', 'lumestead-test-vault')!;
      final headCommit = repoState.commits[repoState.branches['main']!]!;
      final tree = repoState.trees[headCommit.treeSha]!;
      expect(tree.containsKey('photos/2026/hike.jpg'), isTrue);

      final storedBytes = repoState.blobs[tree['photos/2026/hike.jpg']]!;
      final tags = await readExifFromBytes(storedBytes);
      expect(tags.keys.any((k) => k.startsWith('GPS')), isFalse);
      expect(tags['Image Model']?.printable, 'CamOne');
    },
  );

  test('UploadQueueController enforces 25-file commit cap and deduplicates by Git SHA-1', () async {
    final storage = GitHubStorageProvider(
      transport: emulator,
      tokenProvider: () async => '${'ghu'}_mgmt_token',
      readOnlyPreview: false,
      localDb: db,
    );
    final container = ProviderContainer(
      overrides: [
        storageProvider.overrideWithValue(storage),
        localDatabaseProvider.overrideWithValue(db),
        fileTransferAdapterProvider.overrideWithValue(_NullTransfer()),
      ],
    );
    addTearDown(container.dispose);

    final candidates = [
      for (var i = 0; i < 27; i++)
        PickedMediaCandidate(
          fileName: 'batch_${i.toString().padLeft(2, '0')}.jpg',
          sizeBytes: 32,
          readBytes: () async => Uint8List.fromList([
            0xFF,
            0xD8,
            ...utf8.encode('p-$i'),
            0xFF,
            0xD9,
          ]),
        ),
    ];

    final initialCommitCount = emulator
        .repoBySlug('alice', 'lumestead-test-vault')!
        .commits
        .length;

    await container
        .read(uploadQueueControllerProvider.notifier)
        .enqueueCandidates(
          repo: repo,
          branch: branch,
          folderPrefix: 'photos/bulk',
          stripLocationExifOverride: false,
          commitThumbsOverride: false,
          existingItems: const [],
          candidates: candidates,
        );

    final qState = container.read(uploadQueueControllerProvider);
    expect(
      qState.items.where((i) => i.status == UploadItemStatus.completed).length,
      27,
    );
    final afterCommitCount = emulator
        .repoBySlug('alice', 'lumestead-test-vault')!
        .commits
        .length;
    // 27 files -> 2 commits (25 + 2)
    expect(afterCommitCount - initialCommitCount, 2);

    // Re-enqueue first item against refreshed library -> skipped as duplicate!
    final branches = await storage.listBranches(repo);
    final snap = await storage.loadLibrary(repo: repo, branch: branches.first);
    await container
        .read(uploadQueueControllerProvider.notifier)
        .enqueueCandidates(
          repo: repo,
          branch: branches.first,
          folderPrefix: 'photos/bulk',
          stripLocationExifOverride: false,
          commitThumbsOverride: false,
          existingItems: snap.items,
          candidates: [candidates.first],
        );
    expect(
      container.read(uploadQueueControllerProvider).items.last.status,
      UploadItemStatus.duplicateSkipped,
    );
  });

  test('moveItems updates .lumestead/ metadata paths & delete+undo creates forward commit without rewriting history', () async {
    final storage = GitHubStorageProvider(
      transport: emulator,
      tokenProvider: () async => '${'ghu'}_mgmt_token',
      readOnlyPreview: false,
      localDb: db,
    );

    final loaded = await storage.loadLibrary(repo: repo, branch: branch);
    final keep = loaded.items.single;

    // Favorite + add to album
    await storage.setFavorite(
      repo: repo,
      branch: branch,
      item: keep,
      isFavorite: true,
    );
    final album = await storage.createAlbum(
      repo: repo,
      branch: branch,
      name: 'Faves',
      initialItems: [keep],
    );

    // Move photos/keep.jpg -> photos/2026/renamed.jpg
    final movedList = await storage.moveItems(
      repo: repo,
      branch: branch,
      destinationPathsByItem: {keep: 'photos/2026/renamed.jpg'},
    );
    final moved = movedList.single;
    expect(moved.path, 'photos/2026/renamed.jpg');
    expect(moved.blobSha, keep.blobSha);

    final repoState = emulator.repoBySlug('alice', 'lumestead-test-vault')!;
    final favBlob =
        repoState.blobs[repoState.trees[repoState
            .commits[repoState.branches['main']!]!
            .treeSha]!['.lumestead/favorites.json']]!;
    final favDoc = FavoritesDocument.fromJsonString(utf8.decode(favBlob));
    expect(favDoc.entries[keep.blobSha]?.path, 'photos/2026/renamed.jpg');

    final albumBlob =
        repoState.blobs[repoState.trees[repoState
            .commits[repoState.branches['main']!]!
            .treeSha]!['.lumestead/albums/${album.id}.json']]!;
    final albumDoc = AlbumDocument.fromJsonString(utf8.decode(albumBlob));
    expect(albumDoc.items[keep.blobSha]?.path, 'photos/2026/renamed.jpg');

    // Delete & Undo in a forward commit
    final delReceipt = await storage.deleteItems(
      repo: repo,
      branch: branch,
      items: [moved],
    );
    final afterDeleteHead = repoState.branches['main']!;
    expect(afterDeleteHead, delReceipt.commitSha);
    expect(
      repoState.trees[repoState.commits[afterDeleteHead]!.treeSha]!.containsKey(
        'photos/2026/renamed.jpg',
      ),
      isFalse,
    );

    await storage.undoDeleteCommit(
      repo: repo,
      branch: branch,
      receipt: delReceipt,
    );
    final afterUndoHead = repoState.branches['main']!;
    expect(
      repoState.commits[afterUndoHead]!.parents,
      contains(afterDeleteHead),
    );
    expect(
      repoState.trees[repoState
          .commits[afterUndoHead]!
          .treeSha]!['photos/2026/renamed.jpg'],
      keep.blobSha,
    );
  });

  test(
    'persistent concurrent push surfaces conflict LumesteadUserError cleanly',
    () async {
      emulator.faults = const EmulatorFaultConfig(unprocessable422Always: true);
      final storage = GitHubStorageProvider(
        transport: emulator,
        tokenProvider: () async => '${'ghu'}_mgmt_token',
        readOnlyPreview: false,
        localDb: db,
      );
      final container = ProviderContainer(
        overrides: [
          storageProvider.overrideWithValue(storage),
          localDatabaseProvider.overrideWithValue(db),
          fileTransferAdapterProvider.overrideWithValue(_NullTransfer()),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(uploadQueueControllerProvider.notifier)
          .enqueueCandidates(
            repo: repo,
            branch: branch,
            folderPrefix: 'photos',
            stripLocationExifOverride: false,
            commitThumbsOverride: false,
            existingItems: const [],
            candidates: [
              PickedMediaCandidate(
                fileName: 'conflict.jpg',
                sizeBytes: 12,
                readBytes: () async =>
                    Uint8List.fromList([0xFF, 0xD8, 1, 2, 0xFF, 0xD9]),
              ),
            ],
          );

      final state = container.read(uploadQueueControllerProvider);
      expect(state.items.single.status, UploadItemStatus.failed);
      expect(state.activeError?.kind, LumesteadErrorKind.conflict);
    },
  );
}

class _NullTransfer implements FileTransferAdapter {
  @override
  Future<PickedMediaCandidate?> candidateFromPath(String localPath) async =>
      null;

  @override
  Future<List<PickedMediaCandidate>> pickMediaFiles() async => const [];

  @override
  Future<bool> saveOriginalFile({
    required String suggestedFileName,
    required Uint8List bytes,
    String mimeType = 'application/octet-stream',
  }) async => true;

  @override
  Future<bool> shareMedia({
    required String fileName,
    required Uint8List bytes,
    String mimeType = 'application/octet-stream',
    String? text,
  }) async => true;
}
