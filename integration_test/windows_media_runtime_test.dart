import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lumestead/platform/media_decoder/media_decoder.dart';
import 'package:lumestead/platform/media_decoder/pure_dart_media_decoder.dart';
import 'package:lumestead/platform/video_engine/media_kit_video_engine.dart';
import 'package:lumestead/platform/video_engine/video_player_engine.dart';
import 'package:media_kit/media_kit.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Real runtime MediaKit MP4 playback and HEIC header graceful fallback',
    (tester) async {
      MediaKit.ensureInitialized();
      final engine = MediaKitVideoEngine();
      addTearDown(engine.dispose);

      // 1. Mount real Video surface cleanly
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 480,
            height: 270,
            child: engine.buildSurface(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      // 2. Open and play real MP4 sample clip
      final clip = File('tools/seed_assets/videos/lumestead_clip_01.mp4');
      expect(clip.existsSync(), isTrue, reason: 'Missing sample video clip');
      await engine.openBytes(bytes: clip.readAsBytesSync(), codecHint: 'H.264');
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        final s = engine.state.value.status;
        if (s == VideoPlaybackStatus.ready ||
            s == VideoPlaybackStatus.playing ||
            s == VideoPlaybackStatus.paused ||
            s == VideoPlaybackStatus.error ||
            s == VideoPlaybackStatus.unsupported) {
          break;
        }
      }
      await engine.play();
      await tester.pump(const Duration(milliseconds: 500));
      final st = engine.state.value;
      debugPrint(
        '[P4_WIN_MEDIA] status=${st.status.name} dur=${st.duration.inMilliseconds}ms size=${st.width}x${st.height}',
      );
      expect([
        VideoPlaybackStatus.playing,
        VideoPlaybackStatus.ready,
        VideoPlaybackStatus.paused,
      ], contains(st.status));
      expect(st.duration.inMilliseconds, greaterThan(0));

      // 3. Verify HEIC probe degrades gracefully with explicit fallback reason
      final heicHeader = Uint8List.fromList([
        0x00,
        0x00,
        0x00,
        0x18,
        0x66,
        0x74,
        0x79,
        0x70,
        0x68,
        0x65,
        0x69,
        0x63,
        0x00,
        0x00,
        0x00,
        0x00,
        0x6D,
        0x69,
        0x66,
        0x31,
        0x68,
        0x65,
        0x69,
        0x63,
      ]);
      final probe = await const PureDartMediaDecoder().probeHeader(
        heicHeader,
        'IMG_001.heic',
      );
      expect(probe.format, DecodedImageFormat.heic);
      expect(probe.isSupported, isFalse);
      expect(probe.fallbackReason, contains('HEIC container detected'));
    },
  );
}
