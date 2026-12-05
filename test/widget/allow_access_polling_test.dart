import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/app/app.dart';
import 'package:lumestead/app/providers.dart';
import 'package:lumestead/data/local/lumestead_database.dart';
import 'package:lumestead/data/providers/github/github_storage_provider.dart';

import '../support/fake_auth_controller.dart';
import '../support/fake_video_player_engine.dart';

class _SequencedInstallTransport implements GitHubHttpTransport {
  bool includeInstallation = false;
  final List<({Uri url, Map<String, String> headers})> requests = [];

  @override
  Future<HttpResponseData> send({
    required String method,
    required Uri url,
    Map<String, String> headers = const {},
    Object? body,
  }) async {
    requests.add((url: url, headers: headers));

    if (url.path == '/user/installations') {
      final page = int.tryParse(url.queryParameters['page'] ?? '1') ?? 1;
      if (!includeInstallation || page > 1) {
        return HttpResponseData(
          statusCode: 200,
          bodyBytes: utf8.encode('{"total_count":0,"installations":[]}'),
        );
      }
      return HttpResponseData(
        statusCode: 200,
        bodyBytes: utf8.encode(
          jsonEncode({
            'total_count': 1,
            'installations': [
              {
                'id': 42,
                'account': {'login': 'alice'},
                'suspended_at': null,
              },
            ],
          }),
        ),
      );
    }

    if (url.path == '/user/installations/42/repositories') {
      return HttpResponseData(
        statusCode: 200,
        bodyBytes: utf8.encode(
          jsonEncode({
            'total_count': 1,
            'repositories': [
              {
                'id': 777,
                'name': 'my-photos',
                'full_name': 'alice/my-photos',
                'private': true,
                'default_branch': 'main',
                'size': 512,
                'owner': {'login': 'alice'},
              },
            ],
          }),
        ),
      );
    }

    return HttpResponseData(statusCode: 404, bodyBytes: utf8.encode('{}'));
  }
}

class _FixedSlugNotifier extends GithubAppSlugNotifier {
  @override
  String build() => 'lumestead-read-only-0ebc';
}

class _FixedClientNotifier extends GithubClientIdNotifier {
  @override
  String build() => 'Iv23licB4rNGaJFNujng';
}

