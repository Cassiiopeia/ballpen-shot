import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/auto_track/domain/flight_landing_completer.dart';
import 'package:ballpen_shot/features/auto_track/domain/projective_parabola.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve_fitting.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 맞춤 요청 (isolate로 넘기는 값): 발사 지점, 관측 점, 화면 크기(픽셀), 끝 시각 상한(초, 장면 컷, 0 = 없음)
typedef _CompletionRequest = ({
  TimedPixelPoint ballPoint,
  List<TimedPixelPoint> observed,
  double frameWidth,
  double frameHeight,
  double endLimitSeconds,
});

/// 편집 타구 착지 자동 완성 (#326): 공중에서 끝난 타구 > 저장 좌표를 픽셀로 > 맞춤(별도 isolate) > 착지까지 외삽 꼬리 붙인 타구
/// 대상 아님: 땅볼 선, 사용자가 고치거나 지운 꼬리, 이미 착지까지 닿은 꼬리, 관측 점 부족. 관측 점·저장 형식은 그대로 (꼬리는 외삽 꼬리로 표시)
/// 꼬리 끝: 영상 끝 뒤도 착지까지 (마지막 프레임에서 마저 그림, TrajectoryOverrun), 장면 컷에서 자름, 화면 크기 -1~2배 밖에서 자름
abstract final class FlightLandingCompletion {
  // 픽셀로 옮길 때 화면 짧은 변 (맞춤은 짧은 변 기준으로 다시 맞춤이라 값 자체는 상관없음)
  static const double _shortSidePixels = 1080;

  /// 자동 완성 대상인지 (빠른 검사, 맞춤 전)
  static bool isEligible(BallFlight flight) =>
      !flight.isPathFollowing &&
      !flight.isLandingMoved &&
      !flight.isPredictionRemoved &&
      !(flight.extrapolatedTail?.isLandingReached ?? false) &&
      flight.withoutAutoTail().observedPoints.length >
          FlightLandingCompleter.minimumObservedPointCount;

  /// 타구 > 착지까지 이은 타구 (붙일 꼬리가 없으면 null), videoAspectRatio: 영상 가로/세로
  static Future<BallFlight?> complete(
    BallFlight flight, {
    required double videoAspectRatio,
  }) async {
    if (!isEligible(flight) || videoAspectRatio <= 0) return null;
    final BallFlight baseFlight = flight.withoutAutoTail();
    final _CompletionRequest request = _toRequest(baseFlight, videoAspectRatio);
    final CompletedLandingTail? tail = await compute(_completeTail, request);
    if (tail == null) return null;
    return _attachTail(baseFlight, tail, request);
  }

  /// isolate 진입점 (LM 맞춤이 메인 isolate를 수 초 막지 않게)
  static CompletedLandingTail? _completeTail(_CompletionRequest request) =>
      FlightLandingCompleter.complete(
        ballPoint: request.ballPoint,
        observed: request.observed,
        frameWidth: request.frameWidth,
        frameHeight: request.frameHeight,
        endLimitSeconds: request.endLimitSeconds,
      );

  /// 타구 > 맞춤 요청 (첫 점 = 발사 지점, 나머지 관측 점, 끝 시각 상한 = 장면 컷)
  static _CompletionRequest _toRequest(
    BallFlight flight,
    double videoAspectRatio,
  ) {
    final double frameWidth = videoAspectRatio >= 1
        ? _shortSidePixels * videoAspectRatio
        : _shortSidePixels;
    final double frameHeight = videoAspectRatio >= 1
        ? _shortSidePixels
        : _shortSidePixels / videoAspectRatio;
    TimedPixelPoint toPixels(TrajectoryPoint point) => (
      timeSeconds: TrajectoryCurveFitting.toSeconds(point.time),
      x: point.position.dx * frameWidth,
      y: point.position.dy * frameHeight,
    );
    final List<TrajectoryPoint> observedPoints = flight.observedPoints;
    return (
      ballPoint: toPixels(observedPoints.first),
      observed: <TimedPixelPoint>[
        for (final TrajectoryPoint point in observedPoints.skip(1))
          toPixels(point),
      ],
      frameWidth: frameWidth,
      frameHeight: frameHeight,
      endLimitSeconds: TrajectoryCurveFitting.toSeconds(
        flight.visibleUntil ?? Duration.zero,
      ),
    );
  }

  /// 꼬리 점(픽셀) > 저장 좌표 점으로 붙이고 외삽 꼬리 표시 (꼬리 시작 = 마지막 점 시각)
  static BallFlight _attachTail(
    BallFlight flight,
    CompletedLandingTail tail,
    _CompletionRequest request,
  ) {
    final Duration tailStart = flight.points.last.time;
    return flight.withPoints(
      <TrajectoryPoint>[
        ...flight.points,
        for (final TimedPixelPoint point in tail.points)
          TrajectoryPoint(
            time: Duration(
              microseconds: (point.timeSeconds * Duration.microsecondsPerSecond)
                  .round(),
            ),
            position: Offset(
              point.x / request.frameWidth,
              point.y / request.frameHeight,
            ),
          ),
      ],
      replacedTail: TrajectoryExtrapolatedTail(
        start: tailStart,
        isLandingReached: tail.isLandingReached,
      ),
    );
  }
}
