import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:lumestead/app/app.dart';
import 'package:lumestead/app/providers.dart';
import 'package:lumestead/data/local/lumestead_database.dart';
import 'package:lumestead/design_system/components/lumestead_cards.dart';
import 'package:lumestead/domain/models/media_item.dart';
import 'package:lumestead/features/viewer/viewer_screen.dart';
import 'package:lumestead/platform/media_decoder/media_decoder.dart';
import 'package:lumestead/platform/media_decoder/pure_dart_media_decoder.dart';

import '../support/fake_auth_controller.dart';
import '../support/fake_storage_provider.dart';
import '../support/fake_video_player_engine.dart';

class _FixedClientIdNotifier extends GithubClientIdNotifier {
  @override
  String build() => 'Iv23liCodecTest';
}

void main() {
  const decoder = PureDartMediaDecoder();

  test('PureDartMediaDecoder probes JPEG, PNG, WebP, GIF, HEIC, and corrupt inputs safely', () async {
    final px = img.Image(width: 2, height: 2);
    px.setPixelRgba(0, 0, 120, 180, 140, 255);

    final jpegRes = await decoder.probeHeader(
      Uint8List.fromList(img.encodeJpg(px)),
      'sample.jpg',
    );
    expect(jpegRes.format, DecodedImageFormat.jpeg);
    expect(jpegRes.isSupported, isTrue);
    expect(jpegRes.width, 2);

    final pngRes = await decoder.probeHeader(
      Uint8List.fromList(img.encodePng(px)),
      'sample.png',
    );
    expect(pngRes.format, DecodedImageFormat.png);
    expect(pngRes.isSupported, isTrue);

    final gifRes = await decoder.probeHeader(
      Uint8List.fromList(img.encodeGif(px)),
      'sample.gif',
    );
    expect(gifRes.format, DecodedImageFormat.gif);
    expect(gifRes.isSupported, isTrue);

    // Minimal RIFF...WEBPVP8 header probe
    final webpHeader = Uint8List.fromList([
      0x52, 0x49, 0x46, 0x46, 0x1A, 0x00, 0x00, 0x00, // RIFF
      0x57, 0x45, 0x42, 0x50, 0x56, 0x50, 0x38, 0x20, // WEBPVP8
      0x0E, 0x00, 0x00, 0x00, 0x30, 0x01, 0x00, 0x9D,
      0x01, 0x2A, 0x02, 0x00, 0x02, 0x00, 0x00, 0x00,
    ]);
    final webpRes = await decoder.probeHeader(webpHeader, 'sample.webp');
    expect(webpRes.format, DecodedImageFormat.webp);

    // HEIC ftypheic container degrades gracefully with explicit OS native message
    final heicHeader = Uint8List.fromList([
      0x00, 0x00, 0x00, 0x18, 0x66, 0x74, 0x79, 0x70, // ftyp
      0x68, 0x65, 0x69, 0x63, 0x00, 0x00, 0x00, 0x00, // heic
      0x6D, 0x69, 0x66, 0x31, 0x68, 0x65, 0x69, 0x63, // mif1heic
    ]);
    final heicRes = await decoder.probeHeader(heicHeader, 'IMG_001.heic');
    expect(heicRes.format, DecodedImageFormat.heic);
    expect(heicRes.isSupported, isFalse);
    expect(heicRes.fallbackReason, contains('HEIC container detected'));

    // Random/corrupt payload returns unknown without throwing
    final corruptRes = await decoder.probeHeader(
      Uint8List.fromList([0xDE, 0xAD, 0xBE, 0xEF, 0x01, 0x02]),
      'corrupt.bin',
    );
    expect(corruptRes.isSupported, isFalse);
    expect(corruptRes.fallbackReason, isNotEmpty);

    // Real seed asset JPEG if present on disk
    final seedJpg = File('tools/seed_assets/lumestead_photo_01.jpg');
    if (seedJpg.existsSync()) {
      final seedRes = await decoder.probeHeader(
        seedJpg.readAsBytesSync(),
        'lumestead_photo_01.jpg',
      );
      expect(seedRes.format, DecodedImageFormat.jpeg);
      expect(seedRes.isSupported, isTrue);
      expect(seedRes.width, greaterThan(0));
    }
  });

  testWidgets(
    'ViewerScreen displays actionable fallback + Download original for unsupported codecs (HEVC/VP9/AV1/H.264)',
    (tester) async {
      final storage = FakeStorageProvider(readOnlyPreview: true);
      final repos = await storage.listRepositories();
      final branches = await storage.listBranches(repos.first);
      final snap = await storage.loadLibrary(
        repo: repos.first,
        branch: branches.first,
      );
      final videoItem = snap.items.firstWhere(
        (m) => m.mediaType == MediaType.video,
      );

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(1280, 800)),
          child: ProviderScope(
            overrides: [
              localDatabaseProvider.overrideWith((ref) {
                final db = LumesteadLocalDatabase(NativeDatabase.memory());
                ref.onDispose(db.close);
                return db;
              }),
              storageProvider.overrideWithValue(storage),
              videoPlayerEngineFactoryProvider.overrideWithValue(
                () => FakeVideoPlayerEngine(simulateUnsupported: true),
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

      // Switch to Videos filter and open the video item
      await tester.tap(find.text('Videos'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(LumesteadMediaTile).first);
      await tester.pumpAndSettle();

      expect(find.byType(ViewerScreen), findsOneWidget);
      expect(find.textContaining(videoItem.fileName), findsWidgets);
      expect(
        find.textContaining('Simulated unsupported codec'),
        findsOneWidget,
      );
      expect(find.text('Download original'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
