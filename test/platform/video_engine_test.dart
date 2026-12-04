import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/platform/video_engine/media_kit_video_engine.dart';
import 'package:lumestead/platform/video_engine/video_player_engine.dart';

void main() {
  test('MediaKitVideoEngine initializes cleanly or degrades gracefully when headless', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final engine = MediaKitVideoEngine();
    addTearDown(engine.dispose);

    // Should construct valid widget even in headless environment without crashing.
    final surface = engine.buildSurface();
    expect(surface, isA<Widget>());

    final clip = File('tools/seed_assets/lumestead_clip_01.mp4');
    if (clip.existsSync()) {
      await engine.openBytes(bytes: clip.readAsBytesSync(), codecHint: 'H.264');
      expect([
        VideoPlaybackStatus.ready,
        VideoPlaybackStatus.playing,
        VideoPlaybackStatus.paused,
        VideoPlaybackStatus.unsupported,
      ], contains(engine.state.value.status));
    }
  });
}
