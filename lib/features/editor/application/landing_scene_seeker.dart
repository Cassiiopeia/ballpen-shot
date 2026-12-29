import 'dart:async';

import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 착지 안내 장면 맞추기: 영상이 준비되고 선 완성 시각에 실제로 도착할 때까지 다시 시도
/// 도착을 두 번 이어 확인한 뒤에만 끝냄 (준비 전 탐색 무시, 뒤늦은 첫 장면 탐색 대비)
class LandingSceneSeeker {
  LandingSceneSeeker(this.playback);

  final EditorPlayback playback;

  static const Duration retryInterval = Duration(milliseconds: 300);
  // 탐색을 다시 거는 상한 (영상 준비를 기다리는 동안은 세지 않음)
  static const int maximumSeekCount = 20;

  BallFlight? _flight;
  Timer? _timer;
  int _seekCount = 0;
  bool _hasArrived = false;
  // 안내 장면을 맞춘 기준: 선 끝 시각, 재생 가능 구간 끝 (바뀌면 다시 맞춤)
  (Duration, Duration)? _finishedScene;

  (Duration, Duration) _toScene(BallFlight flight) =>
      (flight.points.last.time, playback.playableEnd);

  /// 안내할 타구를 알림: 아직 맞추지 않은 장면이면 시도 시작
  void follow(BallFlight flight) {
    _flight = flight;
    if (_timer != null || _finishedScene == _toScene(flight)) return;
    _seekCount = 0;
    _hasArrived = false;
    _timer = Timer.periodic(retryInterval, (_) => _step());
    _step();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  void _step() {
    final BallFlight flight = _flight!;
    // 영상 준비 전
    if (playback.videoDuration <= Duration.zero) return;
    // 사용자가 먼저 재생: 더 옮기지 않음 (다음에 멈췄을 때 선 끝에서 보임)
    if (playback.isPlaying.value) return _finish(flight);
    if (playback.isLineComplete(flight)) {
      if (_hasArrived) return _finish(flight);
      _hasArrived = true;
      return;
    }
    _hasArrived = false;
    // 자른 구간에 선 끝이 없으면 구간은 두고 미룸 (구간이 바뀌면 다시 시도)
    if (!playback.canShowCompleteLine(flight)) return stop();
    if (_seekCount++ >= maximumSeekCount) return stop();
    unawaited(playback.showCompleteLine(flight));
  }

  void _finish(BallFlight flight) {
    _finishedScene = _toScene(flight);
    stop();
  }
}
