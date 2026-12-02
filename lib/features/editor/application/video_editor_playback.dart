import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:video_player/video_player.dart';

import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/playback_clock.dart';

/// 영상 컨트롤러 기반 재생 조작: 시계 보간, 재생 상태 알림, 탐색, 배속
/// 컨트롤러 소유권 없음 (시계와 리스너만 정리)
class VideoEditorPlayback extends EditorPlayback {
  VideoEditorPlayback({
    required VideoPlayerController controller,
    required TickerProvider tickerProvider,
  }) : _controller = controller,
       _clock = PlaybackClock(
         controller: controller,
         tickerProvider: tickerProvider,
       ),
       _isPlaying = ValueNotifier<bool>(controller.value.isPlaying) {
    _controller.addListener(_onControllerChanged);
  }

  final VideoPlayerController _controller;
  final PlaybackClock _clock;
  final ValueNotifier<bool> _isPlaying;

  @override
  ValueListenable<Duration> get position => _clock;

  @override
  ValueListenable<bool> get isPlaying => _isPlaying;

  @override
  Duration get videoDuration => _controller.value.duration;

  @override
  Future<void> togglePlayback() async {
    if (_controller.value.isPlaying) {
      await _controller.pause();
      return;
    }
    if (_clock.value >= videoDuration) {
      await _controller.seekTo(Duration.zero);
      _clock.jumpTo(Duration.zero);
    }
    await _controller.play();
  }

  @override
  Future<void> seekTo(Duration target) async {
    final Duration clampedTarget = target < Duration.zero
        ? Duration.zero
        : (target > videoDuration ? videoDuration : target);
    if (_controller.value.isPlaying) await _controller.pause();
    // 컨트롤러 보고를 기다리지 않고 화면 시각 먼저 반영
    _clock.jumpTo(clampedTarget);
    await _controller.seekTo(clampedTarget);
  }

  Future<void> setPlaybackSpeed(double speed) {
    return _controller.setPlaybackSpeed(speed);
  }

  void _onControllerChanged() {
    _isPlaying.value = _controller.value.isPlaying;
  }

  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _clock.dispose();
    _isPlaying.dispose();
  }
}
