import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:video_player/video_player.dart';

/// 재생 시각 보간: 영상이 드문드문 알려 주는 위치 사이를 매 프레임 채움
/// 재생 중 Ticker로 (마지막 보고 위치 + 경과 시간 * 배속) 계산, 정지·탐색 시 보고 위치로 즉시 맞춤
class PlaybackClock extends ChangeNotifier
    implements ValueListenable<Duration> {
  PlaybackClock({
    required VideoPlayerController controller,
    required TickerProvider tickerProvider,
  }) : _controller = controller,
       _anchorSpeed = controller.value.playbackSpeed {
    _ticker = tickerProvider.createTicker(_onTick);
    _controller.addListener(_onControllerChanged);
    _syncToController();
  }

  // 보간 값과 보고 위치의 허용 오차, 넘으면 보고 위치로 보정 (ms)
  static const int maximumDriftMilliseconds = 120;

  final VideoPlayerController _controller;
  late final Ticker _ticker;

  Duration _position = Duration.zero;
  Duration _anchorPosition = Duration.zero;
  Duration _anchorElapsed = Duration.zero;
  // 기준점을 잡은 때의 배속
  double _anchorSpeed;
  Duration _lastTickElapsed = Duration.zero;
  Duration _lastReportedPosition = Duration.zero;
  // 재생을 시작한 위치, 영상이 여기서 움직였다고 알리기 전까지 시계를 세워 둠 (null: 움직이는 중)
  Duration? _stalledAt;

  @override
  Duration get value => _position;

  /// 탐색 직후 호출: 컨트롤러 보고를 기다리지 않고 화면 시각 먼저 반영
  void jumpTo(Duration position) {
    _setAnchor(position);
    _updatePosition(position);
  }

  void _onControllerChanged() {
    final playerValue = _controller.value;
    final isPlaying = playerValue.isPlaying && !playerValue.isBuffering;

    // 배속이 바뀌면 지금 위치를 새 기준으로 (지난 시간 전체에 새 배속이 곱해져 건너뛰지 않게)
    if (playerValue.playbackSpeed != _anchorSpeed) {
      _anchorSpeed = playerValue.playbackSpeed;
      _setAnchor(_position);
    }

    // 재생 상태에 따라 Ticker 시작·정지
    if (isPlaying && !_ticker.isActive) {
      _lastTickElapsed = Duration.zero;
      _setAnchor(playerValue.position);
      _stalledAt = playerValue.position;
      _ticker.start();
    } else if (!isPlaying && _ticker.isActive) {
      _ticker.stop();
    }

    if (!isPlaying) {
      _syncToController();
      return;
    }

    // 첫 장면이 실제로 움직인 보고부터 보간 시작 (처음 재생은 영상이 늦게 출발)
    if (_stalledAt != null) {
      if (playerValue.position == _stalledAt) return;
      _stalledAt = null;
      _lastReportedPosition = playerValue.position;
      _setAnchor(playerValue.position);
      _updatePosition(playerValue.position);
      return;
    }

    // 새 위치 보고가 보간 값과 크게 다르면 보정
    if (playerValue.position != _lastReportedPosition) {
      _lastReportedPosition = playerValue.position;
      final driftMilliseconds = (playerValue.position - _position)
          .inMilliseconds
          .abs();
      if (driftMilliseconds > maximumDriftMilliseconds) {
        _setAnchor(playerValue.position);
        _updatePosition(playerValue.position);
      }
    }
  }

  void _onTick(Duration elapsed) {
    _lastTickElapsed = elapsed;
    if (_stalledAt != null) return;
    final sinceAnchorMicroseconds =
        (elapsed - _anchorElapsed).inMicroseconds *
        _controller.value.playbackSpeed;
    _updatePosition(
      _anchorPosition + Duration(microseconds: sinceAnchorMicroseconds.round()),
    );
  }

  void _syncToController() {
    final position = _controller.value.position;
    _lastReportedPosition = position;
    _setAnchor(position);
    _updatePosition(position);
  }

  void _setAnchor(Duration position) {
    _anchorPosition = position;
    _anchorElapsed = _lastTickElapsed;
  }

  void _updatePosition(Duration position) {
    final duration = _controller.value.duration;
    final clampedPosition = position < Duration.zero
        ? Duration.zero
        : (position > duration ? duration : position);
    if (clampedPosition == _position) return;
    _position = clampedPosition;
    notifyListeners();
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _ticker.dispose();
    super.dispose();
  }
}
