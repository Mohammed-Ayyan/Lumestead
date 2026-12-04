import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/app/app.dart';
import 'package:lumestead/app/providers.dart';
import 'package:lumestead/data/providers/github/github_auth_service.dart';

import '../support/fake_auth_controller.dart';
import '../support/fake_storage_provider.dart';

class _TestDeviceAuthController extends FakeAuthController {
  _TestDeviceAuthController() : super(const AuthState.unauthenticated());

  @override
  Future<void> startNativeDeviceFlow() async {
    state = AuthState(
      status: AuthStatus.authorizing,
      challenge: DeviceCodeChallenge(
        deviceCode: 'dev-code-123',
        userCode: 'LMST-9988',
        verificationUri: Uri.parse('https://github.com/login/device'),
        expiresInSeconds: 900,
        intervalSeconds: 5,
      ),
    );
  }

  void completeMockAuthorization() {
    state = const AuthState(
      status: AuthStatus.authenticated,
      accountLogin: 'test-owner',
    );
  }
}

void main() {
  Future<void> pumpAtViewport(
    WidgetTester tester,
    Size size, {
    double textScale = 1.0,
    bool onboarded = true,
    AuthController Function()? authFactory,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: ProviderScope(
          overrides: [
            storageProvider.overrideWithValue(FakeStorageProvider()),
            authControllerProvider.overrideWith(
              authFactory ??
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
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
  }

  for (final entry in <String, Size>{
    'mobile_390x844': const Size(390, 844),
    'mobile_412x915': const Size(412, 915),
    'landscape_phone_844x390': const Size(844, 390),
    'tablet_768x1024': const Size(768, 1024),
    'desktop_1280x800': const Size(1280, 800),
    'desktop_1440x900': const Size(1440, 900),
  }.entries) {
    testWidgets('renders cleanly without overflow at ${entry.key}', (
      tester,
    ) async {
      await pumpAtViewport(tester, entry.value);
      expect(find.text('All Memories'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('renders cleanly at 200% text scale on mobile & desktop', (
    tester,
  ) async {
    await pumpAtViewport(tester, const Size(390, 844), textScale: 2.0);
    expect(find.text('All Memories'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await pumpAtViewport(tester, const Size(1280, 800), textScale: 2.0);
    expect(find.text('All Memories'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('meets tap target and labelled target accessibility guidelines', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpAtViewport(tester, const Size(1280, 800));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  testWidgets(
    'navigates across Albums, Settings, Catalogue, and opens Viewer',
    (tester) async {
      await pumpAtViewport(tester, const Size(1280, 800));

      await tester.tap(find.text('Albums'));
      await tester.pumpAndSettle();
      expect(find.text('Curated Collections'), findsOneWidget);

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Storage & Privacy'), findsOneWidget);

      await tester.tap(find.text('Design System'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Component Catalogue'), findsOneWidget);

      await tester.tap(find.text('Memories'));
      await tester.pumpAndSettle();
      expect(find.text('All Memories'), findsOneWidget);

      // Open first photo in Viewer and toggle EXIF inspector
      await tester.tap(find.bySemanticsLabel(RegExp(r'^Photo:')).first);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Info & EXIF (I)'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Info & EXIF (I)'));
      await tester.pumpAndSettle();
      expect(find.text('Camera & Exposure'), findsOneWidget);
    },
  );

  testWidgets(
    'first-run onboarding walkthrough enforces Device Flow, privacy gates, and enters library',
    (tester) async {
      final authCtrl = _TestDeviceAuthController();
      await pumpAtViewport(
        tester,
        const Size(1280, 800),
        onboarded: false,
        authFactory: () => authCtrl,
      );
      expect(
        find.text('Your memories. Your storage. Your rules.'),
        findsOneWidget,
      );
      expect(find.text('Skip to demo'), findsNothing);

      await tester.tap(find.text('Connect GitHub'));
      await tester.pumpAndSettle();
      expect(find.text('Connect GitHub'), findsOneWidget);

      await tester.enterText(
        find.byType(EditableText).first,
        'Iv23liTestClientId123',
      );
      await tester.tap(find.text('Start GitHub Device Sign-In'));
      await tester.pumpAndSettle();
      expect(find.text('LMST-9988'), findsOneWidget);

      authCtrl.completeMockAuthorization();
      await tester.pumpAndSettle();
      expect(find.text('Signed in as @test-owner'), findsOneWidget);

      await tester.tap(find.text('Choose repository'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a repository'), findsOneWidget);

      // Selecting the public repo requires explicit confirmation
      await tester.tap(find.text('Field Notes Public'));
      await tester.pumpAndSettle();
      expect(find.text('Public repository warning'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Review privacy & limits'));
      await tester.pumpAndSettle();
      expect(find.text('100 MiB per file'), findsOneWidget);
      expect(find.text('1–5 GB per repository'), findsOneWidget);

      await tester.tap(find.text('Open my library'));
      await tester.pumpAndSettle();
      expect(find.text('All Memories'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'first-run onboarding renders without overflow at 390x844 mobile',
    (tester) async {
      await pumpAtViewport(tester, const Size(390, 844), onboarded: false);
      expect(
        find.text('Your memories. Your storage. Your rules.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('videos filter opens inline scrub player in viewer', (
    tester,
  ) async {
    await pumpAtViewport(tester, const Size(1280, 800));
    await tester.tap(find.text('Videos'));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel(RegExp(r'^Video:')).first);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Unmute audio'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Play preview'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.bySemanticsLabel('Pause'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Pause'));
    await tester.pumpAndSettle();
  });
}
