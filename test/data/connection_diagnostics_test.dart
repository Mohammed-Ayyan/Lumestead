import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/core/errors/user_facing_error.dart';
import 'package:lumestead/data/providers/github/connection_diagnostics.dart';
import 'package:lumestead/data/providers/github/github_storage_provider.dart';
import 'package:lumestead/data/providers/storage_provider.dart';

class _DiagnosticsFakeTransport implements GitHubHttpTransport {
  int userStatus = 200;
  bool suspended = false;
  String? ssoHeader;
  int repoStatus = 200;
  int rateRemaining = 4800;

  @override
  Future<HttpResponseData> send({
    required String method,
    required Uri url,
    required Map<String, String> headers,
    Object? body,
  }) async {
    final p = url.path;
    final rlHeaders = {
      'x-ratelimit-limit': '5000',
      'x-ratelimit-remaining': '$rateRemaining',
    };
    if (p == '/rate_limit') {
      return HttpResponseData(
        statusCode: 200,
        headers: rlHeaders,
        bodyBytes: Uint8List.fromList(utf8.encode('{}')),
      );
    }
    if (p == '/user') {
      return HttpResponseData(
        statusCode: userStatus,
        headers: rlHeaders,
        bodyBytes: Uint8List.fromList(
          utf8.encode(jsonEncode({'login': 'alice'})),
        ),
      );
    }
    if (p == '/user/installations') {
      return HttpResponseData(
        statusCode: 200,
        headers: {...rlHeaders, 'x-github-sso': ?ssoHeader},
        bodyBytes: Uint8List.fromList(
          utf8.encode(
            jsonEncode({
              'installations': [
                {
                  'id': 7,
                  'account': {'login': 'alice'},
                  if (suspended) 'suspended_at': '2026-12-01T00:00:00Z',
                },
              ],
            }),
          ),
        ),
      );
    }
    if (p == '/user/installations/7/repositories') {
      return HttpResponseData(
        statusCode: 200,
        headers: rlHeaders,
        bodyBytes: Uint8List.fromList(
          utf8.encode(
            jsonEncode({
              'repositories': suspended
                  ? const <dynamic>[]
                  : [
                      {
                        'id': 1,
                        'name': 'photos',
                        'owner': {'login': 'alice'},
                        'default_branch': 'main',
                        'private': true,
                        'size': 1200,
                      },
                    ],
            }),
          ),
        ),
      );
    }
    if (p == '/repos/alice/photos') {
      return HttpResponseData(
        statusCode: repoStatus,
        headers: rlHeaders,
        bodyBytes: Uint8List.fromList(utf8.encode('{"id":1}')),
      );
    }
    return HttpResponseData(statusCode: 404, bodyBytes: Uint8List(0));
  }
}

void main() {
  const repo = RepositoryDescriptor(
    id: '1',
    owner: 'alice',
    name: 'photos',
    defaultBranch: 'main',
    visibility: RepositoryVisibility.privateRepo,
    approxSizeBytes: 1024,
  );

  test('reports all 6 diagnostics passing when healthy', () async {
    final transport = _DiagnosticsFakeTransport();
    final storage = GitHubStorageProvider(
      transport: transport,
      tokenProvider: () async => '${'ghu'}_valid_1234567890',
    );
    final svc = ConnectionDiagnosticsService(
      transport: transport,
      tokenProvider: () async => '${'ghu'}_valid_1234567890',
      storageProvider: storage,
    );

    final steps = await svc.run(selectedRepo: repo);
    expect(steps.length, 6);
    expect(steps.every((s) => s.passed), isTrue);
  });

  test(
    'detects suspended installation, SAML SSO warning, and missing repo',
    () async {
      final transport = _DiagnosticsFakeTransport()
        ..suspended = true
        ..ssoHeader = 'partial-results; organizations=42'
        ..repoStatus = 404;
      final storage = GitHubStorageProvider(
        transport: transport,
        tokenProvider: () async => '${'ghu'}_valid_1234567890',
      );
      final svc = ConnectionDiagnosticsService(
        transport: transport,
        tokenProvider: () async => '${'ghu'}_valid_1234567890',
        storageProvider: storage,
      );

      final steps = await svc.run(selectedRepo: repo);
      expect(
        steps.firstWhere((s) => s.id == 'installation').errorKind,
        LumesteadErrorKind.suspended,
      );
      expect(
        steps.firstWhere((s) => s.id == 'repos').errorKind,
        LumesteadErrorKind.samlSso,
      );
      expect(
        steps.firstWhere((s) => s.id == 'selectedRepo').errorKind,
        LumesteadErrorKind.repoDeleted,
      );
    },
  );
}
