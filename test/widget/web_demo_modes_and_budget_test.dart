import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/app/app.dart';
import 'package:lumestead/app/providers.dart';
import 'package:lumestead/core/config/app_config.dart';
import 'package:lumestead/data/local/lumestead_database.dart';
import 'package:lumestead/data/providers/github/github_auth_service.dart';
import 'package:lumestead/data/providers/github/github_storage_provider.dart';
import 'package:lumestead/data/providers/storage_provider.dart';
import 'package:lumestead/platform/secure_storage/secure_storage_adapter.dart';

import '../support/fake_auth_controller.dart';
import '../support/fake_storage_provider.dart';
import '../support/fake_video_player_engine.dart';

class _NoopSecureStorage implements SecureStorageAdapter {
  @override
  Future<void> write({required String key, required String value}) async {}

  @override
  Future<String?> read({required String key}) async => null;

  @override
  Future<void> delete({required String key}) async {}

  @override
  Future<void> deleteAll() async {}
}

class _DemoRecordingTransport implements GitHubHttpTransport {
  final List<({String method, Uri url, Map<String, String> headers})> requests =
      [];

  @override
  Future<HttpResponseData> send({
    required String method,
    required Uri url,
    Map<String, String> headers = const {},
    Object? body,
  }) async {
    requests.add((method: method, url: url, headers: headers));

    if (url.host == 'api.github.com' &&
        url.path == '/repos/lumestead/lumestead-demo-photos') {
      return HttpResponseData(
        statusCode: 200,
        bodyBytes: utf8.encode(
          jsonEncode({
            'id': 99001,
            'name': 'lumestead-demo-photos',
            'private': false,
            'default_branch': 'main',
            'size': 2048,
            'owner': {'login': 'lumestead'},
          }),
        ),
      );
    }
    if (url.host == 'api.github.com' &&
        url.path == '/repos/lumestead/lumestead-demo-photos/branches') {
      return HttpResponseData(
        statusCode: 200,
        bodyBytes: utf8.encode(
          jsonEncode([
            {
              'name': 'main',
              'commit': {'sha': 'deadbeef01'},
            },
          ]),
        ),
      );
    }
    if (url.host == 'api.github.com' &&
        url.path ==
            '/repos/lumestead/lumestead-demo-photos/git/trees/deadbeef01') {
      return HttpResponseData(
        statusCode: 200,
        bodyBytes: utf8.encode(
          jsonEncode({
            'truncated': false,
            'tree': [
              {
                'path': 'photos/lumestead_demo_001.jpg',
                'type': 'blob',
                'sha': 'a111111111111111111111111111111111111111',
                'size': 4,
              },
            ],
          }),
        ),
      );
    }
    if (url.host == 'raw.githubusercontent.com' &&
        url.path ==
            '/lumestead/lumestead-demo-photos/main/photos/lumestead_demo_001.jpg') {
      return HttpResponseData(
        statusCode: 200,
        bodyBytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]),
      );
    }
    if (url.path == '/auth/session') {
      return HttpResponseData(
        statusCode: 200,
        headers: const {'x-lumestead-budget-notice': 'warning-80pct'},
        bodyBytes: utf8.encode(
          jsonEncode({
            'authenticated': true,
            'mode': 'read_only_preview',
            'budget': {
              'month': '2026-12',
              'usedBytes': 8500000000,
              'limitBytes': 10737418240,
              'ratio': 0.7916,
              'status': 'warning',
              'downloadUrl': AppConfig.releasesDownloadUrl,
            },
          }),
        ),
      );
    }
    if (url.path.startsWith('/api/github/')) {
      return HttpResponseData(
        statusCode: 503,
        headers: const {'x-lumestead-budget-notice': 'exceeded-100pct'},
        bodyBytes: utf8.encode(
          jsonEncode({
            'error': 'monthly_budget_exceeded',
            'message': 'Demo limit reached this month. Download the app',
            'downloadUrl': AppConfig.releasesDownloadUrl,
          }),
        ),
      );
    }
    return HttpResponseData(statusCode: 404, bodyBytes: utf8.encode('{}'));
  }
}

