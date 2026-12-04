import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/core/logging/sensitive_redactor.dart';
import 'package:lumestead/data/local/lumestead_database.dart';
import 'package:lumestead/data/providers/github/github_storage_provider.dart';
import 'package:lumestead/data/providers/storage_provider.dart';

class FakeGitHubTransport implements GitHubHttpTransport {
  final List<
    ({String method, String url, Map<String, String> headers, Object? body})
  >
  requests = [];
  int refPatchAttempts = 0;
  bool forceOffline = false;
  bool forceUnauthorized = false;
  bool return304OnMatchingEtag = false;
  String? lastTreeIfNoneMatch;

  @override
  Future<HttpResponseData> send({
    required String method,
    required Uri url,
    required Map<String, String> headers,
    Object? body,
  }) async {
    requests.add((
      method: method,
      url: url.toString(),
      headers: headers,
      body: body,
    ));

    if (forceOffline) {
      throw Exception('Simulated socket disconnect');
    }

    if (forceUnauthorized) {
      return HttpResponseData(
        statusCode: 401,
        bodyBytes: Uint8List.fromList(
          utf8.encode(
            '{"message":"Bad credentials for token ${'ghu'}_secret_abc1234567890"}',
          ),
        ),
      );
    }

    final path = url.path;

    // App installation repository discovery
    if (method == 'GET' && path.endsWith('/user/installations')) {
      return HttpResponseData(
        statusCode: 200,
        headers: const {
          'x-ratelimit-limit': '5000',
          'x-ratelimit-remaining': '4920',
          'x-ratelimit-reset': '1900000000',
        },
        bodyBytes: Uint8List.fromList(
          utf8.encode(
            jsonEncode({
              'installations': [
                {'id': 99},
              ],
            }),
          ),
        ),
      );
    }

    if (method == 'GET' &&
        path.endsWith('/user/installations/99/repositories')) {
      return HttpResponseData(
        statusCode: 200,
        headers: const {
          'x-ratelimit-limit': '5000',
          'x-ratelimit-remaining': '4919',
          'x-ratelimit-reset': '1900000000',
        },
        bodyBytes: Uint8List.fromList(
          utf8.encode(
            jsonEncode({
              'repositories': [
                {
                  'id': 1,
                  'name': 'photos-private',
                  'owner': {'login': 'alice'},
                  'default_branch': 'main',
                  'private': true,
                  'size': 2048,
                },
                {
                  'id': 2,
                  'name': 'photos-public',
                  'owner': {'login': 'alice'},
                  'default_branch': 'main',
                  'private': false,
                  'size': 512,
                },
              ],
            }),
          ),
        ),
      );
    }

    // ETag conditional GET + truncated recursive tree triggers subtree traversal
    if (method == 'GET' &&
        path.endsWith('/git/trees/head-sha-1') &&
        url.queryParameters['recursive'] == '1') {
      lastTreeIfNoneMatch = headers['If-None-Match'];
      if (return304OnMatchingEtag && lastTreeIfNoneMatch == '"etag-tree-1"') {
        return HttpResponseData(
          statusCode: 304,
          headers: const {
            'etag': '"etag-tree-1"',
            'x-ratelimit-limit': '5000',
            'x-ratelimit-remaining': '4918',
          },
          bodyBytes: Uint8List(0),
        );
      }
      return HttpResponseData(
        statusCode: 200,
        headers: const {'etag': '"etag-tree-1"'},
        bodyBytes: Uint8List.fromList(
          utf8.encode(jsonEncode({'truncated': true, 'tree': <dynamic>[]})),
        ),
      );
    }

    if (method == 'GET' && path.endsWith('/git/trees/head-sha-1')) {
      return HttpResponseData(
        statusCode: 200,
        bodyBytes: Uint8List.fromList(
          utf8.encode(
            jsonEncode({
              'tree': [
                {'path': 'photos', 'type': 'tree', 'sha': 'subtree-photos'},
              ],
            }),
          ),
        ),
      );
    }

    if (method == 'GET' && path.endsWith('/git/trees/subtree-photos')) {
      return HttpResponseData(
        statusCode: 200,
        bodyBytes: Uint8List.fromList(
          utf8.encode(
            jsonEncode({
              'tree': [
                {
                  'path': 'kyoto.jpg',
                  'type': 'blob',
                  'sha': '1111111111111111111111111111111111111111',
                  'size': 204800,
                },
              ],
            }),
          ),
        ),
      );
    }

    // Concurrent commit simulation (first PATCH returns 422, second returns 200)
    if (method == 'GET' && path.endsWith('/git/ref/heads/main')) {
      return HttpResponseData(
        statusCode: 200,
        bodyBytes: Uint8List.fromList(
          utf8.encode(
            jsonEncode({
              'object': {'sha': 'commit-sha-1'},
            }),
          ),
        ),
      );
    }
    if (method == 'GET' && path.endsWith('/git/commits/commit-sha-1')) {
      return HttpResponseData(
        statusCode: 200,
        bodyBytes: Uint8List.fromList(
          utf8.encode(
            jsonEncode({
              'tree': {'sha': 'base-tree-1'},
            }),
          ),
        ),
      );
    }
    if (method == 'GET' && path.endsWith('/git/trees/base-tree-1')) {
      return HttpResponseData(
        statusCode: 200,
        bodyBytes: Uint8List.fromList(
          utf8.encode(jsonEncode({'tree': <dynamic>[]})),
        ),
      );
    }
    if (method == 'POST' && path.endsWith('/git/blobs')) {
      return HttpResponseData(
        statusCode: 201,
        bodyBytes: Uint8List.fromList(
          utf8.encode(jsonEncode({'sha': 'new-blob-sha'})),
        ),
      );
    }
    if (method == 'POST' && path.endsWith('/git/trees')) {
      return HttpResponseData(
        statusCode: 201,
        bodyBytes: Uint8List.fromList(
          utf8.encode(jsonEncode({'sha': 'new-tree-sha'})),
        ),
      );
    }
    if (method == 'POST' && path.endsWith('/git/commits')) {
      return HttpResponseData(
        statusCode: 201,
        bodyBytes: Uint8List.fromList(
          utf8.encode(jsonEncode({'sha': 'new-commit-sha'})),
        ),
      );
    }
    if (method == 'PATCH' && path.endsWith('/git/refs/heads/main')) {
      refPatchAttempts++;
      if (refPatchAttempts == 1) {
        return HttpResponseData(
          statusCode: 422,
          bodyBytes: Uint8List.fromList(
            utf8.encode('{"message":"Update is not a fast forward"}'),
          ),
        );
      }
      return HttpResponseData(
        statusCode: 200,
        bodyBytes: Uint8List.fromList(
          utf8.encode(jsonEncode({'ref': 'refs/heads/main'})),
        ),
      );
    }

    return HttpResponseData(statusCode: 404, bodyBytes: Uint8List(0));
  }
}

