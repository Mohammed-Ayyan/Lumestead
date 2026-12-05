import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/app/app.dart';
import 'package:lumestead/app/providers.dart';
import 'package:lumestead/data/local/lumestead_database.dart';

import '../support/fake_auth_controller.dart';
import '../support/fake_storage_provider.dart';
import '../support/fake_video_player_engine.dart';

class _FixedClientIdNotifier extends GithubClientIdNotifier {
  @override
  String build() => 'Iv23liA11yTest';
}

void main() {
  for (final size in const [Size(390, 844), Size(768, 1024), Size(1280, 800)]) {
    testWidgets(
      'App renders cleanly at 200% text scale and reduced motion (${size.width.toInt()}x${size.height.toInt()})',
      (tester) async {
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
              textScaler: const TextScaler.linear(2.0),
              disableAnimations: true,
            ),
            child: ProviderScope(
              overrides: [
                localDatabaseProvider.overrideWith((ref) {
                  final db = LumesteadLocalDatabase(NativeDatabase.memory());
                  ref.onDispose(db.close);
                  return db;
                }),
                storageProvider.overrideWithValue(
                  FakeStorageProvider(readOnlyPreview: true),
                ),
                videoPlayerEngineFactoryProvider.overrideWithValue(
                  () => FakeVideoPlayerEngine(),
                ),
                authControllerProvider.overrideWith(FakeAuthController.new),
                githubClientIdProvider.overrideWith(_FixedClientIdNotifier.new),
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

        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      },
    );
  }
}