void main() {
  test('inspectInstallations sends Bearer/Accept/Api-Version headers in native read-only mode, paginates, and handles 0-repo installations', () async {
    final requests = <({Uri url, Map<String, String> headers})>[];
    final fakeToken = ['ghu', 'native_readonly_test_token'].join('_');
    final transport = _CallbackTransport((method, url, headers) async {
      requests.add((url: url, headers: headers));
      if (url.path == '/user/installations') {
        final page = int.tryParse(url.queryParameters['page'] ?? '1') ?? 1;
        if (page == 1) {
          return HttpResponseData(
            statusCode: 200,
            bodyBytes: utf8.encode(
              jsonEncode({
                'installations': [
                  for (var i = 1; i <= 100; i++)
                    {'id': i, 'suspended_at': null},
                ],
              }),
            ),
          );
        }
        return HttpResponseData(
          statusCode: 200,
          bodyBytes: utf8.encode(
            jsonEncode({
              'installations': [
                {'id': 101, 'suspended_at': null},
              ],
            }),
          ),
        );
      }
      if (url.path == '/user/installations/101/repositories') {
        return HttpResponseData(
          statusCode: 200,
          bodyBytes: utf8.encode(
            jsonEncode({
              'repositories': [
                {
                  'id': 9001,
                  'name': 'family-photos',
                  'private': true,
                  'default_branch': 'main',
                  'size': 1024,
                  'owner': {'login': 'alice'},
                },
              ],
            }),
          ),
        );
      }
      // Installations 1..100 return 0 repositories
      return HttpResponseData(
        statusCode: 200,
        bodyBytes: utf8.encode('{"repositories":[]}'),
      );
    });

    final provider = GitHubStorageProvider(
      transport: transport,
      tokenProvider: () async => fakeToken,
      readOnlyPreview: true,
      hostedBrokerUrl: '',
    );

    final result = await provider.inspectInstallations();
    expect(result.rawInstallationCount, 101);
    expect(result.activeInstallationCount, 101);
    expect(result.lastHttpStatus, 200);
    expect(result.repositories, hasLength(1));
    expect(result.repositories.single.fullName, 'alice/family-photos');

    final instReq = requests.first;
    expect(instReq.url.path, '/user/installations');
    expect(instReq.headers['Authorization'], 'Bearer $fakeToken');
    expect(instReq.headers['Accept'], 'application/vnd.github+json');
    expect(instReq.headers['X-GitHub-Api-Version'], '2022-11-28');
    expect(
      requests.where((r) => r.url.path == '/user/installations').length,
      2,
    );
  });

  testWidgets(
    'Allow access shows details panel and transitions to Choose repository after Check again returns an installation',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final db = LumesteadLocalDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final transport = _SequencedInstallTransport();
      final storage = GitHubStorageProvider(
        transport: transport,
        tokenProvider: () async => ['ghu', 'test_token_1234'].join('_'),
        readOnlyPreview: true,
        hostedBrokerUrl: '',
        localDb: db,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localDatabaseProvider.overrideWithValue(db),
            storageProvider.overrideWithValue(storage),
            githubTransportProvider.overrideWithValue(transport),
            githubAppSlugProvider.overrideWith(_FixedSlugNotifier.new),
            githubClientIdProvider.overrideWith(_FixedClientNotifier.new),
            videoPlayerEngineFactoryProvider.overrideWithValue(
              () => FakeVideoPlayerEngine(),
            ),
            authControllerProvider.overrideWith(
              () => FakeAuthController(
                const AuthState(
                  status: AuthStatus.authenticated,
                  accountLogin: 'alice',
                ),
              ),
            ),
          ],
          child: const LumesteadApp(),
        ),
      );

      await tester.pumpAndSettle();

      // Starts on Allow access with Check again & Show details available
      expect(find.text('Allow access to photos'), findsOneWidget);
      expect(find.text('Check again'), findsOneWidget);
      expect(find.text('Show details'), findsOneWidget);

      await tester.tap(find.text('Show details'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Signed in as: @alice'), findsOneWidget);
      expect(
        find.textContaining('App: Lumestead (lumestead-read-only-0ebc)'),
        findsOneWidget,
      );
      expect(find.textContaining('Installations found: 0'), findsOneWidget);
      expect(find.textContaining('Repositories found: 0'), findsOneWidget);
      expect(find.textContaining('Last HTTP status: 200'), findsOneWidget);

      // Next check finds 1 active installation with 1 repo -> advances to Choose repository
      transport.includeInstallation = true;
      await tester.tap(find.text('Check again'));
      await tester.pumpAndSettle();

      expect(find.text('Choose a repository'), findsOneWidget);
      expect(find.textContaining('alice/my-photos'), findsOneWidget);
    },
  );

  testWidgets(
    'Allow access triggers immediate re-check when window regains focus (resumed)',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final db = LumesteadLocalDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final transport = _SequencedInstallTransport();
      final storage = GitHubStorageProvider(
        transport: transport,
        tokenProvider: () async => ['ghu', 'test_token_1234'].join('_'),
        readOnlyPreview: true,
        hostedBrokerUrl: '',
        localDb: db,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localDatabaseProvider.overrideWithValue(db),
            storageProvider.overrideWithValue(storage),
            githubTransportProvider.overrideWithValue(transport),
            githubAppSlugProvider.overrideWith(_FixedSlugNotifier.new),
            githubClientIdProvider.overrideWith(_FixedClientNotifier.new),
            videoPlayerEngineFactoryProvider.overrideWithValue(
              () => FakeVideoPlayerEngine(),
            ),
            authControllerProvider.overrideWith(
              () => FakeAuthController(
                const AuthState(
                  status: AuthStatus.authenticated,
                  accountLogin: 'alice',
                ),
              ),
            ),
          ],
          child: const LumesteadApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Allow access to photos'), findsOneWidget);

      transport.includeInstallation = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.text('Choose a repository'), findsOneWidget);
      expect(find.textContaining('alice/my-photos'), findsOneWidget);
    },
  );
}

class _CallbackTransport implements GitHubHttpTransport {
  _CallbackTransport(this._fn);
  final Future<HttpResponseData> Function(
    String method,
    Uri url,
    Map<String, String> headers,
  )
  _fn;

  @override
  Future<HttpResponseData> send({
    required String method,
    required Uri url,
    Map<String, String> headers = const {},
    Object? body,
  }) => _fn(method, url, headers);
}
