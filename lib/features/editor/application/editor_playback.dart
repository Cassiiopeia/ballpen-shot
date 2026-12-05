import 'package:flutter/foundation.dart';

/// 편집 화면 재생 조작 계약: 현재 시각, 재생 상태, 탐색, 영상 fps 기준 프레임 단위
abstract class EditorPlayback {
  // 영상 프레임률을 모를 때 쓰는 초당 프레임 수 (분석 소스 기본값과 같음)
  static const double fallbackFramesPerSecond = 30;

  /// 영상 원본 초당 프레임 수: 프레임 이동·번호·표시 단위 (모르면 fallbackFramesPerSecond)
  double get videoFramesPerSecond => fallbackFramesPerSecond;

  /// 표시용 정수 초당 프레임 수 (29.97 > 30)
  int get displayFramesPerSecond => videoFramesPerSecond.round();

  /// 한 프레임 길이 (30fps > 33333us)
  Duration get frameStep => Duration(
    microseconds: (Duration.microsecondsPerSecond / videoFramesPerSecond)
        .round(),
  );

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

  /// 영상 시각 > 프레임 번호 (영상 프레임 단위, 가장 가까운 프레임)
  int toFrameIndex(Duration time) =>
      (time.inMicroseconds *
              videoFramesPerSecond /
              Duration.microsecondsPerSecond)
          .round();

  /// 영상 전체 프레임 수
  int get totalFrameCount => toFrameIndex(videoDuration);

  /// 프레임 번호 > 그 프레임으로 이동
  Future<void> seekToFrame(int frameIndex) => seekTo(
    Duration(
      microseconds:
          (frameIndex * Duration.microsecondsPerSecond / videoFramesPerSecond)
              .round(),
    ),
  );
}