void main() {
  test('Try the demo fetches CC0 repo & media directly from GitHub with zero proxy or auth calls', () async {
    final transport = _DemoRecordingTransport();
    final provider = GitHubStorageProvider(
      transport: transport,
      tokenProvider: () async => null,
      readOnlyPreview: true,
      hostedBrokerUrl: 'https://preview-proxy.invalid',
      isPublicDemo: true,
    );

    final repos = await provider.listRepositories();
    expect(repos, hasLength(1));
    expect(repos.first.fullName, 'lumestead/lumestead-demo-photos');
    expect(repos.first.isPublic, isTrue);

    final branches = await provider.listBranches(repos.first);
    expect(branches.single.name, 'main');

    final snap = await provider.loadLibrary(
      repo: repos.first,
      branch: branches.single,
    );
    expect(snap.items, hasLength(1));

    final bytes = await provider.fetchMediaBytes(
      repo: repos.first,
      item: snap.items.first,
      preferredSize: ThumbnailSize.grid256,
    );
    expect(bytes, [0xFF, 0xD8, 0xFF, 0xD9]);

    for (final req in transport.requests) {
      expect(req.url.host, isNot('preview-proxy.invalid'));
      expect(req.headers.containsKey('Authorization'), isFalse);
    }
    expect(
      transport.requests.any((r) => r.url.host == 'raw.githubusercontent.com'),
      isTrue,
    );
  });

  test('Hosted session & proxy budget signals propagate 80% warning and 100% exceeded limit', () async {
    final transport = _DemoRecordingTransport();
    final authService = GitHubAuthService(
      transport: transport,
      storage: _NoopSecureStorage(),
    );

    final session = await authService.checkHostedSessionDetailed(
      'https://preview-proxy.invalid',
    );
    expect(session.authenticated, isTrue);
    expect(session.budget?.isWarning, isTrue);

    String? capturedSignal;
    String? capturedDownloadUrl;
    final proxied = GitHubStorageProvider(
      transport: transport,
      tokenProvider: () async => null,
      readOnlyPreview: true,
      hostedBrokerUrl: 'https://preview-proxy.invalid',
      onBudgetSignal: (sig, {downloadUrl}) {
        capturedSignal = sig;
        capturedDownloadUrl = downloadUrl;
      },
    );

    await expectLater(
      () => proxied.inspectInstallations(),
      throwsA(isA<GitHubStorageException>()),
    );
    expect(capturedSignal, 'exceeded');
    expect(capturedDownloadUrl, AppConfig.releasesDownloadUrl);
  });

  testWidgets(
    'Hosted Web Onboarding shows both "Try the demo" and "Sign in with GitHub", 80% warning, and 100% limit screen',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final db = LumesteadLocalDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localDatabaseProvider.overrideWithValue(db),
            hostedPreviewUiEnabledProvider.overrideWithValue(true),
            storageProvider.overrideWithValue(
              FakeStorageProvider(readOnlyPreview: true),
            ),
            videoPlayerEngineFactoryProvider.overrideWithValue(
              () => FakeVideoPlayerEngine(),
            ),
            authControllerProvider.overrideWith(
              () => FakeAuthController(const AuthState.unauthenticated()),
            ),
          ],
          child: const LumesteadApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Mode A & Mode B both visible in onboarding
      expect(find.text('Try the demo'), findsOneWidget);
      expect(find.text('Sign in with GitHub'), findsOneWidget);

      // 80% warning notice
      final element = tester.element(find.byType(LumesteadApp));
      final container = ProviderScope.containerOf(element);
      container
          .read(hostedBudgetProvider.notifier)
          .setBudget(
            const HostedBudgetStatus(
              status: 'warning',
              usedBytes: 8500000000,
              limitBytes: 10737418240,
              ratio: 0.80,
              month: '2026-12',
              downloadUrl: AppConfig.releasesDownloadUrl,
            ),
          );
      await tester.pumpAndSettle();
      expect(find.textContaining('80% used this month'), findsOneWidget);
      expect(find.text('Download the app'), findsOneWidget);

      // 100% exceeded hard cutoff disables proxy sign-in & offers download + public demo
      container
          .read(hostedBudgetProvider.notifier)
          .setBudget(
            const HostedBudgetStatus(
              status: 'exceeded',
              usedBytes: 10737418240,
              limitBytes: 10737418240,
              ratio: 1.0,
              month: '2026-12',
              downloadUrl: AppConfig.releasesDownloadUrl,
            ),
          );
      await tester.pumpAndSettle();
      expect(
        find.text('Demo limit reached this month. Download the app'),
        findsOneWidget,
      );
      expect(find.text('Download Windows & Android App'), findsOneWidget);
      expect(find.text('Try the demo (no login)'), findsOneWidget);

      // Entering public demo transitions directly into the Library shell!
      await tester.tap(find.text('Try the demo (no login)'));
      await tester.pumpAndSettle();
      expect(container.read(publicDemoModeProvider), isTrue);
      expect(
        find.text('Demo limit reached this month. Download the app'),
        findsNothing,
      );
    },
  );
}
