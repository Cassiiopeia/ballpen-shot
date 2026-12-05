import 'dart:math' as math;

import 'projective_parabola.dart';

/// 끊긴 비행 잇기 판정 결과: 맞춘 곡선과 오차, 기각 사유 (채택이면 null)
class FlightGapBridge {
  const FlightGapBridge({
    required this.curve,
    required this.rmsPixels,
    required this.maximumResidualPixels,
    required this.rejection,
  });

  final ProjectiveParabola? curve;
  final double rmsPixels;
  final double maximumResidualPixels;
  final String? rejection;

  bool get isTrusted => rejection == null;
}

/// 상승 점 + 하강 점 > 투영 포물선 맞춤 > 신뢰 판정 (하나라도 실패하면 잇지 않음: 틀린 선은 선 없음보다 나쁨)
/// 판정 6개: 같은 장면, 맞춤 오차 rms, 점별 오차, 꼭대기가 빈 구간 안·양 끝보다 위, 깊이 항 양수 여유, 상승·하강 점 수
/// 좌표는 기준 프레임 px (카메라 움직임 보정 후), 화면 y는 아래로 증가
abstract final class FlightGapBridger {
  // 오차 상한 기준 화면 긴 변 (px): 아래 px 값은 이 크기 기준, 다른 크기는 비례
  static const double referenceLongSidePixels = 1920;
  // 맞춤 오차 rms 상한, 점별 오차 상한 (px, 기준 긴 변). 프로토타입 #177: 6.0px
  static const double maximumRmsPixels = 12;
  static const double maximumPointResidualPixels = 30;
  // 깊이 항 1 + w t 하한 (비행 전체): 이보다 작으면 분모가 0에 가까워 곡선이 터짐
  static const double minimumDepthTerm = 0.3;
  // 상승·하강 최소 점 수
  static const int minimumRisePointCount = 4;
  static const int minimumDescentPointCount = 4;
  // 꼭대기 탐색 표본 간격 (초)
  static const double apexSampleSeconds = 1 / 240;

  /// 상승(시간순)·하강(시간순) > 판정. isSameScene: 상승 시작~하강 끝 사이 장면 컷 없음
  static FlightGapBridge bridge({
    required List<TimedPixelPoint> risePoints,
    required List<TimedPixelPoint> descentPoints,
    required bool isSameScene,
    required double frameLongSidePixels,
  }) {
    // 판정 순서: 점 수 > 장면 > 맞춤 > 오차 > 깊이 항 > 꼭대기
    if (risePoints.length < minimumRisePointCount ||
        descentPoints.length < minimumDescentPointCount) {
      return _rejected('too few points', null);
    }
    if (!isSameScene) return _rejected('scene cut', null);
    final List<TimedPixelPoint> points = <TimedPixelPoint>[
      ...risePoints,
      ...descentPoints,
    ];
    final ProjectiveParabola? curve = ProjectiveParabolaFitter.fit(points);
    if (curve == null) return _rejected('fit failed', null);
    final double scale = frameLongSidePixels / referenceLongSidePixels;
    final List<double> residuals = <double>[
      for (final TimedPixelPoint point in points) curve.residualAt(point),
    ];
    final double rms = math.sqrt(
      residuals.fold<double>(
            0,
            (double sum, double residual) => sum + residual * residual,
          ) /
          residuals.length,
    );
    final double worst = residuals.reduce(math.max);
    String? rejection;
    if (rms > maximumRmsPixels * scale) {
      rejection = 'rms ${rms.toStringAsFixed(1)}px';
    } else if (worst > maximumPointResidualPixels * scale) {
      rejection = 'point residual ${worst.toStringAsFixed(1)}px';
    } else if (!_hasSaneDepth(curve, points)) {
      rejection = 'depth term';
    } else if (!_hasApexInsideGap(
      curve,
      risePoints.last,
      descentPoints.first,
    )) {
      rejection = 'apex outside gap';
    }
    return FlightGapBridge(
      curve: curve,
      rmsPixels: rms,
      maximumResidualPixels: worst,
      rejection: rejection,
    );
  }

  static FlightGapBridge _rejected(String reason, ProjectiveParabola? curve) =>
      FlightGapBridge(
        curve: curve,
        rmsPixels: double.nan,
        maximumResidualPixels: double.nan,
        rejection: reason,
      );

  /// 깊이 항은 시각에 선형이라 양 끝만 보면 비행 전체 최솟값
  static bool _hasSaneDepth(
    ProjectiveParabola curve,
    List<TimedPixelPoint> points,
  ) =>
      curve.depthTermAt(points.first.timeSeconds) > minimumDepthTerm &&
      curve.depthTermAt(points.last.timeSeconds) > minimumDepthTerm;

  /// 꼭대기(곡선 y 최소) 시각이 상승 끝 ~ 하강 시작 사이, 높이가 양 끝 곡선 위치보다 위
  static bool _hasApexInsideGap(
    ProjectiveParabola curve,
    TimedPixelPoint riseEnd,
    TimedPixelPoint descentStart,
  ) {
    double apexTime = riseEnd.timeSeconds;
    double apexY = curve.positionAt(apexTime).y;
    for (
      double time = riseEnd.timeSeconds;
      time <= descentStart.timeSeconds;
      time += apexSampleSeconds
    ) {
      final double y = curve.positionAt(time).y;
      if (y < apexY) {
        apexY = y;
        apexTime = time;
      }
    }
    final bool isInside =
        apexTime > riseEnd.timeSeconds && apexTime < descentStart.timeSeconds;
    return isInside &&
        apexY < curve.positionAt(riseEnd.timeSeconds).y &&
        apexY < curve.positionAt(descentStart.timeSeconds).y;
  }
}
