import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/app/app.dart';
import 'package:lumestead/app/providers.dart';
import 'package:lumestead/data/local/lumestead_database.dart';

import '../support/fake_auth_controller.dart';
import '../support/fake_storage_provider.dart';

void main() {
  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = const Size(1280, 800),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(size: size),
        child: ProviderScope(
          overrides: [
            localDatabaseProvider.overrideWith((ref) {
              final db = LumesteadLocalDatabase(NativeDatabase.memory());
              ref.onDispose(db.close);
              return db;
            }),
            storageProvider.overrideWithValue(FakeStorageProvider()),
            authControllerProvider.overrideWith(FakeAuthController.new),
            onboardingCompletedProvider.overrideWith(
              () => OnboardingCompletedNotifier(true),
            ),
          ],
          child: const LumesteadApp(),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'public repository selection triggers blocking EXIF privacy gate',
    (tester) async {
      await pumpApp(tester);

      // Open repo picker from quiet sidebar footer
      await tester.tap(find.text('Memories Archive'));
      await tester.pumpAndSettle();

      expect(find.text('Connected Repositories'), findsOneWidget);
      await tester.tap(find.text('Field Notes Public'));
      await tester.pumpAndSettle();

      // Blocking warning must appear
      expect(find.text('Public Repository Warning'), findsOneWidget);
      expect(find.textContaining('world-readable'), findsOneWidget);

      // Cancel keeps private repo active
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Public Repository Warning'), findsNothing);

      // Confirm switches to public repo
      await tester.tap(find.text('Field Notes Public'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('I understand, open public repo'));
      await tester.pumpAndSettle();

      expect(find.text('Field Notes Public'), findsWidgets);
    },
  );

  testWidgets('all simulated QA states render cleanly', (tester) async {
    await pumpApp(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(LumesteadApp)),
    );

    for (final s in [
      SimulatedLibraryState.empty,
      SimulatedLibraryState.error,
      SimulatedLibraryState.offline,
      SimulatedLibraryState.rateLimited,
      SimulatedLibraryState.conflict,
    ]) {
      container.read(simulatedLibraryStateProvider.notifier).setStateValue(s);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    container
        .read(simulatedLibraryStateProvider.notifier)
        .setStateValue(SimulatedLibraryState.normal);
    await tester.pumpAndSettle();
  });
}
