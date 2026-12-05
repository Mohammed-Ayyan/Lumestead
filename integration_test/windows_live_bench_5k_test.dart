import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lumestead/app/app.dart';
import 'package:lumestead/app/providers.dart';
import 'package:lumestead/data/local/lumestead_database.dart';
import 'package:lumestead/data/providers/github/dio_transport.dart';
import 'package:lumestead/data/providers/github/github_storage_provider.dart';
import 'package:lumestead/data/providers/storage_provider.dart';
import 'package:lumestead/domain/models/media_item.dart';
import 'package:lumestead/features/library/library_screen.dart';
import 'package:lumestead/platform/thumb_cache/thumb_cache_io.dart';
import 'package:lumestead/platform/video_engine/media_kit_video_engine.dart';

class _FixedClientIdNotifier extends GithubClientIdNotifier {
  @override
  String build() => 'Iv23liLiveBench5K';
}

class _LiveBenchmarkAuthController extends AuthController {
  _LiveBenchmarkAuthController(this._token);
  final String _token;

  @override
  AuthState build() => const AuthState(
    status: AuthStatus.authenticated,
    accountLogin: 'live-benchmark',
  );

  @override
  Future<void> restoreNativeSession() async {}

  @override
  Future<void> restoreHostedSession() async {}

  @override
  Future<String?> getAccessToken() async => _token;
}

class _CountingTransport implements GitHubHttpTransport {
  _CountingTransport(this._inner);

  final GitHubHttpTransport _inner;
  int totalRequests = 0;
  int blobRequests = 0;
  int? lastRateLimitRemaining;
  int? lastRateLimitLimit;

  void resetCounts() {
    totalRequests = 0;
    blobRequests = 0;
  }

  @override
  Future<HttpResponseData> send({
    required String method,
    required Uri url,
    Map<String, String> headers = const {},
    Object? body,
  }) async {
    totalRequests++;
    if (url.path.contains('/git/blobs/')) {
      blobRequests++;
    }
    final resp = await _inner.send(
      method: method,
      url: url,
      headers: headers,
      body: body,
    );
    final rem = int.tryParse(resp.headers['x-ratelimit-remaining'] ?? '');
    final lim = int.tryParse(resp.headers['x-ratelimit-limit'] ?? '');
    if (rem != null) lastRateLimitRemaining = rem;
    if (lim != null) lastRateLimitLimit = lim;
    return resp;
  }
}

Map<String, String> _loadEnv() {
  final merged = Map<String, String>.from(Platform.environment);
  final file = File('.env.local');
  if (file.existsSync()) {
    for (final raw in file.readAsLinesSync()) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final eq = line.indexOf('=');
      if (eq <= 0) continue;
      final k = line.substring(0, eq).trim();
      final v = line.substring(eq + 1).trim();
      if (!merged.containsKey(k) && v.isNotEmpty) {
        merged[k] = v;
      }
    }
  }
  return merged;
}

