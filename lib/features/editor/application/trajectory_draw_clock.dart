import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_overrun.dart';

/// 궤적 그리기 시각: 영상 시각 > 그리기 시각, 영상 끝에서 재생이 이어지면 마지막 프레임에 멈춘 채 남은 궤적을 마저 진행
/// 재생으로 끝에 닿으면 Ticker로 유지 시간(지우기 포함) 동안 진행, 탐색으로 끝에 닿으면 착지까지 한 번에 (#84, #545)
class TrajectoryDrawClock extends ChangeNotifier
    implements ValueListenable<Duration> {
  TrajectoryDrawClock({
    required ValueListenable<Duration> position,
    required ValueListenable<bool> isPlaying,
    required TickerProvider tickerProvider,
  }) : _position = position,
       _isPlaying = isPlaying {
    _ticker = tickerProvider.createTicker(_onTick);
    _position.addListener(_onPositionChanged);
  }

  // 끝 직전 재생 중이었는지 볼 때 이어진 재생으로 인정하는 거리
  static const Duration _continuousPlayDistance = Duration(milliseconds: 400);

  final ValueListenable<Duration> _position;
  final ValueListenable<bool> _isPlaying;
  late final Ticker _ticker;

  TrajectoryOverrun _overrun = const TrajectoryOverrun.none();

  // 영상 끝에서 이미 진행한 유지 시간
  Duration _playedHold = Duration.zero;
  bool _hasPlayedUpToEnd = false;

  @override
  Duration get value => _overrun.toDrawTime(_position.value + _playedHold);

  /// 끝 뒤 남은 궤적을 진행 중인지 (속도 잔상 등 재생 중 표현용)
  bool get isTailRunning => _ticker.isActive;

  /// 타구가 바뀌어 끝 뒤 궤적이 달라짐: 끝에 멈춰 있으면 새 길이의 착지까지 보여 줌 (그리기 쪽이 새 곡선으로 다시 그림)
  void updateOverrun(TrajectoryOverrun overrun) {
    if (overrun == _overrun) return;
    _overrun = overrun;
    _ticker.stop();
    _playedHold = _isAtVideoEnd ? overrun.landingHoldDuration : Duration.zero;
  }

  bool get _isAtVideoEnd =>
      _overrun.isActive && _position.value >= _overrun.videoDuration;

  void _onPositionChanged() {
    final Duration position = _position.value;
    if (!_overrun.isActive || position < _overrun.videoDuration) {
      _ticker.stop();
      _playedHold = Duration.zero;
      _hasPlayedUpToEnd =
          _isPlaying.value &&
          _overrun.isActive &&
          _overrun.videoDuration - position <= _continuousPlayDistance;
      notifyListeners();
      return;
    }
    if (_ticker.isActive || _playedHold > Duration.zero) return;
    if (_hasPlayedUpToEnd) {
      _ticker.start();
    } else {
      // 탐색으로 끝: 착지 모습에서 멈춤 (지운 뒤 빈 화면 아님)
      _playedHold = _overrun.landingHoldDuration;
    }
    _hasPlayedUpToEnd = false;
    notifyListeners();
  }

  void _onTick(Duration elapsed) {
    if (elapsed >= _overrun.holdDuration) {
      _ticker.stop();
      _playedHold = _overrun.holdDuration;
    } else {
      _playedHold = elapsed;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _position.removeListener(_onPositionChanged);
    _ticker.dispose();
    super.dispose();
  }
}
