import 'dart:math' as math;

import 'impact_candidate.dart';

/// 초안 없이 관측 점만으로 선을 그려도 되는지: 점 수, 타격 직후 시작, 안 끊김, 한 번 이동 거리
/// 실영상 확인: 공이 아닌 선(나무·옷·클럽)은 늦게 시작하거나 한 번에 크게 뜀
abstract final class ObservedTrackCheck {
  static const int minimumPointCount = 3;
  // 타격에서 첫 점까지, 이어지는 점 사이의 시간 상한 (초, 30fps 2프레임 + 여유)
  static const double maximumStartDelaySeconds = 0.085;
  static const double maximumStepGapSeconds = 0.085;
  // 공 위치부터 점 사이 한 번 이동 거리 상한 (화면 비율). 눈 확인 9타: 공 0.22 이하, 몸·클럽 0.30 이상 (표본 작음)
  static const double maximumStep = 0.25;

  static bool isDrawable(ImpactCandidate candidate) {
    final List<TimedScreenPoint> points = candidate.trackPoints;
    final double? ballX = candidate.ballX;
    final double? ballY = candidate.ballY;
    if (points.length < minimumPointCount || ballX == null || ballY == null) {
      return false;
    }
    if (points.first.timeSeconds - candidate.timeSeconds >
        maximumStartDelaySeconds) {
      return false;
    }
    double previousX = ballX;
    double previousY = ballY;
    for (int index = 0; index < points.length; index++) {
      final TimedScreenPoint point = points[index];
      final double step = math.sqrt(
        math.pow(point.x - previousX, 2) + math.pow(point.y - previousY, 2),
      );
      final bool isBroken =
          index > 0 &&
          index < minimumPointCount &&
          point.timeSeconds - points[index - 1].timeSeconds >
              maximumStepGapSeconds;
      if (step > maximumStep || isBroken) return false;
      previousX = point.x;
      previousY = point.y;
    }
    return true;
  }
}
