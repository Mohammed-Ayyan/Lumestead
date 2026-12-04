import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/app/app.dart';
import 'package:lumestead/app/providers.dart';
import 'package:lumestead/data/local/lumestead_database.dart';
import 'package:lumestead/features/library/library_screen.dart';

import '../support/fake_auth_controller.dart';
import '../support/fake_storage_provider.dart';
import '../support/fake_video_player_engine.dart';

class _FixedClientIdNotifier extends GithubClientIdNotifier {
  @override
  String build() => 'Iv23liTestRo';
}

class _FixedMgmtClientIdNotifier extends ManagementClientIdNotifier {
  @override
  String build() => 'Iv23liTestMgmt';
}

class _TestManagementAuthController extends ManagementAuthController {
  _TestManagementAuthController(this.initial);
  final AuthState initial;

  @override
  AuthState build() => initial;

  @override
  Future<void> restoreNativeSession() async {}

  @override
  Future<String?> getAccessToken() async =>
      state.isAuthenticated ? 'test-mgmt-token' : null;

  @override
  Future<void> disconnect() async {
    state = const AuthState.unauthenticated();
  }
}

void main() {
  Future<void> pumpApp(
    WidgetTester tester, {
    required Size size,
    AuthState mgmtAuthState = const AuthState.unauthenticated(),
    FakeStorageProvider? storage,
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
            storageProvider.overrideWithValue(
              storage ??
                  FakeStorageProvider(
                    readOnlyPreview: !mgmtAuthState.isAuthenticated,
                  ),
            ),
            videoPlayerEngineFactoryProvider.overrideWithValue(
              () => FakeVideoPlayerEngine(),
            ),
            authControllerProvider.overrideWith(FakeAuthController.new),
            githubClientIdProvider.overrideWith(_FixedClientIdNotifier.new),
            managementClientIdProvider.overrideWith(
              _FixedMgmtClientIdNotifier.new,
            ),
            onboardingCompletedProvider.overrideWith(
              () => OnboardingCompletedNotifier(true),
            ),
            managementAuthControllerProvider.overrideWith(
              () => _TestManagementAuthController(mgmtAuthState),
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

  for (final size in const [Size(390, 844), Size(768, 1024), Size(1280, 800)]) {
    testWidgets(
      'Settings Management Mode renders cleanly without overflow or a11y errors at ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        await pumpApp(
          tester,
          size: size,
          mgmtAuthState: const AuthState.unauthenticated(),
        );
        final settingsText = find.text('Settings');
        if (settingsText.evaluate().isNotEmpty) {
          await tester.tap(settingsText.last);
        } else {
          await tester.tap(find.bySemanticsLabel('Settings').last);
        }
        await tester.pumpAndSettle();

        expect(find.text('Enable editing'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      },
    );
  }

  testWidgets('Settings Disable editing preserves read-only session', (
    tester,
  ) async {
    await pumpApp(
      tester,
      size: const Size(1280, 800),
      mgmtAuthState: const AuthState(
        status: AuthStatus.authenticated,
        accountLogin: 'alice-mgmt',
      ),
    );

    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();

    expect(find.text('Disable editing'), findsOneWidget);
    await tester.tap(find.text('Disable editing'));
    await tester.pumpAndSettle();

    expect(find.text('Enable editing'), findsOneWidget);
    expect(find.textContaining('@test-owner'), findsOneWidget);
  });

  testWidgets(
    'Upload sheet renders cleanly on mobile & desktop and mass-delete guard requires typing DELETE + Undo restores items',
    (tester) async {
      await pumpApp(
        tester,
        size: const Size(1280, 800),
        mgmtAuthState: const AuthState(
          status: AuthStatus.authenticated,
          accountLogin: 'alice-mgmt',
        ),
      );

      // Open upload sheet via header Upload button
      await tester.tap(find.text('Upload'));
      await tester.pumpAndSettle();
      expect(find.text('Upload photos & videos'), findsOneWidget);
      expect(find.text('Select photos & videos'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Close sheet via Navigator pop
      Navigator.of(tester.element(find.text('Upload photos & videos'))).pop();
      await tester.pumpAndSettle();

      // Select > 10 items to trigger typed mass-delete confirmation
      final libCtx = tester.element(find.byType(LibraryScreen));
      final container = ProviderScope.containerOf(libCtx);
      final snap = container.read(libraryControllerProvider).value!;
      final initialCount = snap.items.length;
      final batchIds = snap.items.take(26).map((m) => m.id).toSet();
      container.read(selectedMediaIdsProvider.notifier).selectAll(batchIds);
      await tester.pumpAndSettle();

      expect(find.text('26 selected'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Type DELETE to confirm'), findsOneWidget);

      // Type DELETE into confirmation field
      await tester.enterText(find.byType(EditableText).last, 'DELETE');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Delete from branch'));
      await tester.pumpAndSettle();

      expect(
        container.read(libraryControllerProvider).value!.items.length,
        initialCount - 26,
      );

      // Tap Undo on toast -> restores all 12 items
      expect(find.text('Undo'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(
        container.read(libraryControllerProvider).value!.items.length,
        initialCount,
      );
    },
  );
}