void main() {
  test('GitHubStorageProvider discovers installed repos and tracks rate-limit headers', () async {
    final db = LumesteadLocalDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final transport = FakeGitHubTransport();
    final provider = GitHubStorageProvider(
      transport: transport,
      tokenProvider: () async => 'ghu_test_token_123456',
      localDb: db,
    );

    final repos = await provider.listRepositories();
    expect(repos.length, 2);
    expect(repos[0].isPublic, isFalse);
    expect(repos[1].isPublic, isTrue);
    expect(provider.rateLimitNotifier.value?.remaining, 4919);

    // Network failure falls back cleanly to Drift cached repositories
    transport.forceOffline = true;
    final cachedRepos = await provider.listRepositories();
    expect(cachedRepos.length, 2);
  });

  test('GitHubStorageProvider traverses subtrees, persists Drift ETag, handles 304 and offline cache, and retries non-fast-forward commits', () async {
    final db = LumesteadLocalDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final transport = FakeGitHubTransport();
    final provider = GitHubStorageProvider(
      transport: transport,
      tokenProvider: () async => 'ghu_test_token_123456',
      localDb: db,
    );

    const repo = RepositoryDescriptor(
      id: '1',
      owner: 'alice',
      name: 'photos',
      defaultBranch: 'main',
      visibility: RepositoryVisibility.privateRepo,
      approxSizeBytes: 1024,
    );
    const branch = BranchDescriptor(
      name: 'main',
      headCommitSha: 'head-sha-1',
      isDefault: true,
    );

    final snapshot = await provider.loadLibrary(repo: repo, branch: branch);
    expect(snapshot.items.length, 1);
    expect(snapshot.items.first.path, 'photos/kyoto.jpg');
    expect(snapshot.isFromOfflineCache, isFalse);

    // Fresh provider instance reuses persisted Drift ETag -> receives 304
    transport.return304OnMatchingEtag = true;
    final secondProvider = GitHubStorageProvider(
      transport: transport,
      tokenProvider: () async => 'ghu_test_token_123456',
      localDb: db,
    );
    final cached304 = await secondProvider.loadLibrary(
      repo: repo,
      branch: branch,
    );
    expect(transport.lastTreeIfNoneMatch, '"etag-tree-1"');
    expect(cached304.items.length, 1);

    // Offline fallback sets isFromOfflineCache = true using Drift index
    transport.forceOffline = true;
    final thirdProvider = GitHubStorageProvider(
      transport: transport,
      tokenProvider: () async => 'ghu_test_token_123456',
      localDb: db,
    );
    final offlineSnap = await thirdProvider.loadLibrary(
      repo: repo,
      branch: branch,
    );
    expect(offlineSnap.isFromOfflineCache, isTrue);
    expect(offlineSnap.items.length, 1);

    transport.forceOffline = false;
    await provider.createAlbum(repo: repo, branch: branch, name: 'Kyoto');
    expect(transport.refPatchAttempts, 2);
  });

  test('401 Unauthorized triggers GitHubAuthRequiredException, callback, and redacts any leaked token', () async {
    var invalidated = false;
    final transport = FakeGitHubTransport()..forceUnauthorized = true;
    final provider = GitHubStorageProvider(
      transport: transport,
      tokenProvider: () async => 'ghu_test_token_123456',
      onAuthInvalidated: () => invalidated = true,
    );

    try {
      await provider.listRepositories();
      fail('Expected GitHubAuthRequiredException');
    } on GitHubAuthRequiredException catch (e) {
      expect(invalidated, isTrue);
      expect(e.statusCode, 401);
      expect(e.message.contains('ghu_secret'), isFalse);
      expect(SensitiveRedactor.redact(e.message), e.message);
    }
  });
}
