import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/data/providers/github/github_storage_provider.dart';
import 'package:lumestead/data/providers/storage_provider.dart';

import '../support/git_faithful_github_emulator.dart';

void main() {
  test(
    'emulator blob, tree, and commit SHA-1 hashes match real git CLI objects',
    () async {
      final tmpDir = Directory.systemTemp.createTempSync(
        'lumestead_git_verify_',
      );
      addTearDown(() {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      });

      final init = await Process.run('git', [
        'init',
      ], workingDirectory: tmpDir.path);
      expect(init.exitCode, 0, reason: init.stderr.toString());

      final nestedDir = Directory('${tmpDir.path}/photos/2026')
        ..createSync(recursive: true);
      final imgBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);
      final noteBytes = Uint8List.fromList(utf8.encode('hello lumestead\n'));
      File('${nestedDir.path}/kyoto.jpg').writeAsBytesSync(imgBytes);
      File('${tmpDir.path}/readme.txt').writeAsBytesSync(noteBytes);

      await Process.run('git', ['add', '-A'], workingDirectory: tmpDir.path);
      const ts = 1764892800;
      final commitRes = await Process.run(
        'git',
        [
          '-c',
          'user.name=Lumestead Test',
          '-c',
          'user.email=test@lumestead.local',
          'commit',
          '-m',
          'Initial commit',
        ],
        workingDirectory: tmpDir.path,
        environment: {
          'GIT_AUTHOR_DATE': '$ts +0000',
          'GIT_COMMITTER_DATE': '$ts +0000',
        },
      );
      expect(commitRes.exitCode, 0, reason: commitRes.stderr.toString());

      final realCommitSha = (await Process.run('git', [
        'rev-parse',
        'HEAD',
      ], workingDirectory: tmpDir.path)).stdout.toString().trim();
      final realTreeSha = (await Process.run('git', [
        'rev-parse',
        'HEAD^{tree}',
      ], workingDirectory: tmpDir.path)).stdout.toString().trim();
      final realImgBlobSha = (await Process.run('git', [
        'hash-object',
        'photos/2026/kyoto.jpg',
      ], workingDirectory: tmpDir.path)).stdout.toString().trim();

      final emu = GitFaithfulGitHubEmulator();
      final seeded = emu.seedRepository(
        initialFiles: {
          'photos/2026/kyoto.jpg': imgBytes,
          'readme.txt': noteBytes,
        },
      );
      final emuHeadSha = seeded.branches['main']!;
      final emuTreeSha = seeded.commits[emuHeadSha]!.treeSha;

      expect(GitFaithfulGitHubEmulator.hashBlob(imgBytes), realImgBlobSha);
      expect(emuTreeSha, realTreeSha);
      expect(emuHeadSha, realCommitSha);
    },
  );

  test('emulator enforces non-fast-forward 422, supports truncated subtrees, Range 206, and concurrent-push recovery', () async {
    final emu = GitFaithfulGitHubEmulator(
      faults: const EmulatorFaultConfig(
        concurrentPushBeforeRefPatch: true,
        forceTruncatedRecursiveTree: true,
      ),
    );
    final img = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);
    emu.seedRepository(
      owner: 'alice',
      name: 'lumestead-test-private',
      initialFiles: {'photos/kyoto.jpg': img},
    );

    final provider = GitHubStorageProvider(
      transport: emu,
      tokenProvider: () async => '${'ghu'}_emulatorToken123456',
    );

    final repos = await provider.listRepositories();
    expect(repos.single.fullName, 'alice/lumestead-test-private');

    final branches = await provider.listBranches(repos.single);
    final snap = await provider.loadLibrary(
      repo: repos.single,
      branch: branches.single,
    );
    expect(snap.items.length, 1);
    expect(snap.items.single.path, 'photos/kyoto.jpg');

    // Concurrent external commit triggers 422 once, then retry succeeds cleanly.
    final album = await provider.createAlbum(
      repo: repos.single,
      branch: branches.single,
      name: 'Autumn',
      initialItems: snap.items,
    );
    expect(album.memberBlobShas, [snap.items.single.blobSha]);

    // Verify Range 206 support
    final rangeResp = await emu.send(
      method: 'GET',
      url: Uri.parse(
        'https://api.github.com/repos/alice/lumestead-test-private/git/blobs/${snap.items.single.blobSha}',
      ),
      headers: const {
        'Accept': 'application/vnd.github.v3.raw',
        'Range': 'bytes=0-3',
      },
    );
    expect(rangeResp.statusCode, 206);
    expect(rangeResp.bodyBytes, Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]));
  });

  test('emulator fault modes cover ETag 304, 403/429 rate-limit retries, archived, protected, SAML, and suspended', () async {
    final emu = GitFaithfulGitHubEmulator(
      faults: const EmulatorFaultConfig(
        rateLimitStatus403Once: true,
        rateLimitRetryAfterSeconds: 0,
        tooManyRequests429Once: true,
      ),
    );
    final img = Uint8List.fromList([
      0x89,
      0x50,
      0x4E,
      0x47,
      0x0D,
      0x0A,
      0x1A,
      0x0A,
    ]);
    emu.seedRepository(
      owner: 'alice',
      name: 'lumestead-test-private',
      initialFiles: {'a.png': img},
    );

    final provider = GitHubStorageProvider(
      transport: emu,
      tokenProvider: () async => '${'ghu'}_emulatorToken123456',
    );
    final r1 = await provider.listRepositories();
    expect(r1.length, 1);

    final repo = r1.single;
    final head =
        ((await emu.send(
                  method: 'GET',
                  url: Uri.parse(
                    'https://api.github.com/repos/alice/lumestead-test-private/git/ref/heads/main',
                  ),
                  headers: const {},
                )).jsonBody['object']
                as Map<String, dynamic>)['sha']
            as String;
    emu.faults = const EmulatorFaultConfig(serverError502Once: true);
    final treeResp = await emu.send(
      method: 'GET',
      url: Uri.parse(
        'https://api.github.com/repos/alice/lumestead-test-private/git/trees/$head?recursive=1',
      ),
      headers: const {},
    );
    expect(treeResp.statusCode, 502);

    final treeOk = await emu.send(
      method: 'GET',
      url: Uri.parse(
        'https://api.github.com/repos/alice/lumestead-test-private/git/trees/$head?recursive=1',
      ),
      headers: const {},
    );
    expect(treeOk.statusCode, 200);
    final etag = treeOk.headers['etag']!;
    final tree304 = await emu.send(
      method: 'GET',
      url: Uri.parse(
        'https://api.github.com/repos/alice/lumestead-test-private/git/trees/$head?recursive=1',
      ),
      headers: {'If-None-Match': etag},
    );
    expect(tree304.statusCode, 304);

    emu.faults = const EmulatorFaultConfig(
      suspendedInstallation: true,
      samlSsoRequired: true,
    );
    final inspection = await provider.inspectInstallations();
    expect(inspection.hasSuspendedOnly, isTrue);
    expect(inspection.ssoOrganizations, ['4242']);

    emu.faults = const EmulatorFaultConfig(archivedRepo: true);
    await expectLater(
      provider.createAlbum(
        repo: repo,
        branch: BranchDescriptor(
          name: 'main',
          headCommitSha: head,
          isDefault: true,
        ),
        name: 'Locked',
      ),
      throwsA(
        isA<GitHubStorageException>().having(
          (e) => e.statusCode,
          'statusCode',
          403,
        ),
      ),
    );

    emu.faults = const EmulatorFaultConfig(protectedBranch: true);
    await expectLater(
      provider.createAlbum(
        repo: repo,
        branch: BranchDescriptor(
          name: 'main',
          headCommitSha: head,
          isDefault: true,
        ),
        name: 'Protected',
      ),
      throwsA(
        isA<GitHubStorageException>().having(
          (e) => e.statusCode,
          'statusCode',
          422,
        ),
      ),
    );
  });
}
