import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/editor/application/editor_flight_loop_preview.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 편집 화면 재생 조작 계약: 현재 시각, 재생 상태, 탐색, 영상 fps 기준 프레임 단위, 재생 가능 구간(자른 구간)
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

  // 재생·이동이 머무는 구간 (자른 구간, null이면 영상 전체)
  ({Duration start, Duration end})? _playableRange;

  Duration get playableStart => _playableRange?.start ?? Duration.zero;
  Duration get playableEnd => _playableRange?.end ?? videoDuration;

  /// 시각 > 재생 가능 구간 안의 시각
  Duration clampToPlayable(Duration time) {
    if (time < playableStart) return playableStart;
    return time > playableEnd ? playableEnd : time;
  }

  /// 재생 가능 구간 지정 (구간 밖에 있던 현재 시각은 구간 안으로 옮김)
  Future<void> usePlayableRange(({Duration start, Duration end})? range) async {
    _playableRange = range;
    if (range == null) return;
    final Duration clampedPosition = clampToPlayable(position.value);
    if (clampedPosition != position.value) await seekTo(clampedPosition);
  }

  /// 재생 중이면 정지, 정지 중이면 재생 (완성 선 장면이면 타격 직전부터, 끝이면 처음부터)
  Future<void> togglePlayback();

  /// 정지 > 해당 시각으로 이동 (재생 가능 구간으로 제한)
  Future<void> seekTo(Duration target);

  // 완성 선 정지 장면 시각, 그 장면에서 재생을 누르면 시작할 시각
  ({Duration stillTime, Duration replayStart})? _completeLineView;

  /// 타구의 선이 다 그려진 장면에서 정지, 다음 재생은 타격 직전부터 (선을 만들 수 없는 타구는 타격 시각)
  Future<void> showCompleteLine(BallFlight flight) async {
    final (Duration, Duration)? loopRange = EditorFlightLoopPreview.toLoopRange(
      flight,
    );
    if (loopRange == null) {
      final Duration? markerTime = flight.markerTime;
      if (markerTime != null) await seekTo(markerTime);
      return;
    }
    final (Duration replayStart, Duration lineEnd) = loopRange;
    // 자른 구간 밖이면 탐색이 닿는 시각으로 (장면 판정과 같은 값)
    final Duration stillTime = clampToPlayable(_toStillTime(flight, lineEnd));
    _completeLineView = (stillTime: stillTime, replayStart: replayStart);
    await seekTo(stillTime);
  }

  /// 선 끝 시각 > 정지해서 다 보이는 시각
  Duration _toStillTime(BallFlight flight, Duration lineEnd) {
    // 장면 컷 뒤에는 선이 숨어 컷 직전, 영상보다 긴 비행은 영상 끝
    final Duration? visibleUntil = flight.visibleUntil;
    Duration stillTime = visibleUntil != null && lineEnd >= visibleUntil
        ? visibleUntil - frameStep
        : lineEnd;
    if (stillTime > videoDuration) stillTime = videoDuration;
    return stillTime;
  }

  /// 지금 자른 구간 안에 타구의 선이 끝까지 그려지는 시각이 있는지
  bool canShowCompleteLine(BallFlight flight) {
    final (Duration, Duration)? loopRange = EditorFlightLoopPreview.toLoopRange(
      flight,
    );
    if (loopRange == null) return true;
    final Duration stillTime = _toStillTime(flight, loopRange.$2);
    return stillTime <= playableEnd + frameStep &&
        stillTime >= playableStart - frameStep;
  }

  /// 지금 시각에 타구의 선이 끝까지 그려져 보이는지 (선을 만들 수 없는 타구는 항상)
  /// 자른 구간 끝이 선 끝보다 앞이면 false
  bool isLineComplete(BallFlight flight) {
    final (Duration, Duration)? loopRange = EditorFlightLoopPreview.toLoopRange(
      flight,
    );
    if (loopRange == null) return true;
    final Duration? visibleUntil = flight.visibleUntil;
    if (visibleUntil != null && position.value >= visibleUntil) return false;
    return position.value >= _toStillTime(flight, loopRange.$2) - frameStep;
  }

  /// 지금 시각이 완성 선 장면인지 (플레이어 보고 시각 차이는 한 프레임까지 허용)
  bool get isShowingCompleteLine {
    final ({Duration stillTime, Duration replayStart})? view =
        _completeLineView;
    return view != null && (position.value - view.stillTime).abs() <= frameStep;
  }

  /// 완성 선 장면에 그대로 있으면 다시 시작할 시각 (한 번만, 다른 곳으로 옮겼으면 null)
  @protected
  Duration? takeReplayStart() {
    final ({Duration stillTime, Duration replayStart})? view =
        _completeLineView;
    _completeLineView = null;
    return view != null && view.stillTime == position.value
        ? view.replayStart
        : null;
  }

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
