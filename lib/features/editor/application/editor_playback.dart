import 'package:flutter/foundation.dart';

/// 편집 화면 재생 조작 계약: 현재 시각, 재생 상태, 탐색
abstract class EditorPlayback {
  // 프레임 이동 단위 (1/60초)
  static const Duration frameStep = Duration(microseconds: 16667);
  // 프레임 이동 단위의 초당 프레임 수 (표시용, 영상 원본 프레임률과 다를 수 있음)
  static const int framesPerSecond = 60;

  /// 매 프레임 갱신되는 현재 영상 시각
  ValueListenable<Duration> get position;
  ValueListenable<bool> get isPlaying;
  Duration get videoDuration;

  /// 재생 중이면 정지, 정지 중이면 재생 (끝이면 처음부터)
  Future<void> togglePlayback();

  /// 정지 > 해당 시각으로 이동 (0..영상 길이로 제한)
  Future<void> seekTo(Duration target);

  /// 영상 시각 > 진행률 0..1
  double toProgress(Duration time) {
    final int durationMicroseconds = videoDuration.inMicroseconds;
    if (durationMicroseconds <= 0) return 0;
    return clampDouble(time.inMicroseconds / durationMicroseconds, 0, 1);
  }

  Future<void> seekToProgress(double progress) {
    return seekTo(videoDuration * clampDouble(progress, 0, 1));
  }

  /// 현재 시각에서 프레임 단위 이동 (음수: 이전)
  Future<void> stepFrames(int frameCount) {
    return seekTo(position.value + frameStep * frameCount);
  }

  /// 영상 시각 > 프레임 번호 (1/60초 단위, 가장 가까운 프레임)
  int toFrameIndex(Duration time) =>
      (time.inMicroseconds / frameStep.inMicroseconds).round();

  /// 영상 전체 프레임 수
  int get totalFrameCount => toFrameIndex(videoDuration);

  /// 프레임 번호 > 그 프레임으로 이동
  Future<void> seekToFrame(int frameIndex) => seekTo(frameStep * frameIndex);
}
