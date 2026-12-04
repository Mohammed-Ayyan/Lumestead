import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'video_player_engine.dart';

/// Concrete [VideoPlayerEngine] backed by `media_kit` / `media_kit_video` (ADR-005).
///
/// Degrades cleanly to [VideoPlaybackStatus.unsupported] with a user-facing
/// explanation when native multimedia binaries are unavailable (e.g. headless tests)
/// or a codec fails to open.
class MediaKitVideoEngine implements VideoPlayerEngine {
  MediaKitVideoEngine() {
    _initBackend();
  }

  final ValueNotifier<VideoPlaybackState> _state = ValueNotifier(
    VideoPlaybackState.initial,
  );
  final List<StreamSubscription<dynamic>> _subs = [];

  Player? _player;
  VideoController? _controller;
  bool _disposed = false;

  @override
  ValueNotifier<VideoPlaybackState> get state => _state;

  void _initBackend() {
    try {
      final player = Player();
      final controller = VideoController(player);
      _player = player;
      _controller = controller;

      _subs.add(
        player.stream.playing.listen((playing) {
          if (_disposed) return;
          final curr = _state.value;
          if (curr.status == VideoPlaybackStatus.error ||
              curr.status == VideoPlaybackStatus.unsupported) {
            return;
          }
          _state.value = curr.copyWith(
            status: playing
                ? VideoPlaybackStatus.playing
                : (curr.duration > Duration.zero
                      ? VideoPlaybackStatus.paused
                      : curr.status),
          );
        }),
      );
      _subs.add(
        player.stream.position.listen((pos) {
          if (_disposed) return;
          _state.value = _state.value.copyWith(position: pos);
        }),
      );
      _subs.add(
        player.stream.duration.listen((dur) {
          if (_disposed) return;
          final curr = _state.value;
          final nextStatus =
              (curr.status == VideoPlaybackStatus.loading &&
                  dur > Duration.zero)
              ? VideoPlaybackStatus.ready
              : curr.status;
          _state.value = curr.copyWith(status: nextStatus, duration: dur);
        }),
      );
      _subs.add(
        player.stream.rate.listen((rate) {
          if (_disposed) return;
          _state.value = _state.value.copyWith(playbackSpeed: rate);
        }),
      );
      _subs.add(
        player.stream.volume.listen((vol) {
          if (_disposed) return;
          _state.value = _state.value.copyWith(isMuted: vol <= 0.01);
        }),
      );
      _subs.add(
        player.stream.width.listen((w) {
          if (_disposed || w == null) return;
          _state.value = _state.value.copyWith(width: w);
        }),
      );
      _subs.add(
        player.stream.height.listen((h) {
          if (_disposed || h == null) return;
          _state.value = _state.value.copyWith(height: h);
        }),
      );
      _subs.add(
        player.stream.error.listen((err) {
          if (_disposed || err.trim().isEmpty) return;
          final lower = err.toLowerCase();
          final unsupported =
              lower.contains('codec') ||
              lower.contains('decoder') ||
              lower.contains('unsupported') ||
              lower.contains('format');
          _state.value = _state.value.copyWith(
            status: unsupported
                ? VideoPlaybackStatus.unsupported
                : VideoPlaybackStatus.error,
            errorMessage: unsupported
                ? 'Codec not supported on this device ($err). Download the original file to open in an external player.'
                : 'Could not play video ($err).',
          );
        }),
      );
    } catch (e) {
      _state.value = _state.value.copyWith(
        status: VideoPlaybackStatus.unsupported,
        errorMessage: 'Inline video engine is unavailable in this environment. Download the original file to watch locally.',
      );
    }
  }

  @override
  Future<void> openSource({
    required String uri,
    Map<String, String> headers = const {},
    String? codecHint,
  }) async {
    final player = _player;
    if (player == null) {
      _state.value = _state.value.copyWith(
        status: VideoPlaybackStatus.unsupported,
        errorMessage:
            'Inline playback for ${codecHint ?? 'video'} is unavailable here. Use Download original to open locally.',
      );
      return;
    }
    _state.value = _state.value.copyWith(
      status: VideoPlaybackStatus.loading,
      position: Duration.zero,
      clearError: true,
    );
    try {
      await player.open(
        Media(uri, httpHeaders: headers.isEmpty ? null : headers),
        play: false,
      );
      if (_disposed) return;
      if (_state.value.status == VideoPlaybackStatus.loading) {
        _state.value = _state.value.copyWith(status: VideoPlaybackStatus.ready);
      }
    } catch (e) {
      if (_disposed) return;
      _state.value = _state.value.copyWith(
        status: VideoPlaybackStatus.unsupported,
        errorMessage:
            'Unable to decode ${codecHint ?? 'this clip'}: $e. Download the original file instead.',
      );
    }
  }

  @override
  Future<void> openBytes({required Uint8List bytes, String? codecHint}) async {
    final player = _player;
    if (player == null) {
      _state.value = _state.value.copyWith(
        status: VideoPlaybackStatus.unsupported,
        errorMessage:
            'Inline playback for ${codecHint ?? 'video'} is unavailable here. Use Download original to open locally.',
      );
      return;
    }
    _state.value = _state.value.copyWith(
      status: VideoPlaybackStatus.loading,
      position: Duration.zero,
      clearError: true,
    );
    try {
      final playable = await Media.memory(bytes);
      await player.open(playable, play: false);
      if (_disposed) return;
      if (_state.value.status == VideoPlaybackStatus.loading) {
        _state.value = _state.value.copyWith(status: VideoPlaybackStatus.ready);
      }
    } catch (e) {
      if (_disposed) return;
      _state.value = _state.value.copyWith(
        status: VideoPlaybackStatus.unsupported,
        errorMessage:
            'Codec ${codecHint ?? ''} is not supported for inline playback here ($e). Use Download original instead.',
      );
    }
  }

  @override
  Future<void> play() async {
    await _player?.play();
  }

  @override
  Future<void> pause() async {
    await _player?.pause();
  }

  @override
  Future<void> seek(Duration position) async {
    await _player?.seek(position);
  }

  @override
  Future<void> setSpeed(double speed) async {
    await _player?.setRate(speed);
  }

  @override
  Future<void> setMuted(bool muted) async {
    await _player?.setVolume(muted ? 0.0 : 100.0);
  }

  @override
  Widget buildSurface({Key? key, BoxFit fit = BoxFit.contain}) {
    final controller = _controller;
    if (controller == null) {
      return SizedBox.shrink(key: key);
    }
    return Video(
      key: key,
      controller: controller,
      controls: (_) => const SizedBox.shrink(),
      fit: fit,
    );
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    await _player?.dispose();
    _player = null;
    _controller = null;
    _state.dispose();
  }
}
