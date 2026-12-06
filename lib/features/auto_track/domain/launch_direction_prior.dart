import 'dart:math' as math;

import 'impact_candidate.dart';

/// 발사 방향 사전 조건: 공 위치에서 첫 움직임이 위쪽 원뿔 안에 있어야 함
/// 조건 3개: 첫 이동 방향, 전체 이동 방향, 원뿔 밖(아래·옆으로 길게)이면 몸·클럽 움직임으로 봄
/// 정규화 좌표(세로 영상 기준) 판정, 이동이 짧아 방향을 알 수 없으면 통과
/// 화면 비율을 받으면 원본 px 각도로도 재서 둘 중 하나라도 원뿔 안이면 통과 (#233, 비행 점 경로 검사만)
abstract final class LaunchDirectionPrior {
  // 위쪽(화면 y 감소)에서 벗어날 수 있는 최대 각도 (도): 공은 티에서 위·안쪽으로 뜸
  static const double maximumAngleFromUpDegrees = 45;
  // 방향을 따질 최소 이동 (정규화 좌표): 이보다 짧으면 흔들림
  static const double minimumHeadingDistance = 0.03;

  /// 후보가 사전 조건을 지키는지 (공 위치나 발사 점이 없으면 판단 근거가 없어 통과)
  static bool isPlausible(ImpactCandidate candidate) =>
      findViolation(candidate) == null;

  /// 어긴 조건의 사유 (영어 로그용 문구), 지켰거나 판단 근거가 없으면 null
  static String? findViolation(ImpactCandidate candidate) {
    final double? ballX = candidate.ballX;
    final double? ballY = candidate.ballY;
    if (ballX == null || ballY == null) return null;
    return findViolationOfPoints(
      ballX: ballX,
      ballY: ballY,
      points: candidate.trackPoints,
    );
  }

  /// 공 위치(정규화)와 발사 점 > 어긴 조건의 사유 (점이 없거나 지켰으면 null)
  /// frameAspectRatio: 화면 가로/세로 (세로 영상 정규화 각도는 가로 이동을 키워, 사람에 가려 늦게 잡힌 왼쪽 발사를 원뿔 밖으로 봄)
  static String? findViolationOfPoints({
    required double ballX,
    required double ballY,
    required List<TimedScreenPoint> points,
    double? frameAspectRatio,
  }) {
    if (points.isEmpty) return null;
    final TimedScreenPoint? firstMoved = _findFirstMovedPoint(
      points,
      ballX,
      ballY,
    );
    if (firstMoved == null) return null;
    return _describeViolation(
          'first move',
          firstMoved.x - ballX,
          firstMoved.y - ballY,
          frameAspectRatio,
        ) ??
        _describeViolation(
          'overall move',
          points.last.x - ballX,
          points.last.y - ballY,
          frameAspectRatio,
        );
  }

  /// 공 위치에서 최소 거리 이상 떨어진 첫 점
  static TimedScreenPoint? _findFirstMovedPoint(
    List<TimedScreenPoint> points,
    double ballX,
    double ballY,
  ) {
    for (final TimedScreenPoint point in points) {
      if (math.sqrt(
            math.pow(point.x - ballX, 2) + math.pow(point.y - ballY, 2),
          ) >=
          minimumHeadingDistance) {
        return point;
      }
    }
    return null;
  }

  /// 이동(dx, dy)이 위쪽 원뿔 밖이면 사유, 안이면 null (화면 비율이 있으면 원본 px 각도로도 판정)
  static String? _describeViolation(
    String label,
    double deltaX,
    double deltaY,
    double? frameAspectRatio,
  ) {
    if (math.sqrt(deltaX * deltaX + deltaY * deltaY) < minimumHeadingDistance) {
      return null;
    }
    if (deltaY >= 0) return '$label goes downward';
    final double angleFromUpDegrees = _angleFromUpDegrees(deltaX, deltaY);
    final bool isInsidePixelCone =
        frameAspectRatio != null &&
        _angleFromUpDegrees(deltaX * frameAspectRatio, deltaY) <=
            maximumAngleFromUpDegrees;
    if (angleFromUpDegrees > maximumAngleFromUpDegrees && !isInsidePixelCone) {
      return '$label ${angleFromUpDegrees.toStringAsFixed(0)} deg from up'
          ' (limit ${maximumAngleFromUpDegrees.toStringAsFixed(0)})';
    }
    return null;
  }

  static double _angleFromUpDegrees(double deltaX, double deltaY) =>
      math.atan2(deltaX.abs(), -deltaY) * 180 / math.pi;
}
