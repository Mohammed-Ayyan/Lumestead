import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/app/app.dart';
import 'package:lumestead/app/providers.dart';
import 'package:lumestead/data/local/lumestead_database.dart';
import 'package:lumestead/data/providers/github/github_auth_service.dart';
import 'package:lumestead/data/providers/github/github_storage_provider.dart';
import 'package:lumestead/design_system/theme/lumestead_theme.dart';
import 'package:lumestead/features/onboarding/connect_flow_state.dart';
import 'package:lumestead/features/onboarding/onboarding_screen.dart';

import '../support/fake_auth_controller.dart';
import '../support/fake_storage_provider.dart';

class _GoldenClientIdNotifier extends GithubClientIdNotifier {
  @override
  String build() => 'Iv23liTestClientId123';
}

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
            localDatabaseProvider.overrideWith((ref) {
              final db = LumesteadLocalDatabase(NativeDatabase.memory());
              ref.onDispose(db.close);
              return db;
            }),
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

    Future<void> captureOnboardingStep(
      WidgetTester tester, {
      required ConnectStep step,
      required AuthState authState,
      required String goldenPath,
    }) async {
      const size = Size(1280, 800);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final themeData = LumesteadThemeData.resolve(
        brightness: Brightness.dark,
        viewportWidth: size.width,
      );
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: size),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: ProviderScope(
              overrides: [
                storageProvider.overrideWithValue(FakeStorageProvider()),
                githubClientIdProvider.overrideWith(
                  _GoldenClientIdNotifier.new,
                ),
                authControllerProvider.overrideWith(
                  () => FakeAuthController(authState),
                ),
                installationInspectionProvider.overrideWith(
                  (ref) async => InstallationInspection(
                    repositories: step == ConnectStep.allowAccess
                        ? const []
                        : await FakeStorageProvider().listRepositories(),
                    activeInstallationCount: step == ConnectStep.allowAccess
                        ? 0
                        : 1,
                  ),
                ),
              ],
              child: LumesteadTheme(
                data: themeData,
                child: DefaultTextStyle(
                  style: themeData.typography.bodyMedium,
                  child: WidgetsApp(
                    color: themeData.colors.accentPrimary,
                    onGenerateRoute: (_) => PageRouteBuilder<void>(
                      pageBuilder: (_, _, _) =>
                          OnboardingScreen(initialStepOverride: step),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      await expectLater(find.byType(WidgetsApp), matchesGoldenFile(goldenPath));
    }

    testWidgets('1280x800 onboarding step1 sign-in dark', (tester) async {
      await captureOnboardingStep(
        tester,
        step: ConnectStep.signIn,
        authState: AuthState(
          status: AuthStatus.authorizing,
          challenge: DeviceCodeChallenge(
            deviceCode: 'dev-code',
            userCode: 'LMST-9988',
            verificationUri: Uri.parse('https://github.com/login/device'),
            expiresInSeconds: 890,
            intervalSeconds: 5,
          ),
        ),
        goldenPath:
            '../../docs/design/screenshots/onboarding_step1_signin_dark.png',
      );
    });

    testWidgets('1280x800 onboarding step2 allow-access dark', (tester) async {
      await captureOnboardingStep(
        tester,
        step: ConnectStep.allowAccess,
        authState: const AuthState(
          status: AuthStatus.authenticated,
          accountLogin: 'test-owner',
        ),
        goldenPath: '../../docs/design/screenshots/onboarding_step2_allow_access_dark.png',
      );
    });

    testWidgets('1280x800 onboarding step3 choose-repo dark', (tester) async {
      await captureOnboardingStep(
        tester,
        step: ConnectStep.chooseRepository,
        authState: const AuthState(
          status: AuthStatus.authenticated,
          accountLogin: 'test-owner',
        ),
        goldenPath: '../../docs/design/screenshots/onboarding_step3_choose_repo_dark.png',
      );
    });

    testWidgets('1280x800 onboarding step4 done dark', (tester) async {
      await captureOnboardingStep(
        tester,
        step: ConnectStep.done,
        authState: const AuthState(
          status: AuthStatus.authenticated,
          accountLogin: 'test-owner',
        ),
        goldenPath:
            '../../docs/design/screenshots/onboarding_step4_done_dark.png',
      );
    });
  });
}
