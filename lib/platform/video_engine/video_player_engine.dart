import 'dart:typed_data';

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
    this.isMuted = false,
    this.width = 0,
    this.height = 0,
    this.errorMessage,
  });

  final VideoPlaybackStatus status;
  final Duration position;
  final Duration duration;
  final double playbackSpeed;
  final bool isMuted;
  final int width;
  final int height;
  final String? errorMessage;

  VideoPlaybackState copyWith({
    VideoPlaybackStatus? status,
    Duration? position,
    Duration? duration,
    double? playbackSpeed,
    bool? isMuted,
    int? width,
    int? height,
    String? errorMessage,
    bool clearError = false,
  }) {
    return VideoPlaybackState(
      status: status ?? this.status,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      isMuted: isMuted ?? this.isMuted,
      width: width ?? this.width,
      height: height ?? this.height,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  static const VideoPlaybackState initial = VideoPlaybackState(
    status: VideoPlaybackStatus.idle,
    position: Duration.zero,
    duration: Duration.zero,
    playbackSpeed: 1.0,
  );
}

/// Platform-agnostic video playback contract (`ADR-005`).
///
/// Implemented by `MediaKitVideoEngine` across desktop, mobile, and web
/// without leaking codec or backend details into viewer UI.
abstract interface class VideoPlayerEngine {
  ValueNotifier<VideoPlaybackState> get state;

  Future<void> openSource({
    required String uri,
    Map<String, String> headers = const {},
    String? codecHint,
  });

  Future<void> openBytes({required Uint8List bytes, String? codecHint});

  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> setSpeed(double speed);
  Future<void> setMuted(bool muted);
  Widget buildSurface({Key? key, BoxFit fit = BoxFit.contain});
  Future<void> dispose();
}
