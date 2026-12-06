import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_accent_timing.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_fade_out.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_visible_range.dart';

/// 움직임 스타일 미리보기: 정지 중 꼬리·페이드·잔상·머리·착지·정점·흐름 효과를 바꾸면 타구마다 출발 > 착지(> 지우기)를 한 번 다시 그림
/// 영상 시각은 그대로 두고 그리기 시각만 바꿈, 끝나면 영상 시각으로 돌아감
class TrajectoryStylePreview extends ChangeNotifier {
  TrajectoryStylePreview({required TickerProvider tickerProvider}) {
    _ticker = tickerProvider.createTicker(_onTick);
  }

  // 미리보기 끝에 착지 모습을 잠깐 더 보여 주는 여유, 너무 긴 미리보기 상한
  static const Duration _endPadding = Duration(milliseconds: 300);
  static const Duration _maximumDuration = Duration(seconds: 6);

  late final Ticker _ticker;
  Duration _elapsed = Duration.zero;
  Duration _duration = Duration.zero;

  bool get isRunning => _ticker.isActive;

  /// 움직임에 영향을 주는 스타일 값이 바뀌었는지 (꼬리, 페이드 아웃, 잔상, 머리·착지·정점·흐름 효과)
  static bool hasMotionStyleChanged(
    TrajectoryStyle previous,
    TrajectoryStyle next,
  ) =>
      previous.tail != next.tail ||
      previous.isFadeOutEnabled != next.isFadeOutEnabled ||
      previous.streakLevel != next.streakLevel ||
      previous.headEffect != next.headEffect ||
      previous.landingEffect != next.landingEffect ||
      previous.hasApexMarker != next.hasApexMarker ||
      previous.isFlowEnabled != next.isFlowEnabled;

  /// 미리보기 시작: 가장 긴 타구가 착지 > 꼬리 따라옴 > (페이드면) 지우기·착지 효과·흐름 중 긴 쪽까지 끝나는 길이
  void start(List<BallFlight> flights, TrajectoryStyle style) {
    final List<Duration> flightDurations = <Duration>[
      for (final BallFlight flight in flights)
        if (!flight.curve.isEmpty)
          flight.curve.endTime - flight.curve.startTime,
    ];
    if (flightDurations.isEmpty) return;
    final Duration longestFlight = flightDurations.reduce(
      (Duration first, Duration second) => first > second ? first : second,
    );
    final Duration fadeSpan = style.isFadeOutEnabled
        ? _fadeSpanOf(longestFlight)
        : Duration.zero;
    final Duration accentSpan = flights
        .where((BallFlight flight) => !flight.curve.isEmpty)
        .map(
          (BallFlight flight) => TrajectoryAccentTiming.changeAfterLandingOf(
            flight.curve,
            style,
            isLandingEnd: flight.isLandingEnd,
          ),
        )
        .fold(
          Duration.zero,
          (Duration first, Duration second) => first > second ? first : second,
        );
    final Duration span =
        longestFlight * (1 + _tailCatchUpRatioOf(style.tail)) +
        (fadeSpan > accentSpan ? fadeSpan : accentSpan) +
        _endPadding;
    _duration = span > _maximumDuration ? _maximumDuration : span;
    _elapsed = Duration.zero;
    _ticker
      ..stop()
      ..start();
    notifyListeners();
  }

  /// 미리보기 중단 (재생·탐색 시작)
  void stop() {
    if (!_ticker.isActive) return;
    _ticker.stop();
    notifyListeners();
  }

  /// 이 타구의 그리기 시각: 미리보기 중이면 출발 + 지난 시간, 아니면 영상 기준 시각
  Duration drawTimeOf(BallFlight flight, Duration videoDrawTime) =>
      isRunning ? flight.curve.startTime + _elapsed : videoDrawTime;

  static double _tailCatchUpRatioOf(TrajectoryTail tail) => switch (tail) {
    TrajectoryTail.full => 0,
    TrajectoryTail.long => TrajectoryVisibleRange.longTailProgressLength,
    TrajectoryTail.short => TrajectoryVisibleRange.shortTailProgressLength,
  };

  static Duration _fadeSpanOf(Duration flight) =>
      TrajectoryFadeOut.holdDuration +
      Duration(
        microseconds: math.min(
          flight.inMicroseconds,
          TrajectoryFadeOut.fadeDuration.inMicroseconds,
        ),
      );

  void _onTick(Duration elapsed) {
    _elapsed = elapsed;
    if (elapsed >= _duration) _ticker.stop();
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}