Future<({int remaining, int limit})> _queryCoreRateLimit(
  GitHubHttpTransport transport,
  String token,
) async {
  final resp = await transport.send(
    method: 'GET',
    url: Uri.parse('https://api.github.com/rate_limit'),
    headers: {
      'Authorization': 'Bearer $token',
      'Accept': 'application/vnd.github+json',
      'X-GitHub-Api-Version': '2022-11-28',
    },
  );
  if (resp.statusCode != 200) {
    throw StateError('Failed to fetch /rate_limit (${resp.statusCode})');
  }
  final core =
      (resp.jsonBody as Map<String, dynamic>)['resources']['core']
          as Map<String, dynamic>;
  return (
    remaining: (core['remaining'] as num).toInt(),
    limit: (core['limit'] as num).toInt(),
  );
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final env = _loadEnv();
  final liveFlag =
      const String.fromEnvironment('LUMESTEAD_LIVE') == '1' ||
      env['LUMESTEAD_LIVE'] == '1';

  group(
    'Live 5k Windows benchmark',
    skip: !liveFlag
        ? 'Opt-in live 5k benchmark (set LUMESTEAD_LIVE=1 with LUMESTEAD_LIVE_USER_TOKEN in .env.local)'
        : false,
    () {
      testWidgets(
        'Live 5,000-image benchmark on lumestead-test-large (2 min scroll + disk thumb cache)',
        (tester) async {
          final token = env['LUMESTEAD_LIVE_USER_TOKEN'] ?? '';
          if (token.isEmpty) {
            throw StateError(
              'Missing LUMESTEAD_LIVE_USER_TOKEN in environment or .env.local. See docs/development/HUMAN_TODO.md.',
            );
          }
          final largeRepoName =
              env['LUMESTEAD_TEST_LARGE_REPO'] ?? 'lumestead-test-large';

          final rawTransport = DioGitHubHttpTransport();
          final countingTransport = _CountingTransport(rawTransport);
          final rateBefore = await _queryCoreRateLimit(rawTransport, token);

          final db = LumesteadLocalDatabase(NativeDatabase.memory());
          addTearDown(db.close);
          final thumbCache = DiskAndMemoryThumbCache(
            maxMemoryBytes: 64 * 1024 * 1024,
          );
          await thumbCache.clear();

          final provider = GitHubStorageProvider(
            transport: countingTransport,
            tokenProvider: () async => token,
            localDb: db,
            thumbCache: thumbCache,
          );

          final repos = await provider.listRepositories();
          final targetRepo = repos.firstWhere(
            (r) => r.name == largeRepoName,
            orElse: () => throw StateError(
              'Repository "$largeRepoName" is not accessible on the active GitHub App token.',
            ),
          );

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                localDatabaseProvider.overrideWithValue(db),
                storageProvider.overrideWithValue(provider),
                repositoriesProvider.overrideWith((ref) async => [targetRepo]),
                videoPlayerEngineFactoryProvider.overrideWithValue(
                  MediaKitVideoEngine.new,
                ),
                githubClientIdProvider.overrideWith(_FixedClientIdNotifier.new),
                onboardingCompletedProvider.overrideWith(
                  () => OnboardingCompletedNotifier(true),
                ),
                authControllerProvider.overrideWith(
                  () => _LiveBenchmarkAuthController(token),
                ),
              ],
              child: const LumesteadApp(),
            ),
          );

          for (var i = 0; i < 300; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 200)),
            );
            await tester.pump(const Duration(milliseconds: 50));
            if (find.byType(CustomScrollView).evaluate().isNotEmpty) {
              break;
            }
          }
          expect(find.byType(LibraryScreen), findsOneWidget);
          expect(find.byType(CustomScrollView), findsOneWidget);

          final controller = tester
              .widget<CustomScrollView>(find.byType(CustomScrollView).first)
              .controller;
          expect(controller, isNotNull);

          final maxExtent = controller!.position.maxScrollExtent;
          expect(maxExtent, greaterThan(0));

          var peakRssBytes = ProcessInfo.currentRss;
          final sw = Stopwatch()..start();
          var step = 0;
          const scrollWindow = Duration(minutes: 2);
          while (sw.elapsed < scrollWindow) {
            final progress = (sw.elapsedMilliseconds % 8000) / 8000.0;
            final wave = progress <= 0.5
                ? progress * 2.0
                : 2.0 - progress * 2.0;
            final offset = (maxExtent * 0.35) * wave;
            controller.jumpTo(offset);
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 40)),
            );
            await tester.pump(const Duration(milliseconds: 16));
            final rss = ProcessInfo.currentRss;
            if (rss > peakRssBytes) peakRssBytes = rss;
            step++;
          }
          final maxRss = ProcessInfo.maxRss;
          if (maxRss > peakRssBytes) peakRssBytes = maxRss;

          final pass1TotalRequests = countingTransport.totalRequests;
          final pass1BlobRequests = countingTransport.blobRequests;
          final rateAfter = await _queryCoreRateLimit(rawTransport, token);

          // Verify disk thumbnail cache prevents repeat downloads even with an empty RAM cache.
          final branches = await provider.listBranches(targetRepo);
          final snap = await provider.loadLibrary(
            repo: targetRepo,
            branch: branches.firstWhere(
              (b) => b.isDefault,
              orElse: () => branches.first,
            ),
          );
          final sampleItems = <MediaItem>[];
          for (final item in snap.items.where((m) => !m.isVideo)) {
            final hit = await thumbCache.get(
              item.blobSha,
              ThumbnailSize.grid256.maxEdgePx,
            );
            if (hit != null && hit.isNotEmpty) {
              sampleItems.add(item);
            } else {
              final rawHit = await thumbCache.get(item.blobSha, 0);
              if (rawHit != null && rawHit.isNotEmpty) {
                sampleItems.add(item);
              }
            }
            if (sampleItems.length >= 25) break;
          }
          expect(sampleItems, isNotEmpty);

          final freshDiskBackedCache = DiskAndMemoryThumbCache(
            maxMemoryBytes: 64 * 1024 * 1024,
          );
          countingTransport.resetCounts();
          final secondProvider = GitHubStorageProvider(
            transport: countingTransport,
            tokenProvider: () async => token,
            localDb: db,
            thumbCache: freshDiskBackedCache,
          );
          for (final item in sampleItems) {
            final bytes = await secondProvider.fetchMediaBytes(
              repo: targetRepo,
              item: item,
              preferredSize: ThumbnailSize.grid256,
            );
            expect(bytes, isNotEmpty);
          }
          expect(countingTransport.blobRequests, 0);

          debugPrint(
            '[P4_WIN_LIVE_5K] items=${snap.items.length} steps=$step '
            'elapsed_sec=${sw.elapsed.inSeconds} '
            'peak_rss_mb=${(peakRssBytes / (1024 * 1024)).toStringAsFixed(1)} '
            'requests_pass1=$pass1TotalRequests blobs_pass1=$pass1BlobRequests '
            'blobs_pass2_disk_cache=${countingTransport.blobRequests} '
            'rate_limit_before=${rateBefore.remaining}/${rateBefore.limit} '
            'rate_limit_after=${rateAfter.remaining}/${rateAfter.limit}',
          );
        },
      );
    },
  );
}
