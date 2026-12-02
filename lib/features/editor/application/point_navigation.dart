import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 점 편집 보조: 현재 시각에 가장 가까운 점, 이전·다음 점, 점 역할 이름(시작·정점·끝)
abstract final class PointNavigation {
  static const String startRoleLabel = '시작';
  static const String apexRoleLabel = '정점';
  static const String endRoleLabel = '끝';

  /// 시각에 가장 가까운 점 번호 (점이 없으면 null)
  static int? findNearestPointIndex(
    List<TrajectoryPoint> points,
    Duration time,
  ) {
    if (points.isEmpty) return null;
    int nearestIndex = 0;
    for (int pointIndex = 1; pointIndex < points.length; pointIndex++) {
      final Duration distance = (points[pointIndex].time - time).abs();
      final Duration nearestDistance = (points[nearestIndex].time - time).abs();
      if (distance < nearestDistance) nearestIndex = pointIndex;
    }
    return nearestIndex;
  }

  /// 현재 점에서 step만큼 이동한 번호 (양 끝에서는 멈춤)
  static int toSteppedIndex(int currentIndex, int step, int pointCount) =>
      (currentIndex + step).clamp(0, pointCount - 1);

  /// 점 역할 이름: 첫 점 시작, 마지막 점 끝, 가장 높은 점 정점 (그 외 null)
  static String? toRoleLabel(List<TrajectoryPoint> points, int pointIndex) {
    if (points.isEmpty) return null;
    if (pointIndex == 0) return startRoleLabel;
    if (pointIndex == points.length - 1) return endRoleLabel;
    // 화면 위쪽일수록 y가 작음
    int apexIndex = 0;
    for (int index = 1; index < points.length; index++) {
      if (points[index].position.dy < points[apexIndex].position.dy) {
        apexIndex = index;
      }
    }
    return apexIndex == pointIndex ? apexRoleLabel : null;
  }
}
