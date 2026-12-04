import 'package:flutter/widgets.dart';

enum VideoPlaybackStatus {
  idle,
  loading,
  ready,
  playing,
  paused,
  error,
  unsupported,
}

class VideoPlaybackState {
  const VideoPlaybackState({
    required this.status,
    required this.position,
    required this.duration,
    required this.playbackSpeed,
    this.errorMessage,
  });

  final VideoPlaybackStatus status;
  final Duration position;
  final Duration duration;
  final double playbackSpeed;
  final String? errorMessage;

  static const VideoPlaybackState initial = VideoPlaybackState(
    status: VideoPlaybackStatus.idle,
    position: Duration.zero,
    duration: Duration.zero,
    playbackSpeed: 1.0,
  );
}

/// Platform-agnostic video playback contract (`ADR-005`).
///
/// Implemented by `MediaKitVideoEngine` on native platforms and
/// `WebVideoEngine` on the hosted preview without leaking codec/player
/// specifics into viewer UI.
abstract interface class VideoPlayerEngine {
  ValueNotifier<VideoPlaybackState> get state;

  Future<void> openSource({
    required String uri,
    Map<String, String> headers = const {},
    String? codecHint,
  });

  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> setSpeed(double speed);
  Widget buildSurface({Key? key, BoxFit fit = BoxFit.contain});
  Future<void> dispose();
}
