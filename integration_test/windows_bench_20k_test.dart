import 'dart:io';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lumestead/app/app.dart';
import 'package:lumestead/app/providers.dart';
import 'package:lumestead/data/local/lumestead_database.dart';
import 'package:lumestead/features/library/library_screen.dart';

import '../test/support/fake_auth_controller.dart';
import '../test/support/fake_storage_provider.dart';
import '../test/support/fake_video_player_engine.dart';

class _FixedClientIdNotifier extends GithubClientIdNotifier {
  @override
  String build() => 'Iv23liBenchmarkTest';
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Windows 20,000-item library scroll benchmark & working set', (
    tester,
  ) async {
    final fakeStorage = FakeStorageProvider(benchmark20k: true);
    final repos = await fakeStorage.listRepositories();
    final db = LumesteadLocalDatabase();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localDatabaseProvider.overrideWithValue(db),
          storageProvider.overrideWithValue(fakeStorage),
          repositoriesProvider.overrideWith((ref) async => repos),
          videoPlayerEngineFactoryProvider.overrideWithValue(
            () => FakeVideoPlayerEngine(),
          ),
          githubClientIdProvider.overrideWith(_FixedClientIdNotifier.new),
          onboardingCompletedProvider.overrideWith(
            () => OnboardingCompletedNotifier(true),
          ),
          authControllerProvider.overrideWith(FakeAuthController.new),
        ],
        child: const LumesteadApp(),
      ),
    );

    // Wait for async library load to complete and render grid items
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.byType(CustomScrollView).evaluate().isNotEmpty) {
        break;
      }
    }
    expect(find.byType(LibraryScreen), findsOneWidget);
    expect(find.byType(CustomScrollView), findsOneWidget);

    final scrollView = tester.widget<CustomScrollView>(
      find.byType(CustomScrollView).first,
    );
    final controller = scrollView.controller;
    expect(controller, isNotNull);

    final timingsMs = <double>[];
    void onTimings(List<FrameTiming> list) {
      for (final t in list) {
        timingsMs.add(t.totalSpan.inMicroseconds / 1000.0);
      }
    }

    SchedulerBinding.instance.addTimingsCallback(onTimings);

    // Perform sustained multi-pass scroll recording >= 500 frames across the 20,000-item library
    final maxExtent = controller!.position.maxScrollExtent;
    expect(maxExtent, greaterThan(5000));
    const steps = 540;
    for (var s = 1; s <= steps; s++) {
      final t = s / steps;
      final wave = t <= 0.5 ? (t * 2.0) : (2.0 - t * 2.0);
      final offset = (maxExtent * 0.25) * wave;
      controller.jumpTo(offset);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle(const Duration(milliseconds: 500));

    SchedulerBinding.instance.removeTimingsCallback(onTimings);

    final rssBytes = ProcessInfo.currentRss;
    final maxRssBytes = ProcessInfo.maxRss;

    final sorted = List<double>.from(timingsMs)..sort();
    expect(sorted.length, greaterThanOrEqualTo(500));
    double pct(double p) => sorted.isEmpty
        ? 0.0
        : sorted[((sorted.length - 1) * p).round().clamp(0, sorted.length - 1)];

    debugPrint(
      '[P4_WIN_BENCH_20K] frames=${sorted.length} '
      'p50=${pct(0.50).toStringAsFixed(2)}ms '
      'p95=${pct(0.95).toStringAsFixed(2)}ms '
      'p99=${pct(0.99).toStringAsFixed(2)}ms '
      'max=${(sorted.isEmpty ? 0.0 : sorted.last).toStringAsFixed(2)}ms '
      'rss_mb=${(rssBytes / (1024 * 1024)).toStringAsFixed(1)} '
      'max_rss_mb=${(maxRssBytes / (1024 * 1024)).toStringAsFixed(1)}',
    );

    if (sorted.isNotEmpty) {
      expect(pct(0.95), lessThanOrEqualTo(33.4));
    }
    await db.close();
  });
}
