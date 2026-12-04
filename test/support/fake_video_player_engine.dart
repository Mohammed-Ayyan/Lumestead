import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:lumestead/platform/video_engine/video_player_engine.dart';

/// Deterministic in-memory [VideoPlayerEngine] for headless widget tests.
class FakeVideoPlayerEngine implements VideoPlayerEngine {
  FakeVideoPlayerEngine({this.simulateUnsupported = false});

  final bool simulateUnsupported;

  final ValueNotifier<VideoPlaybackState> _state = ValueNotifier(
    VideoPlaybackState.initial,
  );

  @override
  ValueNotifier<VideoPlaybackState> get state => _state;

  @override
  Future<void> openSource({
    required String uri,
    Map<String, String> headers = const {},
    String? codecHint,
  }) async {
    _openImpl(codecHint: codecHint);
  }

  @override
  Future<void> openBytes({required Uint8List bytes, String? codecHint}) async {
    _openImpl(codecHint: codecHint);
  }

  void _openImpl({String? codecHint}) {
    if (simulateUnsupported) {
      _state.value = _state.value.copyWith(
        status: VideoPlaybackStatus.unsupported,
        errorMessage: 'Simulated unsupported codec (${codecHint ?? 'unknown'})',
      );
      return;
    }
    _state.value = _state.value.copyWith(
      status: VideoPlaybackStatus.ready,
      duration: const Duration(seconds: 7),
      position: Duration.zero,
      width: 1920,
      height: 1080,
      clearError: true,
    );
  }

  @override
  Future<void> play() async {
    _state.value = _state.value.copyWith(status: VideoPlaybackStatus.playing);
  }

  @override
  Future<void> pause() async {
    _state.value = _state.value.copyWith(status: VideoPlaybackStatus.paused);
  }

  @override
  Future<void> seek(Duration position) async {
    _state.value = _state.value.copyWith(position: position);
  }

  @override
  Future<void> setSpeed(double speed) async {
    _state.value = _state.value.copyWith(playbackSpeed: speed);
  }

  @override
  Future<void> setMuted(bool muted) async {
    _state.value = _state.value.copyWith(isMuted: muted);
  }

  @override
  Widget buildSurface({Key? key, BoxFit fit = BoxFit.contain}) {
    return SizedBox.expand(key: key);
  }

  @override
  Future<void> dispose() async {
    _state.dispose();
  }
}
