import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:exif/exif.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/core/utils/jpeg_gps_stripper.dart';
import 'package:lumestead/data/local/lumestead_database.dart';
import 'package:lumestead/data/providers/github/dio_transport.dart';
import 'package:lumestead/data/providers/github/github_storage_provider.dart';
import 'package:lumestead/data/providers/storage_provider.dart';

Map<String, String> _loadDotEnvLocal() {
  final merged = Map<String, String>.from(Platform.environment);
  final file = File('.env.local');
  if (!file.existsSync()) return merged;
  for (final rawLine in file.readAsLinesSync()) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final eq = line.indexOf('=');
    if (eq <= 0) continue;
    final key = line.substring(0, eq).trim();
    final value = line.substring(eq + 1).trim();
    if (!merged.containsKey(key) && value.isNotEmpty) {
      merged[key] = value;
    }
  }
  return merged;
}

Uint8List _minimalJpegBytes() {
  final seed = File('tools/seed_assets/lumestead_demo_001.jpg');
  if (seed.existsSync()) return seed.readAsBytesSync();
  return Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0xFF, 0xD9]);
}

void main() {
  final liveEnabled = Platform.environment['LUMESTEAD_LIVE'] == '1';

  group(
    'Live GitHub Write Suite on throwaway branch (LUMESTEAD_LIVE=1)',
    skip: !liveEnabled
        ? 'Opt-in live write tests (set LUMESTEAD_LIVE=1 with Management token in .env.local)'
        : false,
    () {
      late String token;
      late GitHubHttpTransport transport;
      late LumesteadLocalDatabase db;
      late GitHubStorageProvider provider;
      late RepositoryDescriptor targetRepo;
      String? createdBranchRef;

      setUpAll(() async {
        final env = _loadDotEnvLocal();
        token = env['LUMESTEAD_MANAGEMENT_LIVE_USER_TOKEN'] ?? '';
        if (token.isEmpty) {
          throw StateError(
            'Missing LUMESTEAD_MANAGEMENT_LIVE_USER_TOKEN. Run `node tools/get_user_token.mjs --mode management`.',
          );
        }
        transport = DioGitHubHttpTransport();
        db = LumesteadLocalDatabase(NativeDatabase.memory());
        provider = GitHubStorageProvider(
          transport: transport,
          tokenProvider: () async => token,
          readOnlyPreview: false,
          localDb: db,
        );

        final repos = await provider.listRepositories();
        final safeTestRepos = repos
            .where((r) => r.name.startsWith('lumestead-test-'))
            .toList();
        if (safeTestRepos.isEmpty) {
          throw StateError(
            'Refusing to run write tests: no installed repository starts with `lumestead-test-`.',
          );
        }
        targetRepo =
            safeTestRepos.where((r) => !r.isPublic).firstOrNull ??
            safeTestRepos.first;
      });

      tearDownAll(() async {
        if (createdBranchRef != null) {
          await transport.send(
            method: 'DELETE',
            url: Uri.parse(
              'https://api.github.com/repos/${targetRepo.owner}/${targetRepo.name}/git/$createdBranchRef',
            ),
            headers: {
              'Authorization': 'Bearer $token',
              'Accept': 'application/vnd.github+json',
            },
          );
        }
        await db.close();
      });

      test('upload, GPS strip, dedup, rename, delete, undo, and album sync on throwaway branch', () async {
        if (!targetRepo.name.startsWith('lumestead-test-')) {
          fail('Safety guard: repository name must begin with lumestead-test-');
        }

        final mainBranch = (await provider.listBranches(targetRepo))
            .firstWhere((b) => b.isDefault);
        final runId = DateTime.now().millisecondsSinceEpoch;
        final branchName = 'test/run-$runId';
        createdBranchRef = 'refs/heads/$branchName';

        final createRefResp = await transport.send(
          method: 'POST',
          url: Uri.parse(
            'https://api.github.com/repos/${targetRepo.owner}/${targetRepo.name}/git/refs',
          ),
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/vnd.github+json',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'ref': createdBranchRef,
            'sha': mainBranch.headCommitSha,
          }),
        );
        expect(createRefResp.statusCode, 201);

        final branch = BranchDescriptor(
          name: branchName,
          headCommitSha: mainBranch.headCommitSha,
          isDefault: false,
        );

        // 1. Upload lossless GPS-stripped JPEG
        final stripped = JpegGpsStripper.stripGpsMetadata(_minimalJpegBytes())
            .bytes;
        final afterTags = await readExifFromBytes(stripped);
        expect(afterTags.keys.any((k) => k.startsWith('GPS')), isFalse);

        final uploadReceipt = await provider.uploadBatch(
          repo: targetRepo,
          branch: branch,
          entries: [
            UploadBatchEntry(
              targetPath: 'photos/live-test/shot-$runId.jpg',
              bytes: stripped,
            ),
          ],
        );
        final uploaded = uploadReceipt.uploadedItems.single;

        // 2. Rename item on throwaway branch
        final renamed = await provider.renameItem(
          repo: targetRepo,
          branch: branch,
          item: uploaded,
          newFileName: 'shot-$runId-renamed.jpg',
        );
        expect(renamed.blobSha, uploaded.blobSha);

        // 3. Album sync & favourite
        await provider.setFavorite(
          repo: targetRepo,
          branch: branch,
          item: renamed,
          isFavorite: true,
        );
        await provider.createAlbum(
          repo: targetRepo,
          branch: branch,
          name: 'Live Run $runId',
          initialItems: [renamed],
        );

        // 4. Delete & Undo restore commit
        final delReceipt = await provider.deleteItems(
          repo: targetRepo,
          branch: branch,
          items: [renamed],
        );
        await provider.undoDeleteCommit(
          repo: targetRepo,
          branch: branch,
          receipt: delReceipt,
        );

        final latestBranches = await provider.listBranches(targetRepo);
        final updatedBranch = latestBranches.firstWhere(
          (b) => b.name == branchName,
        );
        final finalSnap = await provider.loadLibrary(
          repo: targetRepo,
          branch: updatedBranch,
        );
        expect(finalSnap.items.any((m) => m.path == renamed.path), isTrue);
        expect(
          finalSnap.albums.any((a) => a.name == 'Live Run $runId'),
          isTrue,
        );
      });
    },
  );
}
