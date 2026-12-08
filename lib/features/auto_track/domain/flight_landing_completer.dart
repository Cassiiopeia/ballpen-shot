import 'dart:math' as math;

import 'flight_landing_extrapolator.dart';
import 'perspective_flight.dart';
import 'perspective_flight_fitter.dart';
import 'projective_parabola.dart';

/// 착지 완성 결과: 마지막 관측 뒤 꼬리 점(픽셀, 시간순), 지면 착지까지 닿았는지
typedef CompletedLandingTail = ({
  List<TimedPixelPoint> points,
  bool isLandingReached,
});

/// 착지 자동 완성 (#326): 공중에서 끝난 선 > 원근 비행 맞춤(관측 점 3개부터) > 신뢰 단계 없이 정점·하강·착지 꼬리
/// 붙이지 않음 3가지: 비현실 맞춤, 관측과 크게 어긋난 맞춤, 이미 착지한 끝. 꼬리 끝: 지면 착지 / 끝 시각 상한 / 그릴 수 있는 범위 밖
abstract final class FlightLandingCompleter {
  // 맞춤에 쓰는 최소 관측 점 수 (정지 공 제외, 시각이 있어 3점이면 발사 속도·방향이 정해짐)
  static const int minimumObservedPointCount = 3;
  // 맞춤 오차 상한 (내부 픽셀, 짧은 변 1080 기준): 넘으면 관측과 다른 비행이라 붙이지 않음
  static const double maximumFitErrorPixels = 20;

  /// ballPoint: 발사 지점(첫 점), observed: 정지 공 뒤 관측 점 (시간순, 픽셀), endLimitSeconds: 끝 시각 상한 (0 이하 = 없음)
  /// 붙일 꼬리가 없으면 null (맞춤 실패, 이미 착지, 남은 시간 없음)
  static CompletedLandingTail? complete({
    required TimedPixelPoint ballPoint,
    required List<TimedPixelPoint> observed,
    required double frameWidth,
    required double frameHeight,
    double endLimitSeconds = 0,
  }) {
    if (observed.length < minimumObservedPointCount) return null;
    final PerspectiveFlight? flight = PerspectiveFlightFitter.fit(
      ballPoint: ballPoint,
      points: observed,
      frameWidth: frameWidth,
      frameHeight: frameHeight,
      minimumPoints: minimumObservedPointCount,
    );
    if (flight == null ||
        !PerspectiveFlightFitter.isRealistic(flight) ||
        _toFitErrorPixels(flight, observed, frameWidth, frameHeight) >
            maximumFitErrorPixels) {
      return null;
    }
    return _sampleToLanding(
      flight,
      observed.last,
      frameWidth: frameWidth,
      frameHeight: frameHeight,
      endLimitSeconds: endLimitSeconds,
    );
  }

  /// 맞춘 비행 > 마지막 관측 뒤 착지(또는 끝 시각 상한)까지 꼬리 점
  static CompletedLandingTail? _sampleToLanding(
    PerspectiveFlight flight,
    TimedPixelPoint last, {
    required double frameWidth,
    required double frameHeight,
    required double endLimitSeconds,
  }) {
    const double halfSpacingSeconds =
        FlightLandingExtrapolator.tailPointSpacingSeconds / 2;
    final double landingTimeSeconds = flight.landingTimeSeconds;
    final bool isCutAtEndLimit =
        endLimitSeconds > 0 && endLimitSeconds < landingTimeSeconds;
    final double endTimeSeconds = isCutAtEndLimit
        ? endLimitSeconds
        : landingTimeSeconds;
    if (endTimeSeconds <= last.timeSeconds + halfSpacingSeconds) return null;
    final ({double x, double y})? modelAtLast = flight.positionAt(
      last.timeSeconds,
    );
    if (modelAtLast == null) return null;
    final List<TimedPixelPoint> points = FlightLandingExtrapolator.sampleTail(
      flight,
      last: last,
      junctionOffset: (x: last.x - modelAtLast.x, y: last.y - modelAtLast.y),
      endTimeSeconds: endTimeSeconds,
      frameWidth: frameWidth,
      frameHeight: frameHeight,
    );
    if (points.isEmpty) return null;
    return (
      points: points,
      isLandingReached:
          !isCutAtEndLimit && points.last.timeSeconds >= endTimeSeconds - 1e-6,
    );
  }

  /// 맞춤 오차 (내부 픽셀, 짧은 변 1080 기준)
  static double _toFitErrorPixels(
    PerspectiveFlight flight,
    List<TimedPixelPoint> observed,
    double frameWidth,
    double frameHeight,
  ) =>
      FlightLandingExtrapolator.trimmedRootMeanSquareError(flight, observed) *
      PerspectiveFlightFitter.canonicalShortSidePixels /
      math.min(frameWidth, frameHeight);
}
