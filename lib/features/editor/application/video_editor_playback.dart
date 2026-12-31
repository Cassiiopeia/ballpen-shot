import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:video_player/video_player.dart';

import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/playback_clock.dart';

/// 영상 컨트롤러 기반 재생 조작: 시계 보간, 재생 상태 알림, 탐색, 배속(느린 구간 포함), 영상 fps 반영, 자른 구간 끝에서 정지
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
    _clock.addListener(_stopAtPlayableEnd);
  }

  final VideoPlayerController _controller;
  final PlaybackClock _clock;
  final ValueNotifier<bool> _isPlaying;
  double _videoFramesPerSecond = EditorPlayback.fallbackFramesPerSecond;
  // 첫 탐색이 끝났는지 (처음 열 때만 디코더 준비로 첫 탐색이 수 초 걸림)
  bool _hasFirstSeekCompleted = false;
  // 편집 화면에서 고른 배속, 치는 순간 느린 구간
  double _previewSpeed = 1;
  double _slowFactor = 1;
  List<(Duration, Duration)> _slowWindows = const <(Duration, Duration)>[];
  // 마지막으로 요청한 배속, 컨트롤러에 실제로 보낸 배속
  double _requestedSpeed = 1;
  double _sentSpeed = 1;
  Future<void> _speedRequest = Future<void>.value();

  @override
  double get videoFramesPerSecond => _videoFramesPerSecond;

  /// 영상 메타데이터 프레임률 반영 (0 이하는 모르는 값이라 기본값 유지)
  void useVideoFramesPerSecond(double framesPerSecond) {
    if (framesPerSecond > 0) _videoFramesPerSecond = framesPerSecond;
  }

  @override
  ValueListenable<Duration> get position => _clock;

  @override
  ValueListenable<bool> get isPlaying => _isPlaying;

  // 화면 트랙 길이 (소리가 더 긴 파일은 플레이어 길이가 더 김, #1133)
  Duration? _pictureDuration;

  void usePictureDuration(Duration pictureDuration) {
    if (pictureDuration > Duration.zero) _pictureDuration = pictureDuration;
  }

  @override
  Duration get videoDuration {
    final Duration playerDuration = _controller.value.duration;
    final Duration? pictureDuration = _pictureDuration;
    return pictureDuration != null && pictureDuration < playerDuration
        ? pictureDuration
        : playerDuration;
  }

  @override
  Future<void> togglePlayback() async {
    if (_controller.value.isPlaying) {
      await _controller.pause();
      return;
    }
    final Duration? restartTime =
        takeReplayStart() ??
        (_clock.value >= playableEnd ? playableStart : null);
    if (restartTime != null) {
      _clock.jumpTo(restartTime);
      await _controller.seekTo(restartTime);
    }
    await _controller.play();
  }

  @override
  Future<void> seekTo(Duration target) async {
    final Duration clampedTarget = clampToPlayable(target);
    if (_controller.value.isPlaying) await _controller.pause();
    if (!_hasFirstSeekCompleted) {
      // 첫 탐색은 영상 프레임이 바뀐 뒤 시각을 맞춤 (선·점만 먼저 목표 시각으로 가지 않게)
      await _controller.seekTo(clampedTarget);
      _hasFirstSeekCompleted = true;
      _clock.jumpTo(clampedTarget);
      return;
    }
    // 컨트롤러 보고를 기다리지 않고 화면 시각 먼저 반영
    _clock.jumpTo(clampedTarget);
    await _controller.seekTo(clampedTarget);
  }

  Future<void> setPlaybackSpeed(double speed) {
    _previewSpeed = speed;
    return _applySpeed();
  }

  /// 저장 결과와 같은 느린 구간 (비면 없음)
  Future<void> setSlowWindows(
    List<(Duration, Duration)> windows, {
    required double factor,
  }) {
    _slowWindows = windows;
    _slowFactor = factor;
    // 느린 구간이 있을 때만 시계를 들음
    _clock.removeListener(_applySpeed);
    if (windows.isNotEmpty && factor < 1) _clock.addListener(_applySpeed);
    return _applySpeed();
  }

  /// 지금 장면의 배속: 느린 구간 안에서는 미리보기 배속과 비교해 더 느린 쪽
  /// 바뀔 때만 한 번 요청, 앞 요청이 끝난 뒤 보내 늦은 앞 요청이 덮지 않게
  Future<void> _applySpeed() {
    final Duration time = _clock.value;
    final bool isInSlowWindow = _slowWindows.any(
      ((Duration, Duration) window) => time >= window.$1 && time < window.$2,
    );
    final double speed = isInSlowWindow
        ? math.min(_previewSpeed, _slowFactor)
        : _previewSpeed;
    if (speed == _requestedSpeed) return _speedRequest;
    _requestedSpeed = speed;
    return _speedRequest = _speedRequest
        // 앞 요청이 실패해도 다음 요청은 보냄
        .catchError((Object _) {})
        .then((_) => _sendRequestedSpeed());
  }

  /// 기다리는 동안 값이 다시 바뀌었으면 마지막 값만, 이미 보낸 값이면 건너뜀
  Future<void> _sendRequestedSpeed() async {
    if (_requestedSpeed == _sentSpeed) return;
    _sentSpeed = _requestedSpeed;
    await _controller.setPlaybackSpeed(_sentSpeed);
  }

  /// 미리보기 소리 (저장 결과와 같게)
  Future<void> setSoundMuted({required bool isMuted}) =>
      _controller.setVolume(isMuted ? 0 : 1);

  /// 자른 구간 끝에 닿으면 멈춤 (영상 끝은 플레이어가 멈춤)
  void _stopAtPlayableEnd() {
    final Duration playableEnd = this.playableEnd;
    if (playableEnd >= videoDuration ||
        !_controller.value.isPlaying ||
        _clock.value < playableEnd) {
      return;
    }
    seekTo(playableEnd);
  }

  void _onControllerChanged() {
    _isPlaying.value = _controller.value.isPlaying;
  }

  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _clock
      ..removeListener(_stopAtPlayableEnd)
      ..removeListener(_applySpeed);
    _clock.dispose();
    _isPlaying.dispose();
  }
}
