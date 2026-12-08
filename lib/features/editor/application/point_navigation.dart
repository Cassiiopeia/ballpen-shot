import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 점 편집 보조: 이전·다음 점, 점 역할 이름(시작·정점·끝)
abstract final class PointNavigation {
  static const String startRoleLabel = '시작';
  static const String apexRoleLabel = '정점';
  static const String endRoleLabel = '끝';

  /// 이동·번호 대상: 손잡이가 있는 점 번호 (예측 꼬리의 숨은 점 제외)
  static List<int> toHandleIndexes(BallFlight flight) => <int>[
    for (int index = 0; index < flight.points.length; index++)
      if (flight.hasPointHandle(index)) index,
  ];

  /// 현재 점에서 손잡이 step개만큼 이동한 점 번호 (양 끝에서는 멈춤)
  static int toSteppedIndex(
    int currentIndex,
    int step,
    List<int> handleIndexes,
  ) {
    // 손잡이 없는 점에서는 바로 앞 손잡이 기준
    final int order = handleIndexes.lastIndexWhere(
      (int index) => index <= currentIndex,
    );
    return handleIndexes[(order + step).clamp(0, handleIndexes.length - 1)];
  }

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
