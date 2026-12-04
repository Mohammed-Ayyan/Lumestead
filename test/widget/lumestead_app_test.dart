import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/app/app.dart';
import 'package:lumestead/app/providers.dart';

void main() {
  Future<void> pumpAtViewport(
    WidgetTester tester,
    Size size, {
    double textScale = 1.0,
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
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: ProviderScope(
          overrides: [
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
    'first-run onboarding walkthrough enforces privacy gates and enters library',
    (tester) async {
      await pumpAtViewport(tester, const Size(1280, 800), onboarded: false);
      expect(
        find.text('Your memories. Your storage. Your rules.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Set up workspace'));
      await tester.pumpAndSettle();
      expect(find.text('Connect GitHub'), findsOneWidget);

      await tester.tap(find.text('Connect mock GitHub account'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('Signed in as @studio-lumestead'), findsOneWidget);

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
