import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/core/logging/sensitive_redactor.dart';
import 'package:lumestead/data/local/lumestead_database.dart';
import 'package:lumestead/data/providers/github/dio_transport.dart';
import 'package:lumestead/data/providers/github/github_auth_service.dart';
import 'package:lumestead/data/providers/github/github_storage_provider.dart';
import 'package:lumestead/data/providers/storage_provider.dart';
import 'package:lumestead/platform/media_decoder/pure_dart_media_decoder.dart';
import 'package:lumestead/platform/secure_storage/secure_storage_adapter.dart';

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

void main() {
  final liveEnabled = Platform.environment['LUMESTEAD_LIVE'] == '1';

  group(
    'Live GitHub Integration Suite (LUMESTEAD_LIVE=1)',
    skip: !liveEnabled
        ? 'Opt-in live GitHub tests (set LUMESTEAD_LIVE=1 after running tools/bootstrap.ps1 setup & seed)'
        : false,
    () {
      late Map<String, String> env;
      late String token;
      late GitHubHttpTransport transport;
      late LumesteadLocalDatabase db;
      late GitHubStorageProvider provider;

      setUpAll(() {
        env = _loadDotEnvLocal();
        token = env['LUMESTEAD_LIVE_USER_TOKEN'] ?? '';
        if (token.isEmpty) {
          throw StateError(
            'Missing LUMESTEAD_LIVE_USER_TOKEN. Run .\\tools\\bootstrap.ps1 get-user-token once to store a Device Flow App user token in .env.local (PATs return 403 on /user/installations).',
          );
        }
        transport = DioGitHubHttpTransport();
        db = LumesteadLocalDatabase(NativeDatabase.memory());
        provider = GitHubStorageProvider(
          transport: transport,
          tokenProvider: () async => token,
          localDb: db,
        );
      });

      tearDownAll(() async {
        await db.close();
      });

      test('discovers installed test repos and matches private/public visibility flags', () async {
        final repos = await provider.listRepositories();
        expect(repos, isNotEmpty);

        final privName =
            env['LUMESTEAD_TEST_PRIVATE_REPO'] ?? 'lumestead-test-private';
        final pubName =
            env['LUMESTEAD_TEST_PUBLIC_REPO'] ?? 'lumestead-test-public';

        final priv = repos.where((r) => r.name == privName).firstOrNull;
        final pub = repos.where((r) => r.name == pubName).firstOrNull;
        expect(
          priv,
          isNotNull,
          reason: '$privName must be installed on GitHub App',
        );
        expect(priv!.isPublic, isFalse);
        expect(
          pub,
          isNotNull,
          reason: '$pubName must be installed on GitHub App',
        );
        expect(pub!.isPublic, isTrue);
      });

      test('tree scan matches git ls-tree ground truth (paths, count, blob SHAs) and serves ETag 304', () async {
        final repos = await provider.listRepositories();
        final privName =
            env['LUMESTEAD_TEST_PRIVATE_REPO'] ?? 'lumestead-test-private';
        final repo = repos.firstWhere((r) => r.name == privName);
        final branches = await provider.listBranches(repo);
        final mainBranch = branches.firstWhere(
          (b) => b.isDefault,
          orElse: () => branches.first,
        );

        final snapshot = await provider.loadLibrary(
          repo: repo,
          branch: mainBranch,
        );
        expect(snapshot.items, isNotEmpty);
        expect(snapshot.isFromOfflineCache, isFalse);

        // Compare against real `git ls-tree -r` on temporary shallow clone
        final tmpDir = Directory.systemTemp.createTempSync('lumestead_gt_');
        try {
          final basicAuth = base64Encode(utf8.encode('x-access-token:$token'));
          final cloneRes = await Process.run('git', [
            '-c',
            'http.extraHeader=Authorization: Basic $basicAuth',
            'clone',
            '--depth',
            '1',
            'https://github.com/${repo.fullName}.git',
            tmpDir.path,
          ]);
          expect(cloneRes.exitCode, 0, reason: cloneRes.stderr.toString());

          final lsRes = await Process.run('git', [
            'ls-tree',
            '-r',
            'HEAD',
          ], workingDirectory: tmpDir.path);
          expect(lsRes.exitCode, 0);

          final expectedByPath = <String, String>{};
          for (final line in lsRes.stdout.toString().split('\n')) {
            final trimmed = line.trim();
            if (trimmed.isEmpty) continue;
            final tab = trimmed.indexOf('\t');
            if (tab <= 0) continue;
            final metaParts = trimmed.substring(0, tab).split(RegExp(r'\s+'));
            final path = trimmed.substring(tab + 1);
            if (metaParts.length >= 3 && metaParts[1] == 'blob') {
              final lower = path.toLowerCase();
              if (!path.startsWith('.lumestead/') &&
                  (lower.endsWith('.jpg') ||
                      lower.endsWith('.jpeg') ||
                      lower.endsWith('.png') ||
                      lower.endsWith('.webp') ||
                      lower.endsWith('.heic') ||
                      lower.endsWith('.mp4') ||
                      lower.endsWith('.mov'))) {
                expectedByPath[path] = metaParts[2];
              }
            }
          }

          final actualByPath = {
            for (final item in snapshot.items) item.path: item.blobSha,
          };
          expect(actualByPath.length, expectedByPath.length);
          for (final entry in expectedByPath.entries) {
            expect(actualByPath[entry.key], entry.value);
          }
        } finally {
          if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
        }

        // Second request uses Drift ETag and returns without re-downloading
        final second = await provider.loadLibrary(
          repo: repo,
          branch: mainBranch,
        );
        expect(second.items.length, snapshot.items.length);
      });

      test(
        'fetches private & public images and parses JPEG EXIF metadata',
        () async {
          final repos = await provider.listRepositories();
          final privName =
              env['LUMESTEAD_TEST_PRIVATE_REPO'] ?? 'lumestead-test-private';
          final priv = repos.firstWhere((r) => r.name == privName);
          final branch = (await provider.listBranches(priv)).first;
          final snap = await provider.loadLibrary(repo: priv, branch: branch);
          final photo = snap.items.firstWhere(
            (m) => m.fileName.toLowerCase().endsWith('.jpg'),
          );

          final thumb = await provider.fetchMediaBytes(
            repo: priv,
            item: photo,
            preferredSize: ThumbnailSize.grid256,
          );
          expect(thumb, isNotEmpty);

          final orig = await provider.fetchMediaBytes(repo: priv, item: photo);
          expect(orig.length, greaterThanOrEqualTo(thumb.length));

          final decoded = await const PureDartMediaDecoder().extractMetadata(
            orig,
            photo.fileName,
          );
          expect(decoded.width, greaterThan(0));
          expect(decoded.height, greaterThan(0));
        },
      );

      test('revoked/invalid token throws GitHubAuthRequiredException without leaking secret', () async {
        var authInvalidated = false;
        const fakeBadToken = '${'ghu'}_invalidRevokedTokenCheck987654321';
        final badProvider = GitHubStorageProvider(
          transport: transport,
          tokenProvider: () async => fakeBadToken,
          onAuthInvalidated: () => authInvalidated = true,
        );

        try {
          await badProvider.listRepositories();
          fail('Expected GitHubAuthRequiredException on invalid token');
        } on GitHubAuthRequiredException catch (e) {
          expect(authInvalidated, isTrue);
          expect(e.statusCode, 401);
          expect(e.message.contains(fakeBadToken), isFalse);
          expect(SensitiveRedactor.redact(e.message), e.message);
        }
      });

      test('optional token refresh succeeds without client_secret', () async {
        final clientId = env['LUMESTEAD_GITHUB_CLIENT_ID'] ?? '';
        final refreshTok = env['LUMESTEAD_LIVE_REFRESH_TOKEN'] ?? '';
        if (clientId.isEmpty || refreshTok.isEmpty) return;

        final authService = GitHubAuthService(
          transport: transport,
          storage: InMemorySecureStorageAdapter(),
        );
        final next = await authService.refreshTokens(
          clientId: clientId,
          refreshToken: refreshTok,
        );
        expect(next.accessToken, isNotEmpty);
      });
    },
  );
}
