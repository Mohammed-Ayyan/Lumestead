import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/data/providers/github/github_storage_provider.dart';
import 'package:lumestead/data/providers/storage_provider.dart';

class FakeGitHubTransport implements GitHubHttpTransport {
  final List<
    ({String method, String url, Map<String, String> headers, Object? body})
  >
  requests = [];
  int refPatchAttempts = 0;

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

    final path = url.path;

    // Truncated recursive tree triggers subtree traversal
    if (method == 'GET' &&
        path.endsWith('/git/trees/head-sha-1') &&
        url.queryParameters['recursive'] == '1') {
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
  test('GitHubStorageProvider traverses subtrees on truncated trees and retries non-fast-forward commits', () async {
    final transport = FakeGitHubTransport();
    final provider = GitHubStorageProvider(
      transport: transport,
      tokenProvider: () async => 'ghu_test_token_123456',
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

    await provider.createAlbum(repo: repo, branch: branch, name: 'Kyoto');
    expect(transport.refPatchAttempts, 2);
  });
}
