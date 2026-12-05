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
import 'package:path_provider/path_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Android runtime MediaKit MP4 playback and HEIC header graceful fallback',
    (tester) async {
      MediaKit.ensureInitialized();
      final engine = MediaKitVideoEngine();
      addTearDown(engine.dispose);

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 360,
            height: 240,
            child: engine.buildSurface(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      File? clipFile;
      final extDir = await getExternalStorageDirectory();
      if (extDir != null) {
        final candidate = File('${extDir.path}/lumestead_clip_01.mp4');
        if (candidate.existsSync()) clipFile = candidate;
      }
      clipFile ??= File('/data/local/tmp/lumestead_clip_01.mp4');

      expect(
        clipFile.existsSync(),
        isTrue,
        reason: 'Missing pushed MP4 clip at ${clipFile.path}',
      );

      await engine.openBytes(
        bytes: clipFile.readAsBytesSync(),
        codecHint: 'H.264',
      );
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
      for (var i = 0; i < 50; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 50));
        if (engine.state.value.status == VideoPlaybackStatus.playing) {
          break;
        }
      }
      final st = engine.state.value;
      debugPrint(
        '[P4_ANDROID_MEDIA] status=${st.status.name} dur=${st.duration.inMilliseconds}ms pos=${st.position.inMilliseconds}ms size=${st.width}x${st.height} err=${st.errorMessage ?? "none"}',
      );
      expect(
        st.status,
        VideoPlaybackStatus.playing,
        reason:
            'Expected MediaKitVideoEngine to reach playing on Android runtime, got ${st.status.name} (${st.errorMessage})',
      );
      expect(st.duration.inMilliseconds, greaterThan(0));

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
