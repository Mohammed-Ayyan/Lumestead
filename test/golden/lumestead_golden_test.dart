import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/app/app.dart';
import 'package:lumestead/app/providers.dart';

import '../support/fake_auth_controller.dart';
import '../support/fake_storage_provider.dart';

void main() {
  Future<void> captureViewport(
    WidgetTester tester, {
    required Size size,
    required String goldenRelativePath,
    Brightness brightness = Brightness.dark,
    String? tapNavLabel,
    bool onboarded = true,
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
            storageProvider.overrideWithValue(FakeStorageProvider()),
            authControllerProvider.overrideWith(
              () => FakeAuthController(
                onboarded
                    ? const AuthState(
                        status: AuthStatus.authenticated,
                        accountLogin: 'test-owner',
                      )
                    : const AuthState.unauthenticated(),
              ),
            ),
            onboardingCompletedProvider.overrideWith(
              () => OnboardingCompletedNotifier(onboarded),
            ),
          ],
          child: const LumesteadApp(),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 220)),
    );
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(LumesteadApp)),
    );
    container.read(brightnessProvider.notifier).setBrightness(brightness);
    await tester.pumpAndSettle();

    if (tapNavLabel != null) {
      await tester.tap(find.text(tapNavLabel).first);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    // Allow ResizeImage asset decodes to complete cleanly before screenshot capture
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    await expectLater(
      find.byType(LumesteadApp),
      matchesGoldenFile(goldenRelativePath),
    );
  }

  group('Phase 1 Visual QA & Golden Screenshots', () {
    testWidgets('390x844 mobile dark', (tester) async {
      await captureViewport(
        tester,
        size: const Size(390, 844),
        goldenRelativePath:
            '../../docs/design/screenshots/mobile_390x844_dark.png',
      );
    });

    testWidgets('412x915 mobile dark', (tester) async {
      await captureViewport(
        tester,
        size: const Size(412, 915),
        goldenRelativePath:
            '../../docs/design/screenshots/mobile_412x915_dark.png',
      );
    });

    testWidgets('768x1024 tablet dark', (tester) async {
      await captureViewport(
        tester,
        size: const Size(768, 1024),
        goldenRelativePath:
            '../../docs/design/screenshots/tablet_768x1024_dark.png',
      );
    });

    testWidgets('1280x800 desktop dark', (tester) async {
      await captureViewport(
        tester,
        size: const Size(1280, 800),
        goldenRelativePath:
            '../../docs/design/screenshots/desktop_1280x800_dark.png',
      );
    });

    testWidgets('1440x900 desktop light', (tester) async {
      await captureViewport(
        tester,
        size: const Size(1440, 900),
        brightness: Brightness.light,
        goldenRelativePath:
            '../../docs/design/screenshots/desktop_1440x900_light.png',
      );
    });

    testWidgets('1280x800 component catalogue', (tester) async {
      await captureViewport(
        tester,
        size: const Size(1280, 800),
        tapNavLabel: 'Design System',
        goldenRelativePath:
            '../../docs/design/screenshots/catalogue_1280x800.png',
      );
    });

    testWidgets('1280x800 onboarding dark', (tester) async {
      await captureViewport(
        tester,
        size: const Size(1280, 800),
        onboarded: false,
        goldenRelativePath:
            '../../docs/design/screenshots/onboarding_1280x800_dark.png',
      );
    });
  });
}
